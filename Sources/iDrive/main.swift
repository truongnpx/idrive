import SwiftUI
import iDriveKit

@main
@MainActor
struct iDriveApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel.shared
    @StateObject private var loc = Localizer.shared

    var body: some Scene {
        WindowGroup("iDrive") {
            RootView()
                .environmentObject(model)
                .environmentObject(loc)
                .frame(minWidth: 960, minHeight: 620)
                .task { await model.bootstrap() }
        }
        .defaultSize(width: 1140, height: 740)
        .windowToolbarStyle(.unifiedCompact)
        .commands { AppCommands(model: model) }

        Settings {
            SettingsView()
                .environmentObject(model)
                .environmentObject(loc)
                .frame(width: 720, height: 560)
        }
    }
}
