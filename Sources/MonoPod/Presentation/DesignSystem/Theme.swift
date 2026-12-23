import SwiftUI

public enum MonoPodTheme {
    // MARK: - Brand & Semantic Colors

    public static let accentColor = Color(nsColor: .systemPink)
    public static let secondaryAccent = Color(nsColor: .systemBlue)
    public static let diskAudioColor = Color(nsColor: .systemBlue)

    public static let subtleBorder = Color.primary.opacity(0.08)
    public static let prominentBorder = Color.primary.opacity(0.14)
    public static let cardSurface = Color.primary.opacity(0.035)

    // MARK: - Corner Radii (Continuous Squircle Hierarchy)

    public static let badgeRadius: CGFloat = 6
    public static let controlRadius: CGFloat = 8
    public static let smallRadius: CGFloat = 8
    public static let groupRadius: CGFloat = 10
    public static let containerRadius: CGFloat = 12
    public static let cardRadius: CGFloat = 14
    public static let heroRadius: CGFloat = 16
    public static let modalRadius: CGFloat = 20

    // MARK: - Layout & Spacing

    public static let sheetPadding: CGFloat = 20
    public static let sheetSpacing: CGFloat = 16
    public static let rowIconSize: CGFloat = 28
    public static let sheetIconSize: CGFloat = 40

    // MARK: - Unified Motion & Transitions

    @MainActor
    public enum Motion {
        public static let quick: Animation = .snappy(duration: 0.18)
        public static let standard: Animation = .smooth(duration: 0.26)
        public static let spring: Animation = .spring(response: 0.32, dampingFraction: 0.84)
        public static var toastTransition: AnyTransition { .move(edge: .bottom).combined(with: .opacity) }
        public static var contentTransition: AnyTransition { .opacity.combined(with: .scale(scale: 0.985)) }
    }

    // MARK: - Sheet Sizing

    public enum SheetSize {
        case compact
        case regular
        case large
        case extraLarge

        public var width: CGFloat {
            switch self {
            case .compact: return 420
            case .regular: return 520
            case .large: return 640
            case .extraLarge: return 760
            }
        }
    }
}
