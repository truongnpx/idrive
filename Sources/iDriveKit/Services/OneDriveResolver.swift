import Foundation

/// Resolves the Microsoft Graph drive ID to store in a OneDrive remote.
///
/// rclone's interactive `config create` flow lists every drive returned by
/// `/me/drives` and, without a human at the keyboard, auto-selects the first
/// one. Some Microsoft accounts also expose phantom drives (their root cannot
/// be queried) ahead of the real OneDrive; rclone then loops forever retrying
/// the same broken choice and the app stays on “Creating…”.
///
/// Asking Graph for the default drive (`/me/drive`) first, then validating
/// `/drives/<id>/root` the same way rclone does, gives us a working ID up
/// front. We pass it to rclone as `config_driveid`, which skips the broken
/// selection flow entirely.
public enum OneDriveResolver {
    public struct Drive: Equatable, Sendable {
        public let id: String
        public let name: String
        public let driveType: String

        public init(id: String, name: String = "", driveType: String = "") {
            self.id = id
            self.name = name
            self.driveType = driveType
        }
    }

    private struct DriveDTO: Decodable {
        let id: String?
        let name: String?
        let driveType: String?
    }

    private struct DriveListDTO: Decodable {
        let value: [DriveDTO]?
    }

    public static let graphBase = "https://graph.microsoft.com/v1.0"

    /// Extracts the OAuth access token from the JSON blob printed by `rclone authorize`.
    public static func accessToken(fromTokenBlob blob: String) -> String? {
        guard let data = blob.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = object["access_token"] as? String,
              !token.isEmpty else { return nil }
        return token
    }

    /// Candidate drive IDs in the order they should be probed: the account's
    /// default drive first, then the user's personal drives, then everything
    /// else, keeping Microsoft's original order within each group.
    public static func candidateDriveIDs(defaultDriveID: String?, drives: [Drive]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []

        func add(_ raw: String) {
            let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, seen.insert(id).inserted else { return }
            result.append(id)
        }

        if let defaultDriveID { add(defaultDriveID) }

        let ranked = drives.enumerated().sorted { lhs, rhs in
            let left = rank(lhs.element)
            let right = rank(rhs.element)
            if left != right { return left < right }
            return lhs.offset < rhs.offset
        }
        for (_, drive) in ranked { add(drive.id) }
        return result
    }

    private static func rank(_ drive: Drive) -> Int {
        let type = drive.driveType.lowercased()
        if type == "personal" { return 0 }
        if type == "business" { return 1 }
        return 2
    }

    /// Returns a drive ID whose root Graph can read, or nil when no usable
    /// drive exists (or Graph is unreachable).
    public static func resolveDriveID(tokenBlob: String, session: URLSession = .shared) async -> String? {
        guard let token = accessToken(fromTokenBlob: tokenBlob) else { return nil }

        // Fast path: the account's default drive is the right one almost always.
        let defaultID = await fetchDefaultDriveID(token: token, session: session)
        if let defaultID, await rootIsValid(driveID: defaultID, token: token, session: session) {
            return defaultID
        }

        // Otherwise walk the drive list, preferring personal drives, and
        // return the first one whose root Graph can actually read.
        let drives = await fetchDrives(token: token, session: session)
        for id in candidateDriveIDs(defaultDriveID: nil, drives: drives) where id != defaultID {
            if await rootIsValid(driveID: id, token: token, session: session) {
                return id
            }
        }
        return nil
    }

    // MARK: - Graph requests

    private static func get(_ url: URL, token: String, session: URLSession) async -> (status: Int, data: Data)? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return (status, data)
        } catch {
            return nil
        }
    }

    private static func fetchDefaultDriveID(token: String, session: URLSession) async -> String? {
        guard let url = URL(string: "\(graphBase)/me/drive"),
              let response = await get(url, token: token, session: session),
              response.status == 200,
              let dto = try? JSONDecoder().decode(DriveDTO.self, from: response.data),
              let id = dto.id, !id.isEmpty else { return nil }
        return id
    }

    private static func fetchDrives(token: String, session: URLSession) async -> [Drive] {
        guard let url = URL(string: "\(graphBase)/me/drives"),
              let response = await get(url, token: token, session: session),
              response.status == 200,
              let list = try? JSONDecoder().decode(DriveListDTO.self, from: response.data) else {
            return []
        }
        return (list.value ?? []).compactMap { dto in
            guard let id = dto.id, !id.isEmpty else { return nil }
            return Drive(id: id, name: dto.name ?? "", driveType: dto.driveType ?? "")
        }
    }

    private static func rootIsValid(driveID: String, token: String, session: URLSession) async -> Bool {
        let encoded = driveID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? driveID
        guard let url = URL(string: "\(graphBase)/drives/\(encoded)/root"),
              let response = await get(url, token: token, session: session) else { return false }
        return (200...299).contains(response.status)
    }
}
