import Foundation
import Testing
@testable import iDriveKit

@Suite("Shell")
struct ShellTests {
    @Test func runEcho() async throws {
        let result = try await Shell.run(URL(fileURLWithPath: "/bin/echo"), ["hello"])
        #expect(result.code == 0)
        #expect(result.stdout.contains("hello"))
    }

    @Test func runRcloneVersion() async throws {
        guard let binary = RcloneEngine.findBinary() else { return }
        let result = try await Shell.run(binary, ["version"])
        #expect(result.code == 0)
        #expect(result.stdout.contains("rclone"))
    }
}
