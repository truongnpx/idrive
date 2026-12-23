import AppKit
import SwiftUI

public struct LogsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    @UIState private var source: Source = .app
    @UIState private var lines: [String] = []

    public enum Source: Hashable {
        case app
        case drive(UUID)
    }

    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Picker("", selection: $source) {
                    Text("iDrive").tag(Source.app)
                    ForEach(model.drives) { drive in
                        Text(drive.name).tag(Source.drive(drive.id))
                    }
                }
                .labelsHidden()
                .frame(width: 200)

                Spacer()

                Button(loc.t("Refresh")) { reload() }
                    .buttonStyle(.borderless)
                Button(loc.t("Copy")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
                    model.toast = loc.t("Copied")
                }
                .buttonStyle(.borderless)
                Button(loc.t("Delete")) {
                    model.log.clear()
                    reload()
                }
                .buttonStyle(.borderless)
                .disabled(source != .app)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)

            Divider().opacity(0.5)

            LogConsole(lines: lines)
                .padding(16)
        }
        .task(id: source) {
            while !Task.isCancelled {
                reload()
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    reload()
                } label: {
                    Label(loc.t("Refresh"), systemImage: "arrow.clockwise")
                }
            }
        }
    }

    private func reload() {
        switch source {
        case .app:
            lines = model.log.lines.map { line in
                let time = Self.time.string(from: line.date)
                return "\(time)  \(line.level.rawValue.uppercased())  \(line.message)"
            }
        case .drive(let id):
            let url = AppPaths.logsDirectory.appendingPathComponent("drive-\(id.uuidString).log")
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                lines = text.split(separator: "\n").suffix(400).map(String.init)
            } else {
                lines = ["No log for this drive yet."]
            }
        }
    }

    private static let time: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}
