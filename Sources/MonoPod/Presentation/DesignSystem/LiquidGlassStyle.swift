import SwiftUI

public struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat
    var strokeOpacity: Double

    public init(cornerRadius: CGFloat = MonoPodTheme.cardRadius, strokeOpacity: Double = 0.14) {
        self.cornerRadius = cornerRadius
        self.strokeOpacity = strokeOpacity
    }

    public func body(content: Content) -> some View {
        content
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

public struct LiquidGlassButton: ButtonStyle {
    var isProminent: Bool
    var isDestructive: Bool
    @Environment(\.isEnabled) private var isEnabled

    public init(isProminent: Bool = false, isDestructive: Bool = false) {
        self.isProminent = isProminent
        self.isDestructive = isDestructive
    }

    private var labelColor: Color {
        guard isEnabled else { return Color.secondary.opacity(0.55) }
        if isProminent { return .white }
        return isDestructive ? Color(nsColor: .systemRed) : .primary
    }

    private var glassStyle: Glass {
        guard isEnabled else { return .regular }
        if isProminent {
            let tint = isDestructive ? Color(nsColor: .systemRed) : MonoPodTheme.accentColor
            return .regular.tint(tint).interactive()
        }
        if isDestructive {
            return .regular.tint(Color(nsColor: .systemRed).opacity(0.18)).interactive()
        }
        return .regular.interactive()
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: isProminent ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minWidth: 72, minHeight: 28)
            .foregroundStyle(labelColor)
            .glassEffect(glassStyle, in: Capsule(style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.86 : 1.0) : 0.65)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.97 : 1.0)
            .contentShape(Capsule(style: .continuous))
            .animation(MonoPodTheme.Motion.quick, value: configuration.isPressed)
    }
}

public struct MonoPodToolbarButtonStyle: ButtonStyle {
    var isProminent: Bool
    var isDestructive: Bool
    @Environment(\.isEnabled) private var isEnabled

    public init(isProminent: Bool = false, isDestructive: Bool = false) {
        self.isProminent = isProminent
        self.isDestructive = isDestructive
    }

    private var glassStyle: Glass {
        guard isEnabled else { return .regular }
        if isProminent {
            return .regular.tint(MonoPodTheme.accentColor).interactive()
        }
        if isDestructive {
            return .regular.tint(Color(nsColor: .systemRed).opacity(0.16)).interactive()
        }
        return .regular.interactive()
    }

    private var labelColor: Color {
        guard isEnabled else { return Color.secondary.opacity(0.55) }
        if isProminent { return .white }
        return isDestructive ? Color(nsColor: .systemRed) : .primary
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .foregroundStyle(labelColor)
            .glassEffect(glassStyle, in: Capsule(style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1.0) : 0.55)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.97 : 1.0)
            .contentShape(Capsule(style: .continuous))
            .animation(MonoPodTheme.Motion.quick, value: configuration.isPressed)
    }
}

public extension View {
    func liquidGlassCard(cornerRadius: CGFloat = MonoPodTheme.cardRadius, strokeOpacity: Double = 0.14) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, strokeOpacity: strokeOpacity))
    }
}
