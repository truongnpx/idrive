import AppKit
import SwiftUI

public struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    @UIState private var draft = AppSettings()
    @UIState private var loaded = false
    @UIState private var isChecking = false

    public init() {}

    public var body: some View {
        TabView {
            general
                .tabItem { Label(loc.t("General"), systemImage: "gearshape") }
            mounting
                .tabItem { Label(loc.t("Mount point"), systemImage: "externaldrive") }
            performance
                .tabItem { Label(loc.t("Performance"), systemImage: "speedometer") }
            engine
                .tabItem { Label(loc.t("Engine"), systemImage: "cpu") }
            about
                .tabItem { Label(loc.t("About"), systemImage: "info.circle") }
        }
        .padding(.top, 6)
        .onAppear {
            if !loaded {
                draft = model.settings
                loaded = true
            }
        }
        .onChange(of: draft) { newValue in
            model.apply(newValue)
        }
        .onChange(of: model.settings) { newValue in
            if newValue != draft { draft = newValue }
        }
    }

    private var general: some View {
        Form {
            Section {
                Picker(loc.t("Language"), selection: $draft.language) {
                    ForEach(AppLanguage.allCases) { language in
                        Text(language == .system ? loc.t("Automatic") : language.label).tag(language)
                    }
                }
                Text(loc.t("Appearance follows the system."))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle(loc.t("Launch iDrive at login"), isOn: $draft.launchAtLogin)
                Toggle(loc.t("Show menu bar icon"), isOn: $draft.showMenuBar)
                Toggle(loc.t("Notifications"), isOn: $draft.notifications)
                Toggle(loc.t("Notify when a mount fails"), isOn: $draft.notifications)
                    .disabled(!draft.notifications)
            }

            Section {
                Toggle(loc.t("Reconnect automatically"), isOn: $draft.autoReconnect)
                Toggle(loc.t("Check for updates"), isOn: $draft.checkUpdatesAutomatically)
            }
        }
        .formStyle(.grouped)
    }

    private var mounting: some View {
        Form {
            Section(loc.t("Mount location")) {
                Picker("", selection: $draft.mountRootKind) {
                    Text(loc.t("Home folder")).tag(MountRootKind.home)
                    Text(loc.t("/Volumes (system)")).tag(MountRootKind.volumes)
                    Text(loc.t("Custom folder…")).tag(MountRootKind.custom)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                if draft.mountRootKind == .custom {
                    HStack {
                        TextField(loc.t("Custom folder…"), text: $draft.customMountRoot)
                            .textFieldStyle(.roundedBorder)
                        Button(loc.t("Open")) {
                            chooseFolder()
                        }
                    }
                }

                if draft.mountRootKind == .volumes && !model.volumesRootReady {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(loc.t("Mounting under /Volumes requires a one-time administrator approval."), systemImage: "lock.shield")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        Button(loc.t("Enable /Volumes mounting")) {
                            Task { await model.enableVolumesRoot() }
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if draft.mountRootKind == .volumes && model.volumesRootReady {
                    Label(loc.t("Finder shows drives mounted here under Locations."), systemImage: "sidebar.left")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }

                Text(model.volumePath(for: Drive(name: "Example", providerID: "drive", remoteName: "x")))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            Section {
                Stepper(value: $draft.healthInterval, in: 5...120, step: 5) {
                    HStack {
                        Text(loc.t("Health check interval"))
                        Spacer()
                        Text("\(Int(draft.healthInterval)) s")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                Button(loc.t("Unmount")) {
                    Task { await model.unmountAll() }
                }
                .disabled(model.mountedCount == 0)
            }
        }
        .formStyle(.grouped)
    }

    private var performance: some View {
        Form {
            Section {
                Picker(loc.t("Default cache mode"), selection: $draft.defaultCacheMode) {
                    ForEach(CacheMode.allCases) { mode in
                        Text(loc.t(mode.title)).tag(mode)
                    }
                }
                Text(loc.t(draft.defaultCacheMode.explanation))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField(loc.t("Cache size limit"), text: $draft.defaultCacheMaxSize)
                    .textFieldStyle(.roundedBorder)
                TextField(loc.t("Directory cache"), text: $draft.defaultDirCacheTime)
                    .textFieldStyle(.roundedBorder)
                TextField(loc.t("Default bandwidth limit"), text: $draft.defaultBandwidth, prompt: Text("e.g. 10M"))
                    .textFieldStyle(.roundedBorder)
            }

            Section {
                Stepper(value: $draft.concurrentTransfers, in: 1...16) {
                    HStack {
                        Text(loc.t("Concurrent transfers"))
                        Spacer()
                        Text("\(draft.concurrentTransfers)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var engine: some View {
        Form {
            Section(loc.t("Engine")) {
                LabeledContent(loc.t("Engine version")) {
                    Text(model.engineVersion.map { "rclone \($0)" } ?? loc.t("Unknown"))
                        .foregroundStyle(.secondary)
                }
                LabeledContent(loc.t("Engine path")) {
                    Text(model.enginePath ?? "—")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                LabeledContent(loc.t("Config file")) {
                    Text(model.engine.configURL.path)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                HStack {
                    Button(loc.t("Check engine")) {
                        Task { await model.checkEngine() }
                    }
                    Button(loc.t("Reveal config file")) {
                        model.openConfigFile()
                    }
                }
            }

            Section {
                Text(loc.t("Built with a native SwiftUI interface and an embedded sync engine. No account, no telemetry, no subscription."))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var about: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.brandGradient)
                    .frame(width: 76, height: 76)
                Image(systemName: "externaldrive.fill.badge.icloud")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(.white)
            }
            VStack(spacing: 3) {
                Text("iDrive")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("\(loc.t("Version")) \(UpdateChecker.currentVersion())")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Text(loc.t("Built with a native SwiftUI interface and an embedded sync engine. No account, no telemetry, no subscription."))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            HStack(spacing: 10) {
                Button(loc.t("Check for updates")) {
                    Task {
                        isChecking = true
                        await model.checkForUpdates(userInitiated: true)
                        isChecking = false
                    }
                }
                .disabled(isChecking)

                Link(destination: URL(string: "https://github.com/truongnpx/idrive")!) {
                    Text(loc.t("Source code"))
                }

                Link(destination: URL(string: "https://rclone.org")!) {
                    Text("rclone")
                }
            }
            .buttonStyle(.bordered)

            if let update = model.availableUpdate {
                Button {
                    model.openUpdate()
                } label: {
                    Label("\(loc.t("Update available")): \(update.version)", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.accent)
            }

            Text("MIT · © 2026 truongnpx")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = loc.t("Open")
        if panel.runModal() == .OK, let url = panel.url {
            draft.customMountRoot = url.path
        }
    }
}
