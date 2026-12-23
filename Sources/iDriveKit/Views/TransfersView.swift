import SwiftUI

public struct TransfersView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer

    public init() {}

    private var active: [Transfer] {
        model.transfers.transfers.filter { !$0.state.isFinished }
    }

    private var finished: [Transfer] {
        model.transfers.transfers.filter { $0.state.isFinished }
    }

    public var body: some View {
        VStack(spacing: 0) {
            if model.transfers.transfers.isEmpty {
                EmptyState(
                    symbol: "arrow.up.arrow.down.circle",
                    title: loc.t("No transfers yet"),
                    message: loc.t("Uploads and downloads will appear here.")
                )
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !active.isEmpty {
                            SectionLabel(loc.t("In progress"))
                            VStack(spacing: 8) {
                                ForEach(active) { transfer in
                                    TransferRow(transfer: transfer, onCancel: {
                                        model.transfers.cancel(transfer.id)
                                    })
                                }
                            }
                        }
                        if !finished.isEmpty {
                            SectionLabel(loc.t("Completed"))
                            VStack(spacing: 8) {
                                ForEach(finished) { transfer in
                                    TransferRow(transfer: transfer, onCancel: nil)
                                }
                            }
                        }
                    }
                    .padding(22)
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(loc.t("Clear completed")) {
                    model.transfers.clearFinished()
                }
                .disabled(finished.isEmpty)
            }
        }
    }
}

struct TransferRow: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var loc: Localizer
    let transfer: Transfer
    let onCancel: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: transfer.direction.symbol)
                .font(.system(size: 16))
                .foregroundStyle(transfer.direction == .upload ? Theme.accent : Theme.info)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(transfer.title)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                    Pill(stateLabel, tint: stateTint)
                    Spacer()
                    if let eta = transfer.eta, transfer.state == .running {
                        Text(Fmt.duration(eta))
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(transfer.detail)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if transfer.state == .running || transfer.state == .queued {
                    ProgressBar(value: transfer.progress, tint: Theme.accent, height: 4)
                }
                HStack(spacing: 8) {
                    Text("\(Fmt.bytes(transfer.bytes)) / \(Fmt.bytes(transfer.totalBytes))")
                    if transfer.speed > 0 {
                        Text(Fmt.speed(transfer.speed))
                    }
                    if case .failed(let message) = transfer.state {
                        Text(message).foregroundStyle(Theme.danger).lineLimit(1)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }

            if let onCancel, !transfer.state.isFinished {
                Button(action: onCancel) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(loc.t("Cancel"))
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }

    private var stateLabel: String {
        switch transfer.state {
        case .queued: return loc.t("Queued")
        case .running: return loc.t("In progress")
        case .completed: return loc.t("Done")
        case .cancelled: return loc.t("Cancelled")
        case .failed: return loc.t("Failed")
        }
    }

    private var stateTint: Color {
        switch transfer.state {
        case .queued: return .secondary
        case .running: return Theme.accent
        case .completed: return Theme.success
        case .cancelled: return .secondary
        case .failed: return Theme.danger
        }
    }
}
