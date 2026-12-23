import Darwin
import Foundation
import Testing
@testable import iDriveKit

@Suite("Recovery helpers", .serialized)
struct RecoveryTests {
    private func writeHelper(at url: URL, pidFile: URL? = nil) throws {
        let record = pidFile.map { "echo $$ > \"\($0.path)\"\n" } ?? ""
        let script = """
        #!/bin/sh
        \(record)trap 'kill $child 2>/dev/null; exit 143' TERM INT
        echo 'Waiting for code...' >&2
        while true; do
          /bin/sleep 30 &
          child=$!
          wait $child
        done
        """
        try script.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }

    private func waitForPID(in file: URL) async -> Int32? {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if let text = try? String(contentsOf: file, encoding: .utf8),
               let pid = Int32(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return pid
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        return nil
    }

    @Test func mountStartupFailureTranslatesNetworkErrors() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-log-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = """
        2026/12/23 14:17:31 NOTICE: Serving remote control on http://127.0.0.1:49222/
        2026/12/23 14:17:40 ERROR : /: Dir.Stat error: Get "https://graph.microsoft.com/v1.0/me/drive": dial tcp: lookup graph.microsoft.com: no such host
        """
        try? log.write(to: url, atomically: true, encoding: .utf8)
        let message = MountService.startupFailure(stderr: "", logURL: url, logStart: 0)
        #expect(message == "Network error. Check your connection and try again.")
    }

    @Test func mountStartupFailureTranslatesExpiredSignIn() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-log-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        let log = "2026/12/23 14:17:40 ERROR : token expired: invalid_grant\n"
        try? log.write(to: url, atomically: true, encoding: .utf8)
        let message = MountService.startupFailure(stderr: "", logURL: url, logStart: 0)
        #expect(message == "The sign-in for this drive has expired. Open the drive and sign in again.")
    }

    @Test func mountStartupFailureIgnoresOlderLogLines() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-log-\(UUID().uuidString).log")
        defer { try? FileManager.default.removeItem(at: url) }
        try? "2026/12/23 10:00:00 ERROR : no such host\n".write(to: url, atomically: true, encoding: .utf8)
        let offset = MountService.fileSize(url)
        var data = (try? Data(contentsOf: url)) ?? Data()
        data.append(Data("2026/12/23 14:17:40 ERROR : invalid_grant\n".utf8))
        try? data.write(to: url, options: .atomic)
        let message = MountService.startupFailure(stderr: "", logURL: url, logStart: offset)
        #expect(message == "The sign-in for this drive has expired. Open the drive and sign in again.")
    }

    @Test func googleRateLimitErrorGuidesOwnClient() {
        let result = ShellResult(code: 1, stdout: "", stderr: "oauth2: \"rate_limit_exceeded\" too many requests\n")
        let message = RcloneEngine.friendlyMessage(result)
        #expect(message == "Google Drive rate-limited rclone's shared sign-in client. Open “Use your own OAuth app (optional)”, enter a Google Cloud Desktop app Client ID and secret, then sign in again.")
    }

    @Test @MainActor func composerUsesSharedClientByDefaultForGoogle() {
        let google = DriveComposer(engine: RcloneEngine(), settings: AppSettings(), provider: ProviderCatalog.provider(id: "drive"))
        #expect(!google.useCustomClient)
        #expect(google.customClientReady)
        #expect(google.canSignIn)
        google.useCustomClient = true
        #expect(!google.customClientReady)
        #expect(!google.canSignIn)
        google.clientID = "id.apps.googleusercontent.com"
        google.clientSecret = "secret"
        #expect(google.customClientReady)
        #expect(google.canSignIn)

        let oneDrive = DriveComposer(engine: RcloneEngine(), settings: AppSettings(), provider: ProviderCatalog.provider(id: "onedrive"))
        #expect(!oneDrive.useCustomClient)
        #expect(oneDrive.customClientReady)
        oneDrive.useCustomClient = true
        #expect(!oneDrive.customClientReady)
    }

    @Test func mountStartupFailureFallsBackToStderr() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-missing-\(UUID().uuidString).log")
        let message = MountService.startupFailure(stderr: "Fatal error: address already in use", logURL: url, logStart: 0)
        #expect(message == "Another sign-in is still open. Close it and try again.")
        #expect(MountService.startupFailure(stderr: "", logURL: url, logStart: 0) == "The sync engine stopped immediately.")
    }

    @Test func oldSettingsStillDecode() throws {
        let json = #"{"language":"system","mountRootKind":"home","autoReconnect":true}"#
        let settings = try JSONDecoder().decode(AppSettings.self, from: Data(json.utf8))
        #expect(settings.mountRootKind == .home)
        #expect(settings.finderSetupDismissed == false)
        #expect(settings.autoReconnect == true)
    }

    @Test func staleAuthorizeHelpersAreKilled() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-tests-\(UUID().uuidString)")
        let binDir = root.appendingPathComponent("iDrive.app/Contents/Resources/bin")
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = binDir.appendingPathComponent("rclone")
        let pidFile = root.appendingPathComponent("stale.pid")
        try writeHelper(at: fake, pidFile: pidFile)

        let process = Process()
        process.executableURL = fake
        process.arguments = ["authorize", "onedrive"]
        try process.run()
        let pid = await waitForPID(in: pidFile)
        defer {
            if let pid { kill(pid, SIGKILL) }
            if process.isRunning { process.terminate() }
        }
        let recorded = try #require(pid)
        #expect(process.isRunning)

        let engine = RcloneEngine(configURL: root.appendingPathComponent("rclone.conf"))
        await engine.cleanupStaleAuthorizeProcesses()
        try await Task.sleep(nanoseconds: 300_000_000)
        #expect(!process.isRunning, "stale rclone authorize helper survived cleanup")
        #expect(kill(recorded, 0) != 0, "stale helper process is still alive")
    }

    @Test func cancelAuthorizeStopsHelper() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fake = root.appendingPathComponent("fake-rclone")
        let pidFile = root.appendingPathComponent("cancel.pid")
        try writeHelper(at: fake, pidFile: pidFile)

        let engine = RcloneEngine(configURL: root.appendingPathComponent("rclone.conf"), binary: fake)
        let task = Task { try await engine.authorize(type: "drive") { _ in } }
        let pid = await waitForPID(in: pidFile)
        defer { if let pid { kill(pid, SIGKILL) } }
        let recorded = try #require(pid)
        #expect(kill(recorded, 0) == 0, "helper did not start")

        await engine.cancelAuthorize()
        do {
            _ = try await task.value
            Issue.record("authorize should have been cancelled")
        } catch {
            #expect(error.localizedDescription == "Sign-in cancelled")
        }
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(kill(recorded, 0) != 0, "cancelled helper is still running")
    }
}
