import SwiftUI

public struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    @UIState private var columnVisibility: NavigationSplitViewVisibility = .all

    public init() {}

    public var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView()
                .navigationSplitViewColumnWidth(min: 220, ideal: 252, max: 320)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(isPresented: $model.showAddDrive) {
            AddDriveSheet(
                engine: model.engine,
                settings: model.settings,
                takenNames: model.drives.map(\.name)
            )
            .environmentObject(model)
            .environmentObject(loc)
        }
        .sheet(item: $model.editingDrive) { drive in
            AddDriveSheet(
                engine: model.engine,
                settings: model.settings,
                existing: drive,
                takenNames: model.drives.map(\.name)
            )
            .environmentObject(model)
            .environmentObject(loc)
        }
        .alert(item: $model.alert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text(loc.t("Close")))
            )
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                Text(toast)
                    .font(.system(size: 12, weight: .medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
                    .shadow(radius: 8, y: 3)
                    .padding(.bottom, 22)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onAppear {
                        Task {
                            try? await Task.sleep(nanoseconds: 2_200_000_000)
                            withAnimation { model.dismissToast() }
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch model.route {
        case .dashboard:
            DashboardView()
        case .drive(let id):
            DriveDetailView(driveID: id)
                .id(id)
        case .transfers:
            TransfersView()
        case .logs:
            LogsView()
        case .settings:
            SettingsView()
        }
    }
}
