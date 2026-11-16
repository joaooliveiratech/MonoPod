import SwiftUI

public struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat
    var strokeOpacity: Double

    public init(cornerRadius: CGFloat = MonoPodTheme.cardRadius, strokeOpacity: Double = 0.15) {
        self.cornerRadius = cornerRadius
        self.strokeOpacity = strokeOpacity
    }

    public func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.regularMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(strokeOpacity), Color.clear],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.5
                            )
                    )
                    .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 2)
            )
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

    private var fillColor: Color {
        guard isEnabled else { return Color.primary.opacity(0.06) }
        if isProminent { return isDestructive ? Color(nsColor: .systemRed) : MonoPodTheme.accentColor }
        return Color.primary.opacity(0.08)
    }

    private var labelColor: Color {
        guard isEnabled else { return Color.secondary.opacity(0.6) }
        if isProminent { return .white }
        return isDestructive ? Color(nsColor: .systemRed) : .primary
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: isProminent ? .semibold : .regular))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minWidth: 72, minHeight: 28)
            .background(Capsule(style: .continuous).fill(fillColor))
            .overlay(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed && isEnabled ? 0.12 : 0))
            )
            .foregroundStyle(labelColor)
            .contentShape(Capsule(style: .continuous))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct MonoPodToolbarButtonStyle: ButtonStyle {
    var isProminent: Bool
    var isDestructive: Bool

    public init(isProminent: Bool = false, isDestructive: Bool = false) {
        self.isProminent = isProminent
        self.isDestructive = isDestructive
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous).fill(
                    isProminent
                        ? MonoPodTheme.accentColor
                        : (isDestructive ? Color.red.opacity(0.12) : Color.primary.opacity(0.07))
                )
            )
            .overlay(
                Capsule(style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.12 : 0))
            )
            .foregroundStyle(isProminent ? Color.white : (isDestructive ? Color.red : Color.primary))
            .contentShape(Capsule(style: .continuous))
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public extension View {
    func liquidGlassCard(cornerRadius: CGFloat = MonoPodTheme.cardRadius, strokeOpacity: Double = 0.15) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, strokeOpacity: strokeOpacity))
    }
}
