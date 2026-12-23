import Foundation
import SwiftUI
import ServiceManagement
import UserNotifications

public struct LogLine: Identifiable, Hashable, Sendable {
    public enum Level: String, Sendable {
        case debug, info, warn, error

        public var color: Color {
            switch self {
            case .debug: return .secondary
            case .info: return Theme.info
            case .warn: return Theme.warning
            case .error: return Theme.danger
            }
        }
    }

    public let id = UUID()
    public let date: Date
    public let level: Level
    public let message: String

    public init(date: Date = Date(), level: Level, message: String) {
        self.date = date
        self.level = level
        self.message = message
    }
}

@MainActor
public final class AppLog: ObservableObject {
    public static let shared = AppLog()

    @Published public private(set) var lines: [LogLine] = []
    private let limit = 2000
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private init() {
        loadTail()
    }

    public func log(_ message: String, level: LogLine.Level = .info) {
        let line = LogLine(date: Date(), level: level, message: message)
        lines.append(line)
        if lines.count > limit {
            lines.removeFirst(lines.count - limit)
        }
        appendToFile(line)
    }

    public func clear() {
        lines.removeAll()
        try? FileManager.default.removeItem(at: AppPaths.appLogFile)
    }

    public func text() -> String {
        lines.map { "\(formatter.string(from: $0.date))  \($0.level.rawValue.uppercased())  \($0.message)" }
            .joined(separator: "\n")
    }

    private func appendToFile(_ line: LogLine) {
        let text = "\(formatter.string(from: line.date))  \(line.level.rawValue.uppercased())  \(line.message)\n"
        guard let data = text.data(using: .utf8) else { return }
        let url = AppPaths.appLogFile
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
    }

    private func loadTail() {
        guard let data = try? Data(contentsOf: AppPaths.appLogFile),
              let text = String(data: data, encoding: .utf8) else { return }
        for raw in text.split(separator: "\n").suffix(300) {
            let parts = raw.components(separatedBy: "  ")
            guard parts.count >= 3 else { continue }
            let level = LogLine.Level(rawValue: parts[1].lowercased()) ?? .info
            lines.append(LogLine(level: level, message: parts.dropFirst(2).joined(separator: "  ")))
        }
    }
}

public enum UpdateChecker {
    public struct Update: Sendable {
        public let version: String
        public let url: URL
        public let notes: String
    }

    public static func currentVersion() -> String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "0.0.0"
    }

    public static func check(repo: String = "truongnpx/idrive") async -> Update? {
        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let html = json["html_url"] as? String,
              let link = URL(string: html) else {
            return nil
        }
        let latest = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        guard isNewer(latest, than: currentVersion()) else { return nil }
        return Update(version: latest, url: link, notes: (json["body"] as? String) ?? "")
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for index in 0..<max(a.count, b.count) {
            let left = index < a.count ? a[index] : 0
            let right = index < b.count ? b[index] : 0
            if left != right { return left > right }
        }
        return false
    }
}

public enum LoginItem {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    @MainActor
    public static func set(_ enabled: Bool) async -> Bool {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else if SMAppService.mainApp.status == .enabled {
                try await SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            AppLog.shared.log("Login item: \(error.localizedDescription)", level: .warn)
            return false
        }
    }
}

public enum Notifier {
    public static func requestAuthorization() {
        guard Bundle.main.bundleIdentifier != nil else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    public static func post(title: String, body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

/// Native AppKit menu bar item. SwiftUI's `MenuBarExtra(isInserted:)` binding
/// to an `ObservableObject` re-enters the scene graph on macOS 26/27 and can
/// spin the main menu rebuild loop, so the menu bar is hosted with AppKit.
@MainActor
public final class StatusBarController: NSObject, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private weak var model: AppModel?
    private var visible = true

    public func install(model: AppModel) {
        self.model = model
        rebuildItem()
    }

    public func setVisible(_ visible: Bool) {
        guard self.visible != visible || statusItem == nil else { return }
        self.visible = visible
        rebuildItem()
    }

    private func rebuildItem() {
        guard visible, model != nil else {
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
                self.statusItem = nil
            }
            return
        }
        if statusItem == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            let image = NSImage(systemSymbolName: "externaldrive.fill.badge.icloud", accessibilityDescription: "iDrive")
                ?? NSImage(systemSymbolName: "externaldrive.fill", accessibilityDescription: "iDrive")
            image?.isTemplate = true
            item.button?.image = image
            item.button?.toolTip = "iDrive"
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            statusItem = item
        }
        refreshIcon()
    }

    public func refreshIcon() {
        guard let button = statusItem?.button, let model else { return }
        let mounted = model.mountedCount > 0
        let name = mounted ? "externaldrive.fill.badge.icloud" : "externaldrive.badge.icloud"
        let image = NSImage(systemSymbolName: name, accessibilityDescription: "iDrive")
            ?? NSImage(systemSymbolName: "externaldrive", accessibilityDescription: "iDrive")
        image?.isTemplate = true
        button.image = image
        button.toolTip = mounted ? "iDrive · \(model.mountedCount) mounted" : "iDrive"
    }

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let model else { return }
        let mounted = model.mountedCount
        let header = NSMenuItem(title: mounted > 0 ? "iDrive — \(mounted) mounted" : "iDrive", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        for drive in model.drives {
            let state = model.state(drive.id)
            let title = "\(state.isMounted ? "⏏" : "⚡")  \(drive.name)"
            let item = NSMenuItem(title: title, action: #selector(toggleDrive(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = drive.id
            item.state = state.isMounted ? .on : .off
            menu.addItem(item)
        }
        if !model.drives.isEmpty {
            menu.addItem(.separator())
        }

        menu.addItem(item("Open iDrive", #selector(openApp)))
        menu.addItem(item("Add Drive…", #selector(addDrive)))
        menu.addItem(item("Transfers", #selector(openTransfers)))
        menu.addItem(.separator())
        menu.addItem(item("Settings…", #selector(openSettings), key: ","))
        menu.addItem(item("Quit iDrive", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggleDrive(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? UUID else { return }
        Task { await AppModel.shared.toggle(id) }
    }

    @objc private func openApp() {
        showWindow()
    }

    @objc private func addDrive() {
        showWindow()
        AppModel.shared.showAddDrive = true
    }

    @objc private func openTransfers() {
        showWindow()
        AppModel.shared.route = .transfers
    }

    @objc private func openSettings() {
        showWindow()
        AppModel.shared.route = .settings
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && !($0 is NSPanel) && $0.styleMask.contains(.titled) }) {
            window.makeKeyAndOrderFront(nil)
        }
    }
}
