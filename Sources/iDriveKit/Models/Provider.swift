import SwiftUI

public struct ProviderField: Identifiable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let placeholder: String
    public let isSecret: Bool
    public let isRequired: Bool
    public let defaultValue: String

    public init(id: String, label: String, placeholder: String = "", isSecret: Bool = false, isRequired: Bool = true, defaultValue: String = "") {
        self.id = id
        self.label = label
        self.placeholder = placeholder
        self.isSecret = isSecret
        self.isRequired = isRequired
        self.defaultValue = defaultValue
    }
}

public enum ProviderAuth: Hashable, Sendable {
    /// OAuth handled by the embedded engine through the system browser.
    case oauth(allowsCustomClient: Bool)
    /// Plain credential fields written into the engine config.
    case fields([ProviderField])
    /// Nothing to enter (public/anonymous endpoints).
    case none
}

public struct Provider: Identifiable, Hashable, Sendable {
    public let id: String
    public let rcloneType: String
    public let name: String
    public let tagline: String
    public let symbol: String
    public let tintHex: String
    public let auth: ProviderAuth
    public let defaultRoot: String
    public let supportsAbout: Bool
    public let fixedParams: [String: String]
    public let docsURL: String

    public var tint: Color { Color(hex: tintHex) }

    public init(
        id: String,
        rcloneType: String,
        name: String,
        tagline: String,
        symbol: String,
        tintHex: String,
        auth: ProviderAuth,
        defaultRoot: String = "",
        supportsAbout: Bool = true,
        fixedParams: [String: String] = [:],
        docsURL: String = "https://rclone.org/overview/"
    ) {
        self.id = id
        self.rcloneType = rcloneType
        self.name = name
        self.tagline = tagline
        self.symbol = symbol
        self.tintHex = tintHex
        self.auth = auth
        self.defaultRoot = defaultRoot
        self.supportsAbout = supportsAbout
        self.fixedParams = fixedParams
        self.docsURL = docsURL
    }

    public var isOAuth: Bool {
        if case .oauth = auth { return true }
        return false
    }

    public var fields: [ProviderField] {
        if case .fields(let fields) = auth { return fields }
        return []
    }
}

public enum ProviderCatalog {
    public static let all: [Provider] = [
        Provider(
            id: "drive",
            rcloneType: "drive",
            name: "Google Drive",
            tagline: "Personal cloud storage",
            symbol: "g.circle.fill",
            tintHex: "4285F4",
            auth: .oauth(allowsCustomClient: true),
            fixedParams: ["scope": "drive"],
            docsURL: "https://rclone.org/drive/"
        ),
        Provider(
            id: "onedrive",
            rcloneType: "onedrive",
            name: "OneDrive",
            tagline: "Microsoft 365 cloud storage",
            symbol: "cloud.fill",
            tintHex: "0078D4",
            auth: .oauth(allowsCustomClient: true),
            fixedParams: ["drive_type": "personal"],
            docsURL: "https://rclone.org/onedrive/"
        ),
        Provider(
            id: "dropbox",
            rcloneType: "dropbox",
            name: "Dropbox",
            tagline: "File hosting",
            symbol: "shippingbox.fill",
            tintHex: "0061FF",
            auth: .oauth(allowsCustomClient: false),
            docsURL: "https://rclone.org/dropbox/"
        ),
        Provider(
            id: "box",
            rcloneType: "box",
            name: "Box",
            tagline: "Business file hosting",
            symbol: "cube.box.fill",
            tintHex: "0061D5",
            auth: .oauth(allowsCustomClient: false),
            docsURL: "https://rclone.org/box/"
        ),
        Provider(
            id: "pcloud",
            rcloneType: "pcloud",
            name: "pCloud",
            tagline: "Encrypted cloud storage",
            symbol: "cloud.sun.fill",
            tintHex: "19B5FE",
            auth: .oauth(allowsCustomClient: false),
            docsURL: "https://rclone.org/pcloud/"
        ),
        Provider(
            id: "yandex",
            rcloneType: "yandex",
            name: "Yandex Disk",
            tagline: "Cloud storage",
            symbol: "y.circle.fill",
            tintHex: "FC3F1D",
            auth: .oauth(allowsCustomClient: false),
            docsURL: "https://rclone.org/yandex/"
        ),
        Provider(
            id: "mega",
            rcloneType: "mega",
            name: "MEGA",
            tagline: "Encrypted cloud storage",
            symbol: "m.circle.fill",
            tintHex: "D9272E",
            auth: .fields([
                ProviderField(id: "user", label: "Email", placeholder: "you@example.com"),
                ProviderField(id: "pass", label: "Password", isSecret: true),
            ]),
            docsURL: "https://rclone.org/mega/"
        ),
        Provider(
            id: "nextcloud",
            rcloneType: "webdav",
            name: "Nextcloud",
            tagline: "Self-hosted cloud",
            symbol: "cloud.circle.fill",
            tintHex: "0082C9",
            auth: .fields([
                ProviderField(id: "url", label: "Server URL", placeholder: "https://cloud.example.com/remote.php/dav/files/user"),
                ProviderField(id: "vendor", label: "Vendor", placeholder: "nextcloud", defaultValue: "nextcloud"),
                ProviderField(id: "user", label: "Username", placeholder: "user"),
                ProviderField(id: "pass", label: "App password", isSecret: true),
            ]),
            fixedParams: ["vendor": "nextcloud"],
            docsURL: "https://rclone.org/webdav/"
        ),
        Provider(
            id: "webdav",
            rcloneType: "webdav",
            name: "WebDAV",
            tagline: "Any WebDAV server",
            symbol: "network",
            tintHex: "6E6E73",
            auth: .fields([
                ProviderField(id: "url", label: "Server URL", placeholder: "https://example.com/dav"),
                ProviderField(id: "vendor", label: "Vendor", placeholder: "other", defaultValue: "other"),
                ProviderField(id: "user", label: "Username", placeholder: "user"),
                ProviderField(id: "pass", label: "Password", isSecret: true),
            ]),
            fixedParams: ["vendor": "other"],
            docsURL: "https://rclone.org/webdav/"
        ),
        Provider(
            id: "s3",
            rcloneType: "s3",
            name: "Amazon S3",
            tagline: "Object storage",
            symbol: "server.rack",
            tintHex: "FF9900",
            auth: .fields([
                ProviderField(id: "provider", label: "Provider", placeholder: "AWS", defaultValue: "AWS"),
                ProviderField(id: "access_key_id", label: "Access key ID"),
                ProviderField(id: "secret_access_key", label: "Secret access key", isSecret: true),
                ProviderField(id: "region", label: "Region", placeholder: "us-east-1", isRequired: false),
                ProviderField(id: "endpoint", label: "Endpoint", placeholder: "https://s3.example.com", isRequired: false),
            ]),
            docsURL: "https://rclone.org/s3/"
        ),
        Provider(
            id: "b2",
            rcloneType: "b2",
            name: "Backblaze B2",
            tagline: "Object storage",
            symbol: "flame.fill",
            tintHex: "E21E29",
            auth: .fields([
                ProviderField(id: "account", label: "Account ID or key"),
                ProviderField(id: "key", label: "Application key", isSecret: true),
            ]),
            docsURL: "https://rclone.org/b2/"
        ),
        Provider(
            id: "sftp",
            rcloneType: "sftp",
            name: "SFTP",
            tagline: "SFTP over SSH",
            symbol: "terminal.fill",
            tintHex: "2E7D32",
            auth: .fields([
                ProviderField(id: "host", label: "Host", placeholder: "server.example.com"),
                ProviderField(id: "user", label: "Username"),
                ProviderField(id: "port", label: "Port", placeholder: "22", isRequired: false, defaultValue: "22"),
                ProviderField(id: "pass", label: "Password", isSecret: true, isRequired: false),
            ]),
            docsURL: "https://rclone.org/sftp/"
        ),
    ]

    public static func provider(id: String) -> Provider {
        all.first { $0.id == id } ?? all[0]
    }

    public static var oauthProviders: [Provider] {
        all.filter(\.isOAuth)
    }
}

public extension Color {
    init(hex: String) {
        var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("#") { cleaned.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        } else {
            r = 0.5; g = 0.5; b = 0.5
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}
