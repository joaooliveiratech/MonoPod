import SwiftUI

public struct DeviceStorageBar: View {
    public let device: iPodDevice

    public init(device: iPodDevice) {
        self.device = device
    }

    @ObservedObject private var loc = LocalizationManager.shared

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.08))

                    let usedWidth = max(0, geo.size.width * CGFloat(min(1.0, max(0.0, device.usagePercentage))))
                    Capsule(style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [MonoPodTheme.diskAudioColor, MonoPodTheme.diskAudioColor.opacity(0.85)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: usedWidth)
                        .overlay(
                            Capsule(style: .continuous)
                                .stroke(Color.white.opacity(0.2), lineWidth: 0.5)
                        )
                }
            }
            .frame(height: 7)

            HStack(alignment: .center, spacing: 6) {
                Text(loc.tr(.storage))
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)

                Text("•")
                    .foregroundColor(.secondary.opacity(0.6))
                    .font(.system(size: 10))

                HStack(spacing: 4) {
                    Circle()
                        .fill(MonoPodTheme.diskAudioColor)
                        .frame(width: 6, height: 6)
                    Text(device.formattedUsedSpace)
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(.secondary)
                }

                Spacer()

                HStack(spacing: 4) {
                    Circle()
                        .fill(Color.secondary.opacity(0.25))
                        .frame(width: 6, height: 6)
                    Text("\(device.formattedFreeSpace) \(loc.language == .portuguese ? "livres" : "free")")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

}
