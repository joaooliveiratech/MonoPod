import SwiftUI

public enum iPodIllustrationSize {
    case small   // For Sidebar device card (36 x 52)
    case medium  // For Dialogs & cards (52 x 76)
    case large   // For Hardware & Specs hero card (76 x 110)

    var width: CGFloat {
        switch self {
        case .small: return 36
        case .medium: return 52
        case .large: return 76
        }
    }

    var height: CGFloat {
        switch self {
        case .small: return 52
        case .medium: return 76
        case .large: return 110
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .small: return 5
        case .medium: return 8
        case .large: return 11
        }
    }

    var screenWidth: CGFloat {
        switch self {
        case .small: return 28
        case .medium: return 42
        case .large: return 60
        }
    }

    var screenHeight: CGFloat {
        switch self {
        case .small: return 18
        case .medium: return 28
        case .large: return 40
        }
    }

    var screenCornerRadius: CGFloat {
        switch self {
        case .small: return 2
        case .medium: return 3
        case .large: return 4
        }
    }

    var wheelRadius: CGFloat {
        switch self {
        case .small: return 11
        case .medium: return 16
        case .large: return 23
        }
    }

    var centerBtnRadius: CGFloat {
        switch self {
        case .small: return 4
        case .medium: return 6
        case .large: return 8.5
        }
    }

    var fontSize: CGFloat {
        switch self {
        case .small: return 0
        case .medium: return 5
        case .large: return 6.5
        }
    }
}

/// A faithful, resolution-independent vector rendering of an iPod Classic device.
public struct iPodDeviceIllustrationView: View {
    public let size: iPodIllustrationSize
    public var modelName: String

    public init(size: iPodIllustrationSize = .small, modelName: String = "iPod Classic") {
        self.size = size
        self.modelName = modelName
    }

    public var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                .fill(Color.black.opacity(0.18))
                .frame(width: size.width, height: size.height)
                .offset(y: size == .large ? 3 : 1.5)
                .blur(radius: size == .large ? 4 : 2)

            RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(white: 0.98),
                            Color(white: 0.93),
                            Color(white: 0.86),
                            Color(white: 0.80)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size.width, height: size.height)
                .overlay(
                    RoundedRectangle(cornerRadius: size.cornerRadius, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white,
                                    Color(white: 0.70),
                                    Color.white,
                                    Color(white: 0.65)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: size == .large ? 1.5 : 1.0
                        )
                )

            VStack(spacing: size == .large ? 8 : (size == .medium ? 5 : 3)) {
                ZStack {
                    RoundedRectangle(cornerRadius: size.screenCornerRadius, style: .continuous)
                        .fill(Color(white: 0.08))
                        .frame(width: size.screenWidth, height: size.screenHeight)

                    RoundedRectangle(cornerRadius: max(1, size.screenCornerRadius - 1), style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 1.0, green: 0.18, blue: 0.33), // Apple Music Coral
                                    Color(red: 0.45, green: 0.20, blue: 0.85), // Violet
                                    Color(red: 0.0, green: 0.55, blue: 1.0)   // Cyan-Blue
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: size.screenWidth - (size == .large ? 4 : 2),
                               height: size.screenHeight - (size == .large ? 4 : 2))
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: size == .large ? 8 : (size == .medium ? 6 : 4)))
                                .foregroundColor(.white.opacity(0.95))
                        )
                }
                .padding(.top, size == .large ? 7 : (size == .medium ? 5 : 3))

                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color(white: 0.94),
                                    Color(white: 0.88),
                                    Color(white: 0.80)
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: size.wheelRadius
                            )
                        )
                        .frame(width: size.wheelRadius * 2, height: size.wheelRadius * 2)
                        .overlay(
                            Circle()
                                .stroke(Color(white: 0.72), lineWidth: 0.5)
                        )

                    if size.fontSize > 0 {
                        VStack {
                            Text("MENU")
                                .font(.system(size: size.fontSize, weight: .bold))
                                .foregroundColor(Color(white: 0.35))
                                .padding(.top, 1.5)
                            Spacer()
                            Image(systemName: "playpause.fill")
                                .font(.system(size: size.fontSize - 1.5))
                                .foregroundColor(Color(white: 0.35))
                                .padding(.bottom, 1.5)
                        }
                        .frame(height: size.wheelRadius * 2)

                        HStack {
                            Image(systemName: "backward.fill")
                                .font(.system(size: size.fontSize - 1.5))
                                .foregroundColor(Color(white: 0.35))
                                .padding(.leading, 1.5)
                            Spacer()
                            Image(systemName: "forward.fill")
                                .font(.system(size: size.fontSize - 1.5))
                                .foregroundColor(Color(white: 0.35))
                                .padding(.trailing, 1.5)
                        }
                        .frame(width: size.wheelRadius * 2)
                    }

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    Color.white,
                                    Color(white: 0.92),
                                    Color(white: 0.84)
                                ],
                                center: .center,
                                startRadius: 0,
                                endRadius: size.centerBtnRadius
                            )
                        )
                        .frame(width: size.centerBtnRadius * 2, height: size.centerBtnRadius * 2)
                        .overlay(
                            Circle()
                                .stroke(Color(white: 0.75), lineWidth: 0.5)
                        )
                }

                Spacer(minLength: 0)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}
