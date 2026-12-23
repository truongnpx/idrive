import Foundation

public enum Fmt {
    private static let byteFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useAll]
        f.includesUnit = true
        f.isAdaptive = true
        return f
    }()

    public static func bytes(_ value: Int64?) -> String {
        guard let value, value >= 0 else { return "—" }
        return byteFormatter.string(fromByteCount: value)
    }

    public static func bytes(_ value: Double?) -> String {
        guard let value, value >= 0 else { return "—" }
        return byteFormatter.string(fromByteCount: Int64(value))
    }

    public static func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond > 0 else { return "0 B/s" }
        return "\(byteFormatter.string(fromByteCount: Int64(bytesPerSecond)))/s"
    }

    public static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "—" }
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s)s" }
        if s < 3600 { return "\(s / 60)m \(s % 60)s" }
        return "\(s / 3600)h \((s % 3600) / 60)m"
    }

    private static let relative: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    public static func relativeDate(_ date: Date?) -> String {
        guard let date else { return "—" }
        return relative.localizedString(for: date, relativeTo: Date())
    }

    private static let medium: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()

    public static func date(_ date: Date?) -> String {
        guard let date else { return "—" }
        return medium.string(from: date)
    }

    public static func fileSize(_ value: Int64, isDir: Bool) -> String {
        if isDir { return "—" }
        return bytes(value)
    }

    /// Human readable bandwidth limit, e.g. "10M" -> "10 MB/s".
    private static let binaryFormatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .binary
        f.allowedUnits = [.useKB, .useMB, .useGB]
        f.includesUnit = true
        f.isAdaptive = true
        return f
    }()

    public static func bandwidth(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return "Unlimited" }
        let upper = trimmed.uppercased()
        let digits = upper.prefix { $0.isNumber || $0 == "." }
        let suffix = upper.dropFirst(digits.count)
        let number = Double(digits) ?? 0
        let multiplier: Double
        switch suffix {
        case "K", "KB", "KS": multiplier = 1024
        case "M", "MB", "MS": multiplier = 1024 * 1024
        case "G", "GB", "GS": multiplier = 1024 * 1024 * 1024
        default: multiplier = 1
        }
        return "\(binaryFormatter.string(fromByteCount: Int64(number * multiplier)))/s"
    }
}

public extension Int64 {
    var humanBytes: String { Fmt.bytes(self) }
}
