import SwiftUI

public struct DashboardView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                hero

                if model.settings.finderSetupDismissed == false,
                   !(model.settings.mountRootKind == .volumes && model.volumesRootReady) {
                    finderBanner
                }

                HStack(spacing: 12) {
                    StatTile(
                        title: loc.t("Drives"),
                        value: "\(model.drives.count)",
                        caption: "\(model.mountedCount) \(loc.t("Mounted").lowercased())",
                        symbol: "externaldrive.fill",
                        tint: Theme.accent
                    )
                    StatTile(
                        title: loc.t("Total cloud storage"),
                        value: Fmt.bytes(model.totalBytes),
                        caption: model.usedBytes.map { "\(Fmt.bytes($0)) \(loc.t("Used").lowercased())" },
                        symbol: "cloud.fill",
                        tint: Theme.info
                    )
                    StatTile(
                        title: loc.t("Active transfers"),
                        value: "\(model.transfers.activeCount)",
                        caption: model.transfers.transfers.isEmpty ? loc.t("None") : loc.t("In progress"),
                        symbol: "arrow.up.arrow.down",
                        tint: Theme.warning
                    )
                    StatTile(
                        title: loc.t("Engine"),
                        value: model.engineReady ? (model.engineVersion.map { "v\($0)" } ?? "OK") : loc.t("Engine missing"),
                        caption: "rclone",
                        symbol: "cpu",
                        tint: model.engineReady ? Theme.success : Theme.danger
                    )
                }

                if model.drives.isEmpty {
                    emptyState
                } else {
                    HStack {
                        SectionLabel(loc.t("Drives"))
                        Spacer()
                        Button {
                            model.showAddDrive = true
                        } label: {
                            Label(loc.t("Add Drive"), systemImage: "plus")
                                .font(.system(size: 11, weight: .medium))
                        }
                        .buttonStyle(.borderless)
                    }

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 12) {
                        ForEach(model.drives) { drive in
                            DriveCard(drive: drive)
                        }
                    }
                }

                if !model.log.lines.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionLabel(loc.t("Activity"))
                            Spacer()
                            Button(loc.t("Logs")) { model.route = .logs }
                                .buttonStyle(.borderless)
                                .font(.system(size: 11))
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(model.log.lines.suffix(6).reversed()) { line in
                                HStack(spacing: 8) {
                                    Circle().fill(line.level.color).frame(width: 5, height: 5)
                                    Text(line.message)
                                        .font(.system(size: 11))
                                        .lineLimit(1)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text(Fmt.relativeDate(line.date))
                                        .font(.system(size: 10))
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                        .card(padding: 14)
                    }
                }
            }
            .padding(22)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.showAddDrive = true
                } label: {
                    Label(loc.t("Add Drive"), systemImage: "plus")
                }
                .help(loc.t("Add Drive"))
            }
            ToolbarItem(placement: .automatic) {
                Button {
                    Task { await model.refreshAllAbout() }
                } label: {
                    Label(loc.t("Refresh"), systemImage: "arrow.clockwise")
                }
                .help(loc.t("Refresh"))
            }
        }
    }

    private var hero: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Theme.brandGradient)

            Circle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 260, height: 260)
                .offset(x: 420, y: -80)
            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 180, height: 180)
                .offset(x: 520, y: 60)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("iDrive")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.75))
                        .tracking(2)
                        .textCase(.uppercase)
                    Text(loc.t("All your clouds, one Finder."))
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                    Text(loc.t("Mount Google Drive, OneDrive, Dropbox and more as real volumes on your Mac."))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.82))
                        .frame(maxWidth: 420, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        Button {
                            model.showAddDrive = true
                        } label: {
                            Label(loc.t("Add Drive"), systemImage: "plus")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.white)
                        .foregroundStyle(Theme.accent)

                        if model.mountedCount > 0 {
                            Button {
                                model.route = .transfers
                            } label: {
                                Label(loc.t("Transfers"), systemImage: "arrow.up.arrow.down")
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.white)
                        }
                    }
                    .padding(.top, 4)
                }
                Spacer()
                heroArtwork
            }
            .padding(24)
        }
        .frame(minHeight: 190)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Theme.accent.opacity(0.25), radius: 18, y: 8)
    }

    private var finderBanner: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.accent.opacity(0.14))
                    .frame(width: 34, height: 34)
                Image(systemName: "sidebar.left")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(loc.t("Show drives in Finder"))
                    .font(.system(size: 12, weight: .semibold))
                Text(loc.t("Mount under /Volumes/iDrive so Finder lists each drive as a real volume. One-time administrator approval is required."))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(loc.t("Not now")) { model.dismissFinderSetup() }
                .buttonStyle(.borderless)
                .font(.system(size: 11))
            Button {
                Task { await model.enableVolumesRoot() }
            } label: {
                Label(loc.t("Enable Finder integration"), systemImage: "folder.badge.plus")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.25), lineWidth: 1)
        )
    }

    private var heroArtwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.12))
                .frame(width: 148, height: 108)
                .rotationEffect(.degrees(-6))
            Image(systemName: "cloud.fill")
                .font(.system(size: 46, weight: .regular))
                .foregroundStyle(.white.opacity(0.95))
                .offset(y: -14)
            Image(systemName: "externaldrive.fill")
                .font(.system(size: 30, weight: .regular))
                .foregroundStyle(.white.opacity(0.85))
                .offset(y: 24)
        }
        .padding(.trailing, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            EmptyState(
                symbol: "externaldrive.badge.icloud",
                title: loc.t("No drives yet"),
                message: loc.t("Connect your first cloud drive to get started."),
                actionTitle: loc.t("Add Drive"),
                action: { model.showAddDrive = true }
            )
            .frame(height: 240)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 0)
    }
}

public struct DriveCard: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    let drive: Drive

    public init(drive: Drive) {
        self.drive = drive
    }

    private var state: MountState { model.state(drive.id) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ProviderGlyph(provider: drive.provider, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(drive.name)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                    Text(drive.provider.name)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Pill(state.label, tint: state.tint, symbol: state.symbol)
            }

            if let fraction = drive.usageFraction, let total = drive.totalBytes, let used = drive.usedBytes {
                VStack(alignment: .leading, spacing: 5) {
                    ProgressBar(value: fraction, tint: fraction > 0.9 ? Theme.danger : Theme.accent)
                    HStack {
                        Text("\(Fmt.bytes(used)) \(loc.t("of %@", Fmt.bytes(total)))")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Fmt.bandwidth(drive.options.bandwidthLimit))
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
            } else {
                Text(state.mountPath ?? loc.t("Not connected"))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                MountButton(state: state) {
                    Task { await model.toggle(drive.id) }
                }
                .controlSize(.small)

                Spacer()

                IconButton("folder", help: loc.t("Open in Finder")) {
                    model.revealInFinder(drive)
                }
                IconButton("slider.horizontal.3", help: loc.t("Edit")) {
                    model.editingDrive = drive
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(state.isMounted ? Theme.accent.opacity(0.35) : Color.primary.opacity(0.07), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture {
            model.route = .drive(drive.id)
        }
        .contextMenu {
            Button(loc.t(state.isMounted ? "Unmount" : "Mount")) {
                Task { await model.toggle(drive.id) }
            }
            Button(loc.t("Open in Finder")) { model.revealInFinder(drive) }
            Divider()
            Button(loc.t("Edit")) { model.editingDrive = drive }
        }
    }
}
