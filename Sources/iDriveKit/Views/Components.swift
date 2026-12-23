import SwiftUI

public extension MountState {
    var label: String {
        switch self {
        case .mounted: return Localizer.shared.t("Mounted")
        case .mounting: return Localizer.shared.t("Mounting…")
        case .unmounting: return Localizer.shared.t("Unmounting…")
        case .failed: return Localizer.shared.t("Failed")
        case .unmounted: return Localizer.shared.t("Unmounted")
        }
    }

    var tint: Color {
        switch self {
        case .mounted: return Theme.success
        case .mounting, .unmounting: return Theme.warning
        case .failed: return Theme.danger
        case .unmounted: return Color.secondary
        }
    }

    var symbol: String {
        switch self {
        case .mounted: return "checkmark.circle.fill"
        case .mounting, .unmounting: return "clock.arrow.circlepath"
        case .failed: return "exclamationmark.triangle.fill"
        case .unmounted: return "circle.dashed"
        }
    }
}

public struct MountButton: View {
    let state: MountState
    let action: () -> Void

    public init(state: MountState, action: @escaping () -> Void) {
        self.state = state
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if state.isBusy {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                } else {
                    Image(systemName: state.isMounted ? "eject.fill" : "bolt.fill")
                        .font(.system(size: 10, weight: .bold))
                }
                Text(state.isMounted ? Localizer.shared.t("Unmount") : Localizer.shared.t("Mount"))
                    .font(.system(size: 12, weight: .semibold))
            }
            .frame(minWidth: 86)
        }
        .buttonStyle(.borderedProminent)
        .tint(state.isMounted ? Color.secondary.opacity(0.6) : Theme.accent)
        .controlSize(.regular)
        .disabled(state.isBusy)
    }
}

public struct IconButton: View {
    let symbol: String
    let help: String
    var disabled: Bool = false
    let action: () -> Void

    public init(_ symbol: String, help: String, disabled: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(disabled)
        .help(help)
    }
}

public struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    public init(message: String, onDismiss: @escaping () -> Void) {
        self.message = message
        self.onDismiss = onDismiss
    }

    public var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.warning)
            Text(message)
                .font(.system(size: 11))
                .lineLimit(3)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.warning.opacity(0.12))
        )
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}

public struct LogConsole: View {
    let lines: [String]
    @EnvironmentObject private var loc: Localizer

    public init(lines: [String]) {
        self.lines = lines
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(line.contains("ERROR") ? Theme.danger : Color.primary.opacity(0.8))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(10)
        }
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(nsColor: .textBackgroundColor).opacity(0.7))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06))
        )
    }
}

public struct LabeledValue: View {
    let label: String
    let value: String
    var mono: Bool = false

    public init(_ label: String, _ value: String, mono: Bool = false) {
        self.label = label
        self.value = value
        self.mono = mono
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.tertiary)
                .textCase(.uppercase)
            Text(value)
                .font(.system(size: 11, weight: .medium, design: mono ? .monospaced : .default))
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}
