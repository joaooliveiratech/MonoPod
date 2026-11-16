import SwiftUI

public enum MonoPodTheme {
    public static let accentColor = Color(red: 0.98, green: 0.18, blue: 0.33)
    public static let secondaryAccent = Color(red: 0.35, green: 0.50, blue: 0.98)

    public static let diskAudioColor = Color(nsColor: .systemBlue)
    public static let diskVideoColor = Color(nsColor: .systemPurple)
    public static let diskPodcastsColor = Color(nsColor: .systemOrange)
    public static let diskAudiobooksColor = Color(nsColor: .systemTeal)
    public static let diskOtherColor = Color(nsColor: .systemGray)
    public static let diskFreeColor = Color.primary.opacity(0.08)

    public static let badgeRadius: CGFloat = 6
    public static let smallRadius: CGFloat = 8
    public static let controlRadius: CGFloat = 8
    public static let groupRadius: CGFloat = 10
    public static let containerRadius: CGFloat = 12
    public static let cardRadius: CGFloat = 14
    public static let heroRadius: CGFloat = 16
    public static let modalRadius: CGFloat = 20

    public static let subtleBorder = Color.primary.opacity(0.08)
    public static let prominentBorder = Color.primary.opacity(0.14)

    public static let sheetPadding: CGFloat = 20
    public static let sheetSpacing: CGFloat = 16
    public static let rowIconSize: CGFloat = 28
    public static let sheetIconSize: CGFloat = 40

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
