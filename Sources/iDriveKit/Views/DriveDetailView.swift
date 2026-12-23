import SwiftUI

public struct DriveDetailView: View {
    public let driveID: UUID
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    @UIState private var tab: Tab = .files
    @UIState private var pendingDelete = false

    public enum Tab: String, CaseIterable, Identifiable {
        case files, activity, settings
        public var id: String { rawValue }

        var title: String {
            switch self {
            case .files: return Localizer.shared.t("Files")
            case .activity: return Localizer.shared.t("Activity")
            case .settings: return Localizer.shared.t("Settings")
            }
        }

        var symbol: String {
            switch self {
            case .files: return "folder"
            case .activity: return "waveform.path.ecg"
            case .settings: return "slider.horizontal.3"
            }
        }
    }

    public init(driveID: UUID) {
        self.driveID = driveID
    }

    public var body: some View {
        Group {
            if let drive = model.drive(driveID) {
                content(drive)
            } else {
                EmptyState(
                    symbol: "questionmark.folder",
                    title: loc.t("Not connected"),
                    message: loc.t("This drive no longer exists."),
                    actionTitle: loc.t("Dashboard"),
                    action: { model.route = .dashboard }
                )
            }
        }
    }

    private func content(_ drive: Drive) -> some View {
        VStack(spacing: 0) {
            header(drive)
            infoStrip(drive)

            if let message = model.state(drive.id).failureMessage {
                HStack(spacing: 7) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                    Text(message)
                        .font(.system(size: 11))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .foregroundStyle(Theme.danger)
                .padding(.horizontal, 22)
                .padding(.bottom, 6)
            }

            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { item in
                    Label(loc.t(item.title), systemImage: item.symbol).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 360)
            .padding(.vertical, 10)

            Divider().opacity(0.5)

            switch tab {
            case .files:
                DriveFilesView(drive: drive, engine: model.engine)
                    .id("\(drive.id)-\(drive.rootPath)-\(drive.name)")
            case .activity:
                DriveActivityView(drive: drive)
            case .settings:
                DriveSettingsForm(drive: drive)
            }
        }
        .navigationTitle(drive.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                MountButton(state: model.state(drive.id)) {
                    Task { await model.toggle(drive.id) }
                }
            }
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button(loc.t("Open in Finder")) { model.revealInFinder(drive) }
                    Button(loc.t("Copy path")) { model.copyMountPath(drive) }
                    Divider()
                    Button(loc.t("Edit")) { model.editingDrive = drive }
                    Button(loc.t("Sign in with %@", drive.provider.name)) {
                        Task { await model.reauthorize(drive) }
                    }
                    Divider()
                    Button(loc.t("Remove"), role: .destructive) { pendingDelete = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .confirmationDialog(
            loc.t("Remove drive?"),
            isPresented: $pendingDelete
        ) {
            Button(loc.t("Remove"), role: .destructive) {
                Task { await model.remove(drive) }
            }
            Button(loc.t("Cancel"), role: .cancel) {}
        } message: {
            Text(loc.t("This removes the drive from iDrive and deletes its saved credentials. Your files in the cloud are not touched."))
        }
    }

    private func header(_ drive: Drive) -> some View {
        HStack(alignment: .center, spacing: 14) {
            ProviderGlyph(provider: drive.provider, size: 52)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(drive.name)
                        .font(.system(size: 20, weight: .semibold, design: .rounded))
                    Pill(model.state(drive.id).label, tint: model.state(drive.id).tint, symbol: model.state(drive.id).symbol)
                    if drive.options.readOnly {
                        Pill(loc.t("Read-only"), tint: Theme.info, symbol: "lock.fill")
                    }
                }
                Text("\(drive.provider.name) · \(drive.displayPath)")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let fraction = drive.usageFraction, let total = drive.totalBytes, let used = drive.usedBytes {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(Fmt.bytes(used)) / \(Fmt.bytes(total))")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.secondary)
                    ProgressBar(value: fraction, tint: fraction > 0.9 ? Theme.danger : Theme.accent)
                        .frame(width: 140)
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private func infoStrip(_ drive: Drive) -> some View {
        HStack(spacing: 22) {
            if let path = model.state(drive.id).mountPath {
                Button {
                    model.copyMountPath(drive)
                } label: {
                    LabeledValue(loc.t("Mount point"), path, mono: true)
                }
                .buttonStyle(.plain)
                .help(loc.t("Copy path"))
            } else {
                LabeledValue(loc.t("Mount point"), loc.t("Not connected"))
            }
            LabeledValue(loc.t("Cache mode"), loc.t(drive.options.cacheMode.title))
            LabeledValue(loc.t("Bandwidth limit"), drive.options.bandwidthLimit.isEmpty ? loc.t("Unlimited") : Fmt.bandwidth(drive.options.bandwidthLimit))
            LabeledValue(loc.t("Auto-mount at launch"), drive.autoMount ? loc.t("On") : loc.t("Off"))
            Spacer()
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 4)
    }
}

// MARK: - Files

struct DriveFilesView: View {
    @EnvironmentObject private var model: AppModel
    let drive: Drive
    @StateObject private var browser: RemoteBrowser

    init(drive: Drive, engine: RcloneEngine) {
        self.drive = drive
        _browser = StateObject(wrappedValue: RemoteBrowser(drive: drive, engine: engine))
    }

    var body: some View {
        FileBrowserView(browser: browser)
    }
}

// MARK: - Activity

struct DriveActivityView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    let drive: Drive

    @UIState private var lines: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                StatTile(
                    title: loc.t("Speed"),
                    value: Fmt.speed(model.stats[drive.id]?.speed ?? 0),
                    caption: loc.t("In progress"),
                    symbol: "speedometer",
                    tint: Theme.accent
                )
                StatTile(
                    title: loc.t("Transferred"),
                    value: Fmt.bytes(model.stats[drive.id]?.bytes ?? 0),
                    caption: Fmt.bytes(model.stats[drive.id]?.totalBytes ?? 0),
                    symbol: "arrow.up.arrow.down",
                    tint: Theme.info
                )
                StatTile(
                    title: loc.t("Status"),
                    value: model.state(drive.id).label,
                    caption: model.state(drive.id).mountPath,
                    symbol: model.state(drive.id).symbol,
                    tint: model.state(drive.id).tint
                )
            }

            HStack {
                SectionLabel(loc.t("Logs"))
                Spacer()
                Button(loc.t("Refresh")) { lines = readTail() }
                    .buttonStyle(.borderless)
                    .font(.system(size: 11))
            }

            LogConsole(lines: lines)
        }
        .padding(22)
        .task {
            while !Task.isCancelled {
                lines = readTail()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
    }

    private func readTail() -> [String] {
        let url = AppPaths.logsDirectory.appendingPathComponent("drive-\(drive.id.uuidString).log")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            return ["No engine log yet. Mount the drive to see live activity."]
        }
        return text.split(separator: "\n").suffix(300).map(String.init)
    }
}

// MARK: - Settings

struct DriveSettingsForm: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    let drive: Drive
    @UIState private var draft: Drive
    @UIState private var saved = false

    init(drive: Drive) {
        self.drive = drive
        _draft = State(initialValue: drive)
    }

    private var isMounted: Bool { model.state(drive.id).isMounted }

    var body: some View {
        Form {
            Section(loc.t("General")) {
                TextField(loc.t("Drive name"), text: $draft.name)
                TextField(loc.t("Remote folder"), text: $draft.rootPath, prompt: Text("/"))
                Toggle(loc.t("Auto-mount at launch"), isOn: $draft.autoMount)
            }

            Section(loc.t("Performance")) {
                Picker(loc.t("Cache mode"), selection: $draft.options.cacheMode) {
                    ForEach(CacheMode.allCases) { mode in
                        Text(loc.t(mode.title)).tag(mode)
                    }
                }
                Text(loc.t(draft.options.cacheMode.explanation))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField(loc.t("Cache size limit"), text: $draft.options.cacheMaxSize, prompt: Text("10G"))
                TextField(loc.t("Directory cache"), text: $draft.options.dirCacheTime, prompt: Text("1m"))
                TextField(loc.t("Bandwidth limit"), text: $draft.options.bandwidthLimit, prompt: Text("e.g. 10M"))
                Toggle(loc.t("Read-only"), isOn: $draft.options.readOnly)
            }

            Section {
                HStack {
                    if isMounted {
                        Label(loc.t("Unmount the drive to change these settings."), systemImage: "info.circle")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if saved {
                        Label(loc.t("Save"), systemImage: "checkmark")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.success)
                    }
                    Button(loc.t("Save")) { save() }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.accent)
                        .disabled(draft == drive)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func save() {
        var updated = draft
        updated.id = drive.id
        updated.remoteName = drive.remoteName
        updated.createdAt = drive.createdAt
        updated.providerID = drive.providerID
        updated.rootPath = updated.rootPath.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        model.update(updated)
        saved = true
        if isMounted {
            Task {
                await model.unmount(drive.id)
                await model.mount(drive.id, silent: true)
            }
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            saved = false
        }
    }
}
