import Darwin
import Foundation

public enum EngineError: LocalizedError {
    case binaryMissing
    case notConfigured
    case backend(String)

    public var errorDescription: String? {
        switch self {
        case .binaryMissing:
            return "The bundled sync engine is missing. Reinstall iDrive or run `make engine` in the source tree."
        case .notConfigured:
            return "This drive has not been signed in yet."
        case .backend(let message):
            return message
        }
    }
}

public struct TransferStats: Sendable {
    public var bytes: Int64
    public var totalBytes: Int64
    public var speed: Double
    public var transfers: Int
    public var totalTransfers: Int
    public var errors: Int
    public var eta: Double?

    public init(bytes: Int64 = 0, totalBytes: Int64 = 0, speed: Double = 0, transfers: Int = 0, totalTransfers: Int = 0, errors: Int = 0, eta: Double? = nil) {
        self.bytes = bytes
        self.totalBytes = totalBytes
        self.speed = speed
        self.transfers = transfers
        self.totalTransfers = totalTransfers
        self.errors = errors
        self.eta = eta
    }
}

/// Thin, typed wrapper around the embedded rclone binary.
public actor RcloneEngine {
    public private(set) var binary: URL?
    public private(set) var version: String?
    public let configURL: URL
    private let binaryOverride: URL?

    private var authorizeTask: ShellTask?
    private var authorizeGeneration = 0
    private var copyTasks: [UUID: ShellTask] = [:]

    public init(configURL: URL = AppPaths.rcloneConfig, binary: URL? = nil) {
        self.configURL = configURL
        self.binary = binary
        self.binaryOverride = binary
    }

    // MARK: - Discovery

    public static func findBinary() -> URL? {
        var candidates: [String] = []
        if let override = ProcessInfo.processInfo.environment["IDRIVE_RCLONE"], !override.isEmpty {
            candidates.append(override)
        }
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("bin/rclone").path)
        }
        if let executable = Bundle.main.executableURL {
            candidates.append(executable.deletingLastPathComponent().appendingPathComponent("rclone").path)
        }
        let cwd = FileManager.default.currentDirectoryPath
        candidates.append(cwd + "/.build/engine/rclone")
        candidates.append(cwd + "/Vendor/rclone")
        candidates.append("/opt/homebrew/bin/rclone")
        candidates.append("/usr/local/bin/rclone")
        candidates.append(NSHomeDirectory() + "/.local/bin/rclone")

        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    @discardableResult
    public func refresh() async -> String? {
        binary = binaryOverride ?? Self.findBinary()
        guard let binary else {
            version = nil
            return nil
        }
        do {
            let result = try await Shell.run(binary, ["version"])
            let first = result.stdout.split(separator: "\n").first.map(String.init) ?? ""
            version = first.replacingOccurrences(of: "rclone ", with: "").trimmingCharacters(in: .whitespaces)
        } catch {
            version = nil
        }
        return version
    }

    public var isReady: Bool { binary != nil }

    public func currentBinary() -> URL? { binary }

    private func requireBinary() throws -> URL {
        guard let binary else { throw EngineError.binaryMissing }
        return binary
    }

    private func baseArgs() -> [String] {
        ["--config", configURL.path]
    }

    // MARK: - Config

    public func remoteNames() async -> [String] {
        let remotes = await configRemotes()
        return remotes.keys.sorted()
    }

    /// Parses `rclone config dump` (JSON in current rclone versions, INI in older ones).
    public func configRemotes() async -> [String: [String: String]] {
        guard let binary else { return [:] }
        guard let result = try? await Shell.run(binary, baseArgs() + ["config", "dump"]), result.succeeded else {
            return [:]
        }
        if let data = result.stdout.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: [String: Any]] {
            var remotes: [String: [String: String]] = [:]
            for (name, values) in json {
                remotes[name] = values.mapValues { "\($0)" }
            }
            return remotes
        }
        var remotes: [String: [String: String]] = [:]
        var current: String?
        for rawLine in result.stdout.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix(";") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") {
                let name = String(line.dropFirst().dropLast())
                current = name
                remotes[name] = [:]
                continue
            }
            guard let equals = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<equals]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: equals)...]).trimmingCharacters(in: .whitespaces)
            if let current {
                remotes[current]?[key] = value
            }
        }
        return remotes
    }

    public func createRemote(name: String, type: String, params: [String: String]) async throws {
        var args = baseArgs() + ["config", "create", name, type]
        for key in params.keys.sorted() {
            guard let value = params[key], !value.isEmpty else { continue }
            args.append("\(key)=\(value)")
        }
        let result = try await runConfigCommand(args)
        guard result.succeeded else {
            throw EngineError.backend(Self.friendly(result))
        }
        secureConfigFile()
    }

    public func updateRemote(name: String, params: [String: String]) async throws {
        var args = baseArgs() + ["config", "update", name]
        for key in params.keys.sorted() {
            guard let value = params[key], !value.isEmpty else { continue }
            args.append("\(key)=\(value)")
        }
        let result = try await runConfigCommand(args)
        guard result.succeeded else { throw EngineError.backend(Self.friendly(result)) }
        secureConfigFile()
    }

    /// `rclone config create/update` normally finishes as soon as the token is
    /// written. On some accounts (notably OneDrive with phantom drives) it can
    /// fall into an endless interactive prompt loop when stdin is closed, so
    /// every config command runs under a hard deadline.
    private func runConfigCommand(_ args: [String], timeout: TimeInterval = 75) async throws -> ShellResult {
        let binary = try requireBinary()
        let task: ShellTask
        do {
            task = try ShellTask(executable: binary, arguments: args)
        } catch {
            throw EngineError.backend(error.localizedDescription)
        }
        do {
            try task.start()
        } catch {
            throw EngineError.backend(error.localizedDescription)
        }
        return try await withThrowingTaskGroup(of: ShellResult.self) { group in
            group.addTask { try await task.wait() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                task.terminate()
                throw EngineError.backend("The cloud provider did not respond in time. Check your connection and try again.")
            }
            guard let first = try await group.next() else {
                throw EngineError.backend("The sync engine returned no result.")
            }
            group.cancelAll()
            return first
        }
    }

    public func deleteRemote(name: String) async {
        guard let binary else { return }
        _ = try? await Shell.run(binary, baseArgs() + ["config", "delete", name])
    }

    public func remoteExists(_ name: String) async -> Bool {
        await configRemotes()[name] != nil
    }

    private func secureConfigFile() {
        guard FileManager.default.fileExists(atPath: configURL.path) else { return }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configURL.path)
    }

    // MARK: - OAuth

    /// rclone's OAuth helper always listens on 127.0.0.1:53682. If a helper
    /// from a cancelled sign-in or a previous launch is still alive, every
    /// new sign-in fails with "address already in use". Clean those helpers
    /// up before opening the browser and whenever the app starts or quits.
    public func cleanupStaleAuthorizeProcesses() async {
        let ps = URL(fileURLWithPath: "/bin/ps")
        guard let result = try? await Shell.run(ps, ["-axo", "pid=,command="]), result.succeeded else { return }
        var pids: [Int32] = []
        for rawLine in result.stdout.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let space = line.firstIndex(of: " "), let pid = Int32(line[..<space]) else { continue }
            let command = String(line[space...])
            guard command.contains("rclone authorize") else { continue }
            let ours = command.contains("iDrive.app/")
                || command.contains("Contents/Resources/bin/rclone")
                || (binary.map { command.contains($0.path) } ?? false)
            guard ours else { continue }
            pids.append(pid)
        }
        guard !pids.isEmpty else { return }
        for pid in pids { kill(pid, SIGTERM) }
        try? await Task.sleep(nanoseconds: 250_000_000)
        for pid in pids where kill(pid, 0) == 0 { kill(pid, SIGKILL) }
        try? await Task.sleep(nanoseconds: 100_000_000)
    }

    public func authorize(
        type: String,
        clientID: String? = nil,
        clientSecret: String? = nil,
        onStatus: @escaping @Sendable (String) -> Void
    ) async throws -> String {
        let binary = try requireBinary()
        authorizeGeneration += 1
        let generation = authorizeGeneration

        // Only one rclone authorize helper can own port 53682 at a time.
        await stopActiveAuthorize()
        await cleanupStaleAuthorizeProcesses()
        guard authorizeGeneration == generation else { throw EngineError.backend("Sign-in cancelled") }
        if await Self.listeningPID(port: 53682) != nil {
            throw EngineError.backend("Port 53682 is already in use by another app. Close it and try again.")
        }

        var args = ["authorize", type]
        if let clientID, !clientID.isEmpty, let clientSecret, !clientSecret.isEmpty {
            args.append(clientID)
            args.append(clientSecret)
        }
        args += baseArgs()

        let task = try ShellTask(executable: binary, arguments: args)
        task.onStdout = { line in onStatus(line) }
        task.onStderr = { line in onStatus(line) }
        authorizeTask = task
        defer { if authorizeTask === task { authorizeTask = nil } }

        do {
            try task.start()
        } catch {
            throw EngineError.backend(error.localizedDescription)
        }

        let result: ShellResult
        do {
            result = try await withThrowingTaskGroup(of: ShellResult.self) { group in
                group.addTask { try await task.wait() }
                group.addTask {
                    try await Task.sleep(nanoseconds: 600_000_000_000)
                    task.terminate()
                    throw EngineError.backend("Sign-in timed out")
                }
                guard let first = try await group.next() else {
                    throw EngineError.backend("Sign-in cancelled")
                }
                group.cancelAll()
                return first
            }
        } catch {
            await Self.finish(task)
            if authorizeGeneration != generation || Task.isCancelled {
                throw EngineError.backend("Sign-in cancelled")
            }
            if let engineError = error as? EngineError { throw engineError }
            throw EngineError.backend(error.localizedDescription)
        }

        if authorizeGeneration != generation || Task.isCancelled {
            await Self.finish(task)
            throw EngineError.backend("Sign-in cancelled")
        }
        if result.code == 0, let token = Self.parseToken(from: result.stdout) {
            return token
        }
        throw EngineError.backend(Self.friendly(result))
    }

    public func cancelAuthorize() {
        authorizeGeneration += 1
        authorizeTask?.terminate()
    }

    private func stopActiveAuthorize() async {
        guard let task = authorizeTask else { return }
        authorizeTask = nil
        await Self.finish(task)
    }

    /// Terminates a helper process and waits until it is really gone so the
    /// OAuth callback port is free before the next sign-in starts.
    private static func finish(_ task: ShellTask) async {
        if task.isRunning { task.terminate() }
        let deadline = Date().addingTimeInterval(1.5)
        while task.isRunning, Date() < deadline {
            try? await Task.sleep(nanoseconds: 60_000_000)
        }
        if task.isRunning {
            kill(task.pid, SIGKILL)
            try? await Task.sleep(nanoseconds: 80_000_000)
        }
    }

    static func listeningPID(port: Int) async -> Int32? {
        guard let lsof = Shell.which("lsof") else { return nil }
        guard let result = try? await Shell.run(lsof, ["-nP", "-iTCP:\(port)", "-sTCP:LISTEN", "-t"]), result.succeeded else { return nil }
        for token in result.stdout.split(whereSeparator: { $0.isWhitespace }) {
            if let pid = Int32(token) { return pid }
        }
        return nil
    }

    static func parseToken(from output: String) -> String? {
        let startMarker = "Paste the following into your remote machine --->"
        let endMarker = "<---End paste"
        if let start = output.range(of: startMarker),
           let end = output.range(of: endMarker, range: start.upperBound..<output.endIndex) {
            let token = output[start.upperBound..<end.lowerBound]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty { return token }
        }
        // Fallback: last JSON object printed on a single line.
        let lines = output.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        for line in lines.reversed() where line.hasPrefix("{") && line.hasSuffix("}") {
            return line
        }
        return nil
    }

    // MARK: - Remote operations

    public nonisolated func remotePath(remote: String, path: String) -> String {
        let trimmed = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "\(remote):" : "\(remote):\(trimmed)"
    }

    public func about(remote: String, path: String = "") async throws -> AboutInfo? {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + ["about", remotePath(remote: remote, path: path), "--json"])
        guard result.succeeded else { return nil }
        guard let data = result.stdout.data(using: .utf8) else { return nil }
        struct Raw: Decodable {
            var total: Int64?
            var used: Int64?
            var free: Int64?
            var trashed: Int64?
        }
        guard let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return nil }
        return AboutInfo(total: raw.total, used: raw.used, free: raw.free, trashed: raw.trashed)
    }

    public func lsjson(remote: String, path: String) async throws -> [RemoteEntry] {
        let binary = try requireBinary()
        let target = remotePath(remote: remote, path: path)
        let result = try await Shell.run(binary, baseArgs() + ["lsjson", target, "--max-depth", "1"])
        guard result.succeeded else {
            throw EngineError.backend(Self.friendlyMessage(result))
        }
        guard let data = result.stdout.data(using: .utf8), !result.stdout.isEmpty else { return [] }
        do {
            var entries = try JSONDecoder().decode([RemoteEntry].self, from: data)
            entries.sort { lhs, rhs in
                if lhs.isDir != rhs.isDir { return lhs.isDir }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
            return entries
        } catch {
            throw EngineError.backend("Could not read this folder. \(error.localizedDescription)")
        }
    }

    public func mkdir(remote: String, path: String) async throws {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + ["mkdir", remotePath(remote: remote, path: path)])
        guard result.succeeded else { throw EngineError.backend(Self.friendlyMessage(result)) }
    }

    public func deleteFile(remote: String, path: String) async throws {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + ["deletefile", remotePath(remote: remote, path: path)])
        guard result.succeeded else { throw EngineError.backend(Self.friendlyMessage(result)) }
    }

    public func purge(remote: String, path: String) async throws {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + ["purge", remotePath(remote: remote, path: path)])
        guard result.succeeded else { throw EngineError.backend(Self.friendlyMessage(result)) }
    }

    public func moveTo(remote: String, from: String, to: String) async throws {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + [
            "moveto", remotePath(remote: remote, path: from), remotePath(remote: remote, path: to)
        ])
        guard result.succeeded else { throw EngineError.backend(Self.friendlyMessage(result)) }
    }

    /// Streams progress from `rclone copy`. Cancellable through `cancelTransfer(id:)`.
    public func copyStreaming(
        id: UUID,
        source: String,
        destination: String,
        transfers: Int,
        onStats: @escaping @Sendable (TransferStats) -> Void
    ) async throws {
        let binary = try requireBinary()
        let args = baseArgs() + [
            "copy", source, destination,
            "--stats", "600ms",
            "--stats-log-level", "NOTICE",
            "--use-json-log",
            "--transfers", String(max(1, transfers)),
            "--checkers", "8",
            "--log-level", "ERROR",
            "--create-empty-src-dirs",
        ]
        let task = try ShellTask(executable: binary, arguments: args)
        copyTasks[id] = task
        defer { copyTasks[id] = nil }

        task.onStdout = { line in Self.consumeStatsLine(line, onStats) }
        task.onStderr = { line in Self.consumeStatsLine(line, onStats) }

        do {
            try task.start()
        } catch {
            throw EngineError.backend(error.localizedDescription)
        }

        let result = try await task.wait()
        if result.code == 143 || result.code == 15 {
            throw ShellError.cancelled
        }
        guard result.code == 0 else {
            throw EngineError.backend(Self.friendlyMessage(result))
        }
    }

    public func cancelTransfer(id: UUID) {
        copyTasks[id]?.terminate()
        copyTasks[id] = nil
    }

    /// Small, non-streaming copy used for previews and one-off moves.
    public func copyTo(source: String, destination: String) async throws {
        let binary = try requireBinary()
        let result = try await Shell.run(binary, baseArgs() + ["copyto", source, destination, "--log-level", "ERROR"])
        guard result.succeeded else { throw EngineError.backend(Self.friendlyMessage(result)) }
    }

    public func size(remote: String, path: String) async -> Int64? {
        guard let binary else { return nil }
        let result = try? await Shell.run(binary, baseArgs() + ["size", remotePath(remote: remote, path: path), "--json"])
        guard let result, result.succeeded, let data = result.stdout.data(using: .utf8) else { return nil }
        struct Raw: Decodable { var bytes: Int64? }
        return (try? JSONDecoder().decode(Raw.self, from: data))?.bytes
    }

    static func consumeStatsLine(_ line: String, _ onStats: @Sendable (TransferStats) -> Void) {
        guard line.hasPrefix("{"), let data = line.data(using: .utf8) else { return }
        struct Payload: Decodable {
            struct Stats: Decodable {
                var bytes: Double?
                var totalBytes: Double?
                var speed: Double?
                var transfers: Int?
                var totalTransfers: Int?
                var errors: Int?
                var eta: Double?
            }
            var stats: Stats?
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data), let stats = payload.stats else { return }
        onStats(TransferStats(
            bytes: Int64(stats.bytes ?? 0),
            totalBytes: Int64(stats.totalBytes ?? 0),
            speed: stats.speed ?? 0,
            transfers: stats.transfers ?? 0,
            totalTransfers: stats.totalTransfers ?? 0,
            errors: stats.errors ?? 0,
            eta: stats.eta
        ))
    }

    // MARK: - Live mount stats (rclone rc)

    public func mountStats(port: Int) async -> TransferStats? {
        guard let url = URL(string: "http://127.0.0.1:\(port)/core/stats") else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3
        request.httpBody = Data("{}".utf8)
        guard let (data, response) = try? await URLSession.shared.data(for: request) else { return nil }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
        struct Raw: Decodable {
            var bytes: Double?
            var totalBytes: Double?
            var speed: Double?
            var transfers: Int?
            var totalTransfers: Int?
            var errors: Int?
            var eta: Double?
        }
        guard let raw = try? JSONDecoder().decode(Raw.self, from: data) else { return nil }
        return TransferStats(
            bytes: Int64(raw.bytes ?? 0),
            totalBytes: Int64(raw.totalBytes ?? 0),
            speed: raw.speed ?? 0,
            transfers: raw.transfers ?? 0,
            totalTransfers: raw.totalTransfers ?? 0,
            errors: raw.errors ?? 0,
            eta: raw.eta
        )
    }

    // MARK: - Helpers

    nonisolated static func friendly(_ result: ShellResult) -> String {
        friendlyMessage(result)
    }

    nonisolated static func friendlyMessage(_ result: ShellResult) -> String {
        let raw = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        var message = raw.isEmpty ? fallback : raw
        // rclone prefixes diagnostics with timestamps and levels.
        if let range = message.range(of: "ERROR : ") {
            message = String(message[range.upperBound...])
        }
        if let range = message.range(of: "Failed to ") {
            message = String(message[range.lowerBound...])
        }
        let lower = message.lowercased()
        if lower.contains("401") || lower.contains("unauthorized") || lower.contains("invalid_grant") || lower.contains("token expired") {
            return "The sign-in for this drive has expired. Open the drive and sign in again."
        }
        if lower.contains("address already in use") || lower.contains("failed to start auth webserver") {
            return "Another sign-in is still open. Close it and try again."
        }
        if lower.contains("rate limit") || lower.contains("rate_limit") || lower.contains("too many requests") || lower.contains("429") {
            return "Google Drive rate-limited rclone's shared sign-in client. Open “Use your own OAuth app (optional)”, enter a Google Cloud Desktop app Client ID and secret, then sign in again."
        }
        if lower.contains("sign-in timed out") {
            return "Sign-in timed out. Please try again."
        }
        if lower.contains("no such host") || lower.contains("network is unreachable") || lower.contains("connection refused") {
            return "Network error. Check your connection and try again."
        }
        if lower.contains("directory not found") || lower.contains("object not found") {
            return "That folder no longer exists in the cloud."
        }
        if message.count > 600 {
            message = String(message.prefix(600)) + "…"
        }
        return message.isEmpty ? "The sync engine reported an unknown error." : message
    }
}
