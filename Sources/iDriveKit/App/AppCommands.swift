import SwiftUI

public struct AppCommands: Commands {
    private let model: AppModel

    public init(model: AppModel) {
        self.model = model
    }

    public var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add Drive") { model.showAddDrive = true }
                .keyboardShortcut("n", modifiers: .command)
        }

        DriveCommands(model: model)
    }
}

/// Kept as its own `Commands` value so each builder stays small and the menu
/// does not depend on high-frequency observable state (which makes SwiftUI
/// rebuild the whole main menu on every model change).
struct DriveCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandMenu("Drive") {
            Button("Mount / Unmount") {
                Task { await model.mountSelected() }
            }
            .keyboardShortcut("m", modifiers: [.command, .shift])

            Button("Refresh") {
                if case .drive(let id) = model.route {
                    Task { await model.mount(id, silent: true) }
                }
                Task { await model.refreshAllAbout() }
            }
            .keyboardShortcut("r", modifiers: .command)

            Divider()

            Button("Open in Finder") {
                if case .drive(let id) = model.route, let drive = model.drive(id) {
                    model.revealInFinder(drive)
                }
            }
            .keyboardShortcut("f", modifiers: [.command, .shift])

            Button("Copy Mount Path") {
                if case .drive(let id) = model.route, let drive = model.drive(id) {
                    model.copyMountPath(drive)
                }
            }
        }

        CommandGroup(after: .appTermination) {
            Button("Check for Updates…") {
                Task { await model.checkForUpdates(userInitiated: true) }
            }
        }
    }
}
