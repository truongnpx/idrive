import Foundation
import Testing
@testable import iDriveKit

@Suite("OneDrive resolver")
struct OneDriveResolverTests {
    @Test func extractsAccessToken() {
        #expect(OneDriveResolver.accessToken(fromTokenBlob: #"{"access_token":"abc","refresh_token":"def"}"#) == "abc")
        #expect(OneDriveResolver.accessToken(fromTokenBlob: #"{"access_token":""}"#) == nil)
        #expect(OneDriveResolver.accessToken(fromTokenBlob: "not json") == nil)
    }

    @Test func candidateOrderingPutsDefaultAndPersonalFirst() {
        let drives = [
            OneDriveResolver.Drive(id: "shared-1", name: "Shared", driveType: "documentLibrary"),
            OneDriveResolver.Drive(id: "b!broken", name: "Ghost", driveType: "personal"),
            OneDriveResolver.Drive(id: "8833", name: "OneDrive", driveType: "personal"),
            OneDriveResolver.Drive(id: "biz", name: "Work", driveType: "business"),
            OneDriveResolver.Drive(id: "8833", name: "Duplicate", driveType: "personal"),
        ]
        let ids = OneDriveResolver.candidateDriveIDs(defaultDriveID: "8833", drives: drives)
        #expect(ids == ["8833", "b!broken", "biz", "shared-1"])
    }

    @Test func candidateOrderingWithoutDefault() {
        let drives = [
            OneDriveResolver.Drive(id: "a", driveType: "business"),
            OneDriveResolver.Drive(id: "b", driveType: "personal"),
        ]
        #expect(OneDriveResolver.candidateDriveIDs(defaultDriveID: nil, drives: drives) == ["b", "a"])
        #expect(OneDriveResolver.candidateDriveIDs(defaultDriveID: "  ", drives: []) == [])
    }

    /// Manual check against a real account:
    /// `IDRIVE_TEST_ONEDRIVE_TOKEN='{"access_token":"..."}' swift test --filter OneDrive`.
    @Test func liveGraphLookup() async {
        guard let token = ProcessInfo.processInfo.environment["IDRIVE_TEST_ONEDRIVE_TOKEN"], !token.isEmpty else { return }
        let id = await OneDriveResolver.resolveDriveID(tokenBlob: token)
        #expect(id != nil)
    }
}
