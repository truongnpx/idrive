import SwiftUI

public struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    @UIState private var pendingDelete: Drive?

    public init() {}

    public var body: some View {
        List(selection: $model.route) {
            Section {
                Label(loc.t("Dashboard"), systemImage: "square.grid.2x2.fill")
                    .tag(AppModel.Route.dashboard)
                Label {
                    HStack {
                        Text(loc.t("Transfers"))
                        Spacer()
                        if model.transfers.activeCount > 0 {
                            Text("\(model.transfers.activeCount)")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Theme.accent))
                        }
                    }
                } icon: {
                    Image(systemName: "arrow.up.arrow.down.circle.fill")
                }
                .tag(AppModel.Route.transfers)
            }

            Section(loc.t("Drives")) {
                ForEach(model.drives) { drive in
                    SidebarDriveRow(drive: drive)
                        .tag(AppModel.Route.drive(drive.id))
                        .contextMenu {
                            Button(loc.t(model.state(drive.id).isMounted ? "Unmount" : "Mount")) {
                                Task { await model.toggle(drive.id) }
                            }
                            Button(loc.t("Open in Finder")) { model.revealInFinder(drive) }
                            Divider()
                            Button(loc.t("Edit")) { model.editingDrive = drive }
                            Button(loc.t("Remove"), role: .destructive) { pendingDelete = drive }
                        }
                }

                Button {
                    model.showAddDrive = true
                } label: {
                    Label(loc.t("Add Drive"), systemImage: "plus.circle.fill")
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 2)
            }

            Section(loc.t("System")) {
                Label(loc.t("Logs"), systemImage: "doc.text.magnifyingglass")
                    .tag(AppModel.Route.logs)
                Label(loc.t("Settings"), systemImage: "gearshape.fill")
                    .tag(AppModel.Route.settings)
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            footer
        }
        .confirmationDialog(
            loc.t("Remove drive?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { drive in
            Button(loc.t("Remove"), role: .destructive) {
                Task { await model.remove(drive) }
                pendingDelete = nil
            }
            Button(loc.t("Cancel"), role: .cancel) { pendingDelete = nil }
        } message: { _ in
            Text(loc.t("This removes the drive from iDrive and deletes its saved credentials. Your files in the cloud are not touched."))
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().opacity(0.5)
            HStack(spacing: 8) {
                Circle()
                    .fill(model.engineReady ? Theme.success : Theme.danger)
                    .frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.engineReady ? loc.t("Engine ready") : loc.t("Engine missing"))
                        .font(.system(size: 10, weight: .medium))
                    Text(model.engineVersion.map { "rclone \($0)" } ?? "—")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Text("\(model.mountedCount)/\(model.drives.count)")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(.thinMaterial)
    }
}

struct SidebarDriveRow: View {
    @EnvironmentObject private var model: AppModel
    let drive: Drive

    var body: some View {
        HStack(spacing: 9) {
            ProviderGlyph(provider: drive.provider, size: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(drive.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            StatusDot(state: model.state(drive.id))
        }
        .padding(.vertical, 2)
    }

    private var subtitle: String {
        switch model.state(drive.id) {
        case .mounted:
            return drive.provider.name
        case .mounting:
            return Localizer.shared.t("Mounting…")
        case .unmounting:
            return Localizer.shared.t("Unmounting…")
        case .failed:
            return Localizer.shared.t("Failed")
        case .unmounted:
            return drive.provider.name
        }
    }
}

public struct ProviderGlyph: View {
    let provider: Provider
    var size: CGFloat = 32

    public init(provider: Provider, size: CGFloat = 32) {
        self.provider = provider
        self.size = size
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [provider.tint.opacity(0.95), provider.tint.opacity(0.65)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: provider.symbol)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: provider.tint.opacity(0.25), radius: 3, y: 1)
    }
}
