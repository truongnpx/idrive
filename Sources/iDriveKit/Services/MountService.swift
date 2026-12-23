import Foundation
import Security

public enum MountError: LocalizedError {
    case engineMissing
    case mountRootUnavailable(String)
    case engineFailed(String)
    case mountFailed(String)
    case timeout

    public var errorDescription: String? {
        switch self {
        case .engineMissing:
            return "The bundled sync engine is missing."
        case .mountRootUnavailable(let path):
            return "iDrive cannot write to \(path). Choose another mount location in Settings."
        case .engineFailed(let message):
            return message
        case .mountFailed(let message):
            return message
        case .timeout:
            return "The drive did not finish mounting in time."
        }
    }
}

public final class MountSession: @unchecked Sendable {
    public let driveID: UUID
    public let mountPath: String
    public let servePort: Int
    public let rcPort: Int
    public let token: String
    public let logURL: URL
    public let startedAt: Date
    public let process: ShellTask

    public init(driveID: UUID, mountPath: String, servePort: Int, rcPort: Int, token: String, logURL: URL, startedAt: Date, process: ShellTask) {
        self.driveID = driveID
        self.mountPath = mountPath
        self.servePort = servePort
        self.rcPort = rcPort
        self.token = token
        self.logURL = logURL
        self.startedAt = startedAt
        self.process = process
    }

    public var isAlive: Bool { process.isRunning }

    public var webdavURL: String {
        "http://127.0.0.1:\(servePort)/\(token)/"
    }
}

/// Owns the lifecycle of the per-drive WebDAV servers and their macOS volumes.
public actor MountService {
    private var sessions: [UUID: MountSession] = [:]

    public init() {}

    public func session(for id: UUID) -> MountSession? {
        sessions[id]
    }

    public func activeSessions() -> [UUID: MountSession] {
        sessions
    }

    public func mount(drive: Drive, engine: RcloneEngine, settings: AppSettings) async throws -> MountSession {
        if let existing = sessions[drive.id], existing.isAlive, Self.isVolumeMounted(existing.mountPath) {
            return existing
        }
        if let existing = sessions[drive.id] {
            await teardown(existing)
            sessions[drive.id] = nil
        }

        guard let binary = await engine.currentBinary() ?? RcloneEngine.findBinary() else {
            throw MountError.engineMissing
        }

        let (root, _) = try Self.resolvedRoot(settings)
        try Self.prepareRoot(root)

        let mountPath = Self.uniqueMountPath(root: root, volumeName: drive.volumeName)
        try FileManager.default.createDirectory(atPath: mountPath, withIntermediateDirectories: true)

        let cacheDir = AppPaths.cacheDirectory.appendingPathComponent(drive.id.uuidString, isDirectory: true)
        AppPaths.ensure(cacheDir)

        let logURL = AppPaths.logsDirectory.appendingPathComponent("drive-\(drive.id.uuidString).log")
        Self.rotateLog(at: logURL)

        let servePort = Ports.free()
        var rcPort = Ports.free()
        while rcPort == servePort { rcPort = Ports.free() }
        let token = Self.randomToken()

        var args: [String] = [
            "--config", engine.configURL.path,
            "serve", "webdav", Self.target(for: drive),
            "--addr", "127.0.0.1:\(servePort)",
            "--baseurl", "/\(token)",
            "--vfs-cache-mode", drive.options.cacheMode.rawValue,
            "--cache-dir", cacheDir.path,
            "--dir-cache-time", drive.options.dirCacheTime.isEmpty ? "1m" : drive.options.dirCacheTime,
            "--rc",
            "--rc-addr", "127.0.0.1:\(rcPort)",
            "--rc-no-auth",
            "--log-file", logURL.path,
            "--log-level", "INFO",
            "--umask", "022",
            "--timeout", "10m",
            "--contimeout", "30s",
            "--stats", "0",
        ]

        if drive.options.cacheMode != .off, !drive.options.cacheMaxSize.isEmpty {
            args += ["--vfs-cache-max-size", drive.options.cacheMaxSize]
        }
        if drive.options.readOnly {
            args.append("--read-only")
        }
        let bandwidth = drive.options.bandwidthLimit.trimmingCharacters(in: .whitespaces)
        if !bandwidth.isEmpty {
            args += ["--bwlimit", bandwidth]
        }
        args += drive.options.extraFlags

        let task: ShellTask
        do {
            task = try ShellTask(executable: binary, arguments: args)
        } catch {
            throw MountError.engineFailed(error.localizedDescription)
        }

        var launchError = ""
        task.onStderr = { line in
            if line.contains("ERROR") || line.contains("Fatal") {
                launchError += line + "\n"
            }
        }

        do {
            try task.start()
        } catch {
            throw MountError.engineFailed(error.localizedDescription)
        }

        // Give the process a moment to fail fast (bad credentials, bad config).
        try? await Task.sleep(nanoseconds: 400_000_000)
        if !task.isRunning {
            let message = launchError.isEmpty ? "The sync engine stopped immediately." : launchError
            try? FileManager.default.removeItem(atPath: mountPath)
            throw MountError.engineFailed(Self.clean(message))
        }

        guard await Ports.waitForPort(servePort, timeout: 30) else {
            task.terminate()
            try? FileManager.default.removeItem(atPath: mountPath)
            throw MountError.timeout
        }

        let url = "http://127.0.0.1:\(servePort)/\(token)/"
        let mountTool = URL(fileURLWithPath: "/sbin/mount_webdav")
        let result: ShellResult
        do {
            result = try await Shell.run(mountTool, ["-S", url, mountPath])
        } catch {
            task.terminate()
            try? FileManager.default.removeItem(atPath: mountPath)
            throw MountError.mountFailed(error.localizedDescription)
        }

        guard result.succeeded else {
            task.terminate()
            try? FileManager.default.removeItem(atPath: mountPath)
            let detail = result.stderr.isEmpty ? result.stdout : result.stderr
            throw MountError.mountFailed(Self.clean(detail.isEmpty ? "mount_webdav failed with code \(result.code)" : detail))
        }

        // Confirm the volume really showed up.
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline, !Self.isVolumeMounted(mountPath) {
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        if !Self.isVolumeMounted(mountPath) {
            _ = try? await Shell.run(URL(fileURLWithPath: "/usr/sbin/diskutil"), ["unmount", "force", mountPath])
            task.terminate()
            throw MountError.mountFailed("The volume disappeared right after mounting.")
        }

        let session = MountSession(
            driveID: drive.id,
            mountPath: mountPath,
            servePort: servePort,
            rcPort: rcPort,
            token: token,
            logURL: logURL,
            startedAt: Date(),
            process: task
        )
        sessions[drive.id] = session
        return session
    }

    public func unmount(driveID: UUID) async {
        guard let session = sessions[driveID] else { return }
        await teardown(session)
        sessions[driveID] = nil
    }

    public func unmountAll() async {
        for (_, session) in sessions {
            await teardown(session)
        }
        sessions.removeAll()
    }

    public func forget(driveID: UUID) async {
        await unmount(driveID: driveID)
    }

    private func teardown(_ session: MountSession) async {
        let diskutil = URL(fileURLWithPath: "/usr/sbin/diskutil")
        if Self.isVolumeMounted(session.mountPath) {
            _ = try? await Shell.run(diskutil, ["unmount", session.mountPath])
            if Self.isVolumeMounted(session.mountPath) {
                _ = try? await Shell.run(diskutil, ["unmount", "force", session.mountPath])
            }
            if Self.isVolumeMounted(session.mountPath) {
                _ = try? await Shell.run(URL(fileURLWithPath: "/sbin/umount"), ["-f", session.mountPath])
            }
        }

        session.process.terminate()
        let deadline = Date().addingTimeInterval(4)
        while session.process.isRunning, Date() < deadline {
            try? await Task.sleep(nanoseconds: 120_000_000)
        }
        if session.process.isRunning {
            kill(session.process.pid, SIGKILL)
        }

        if !Self.isVolumeMounted(session.mountPath) {
            if let contents = try? FileManager.default.contentsOfDirectory(atPath: session.mountPath), contents.isEmpty {
                try? FileManager.default.removeItem(atPath: session.mountPath)
            }
        }
    }

    /// Removes volumes left behind by a crash or a force quit.
    public func cleanStaleMounts(drives: [Drive], settings: AppSettings) async {
        guard let root = try? Self.resolvedRoot(settings).0 else { return }
        for drive in drives {
            let path = root.appendingPathComponent(drive.volumeName).path
            if let session = sessions[drive.id], session.isAlive { continue }
            if Self.isVolumeMounted(path) {
                _ = try? await Shell.run(URL(fileURLWithPath: "/usr/sbin/diskutil"), ["unmount", "force", path])
            }
            // Also stop an orphaned WebDAV server from a previous crash so it
            // does not keep holding ports or polling the cloud.
            _ = try? await Shell.run(URL(fileURLWithPath: "/usr/bin/pkill"), ["-f", "serve webdav \(drive.remoteName):"])
        }
    }

    // MARK: - Root resolution

    public static func resolvedRoot(_ settings: AppSettings) throws -> (URL, Bool) {
        switch settings.mountRootKind {
        case .home:
            let url = AppPaths.defaultHomeMountRoot
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return (url, false)
        case .custom:
            let expanded = (settings.customMountRoot as NSString).expandingTildeInPath
            guard !expanded.isEmpty else {
                let url = AppPaths.defaultHomeMountRoot
                try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return (url, true)
            }
            let url = URL(fileURLWithPath: expanded, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return (url, false)
        case .volumes:
            let url = AppPaths.volumesMountRoot
            do {
                try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
                return (url, false)
            } catch {
                // /Volumes is owned by root. Fall back to the home folder so the
                // drive still mounts, and let the UI surface the hint.
                let fallback = AppPaths.defaultHomeMountRoot
                try? FileManager.default.createDirectory(at: fallback, withIntermediateDirectories: true)
                return (fallback, true)
            }
        }
    }

    private static func prepareRoot(_ root: URL) throws {
        if !FileManager.default.fileExists(atPath: root.path) {
            do {
                try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            } catch {
                throw MountError.mountRootUnavailable(root.path)
            }
        }
        guard FileManager.default.isWritableFile(atPath: root.path) else {
            throw MountError.mountRootUnavailable(root.path)
        }
    }

    public static func uniqueMountPath(root: URL, volumeName: String) -> String {
        var candidate = root.appendingPathComponent(volumeName).path
        var index = 2
        while isVolumeMounted(candidate) {
            candidate = root.appendingPathComponent("\(volumeName) (\(index))").path
            index += 1
            if index > 99 { break }
        }
        return candidate
    }

    // MARK: - System checks

    public static func isVolumeMounted(_ path: String) -> Bool {
        var info = statfs()
        guard statfs(path, &info) == 0 else { return false }
        let type = cString(info.f_fstypename)
        guard type == "webdav" else { return false }
        let mountedOn = cString(info.f_mntonname)
        return canonicalPath(mountedOn) == canonicalPath(path)
    }

    /// macOS volumes are case-insensitive by default, so `/Users/me/iDrive`
    /// and `/Users/me/idrive` can be the same directory while `statfs` reports
    /// whichever spelling the mount tool happened to use. Compare canonical,
    /// case-folded paths.
    private static func canonicalPath(_ path: String) -> String {
        let trimmed = path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
        let resolved = (trimmed as NSString).resolvingSymlinksInPath
        return resolved.lowercased()
    }

    public static func mountedWebDAVPaths(under root: URL) -> [String] {
        let rootPath = root.standardizedFileURL.path
        var results: [String] = []
        for volume in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? [] {
            guard volume.path.hasPrefix(rootPath) else { continue }
            if isVolumeMounted(volume.path) {
                results.append(volume.path)
            }
        }
        return results
    }

    private static func cString<T>(_ tuple: T) -> String {
        var value = tuple
        return withUnsafePointer(to: &value) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: MemoryLayout<T>.size) { chars in
                String(cString: chars)
            }
        }
    }

    // MARK: - Helpers

    public static func target(for drive: Drive) -> String {
        let trimmed = drive.rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return trimmed.isEmpty ? "\(drive.remoteName):" : "\(drive.remoteName):\(trimmed)"
    }

    static func randomToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func rotateLog(at url: URL) {
        let fm = FileManager.default
        guard let attributes = try? fm.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber, size.intValue > 2_000_000 else { return }
        try? fm.removeItem(at: url)
    }

    static func clean(_ message: String) -> String {
        message
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(4)
            .joined(separator: " ")
    }
}

public enum SystemSetup {
    /// Creates /Volumes/iDrive once, with the current user as owner.
    /// Uses the standard macOS administrator prompt; nothing is installed.
    public static func enableVolumesRoot() async throws {
        let uid = getuid()
        let gid = getgid()
        let script = "mkdir -p /Volumes/iDrive && chown \(uid):\(gid) /Volumes/iDrive && chmod 755 /Volumes/iDrive"
        let escaped = script.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let apple = "do shell script \"\(escaped)\" with administrator privileges"
        let result = try await Shell.run(URL(fileURLWithPath: "/usr/bin/osascript"), ["-e", apple])
        guard result.succeeded else {
            throw MountError.mountRootUnavailable("/Volumes/iDrive")
        }
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: "/Volumes/iDrive"
        )
    }

    public static var volumesRootReady: Bool {
        FileManager.default.isWritableFile(atPath: "/Volumes/iDrive")
    }
}
