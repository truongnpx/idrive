import Foundation
import Testing
@testable import iDriveKit

@Suite("iDrive core")
struct CoreTests {
    @Test func tokenParsing() {
        let output = """
        Waiting for code...
        Got code
        Paste the following into your remote machine --->
        {"access_token":"abc","refresh_token":"def","expiry":"2027-01-01T00:00:00Z"}
        <---End paste
        """
        #expect(
            RcloneEngine.parseToken(from: output)
                == #"{"access_token":"abc","refresh_token":"def","expiry":"2027-01-01T00:00:00Z"}"#
        )
    }

    @Test func tokenParsingFallback() {
        let output = "some noise\n{\"access_token\":\"x\"}\nbye"
        #expect(RcloneEngine.parseToken(from: output) == #"{"access_token":"x"}"#)
        #expect(RcloneEngine.parseToken(from: "nothing here") == nil)
    }

    @Test func nanosecondDates() {
        #expect(ISO8601.date(from: "2026-12-22T21:07:46.527200555+07:00") != nil)
        #expect(ISO8601.date(from: "2026-12-22T21:07:46+07:00") != nil)
        #expect(ISO8601.date(from: "not a date") == nil)
    }

    @Test func remoteEntryDecoding() throws {
        let json = """
        [
          {"Path":"docs","Name":"docs","Size":-1,"MimeType":"inode/directory","ModTime":"2026-12-22T21:07:46.527200555+07:00","IsDir":true},
          {"Path":"docs/a.txt","Name":"a.txt","Size":1234,"MimeType":"text/plain","ModTime":"2026-12-22T21:07:46+07:00","IsDir":false}
        ]
        """
        let entries = try JSONDecoder().decode([RemoteEntry].self, from: Data(json.utf8))
        #expect(entries.count == 2)
        #expect(entries[0].isDir)
        #expect(entries[1].size == 1234)
        #expect(entries[1].modified != nil)
    }

    @Test func transferStatsParsing() {
        let line = #"{"level":"info","msg":"x","stats":{"bytes":2048,"totalBytes":4096,"speed":1024.5,"transfers":1,"totalTransfers":2,"errors":0,"eta":2}}"#
        final class Box: @unchecked Sendable { var value: TransferStats? }
        let box = Box()
        RcloneEngine.consumeStatsLine(line) { box.value = $0 }
        #expect(box.value?.bytes == 2048)
        #expect(box.value?.totalBytes == 4096)
        #expect(abs((box.value?.speed ?? 0) - 1024.5) < 0.01)
        #expect(box.value?.totalTransfers == 2)
    }

    @Test func targetPath() {
        var drive = Drive(name: "Work", providerID: "drive", remoteName: "idrive-drive-abcd", rootPath: "/Team/")
        #expect(MountService.target(for: drive) == "idrive-drive-abcd:Team")
        drive.rootPath = ""
        #expect(MountService.target(for: drive) == "idrive-drive-abcd:")
    }

    @Test func volumeNameSanitising() {
        #expect(Drive(name: "My / Cloud: Drive", providerID: "drive", remoteName: "r").volumeName == "My - Cloud- Drive")
        #expect(Drive(name: "   ", providerID: "drive", remoteName: "r").volumeName == "iDrive")
    }

    @Test func uniqueMountPathDoesNotCollideWithRealDirs() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("idrive-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let path = MountService.uniqueMountPath(root: root, volumeName: "Demo")
        #expect(path == root.appendingPathComponent("Demo").path)
    }

    @Test func versionComparison() {
        #expect(UpdateChecker.isNewer("1.2.0", than: "1.1.9"))
        #expect(UpdateChecker.isNewer("2.0", than: "1.9.9"))
        #expect(!UpdateChecker.isNewer("1.2.0", than: "1.2.0"))
        #expect(!UpdateChecker.isNewer("1.2.0", than: "1.10.0"))
    }

    @Test func bandwidthFormatting() {
        #expect(Fmt.bandwidth("") == "Unlimited")
        #expect(Fmt.bandwidth("10M").contains("10"))
        #expect(Fmt.bandwidth("500K").contains("500"))
    }

    @Test func settingsRoundTrip() throws {
        var settings = AppSettings()
        settings.language = .vietnamese
        settings.healthInterval = 30
        settings.defaultCacheMode = .full
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        #expect(settings == decoded)
    }

    @Test func settingsTolerantDecoding() throws {
        let partial = Data(#"{"language":"vietnamese"}"#.utf8)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: partial)
        #expect(decoded.language == .vietnamese)
        #expect(decoded.defaultCacheMode == .writes)
        #expect(decoded.concurrentTransfers == 4)
    }

    @Test func providerCatalogIntegrity() {
        let ids = ProviderCatalog.all.map(\.id)
        #expect(ids.count == Set(ids).count)
        for provider in ProviderCatalog.all {
            #expect(!provider.symbol.isEmpty)
            #expect(!provider.name.isEmpty)
            if provider.isOAuth {
                #expect(provider.fields.isEmpty)
            } else {
                #expect(!provider.fields.isEmpty)
            }
        }
    }

    @Test @MainActor func breadcrumbs() {
        let drive = Drive(name: "Cloud", providerID: "drive", remoteName: "r", rootPath: "root")
        let browser = RemoteBrowser(drive: drive, engine: RcloneEngine())
        browser.path = "root/a/b"
        #expect(browser.breadcrumbs.map(\.0) == ["Cloud", "a", "b"])
        #expect(browser.relativePath == "a/b")
    }

    @Test func localizationFallsBackToEnglish() {
        let loc = Localizer.shared
        loc.apply(.english)
        #expect(loc.t("Add Drive") == "Add Drive")
        loc.apply(.vietnamese)
        #expect(loc.t("Add Drive") == "Thêm ổ đĩa")
        #expect(loc.t("Some unknown string") == "Some unknown string")
        loc.apply(.english)
    }

    @Test func transferStateFinish() {
        #expect(Transfer.State.completed.isFinished)
        #expect(Transfer.State.failed("x").isFinished)
        #expect(!Transfer.State.running.isFinished)
    }

    @Test func cacheModesCoverAllOptions() {
        #expect(CacheMode.allCases.map(\.rawValue) == ["off", "minimal", "writes", "full"])
    }
}
