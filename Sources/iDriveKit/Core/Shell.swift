import Foundation

public struct ShellResult: Sendable {
    public let code: Int32
    public let stdout: String
    public let stderr: String

    public init(code: Int32, stdout: String, stderr: String) {
        self.code = code
        self.stdout = stdout
        self.stderr = stderr
    }

    public var succeeded: Bool { code == 0 }

    public var combined: String {
        [stdout, stderr].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

public enum ShellError: LocalizedError {
    case launchFailed(String)
    case failed(code: Int32, message: String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .launchFailed(let m): return m
        case .failed(let code, let message): return message.isEmpty ? "Process exited with code \(code)" : message
        case .cancelled: return "Cancelled"
        }
    }
}

/// A child process that streams its output line by line.
public final class ShellTask: @unchecked Sendable {
    public let process = Process()
    private let outPipe = Pipe()
    private let errPipe = Pipe()
    private let lock = NSLock()
    private var outBuffer = Data()
    private var errBuffer = Data()
    private var outText = ""
    private var errText = ""
    private var continuation: CheckedContinuation<ShellResult, Error>?
    private var exitCode: Int32?
    private var outClosed = false
    private var errClosed = false
    private var finished = false
    private var result: ShellResult?

    public var onStdout: ((String) -> Void)?
    public var onStderr: ((String) -> Void)?

    public init(executable: URL, arguments: [String], environment: [String: String] = [:], cwd: URL? = nil) throws {
        process.executableURL = executable
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        for (key, value) in environment { env[key] = value }
        process.environment = env
        if let cwd { process.currentDirectoryURL = cwd }
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = FileHandle.nullDevice

        process.terminationHandler = { [weak self] proc in
            guard let self else { return }
            self.lock.lock()
            self.exitCode = proc.terminationStatus
            self.lock.unlock()
            self.completeIfReady()
        }
    }

    /// Starts background readers for stdout/stderr. Reading until EOF (instead
    /// of relying on a terminal notification) guarantees no output is lost
    /// when the child exits quickly.
    private func startReaders() {
        let outHandle = outPipe.fileHandleForReading
        let errHandle = errPipe.fileHandleForReading
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            while true {
                let data = outHandle.availableData
                if data.isEmpty { break }
                self?.consume(data, isError: false)
            }
            guard let self else { return }
            self.lock.lock()
            self.outClosed = true
            self.lock.unlock()
            self.completeIfReady()
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            while true {
                let data = errHandle.availableData
                if data.isEmpty { break }
                self?.consume(data, isError: true)
            }
            guard let self else { return }
            self.lock.lock()
            self.errClosed = true
            self.lock.unlock()
            self.completeIfReady()
        }
    }

    private func consume(_ data: Data, isError: Bool) {
        lock.lock()
        var lines: [String] = []
        if isError {
            errBuffer.append(data)
            while let index = errBuffer.firstIndex(of: 0x0A) {
                let lineData = errBuffer[errBuffer.startIndex..<index]
                errBuffer.removeSubrange(errBuffer.startIndex...index)
                if let line = String(data: lineData, encoding: .utf8) { lines.append(line) }
            }
            if let text = String(data: data, encoding: .utf8) { errText += text }
        } else {
            outBuffer.append(data)
            while let index = outBuffer.firstIndex(of: 0x0A) {
                let lineData = outBuffer[outBuffer.startIndex..<index]
                outBuffer.removeSubrange(outBuffer.startIndex...index)
                if let line = String(data: lineData, encoding: .utf8) { lines.append(line) }
            }
            if let text = String(data: data, encoding: .utf8) { outText += text }
        }
        lock.unlock()

        guard !lines.isEmpty else { return }
        for line in lines {
            if isError { onStderr?(line) } else { onStdout?(line) }
        }
    }

    /// Resolves the pending continuation once the process has exited and both
    /// pipes reached EOF. Safe to call from any thread and any number of times.
    private func completeIfReady() {
        lock.lock()
        if finished || exitCode == nil || !outClosed || !errClosed {
            lock.unlock()
            return
        }
        finished = true
        let outTail = String(data: outBuffer, encoding: .utf8) ?? ""
        let errTail = String(data: errBuffer, encoding: .utf8) ?? ""
        let final = ShellResult(code: exitCode ?? 0, stdout: outText, stderr: errText)
        result = final
        let cont = continuation
        continuation = nil
        lock.unlock()

        if !outTail.isEmpty { onStdout?(outTail) }
        if !errTail.isEmpty { onStderr?(errTail) }
        cont?.resume(returning: final)
    }

    public func start() throws {
        try process.run()
        startReaders()
    }

    public func wait() async throws -> ShellResult {
        return try await withCheckedThrowingContinuation { cont in
            lock.lock()
            if finished, let result {
                lock.unlock()
                cont.resume(returning: result)
                return
            }
            continuation = cont
            lock.unlock()
        }
    }

    public func terminate() {
        if process.isRunning {
            process.terminate()
        }
    }

    public func interrupt() {
        if process.isRunning {
            kill(process.processIdentifier, SIGINT)
        }
    }

    public var isRunning: Bool { process.isRunning }
    public var pid: Int32 { process.processIdentifier }
}

public enum Shell {
    public static func which(_ name: String) -> URL? {
        let paths = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)",
            "/bin/\(name)",
            "/sbin/\(name)",
            "/usr/sbin/\(name)",
        ]
        for path in paths where FileManager.default.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }

    @discardableResult
    public static func run(
        _ executable: URL,
        _ arguments: [String],
        environment: [String: String] = [:],
        cwd: URL? = nil
    ) async throws -> ShellResult {
        let task: ShellTask
        do {
            task = try ShellTask(executable: executable, arguments: arguments, environment: environment, cwd: cwd)
        } catch {
            throw ShellError.launchFailed(error.localizedDescription)
        }
        do {
            try task.start()
        } catch {
            throw ShellError.launchFailed(error.localizedDescription)
        }
        return try await task.wait()
    }

    @discardableResult
    public static func runChecked(
        _ executable: URL,
        _ arguments: [String],
        environment: [String: String] = [:],
        cwd: URL? = nil
    ) async throws -> ShellResult {
        let result = try await run(executable, arguments, environment: environment, cwd: cwd)
        guard result.succeeded else {
            let message = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw ShellError.failed(code: result.code, message: message.isEmpty ? result.stdout : message)
        }
        return result
    }

    /// Run a command, feeding a small amount of text to stdin.
    @discardableResult
    public static func runWithInput(
        _ executable: URL,
        _ arguments: [String],
        input: String,
        environment: [String: String] = [:]
    ) async throws -> ShellResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        for (key, value) in environment { env[key] = value }
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        let inPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        process.standardInput = inPipe

        do {
            try process.run()
        } catch {
            throw ShellError.launchFailed(error.localizedDescription)
        }

        if let data = input.data(using: .utf8) {
            inPipe.fileHandleForWriting.write(data)
        }
        try? inPipe.fileHandleForWriting.close()

        return try await withCheckedThrowingContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                cont.resume(returning: ShellResult(
                    code: process.terminationStatus,
                    stdout: String(data: outData, encoding: .utf8) ?? "",
                    stderr: String(data: errData, encoding: .utf8) ?? ""
                ))
            }
        }
    }
}
