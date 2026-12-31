import SwiftUI

public struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = MonoPodTheme.cardRadius) {
        self.cornerRadius = cornerRadius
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
    @Environment(\.appearsActive) private var appearsActive

    public init(isProminent: Bool = false, isDestructive: Bool = false) {
        self.isProminent = isProminent
        self.isDestructive = isDestructive
    }

    private var labelColor: Color {
        guard isEnabled else { return Color.secondary.opacity(0.55) }
        if isProminent { return appearsActive ? .white : .primary }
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
    @Environment(\.appearsActive) private var appearsActive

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
        if isProminent { return appearsActive ? .white : .primary }
        return isDestructive ? Color(nsColor: .systemRed) : .primary
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(minHeight: 28)
            .foregroundStyle(labelColor)
            .glassEffect(glassStyle, in: Capsule(style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1.0) : 0.55)
            .scaleEffect(configuration.isPressed && isEnabled ? 0.97 : 1.0)
            .contentShape(Capsule(style: .continuous))
            .animation(MonoPodTheme.Motion.quick, value: configuration.isPressed)
    }
}

struct MonoPodToolbarMenuLabel: View {
    let title: String
    let systemImage: String
    var isProminent = false
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 12, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .frame(height: 28)
            .foregroundStyle(isProminent && appearsActive ? Color.white : Color.primary)
            .glassEffect(
                isProminent ? .regular.tint(MonoPodTheme.accentColor).interactive() : .regular.interactive(),
                in: Capsule(style: .continuous)
            )
            .contentShape(Capsule(style: .continuous))
    }
}

public extension View {
    func liquidGlassCard(cornerRadius: CGFloat = MonoPodTheme.cardRadius) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius))
    }
}
