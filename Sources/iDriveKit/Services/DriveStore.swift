import Foundation

@MainActor
public final class DriveStore {
    public private(set) var drives: [Drive] = []

    public init() {
        load()
    }

    public func load() {
        guard let data = try? Data(contentsOf: AppPaths.drivesFile) else {
            drives = []
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        drives = (try? decoder.decode([Drive].self, from: data)) ?? []
    }

    public func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(drives) else { return }
        try? data.write(to: AppPaths.drivesFile, options: .atomic)
    }

    public func upsert(_ drive: Drive) {
        if let index = drives.firstIndex(where: { $0.id == drive.id }) {
            drives[index] = drive
        } else {
            drives.append(drive)
        }
        save()
    }

    @discardableResult
    public func remove(id: UUID) -> Drive? {
        guard let index = drives.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = drives.remove(at: index)
        save()
        return removed
    }

    public func drive(id: UUID) -> Drive? {
        drives.first { $0.id == id }
    }

    public func nameExists(_ name: String, excluding: UUID? = nil) -> Bool {
        drives.contains { $0.id != excluding && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }
    }
}
