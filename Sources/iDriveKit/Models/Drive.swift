import Foundation

public enum CacheMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case minimal
    case writes
    case full

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .off: return "Off"
        case .minimal: return "Minimal"
        case .writes: return "Writes"
        case .full: return "Full"
        }
    }

    public var explanation: String {
        switch self {
        case .off: return "Streams every read and write. Slowest, but nothing is stored locally."
        case .minimal: return "Caches files opened for reading while they are open."
        case .writes: return "Uploads are buffered locally first. Best balance for most drives."
        case .full: return "Caches reads and writes. Fastest, uses the most disk space."
        }
    }
}

public struct MountOptions: Codable, Hashable, Sendable {
    public var readOnly: Bool = false
    public var cacheMode: CacheMode = .writes
    public var cacheMaxSize: String = "10G"
    public var dirCacheTime: String = "1m"
    public var bandwidthLimit: String = ""
    public var extraFlags: [String] = []

    public init() {}

    public init(readOnly: Bool, cacheMode: CacheMode, cacheMaxSize: String, dirCacheTime: String, bandwidthLimit: String, extraFlags: [String] = []) {
        self.readOnly = readOnly
        self.cacheMode = cacheMode
        self.cacheMaxSize = cacheMaxSize
        self.dirCacheTime = dirCacheTime
        self.bandwidthLimit = bandwidthLimit
        self.extraFlags = extraFlags
    }
}

public enum MountState: Equatable, Hashable, Sendable {
    case unmounted
    case mounting
    case mounted(path: String, since: Date)
    case unmounting
    case failed(String)

    public var isMounted: Bool {
        if case .mounted = self { return true }
        return false
    }

    public var isBusy: Bool {
        switch self {
        case .mounting, .unmounting: return true
        default: return false
        }
    }

    public var mountPath: String? {
        if case .mounted(let path, _) = self { return path }
        return nil
    }

    public var failureMessage: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}

public struct Drive: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var providerID: String
    public var remoteName: String
    public var rootPath: String
    public var options: MountOptions
    public var autoMount: Bool
    public var createdAt: Date
    public var lastMountedAt: Date?
    public var totalBytes: Int64?
    public var usedBytes: Int64?
    public var accountLabel: String?

    public init(
        id: UUID = UUID(),
        name: String,
        providerID: String,
        remoteName: String,
        rootPath: String = "",
        options: MountOptions = MountOptions(),
        autoMount: Bool = true,
        createdAt: Date = Date(),
        lastMountedAt: Date? = nil,
        totalBytes: Int64? = nil,
        usedBytes: Int64? = nil,
        accountLabel: String? = nil
    ) {
        self.id = id
        self.name = name
        self.providerID = providerID
        self.remoteName = remoteName
        self.rootPath = rootPath
        self.options = options
        self.autoMount = autoMount
        self.createdAt = createdAt
        self.lastMountedAt = lastMountedAt
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.accountLabel = accountLabel
    }

    public var provider: Provider {
        ProviderCatalog.provider(id: providerID)
    }

    /// Name used for the volume and for the mount folder.
    public var volumeName: String {
        var clean = name.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { clean = "iDrive" }
        return String(clean.prefix(64))
    }

    public var displayPath: String {
        rootPath.isEmpty ? "/" : "/" + rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }

    public var usageFraction: Double? {
        guard let totalBytes, totalBytes > 0, let usedBytes else { return nil }
        return min(1, max(0, Double(usedBytes) / Double(totalBytes)))
    }
}

public struct AboutInfo: Codable, Hashable, Sendable {
    public var total: Int64?
    public var used: Int64?
    public var free: Int64?
    public var trashed: Int64?

    public init(total: Int64? = nil, used: Int64? = nil, free: Int64? = nil, trashed: Int64? = nil) {
        self.total = total
        self.used = used
        self.free = free
        self.trashed = trashed
    }
}

public struct RemoteEntry: Identifiable, Hashable, Sendable {
    public var path: String
    public var name: String
    public var isDir: Bool
    public var size: Int64
    public var modified: Date?
    public var mimeType: String?

    public var id: String { path }

    public init(path: String, name: String, isDir: Bool, size: Int64, modified: Date?, mimeType: String?) {
        self.path = path
        self.name = name
        self.isDir = isDir
        self.size = size
        self.modified = modified
        self.mimeType = mimeType
    }

    private enum CodingKeys: String, CodingKey {
        case Path, Name, Size, MimeType, ModTime, IsDir
    }
}

extension RemoteEntry: Decodable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        path = try container.decodeIfPresent(String.self, forKey: .Path) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .Name) ?? ""
        isDir = try container.decodeIfPresent(Bool.self, forKey: .IsDir) ?? false
        size = try container.decodeIfPresent(Int64.self, forKey: .Size) ?? 0
        mimeType = try container.decodeIfPresent(String.self, forKey: .MimeType)
        if let raw = try container.decodeIfPresent(String.self, forKey: .ModTime) {
            modified = ISO8601.date(from: raw)
        } else {
            modified = nil
        }
    }
}

public enum ISO8601 {
    private static let withFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// rclone emits nanoseconds (e.g. 2024-01-02T03:04:05.123456789+07:00).
    /// Foundation only reliably parses 3 fractional digits, so trim the rest.
    private static func normalised(_ string: String) -> String {
        guard let dot = string.firstIndex(of: ".") else { return string }
        var end = string.index(after: dot)
        var digits = 0
        while end < string.endIndex, string[end].isNumber, digits < 9 {
            end = string.index(after: end)
            digits += 1
        }
        guard digits > 0 else { return string }
        let fraction = string[string.index(after: dot)..<end]
        let trimmed = String(fraction.prefix(3)).padding(toLength: 3, withPad: "0", startingAt: 0)
        return String(string[..<dot]) + "." + trimmed + String(string[end...])
    }

    public static func date(from string: String) -> Date? {
        if let date = withFraction.date(from: string) { return date }
        if let date = plain.date(from: string) { return date }
        return withFraction.date(from: normalised(string)) ?? plain.date(from: normalised(string))
    }
}

public struct Transfer: Identifiable, Hashable, Sendable {
    public enum Direction: String, Sendable {
        case upload
        case download

        public var symbol: String {
            switch self {
            case .upload: return "arrow.up.circle.fill"
            case .download: return "arrow.down.circle.fill"
            }
        }
    }

    public enum State: Equatable, Hashable, Sendable {
        case queued
        case running
        case completed
        case failed(String)
        case cancelled

        public var isFinished: Bool {
            switch self {
            case .completed, .failed, .cancelled: return true
            default: return false
            }
        }
    }

    public var id: UUID = UUID()
    public var title: String
    public var detail: String
    public var direction: Direction
    public var state: State = .queued
    public var bytes: Int64 = 0
    public var totalBytes: Int64 = 0
    public var speed: Double = 0
    public var startedAt: Date = Date()
    public var finishedAt: Date?
    public var driveID: UUID?

    public var progress: Double {
        guard totalBytes > 0 else { return state == .completed ? 1 : 0 }
        return min(1, max(0, Double(bytes) / Double(totalBytes)))
    }

    public var eta: Double? {
        guard speed > 0, totalBytes > bytes else { return nil }
        return Double(totalBytes - bytes) / speed
    }
}

public struct AppAlert: Identifiable, Sendable {
    public let id = UUID()
    public var title: String
    public var message: String
    public var isError: Bool = true

    public init(title: String, message: String, isError: Bool = true) {
        self.title = title
        self.message = message
        self.isError = isError
    }
}
