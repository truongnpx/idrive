import Foundation

public enum MountRootKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case home
    case volumes
    case custom

    public var id: String { rawValue }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public var language: AppLanguage = .system
    public var launchAtLogin: Bool = false
    public var notifications: Bool = true
    public var showMenuBar: Bool = true
    public var mountRootKind: MountRootKind = .home
    public var customMountRoot: String = ""
    public var autoReconnect: Bool = true
    public var healthInterval: Double = 15
    public var defaultCacheMode: CacheMode = .writes
    public var defaultCacheMaxSize: String = "10G"
    public var defaultDirCacheTime: String = "1m"
    public var defaultBandwidth: String = ""
    public var concurrentTransfers: Int = 4
    public var checkUpdatesAutomatically: Bool = true
    public var finderSetupDismissed: Bool = false

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case language, launchAtLogin, notifications, showMenuBar, mountRootKind, customMountRoot
        case autoReconnect, healthInterval, defaultCacheMode, defaultCacheMaxSize, defaultDirCacheTime
        case defaultBandwidth, concurrentTransfers, checkUpdatesAutomatically, finderSetupDismissed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = AppSettings()
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? defaults.language
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? defaults.launchAtLogin
        notifications = try c.decodeIfPresent(Bool.self, forKey: .notifications) ?? defaults.notifications
        showMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showMenuBar) ?? defaults.showMenuBar
        mountRootKind = try c.decodeIfPresent(MountRootKind.self, forKey: .mountRootKind) ?? defaults.mountRootKind
        customMountRoot = try c.decodeIfPresent(String.self, forKey: .customMountRoot) ?? defaults.customMountRoot
        autoReconnect = try c.decodeIfPresent(Bool.self, forKey: .autoReconnect) ?? defaults.autoReconnect
        healthInterval = try c.decodeIfPresent(Double.self, forKey: .healthInterval) ?? defaults.healthInterval
        defaultCacheMode = try c.decodeIfPresent(CacheMode.self, forKey: .defaultCacheMode) ?? defaults.defaultCacheMode
        defaultCacheMaxSize = try c.decodeIfPresent(String.self, forKey: .defaultCacheMaxSize) ?? defaults.defaultCacheMaxSize
        defaultDirCacheTime = try c.decodeIfPresent(String.self, forKey: .defaultDirCacheTime) ?? defaults.defaultDirCacheTime
        defaultBandwidth = try c.decodeIfPresent(String.self, forKey: .defaultBandwidth) ?? defaults.defaultBandwidth
        concurrentTransfers = try c.decodeIfPresent(Int.self, forKey: .concurrentTransfers) ?? defaults.concurrentTransfers
        checkUpdatesAutomatically = try c.decodeIfPresent(Bool.self, forKey: .checkUpdatesAutomatically) ?? defaults.checkUpdatesAutomatically
        finderSetupDismissed = try c.decodeIfPresent(Bool.self, forKey: .finderSetupDismissed) ?? defaults.finderSetupDismissed
    }
}

public enum AppPaths {
    public static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("iDrive", isDirectory: true)
        ensure(url)
        return url
    }

    public static var logsDirectory: URL {
        let url = supportDirectory.appendingPathComponent("logs", isDirectory: true)
        ensure(url)
        return url
    }

    public static var cacheDirectory: URL {
        let url = supportDirectory.appendingPathComponent("cache", isDirectory: true)
        ensure(url)
        return url
    }

    public static var rcloneConfig: URL {
        supportDirectory.appendingPathComponent("rclone.conf")
    }

    public static var drivesFile: URL {
        supportDirectory.appendingPathComponent("drives.json")
    }

    public static var settingsFile: URL {
        supportDirectory.appendingPathComponent("settings.json")
    }

    public static var appLogFile: URL {
        logsDirectory.appendingPathComponent("idrive.log")
    }

    public static var defaultHomeMountRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("iDriveVolumes", isDirectory: true)
    }

    public static var volumesMountRoot: URL {
        URL(fileURLWithPath: "/Volumes/iDrive", isDirectory: true)
    }

    public static func ensure(_ url: URL) {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }
}

public enum SettingsStore {
    public static func load() -> AppSettings {
        guard let data = try? Data(contentsOf: AppPaths.settingsFile) else { return AppSettings() }
        return (try? JSONDecoder().decode(AppSettings.self, from: data)) ?? AppSettings()
    }

    public static func save(_ settings: AppSettings) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(settings) else { return }
        try? data.write(to: AppPaths.settingsFile, options: .atomic)
    }
}
