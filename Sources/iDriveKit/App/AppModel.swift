import AppKit
import Foundation
import SwiftUI

@MainActor
public final class AppModel: ObservableObject {
    public static let shared = AppModel()

    public enum Route: Hashable {
        case dashboard
        case drive(UUID)
        case transfers
        case logs
        case settings
    }

    @Published public private(set) var drives: [Drive] = []
    @Published public var states: [UUID: MountState] = [:]
    @Published public var settings: AppSettings
    @Published public var route: Route = .dashboard
    @Published public var alert: AppAlert?
    @Published public var engineVersion: String?
    @Published public var enginePath: String?
    @Published public var engineReady = false
    @Published public var showAddDrive = false
    @Published public var editingDrive: Drive?
    @Published public var availableUpdate: UpdateChecker.Update?
    @Published public var stats: [UUID: TransferStats] = [:]
    @Published public var isBooting = true
    @Published public var toast: String?
    @Published public var isCheckingUpdates = false
    @Published public var volumesRootReady = SystemSetup.volumesRootReady

    public let store: DriveStore
    public let engine: RcloneEngine
    public let mounts: MountService
    public let transfers: TransferCenter
    public let log = AppLog.shared
    public let statusBar = StatusBarController()

    private var healthTask: Task<Void, Never>?
    private var statsTask: Task<Void, Never>?
    private var reconnectAttempts: [UUID: Int] = [:]
    private var mountRetryTasks: [UUID: Task<Void, Never>] = [:]
    private var mountFailureCounts: [UUID: Int] = [:]
    private var isShuttingDown = false
    private var didBootstrap = false
    private var aboutRefresh: Task<Void, Never>?

    public init() {
        let engine = RcloneEngine()
        let store = DriveStore()
        let settings = SettingsStore.load()
        self.engine = engine
        self.store = store
        self.mounts = MountService()
        self.transfers = TransferCenter(engine: engine)
        self.settings = settings
        self.drives = store.drives
        Localizer.shared.apply(settings.language)
        for drive in drives {
            states[drive.id] = .unmounted
        }
        transfers.onFinished = { [weak self] in
            self?.log.log("Transfer finished")
        }
    }

    // MARK: - Lifecycle

    public func bootstrap() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        isBooting = true
        defer { isBooting = false }

        Localizer.shared.apply(settings.language)
        statusBar.setVisible(settings.showMenuBar)
        statusBar.install(model: self)

        let version = await engine.refresh()
        engineReady = await engine.currentBinary() != nil
        engineVersion = version
        enginePath = await engine.currentBinary()?.path
        log.log("iDrive \(UpdateChecker.currentVersion()) started · engine \(version ?? "missing")")

        if !engineReady {
            alert = AppAlert(
                title: "Engine not found",
                message: "The bundled sync engine is missing. Reinstall iDrive or run `make engine` in the source tree."
            )
        }

        await mounts.cleanStaleMounts(drives: drives, settings: settings)
        // A leftover rclone OAuth helper holds port 53682 and breaks every
        // later sign-in (OneDrive, Google Drive…). Clear them on startup.
        await engine.cleanupStaleAuthorizeProcesses()
        if settings.notifications { Notifier.requestAuthorization() }
        if settings.launchAtLogin, !LoginItem.isEnabled {
            _ = await LoginItem.set(true)
        }

        startHealthLoop()
        startStatsLoop()

        // Mount drives in parallel so one slow provider never delays others.
        for drive in drives where drive.autoMount {
            Task { [weak self] in
                await self?.mount(drive.id, silent: true)
            }
        }
        try? await Task.sleep(nanoseconds: 150_000_000)

        if settings.checkUpdatesAutomatically {
            await checkForUpdates(userInitiated: false)
        }

        applyLaunchOverrides()
    }

    /// Optional environment overrides used for demos, UI tests and automation:
    /// `IDRIVE_ROUTE=dashboard|drive1|drive2|transfers|logs|settings` and
    /// `IDRIVE_SHOW_ADD=1`.
    private func applyLaunchOverrides() {
        let env = ProcessInfo.processInfo.environment
        if let forced = env["IDRIVE_ROUTE"] {
            switch forced {
            case "transfers": route = .transfers
            case "logs": route = .logs
            case "settings": route = .settings
            case "drive1": if let first = drives.first { route = .drive(first.id) }
            case "drive2": if drives.count > 1 { route = .drive(drives[1].id) }
            default: break
            }
        }
        if env["IDRIVE_SHOW_ADD"] == "1" {
            showAddDrive = true
        }
        if env["IDRIVE_SHOW_TRANSFERS"] == "1" {
            seedDemoTransfers()
        }
    }

    private func seedDemoTransfers() {
        transfers.demoState()
    }

    public func shutdown() async {
        isShuttingDown = true
        healthTask?.cancel()
        statsTask?.cancel()
        aboutRefresh?.cancel()
        for (_, task) in mountRetryTasks { task.cancel() }
        mountRetryTasks.removeAll()
        await engine.cancelAuthorize()
        await mounts.unmountAll()
        await engine.cleanupStaleAuthorizeProcesses()
        log.log("iDrive stopped")
    }

    // MARK: - Drives

    public func drive(_ id: UUID) -> Drive? {
        drives.first { $0.id == id }
    }

    public func state(_ id: UUID) -> MountState {
        states[id] ?? .unmounted
    }

    public var mountedCount: Int {
        drives.filter { state($0.id).isMounted }.count
    }

    public var totalBytes: Int64? {
        let values = drives.compactMap(\.totalBytes)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    public var usedBytes: Int64? {
        let values = drives.compactMap(\.usedBytes)
        return values.isEmpty ? nil : values.reduce(0, +)
    }

    public func add(_ drive: Drive) {
        store.upsert(drive)
        drives = store.drives
        states[drive.id] = .unmounted
        log.log("Added drive \(drive.name) (\(drive.provider.name))")
    }

    public func update(_ drive: Drive) {
        store.upsert(drive)
        drives = store.drives
    }

    private func mutate(_ id: UUID, _ change: (inout Drive) -> Void) {
        guard let index = drives.firstIndex(where: { $0.id == id }) else { return }
        change(&drives[index])
        store.upsert(drives[index])
    }

    public func remove(_ drive: Drive) async {
        cancelMountRetry(drive.id)
        mountFailureCounts[drive.id] = 0
        await mounts.unmount(driveID: drive.id)
        await engine.deleteRemote(name: drive.remoteName)
        store.remove(id: drive.id)
        drives = store.drives
        states[drive.id] = nil
        if route == .drive(drive.id) { route = .dashboard }
        log.log("Removed drive \(drive.name)", level: .warn)
    }

    // MARK: - Mounting

    public func mount(_ id: UUID, silent: Bool = false) async {
        guard let drive = drive(id) else { return }
        guard !state(id).isBusy, !state(id).isMounted else { return }
        guard engineReady else {
            states[id] = .failed("The sync engine is missing.")
            return
        }

        states[id] = .mounting
        do {
            let session = try await mounts.mount(drive: drive, engine: engine, settings: settings)
            states[id] = .mounted(path: session.mountPath, since: session.startedAt)
            mutate(id) { $0.lastMountedAt = Date() }
            reconnectAttempts[id] = 0
            mountFailureCounts[id] = 0
            cancelMountRetry(id)
            log.log("Mounted \(drive.name) at \(session.mountPath)")
            statusBar.refreshIcon()
            if settings.mountRootKind == .volumes, !session.mountPath.hasPrefix("/Volumes/") {
                log.log("/Volumes is not writable; mounted in the home folder instead.", level: .warn)
            }
            Task { await refreshAbout(id) }
        } catch {
            let message = Localizer.shared.t(error.localizedDescription)
            states[id] = .failed(message)
            log.log("Could not mount \(drive.name): \(message)", level: .error)
            if !silent {
                alert = AppAlert(title: Localizer.shared.t("Could not mount %@", drive.name), message: message)
                if settings.notifications {
                    Notifier.post(title: drive.name, body: message)
                }
            }
            // A signed-in drive should come back by itself when the network
            // (or the provider) recovers, without the user pressing anything.
            scheduleMountRetry(id)
        }
    }

    private func scheduleMountRetry(_ id: UUID) {
        guard settings.autoReconnect, !isShuttingDown else { return }
        guard mountRetryTasks[id] == nil else { return }
        let attempt = (mountFailureCounts[id] ?? 0) + 1
        mountFailureCounts[id] = attempt
        let delay = min(60, 5 * Int(pow(2.0, Double(min(attempt - 1, 4)))))
        if let name = drive(id)?.name {
            log.log("Will retry \(name) in \(delay)s (attempt \(attempt))", level: .warn)
        }
        mountRetryTasks[id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await self?.retryMount(id)
        }
    }

    private func retryMount(_ id: UUID) async {
        mountRetryTasks[id] = nil
        guard !isShuttingDown, settings.autoReconnect, let drive = drive(id) else { return }
        guard !state(id).isMounted, !state(id).isBusy else { return }
        log.log("Retrying \(drive.name) (attempt \(mountFailureCounts[id] ?? 1))")
        await mount(id, silent: true)
    }

    private func cancelMountRetry(_ id: UUID) {
        mountRetryTasks[id]?.cancel()
        mountRetryTasks[id] = nil
    }

    public func unmount(_ id: UUID) async {
        guard let drive = drive(id) else { return }
        cancelMountRetry(id)
        mountFailureCounts[id] = 0
        states[id] = .unmounting
        await mounts.unmount(driveID: id)
        states[id] = .unmounted
        stats[id] = nil
        log.log("Unmounted \(drive.name)")
        statusBar.refreshIcon()
    }

    public func toggle(_ id: UUID) async {
        if state(id).isMounted {
            await unmount(id)
        } else {
            cancelMountRetry(id)
            mountFailureCounts[id] = 0
            await mount(id)
        }
    }

    public func mountSelected() async {
        if case .drive(let id) = route {
            await toggle(id)
        }
    }

    public func unmountAll() async {
        for drive in drives where state(drive.id).isMounted {
            await unmount(drive.id)
        }
    }

    public func reveal(_ drive: Drive) {
        if let path = state(drive.id).mountPath {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        } else {
            route = .drive(drive.id)
        }
    }

    public func revealInFinder(_ drive: Drive) {
        if let path = state(drive.id).mountPath {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } else {
            route = .drive(drive.id)
        }
    }

    public func copyMountPath(_ drive: Drive) {
        guard let path = state(drive.id).mountPath else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
        toast = Localizer.shared.t("Copied")
    }

    public func openConfigFile() {
        NSWorkspace.shared.activateFileViewerSelecting([engine.configURL])
    }

    // MARK: - Accounts

    public func reauthorize(_ drive: Drive) async {
        let provider = drive.provider
        guard provider.isOAuth else {
            alert = AppAlert(title: Localizer.shared.t("Sign-in failed"), message: "This drive uses stored credentials. Edit the drive to update them.")
            return
        }
        do {
            log.log("Re-authorizing \(drive.name)")
            let token = try await engine.authorize(type: provider.rcloneType) { _ in }
            try await engine.updateRemote(name: drive.remoteName, params: ["token": token])
            if state(drive.id).isMounted {
                await unmount(drive.id)
                await mount(drive.id, silent: true)
            }
            toast = Localizer.shared.t("Signed in")
        } catch {
            alert = AppAlert(title: Localizer.shared.t("Sign-in failed"), message: error.localizedDescription)
        }
    }

    // MARK: - Stats

    private func refreshAbout(_ id: UUID) async {
        guard let drive = drive(id) else { return }
        guard let info = try? await engine.about(remote: drive.remoteName, path: drive.rootPath) else { return }
        mutate(id) {
            $0.totalBytes = info.total
            $0.usedBytes = info.used
        }
    }

    public func refreshAllAbout() async {
        for drive in drives {
            await refreshAbout(drive.id)
        }
    }

    private func startStatsLoop() {
        statsTask?.cancel()
        statsTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard let self else { return }
                await self.collectStats()
            }
        }
    }

    private func collectStats() async {
        for drive in drives where state(drive.id).isMounted {
            guard let session = await mounts.session(for: drive.id) else { continue }
            if let snapshot = await engine.mountStats(port: session.rcPort) {
                stats[drive.id] = snapshot
            }
        }
    }

    // MARK: - Health

    private func startHealthLoop() {
        healthTask?.cancel()
        healthTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let interval = max(5, self.settings.healthInterval)
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                await self.checkHealth()
            }
        }
    }

    private func checkHealth() async {
        for drive in drives {
            guard case .mounted(let path, _) = state(drive.id) else { continue }
            let session = await mounts.session(for: drive.id)
            let alive = session?.isAlive ?? false
            if !alive || !MountService.isVolumeMounted(path) {
                states[drive.id] = .failed("The volume was disconnected.")
                stats[drive.id] = nil
                log.log("\(drive.name) was disconnected", level: .warn)
                if settings.autoReconnect {
                    await reconnect(drive)
                }
            }
        }
    }

    private func reconnect(_ drive: Drive) async {
        let attempts = (reconnectAttempts[drive.id] ?? 0) + 1
        reconnectAttempts[drive.id] = attempts
        guard attempts <= 3 else {
            log.log("Giving up reconnecting \(drive.name) after 3 attempts", level: .error)
            if settings.notifications {
                Notifier.post(title: drive.name, body: "The drive could not be reconnected. Open iDrive to retry.")
            }
            return
        }
        let delay = UInt64(attempts) * 1_500_000_000
        try? await Task.sleep(nanoseconds: delay)
        log.log("Reconnecting \(drive.name) (attempt \(attempts))")
        states[drive.id] = .unmounted
        await mount(drive.id, silent: true)
    }

    // MARK: - Settings

    public func apply(_ newSettings: AppSettings) {
        let languageChanged = newSettings.language != settings.language
        let loginChanged = newSettings.launchAtLogin != settings.launchAtLogin
        let menuChanged = newSettings.showMenuBar != settings.showMenuBar
        settings = newSettings
        SettingsStore.save(newSettings)
        if !newSettings.autoReconnect {
            for (_, task) in mountRetryTasks { task.cancel() }
            mountRetryTasks.removeAll()
        }
        if languageChanged {
            Localizer.shared.apply(newSettings.language)
        }
        if menuChanged {
            statusBar.setVisible(newSettings.showMenuBar)
        }
        statusBar.refreshIcon()
        if loginChanged {
            Task { _ = await LoginItem.set(newSettings.launchAtLogin) }
        }
        if newSettings.healthInterval != 15 {
            startHealthLoop()
        }
    }

    public func enableVolumesRoot() async {
        do {
            try await SystemSetup.enableVolumesRoot()
            volumesRootReady = true
            toast = Localizer.shared.t("Administrator approval granted.")
            log.log("Enabled /Volumes/iDrive mount root")
            if settings.mountRootKind != .volumes {
                var updated = settings
                updated.mountRootKind = .volumes
                updated.finderSetupDismissed = true
                apply(updated)
            }
            // Move drives that are already mounted into /Volumes/iDrive so
            // Finder lists them as real network volumes under Locations.
            await relocateMountedDrives()
        } catch {
            alert = AppAlert(title: Localizer.shared.t("Permission denied"), message: error.localizedDescription)
        }
    }

    public func dismissFinderSetup() {
        var updated = settings
        updated.finderSetupDismissed = true
        apply(updated)
    }

    private func relocateMountedDrives() async {
        let ids = drives.filter { state($0.id).isMounted }.map(\.id)
        guard !ids.isEmpty else { return }
        for id in ids { await unmount(id) }
        for id in ids { await mount(id, silent: true) }
    }

    public func checkEngine() async {
        let version = await engine.refresh()
        engineVersion = version
        enginePath = await engine.currentBinary()?.path
        engineReady = await engine.currentBinary() != nil
        if let version {
            toast = "rclone \(version)"
        } else {
            alert = AppAlert(title: Localizer.shared.t("Engine not found"), message: Localizer.shared.t("The bundled sync engine is missing. Reinstall iDrive or run `make engine` in the source tree."))
        }
    }

    // MARK: - Updates

    public func checkForUpdates(userInitiated: Bool) async {
        guard !isCheckingUpdates else { return }
        isCheckingUpdates = true
        defer { isCheckingUpdates = false }
        if let update = await UpdateChecker.check() {
            availableUpdate = update
            if userInitiated {
                alert = AppAlert(
                    title: Localizer.shared.t("Update available"),
                    message: "\(update.version) · \(update.url.absoluteString)",
                    isError: false
                )
            }
        } else if userInitiated {
            toast = Localizer.shared.t("You're up to date")
        }
    }

    public func openUpdate() {
        if let update = availableUpdate {
            NSWorkspace.shared.open(update.url)
        }
    }

    // MARK: - Utility

    public func mountedPath(for drive: Drive) -> String? {
        state(drive.id).mountPath
    }

    public func volumePath(for drive: Drive) -> String {
        if let path = state(drive.id).mountPath { return path }
        let root = (try? MountService.resolvedRoot(settings).0) ?? AppPaths.defaultHomeMountRoot
        return root.appendingPathComponent(drive.volumeName).path
    }

    public func dismissToast() {
        toast = nil
    }
}

public final class AppDelegate: NSObject, NSApplicationDelegate {
    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    public func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task { @MainActor in
            await AppModel.shared.shutdown()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
