import SwiftUI

/// `@State` is a Swift macro supplied by Xcode's SwiftUIMacros plugin. The
/// Command Line Tools SDK ships the `State` property wrapper but not the
/// plugin, so builds without full Xcode use this alias to reach the wrapper
/// directly. Behaviour is identical; it lets `swift build` and CI work with
/// either toolchain.
public typealias UIState<Value> = State<Value>

public enum Theme {
    public static let accent = Color(red: 0.40, green: 0.36, blue: 0.98)
    public static let accentAlt = Color(red: 0.70, green: 0.36, blue: 0.98)
    public static let success = Color(red: 0.16, green: 0.74, blue: 0.45)
    public static let warning = Color(red: 0.98, green: 0.66, blue: 0.20)
    public static let danger = Color(red: 0.94, green: 0.32, blue: 0.36)
    public static let info = Color(red: 0.20, green: 0.60, blue: 0.98)

    public static let corner: CGFloat = 16
    public static let smallCorner: CGFloat = 10

    public static var brandGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accentAlt],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var subtleGradient: LinearGradient {
        LinearGradient(
            colors: [accent.opacity(0.16), accentAlt.opacity(0.05)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

public struct Card: ViewModifier {
    var padding: CGFloat
    var radius: CGFloat

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
            )
    }
}

public extension View {
    func card(padding: CGFloat = 16, radius: CGFloat = Theme.corner) -> some View {
        modifier(Card(padding: padding, radius: radius))
    }

    func panelBackground() -> some View {
        background(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .fill(.regularMaterial)
        )
    }

    @ViewBuilder
    func hideScrollBackground() -> some View {
        scrollContentBackground(.hidden)
    }
}

public struct StatTile: View {
    let title: String
    let value: String
    let caption: String?
    let symbol: String
    let tint: Color

    public init(title: String, value: String, caption: String? = nil, symbol: String, tint: Color = Theme.accent) {
        self.title = title
        self.value = value
        self.caption = caption
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint.opacity(0.14))
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(value)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if let caption {
                    Text(caption)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }
}

public struct SectionLabel: View {
    let text: String
    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.4)
    }
}

public struct Pill: View {
    let text: String
    let tint: Color
    var symbol: String? = nil
    var filled: Bool = false

    public init(_ text: String, tint: Color, symbol: String? = nil, filled: Bool = false) {
        self.text = text
        self.tint = tint
        self.symbol = symbol
        self.filled = filled
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 9, weight: .bold))
            }
            Text(text).font(.system(size: 11, weight: .medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .foregroundStyle(filled ? Color.white : tint)
        .background(
            Capsule().fill(filled ? AnyShapeStyle(tint) : AnyShapeStyle(tint.opacity(0.14)))
        )
    }
}

public struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    public init(symbol: String, title: String, message: String, actionTitle: String? = nil, action: (() -> Void)? = nil) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actionTitle = actionTitle
        self.action = action
    }

    public var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Theme.subtleGradient)
                    .frame(width: 76, height: 76)
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.brandGradient)
            }
            Text(title).font(.system(size: 16, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

public struct StatusDot: View {
    let state: MountState
    @UIState private var pulsing = false

    public init(state: MountState) { self.state = state }

    public var body: some View {
        Circle()
            .fill(color)
            .frame(width: 7, height: 7)
            .overlay(
                Circle()
                    .stroke(color.opacity(0.35), lineWidth: 4)
                    .scaleEffect(pulsing ? 1.8 : 0.9)
                    .opacity(pulsing ? 0 : 1)
            )
            .onAppear {
                guard state.isBusy else { return }
                withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) {
                    pulsing = true
                }
            }
    }

    private var color: Color {
        switch state {
        case .mounted: return Theme.success
        case .mounting, .unmounting: return Theme.warning
        case .failed: return Theme.danger
        case .unmounted: return Color.secondary.opacity(0.5)
        }
    }
}

public struct ProgressBar: View {
    let value: Double
    var tint: Color = Theme.accent
    var height: CGFloat = 6

    public init(value: Double, tint: Color = Theme.accent, height: CGFloat = 6) {
        self.value = value
        self.tint = tint
        self.height = height
    }

    public var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule()
                    .fill(LinearGradient(colors: [tint, tint.opacity(0.65)], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, min(1, value)) * proxy.size.width)
            }
        }
        .frame(height: height)
    }
}
