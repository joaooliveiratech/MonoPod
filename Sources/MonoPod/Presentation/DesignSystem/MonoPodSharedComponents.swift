import SwiftUI
import AppKit

/// Unified artwork thumbnail with consistent corner radius, subtle border, smooth fade-in, and fallback icon.
public struct MonoPodArtworkThumbnail: View {
    let image: NSImage?
    let fallbackSymbol: String
    let size: CGSize
    let cornerRadius: CGFloat
    let tint: Color

    public init(
        image: NSImage?,
        fallbackSymbol: String = "music.note",
        size: CGFloat = 40,
        cornerRadius: CGFloat = MonoPodTheme.controlRadius,
        tint: Color = .secondary
    ) {
        self.image = image
        self.fallbackSymbol = fallbackSymbol
        self.size = CGSize(width: size, height: size)
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    public init(
        image: NSImage?,
        fallbackSymbol: String = "music.note",
        size: CGSize,
        cornerRadius: CGFloat = MonoPodTheme.controlRadius,
        tint: Color = .secondary
    ) {
        self.image = image
        self.fallbackSymbol = fallbackSymbol
        self.size = size
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    public var body: some View {
        LibraryArtwork(image: image, symbol: fallbackSymbol, cornerRadius: cornerRadius)
            .frame(width: size.width, height: size.height)
    }
}

/// Unified pill badge for audio formats (ALAC, MP3, FLAC), playlist types (SMART, VIDEO), and status tags.
public struct MonoPodBadge: View {
    let text: String
    let systemImage: String?
    let tint: Color

    public init(_ text: String, systemImage: String? = nil, tint: Color = .secondary) {
        self.text = text
        self.systemImage = systemImage
        self.tint = tint
    }

    public var body: some View {
        HStack(spacing: 3) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 9, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
        }
        .lineLimit(1)
        .fixedSize()
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
    }
}

/// Unified sortable column header shared across the track tables.
public struct MonoPodSortableColumnHeader: View {
    let title: String
    let isActive: Bool
    let isAscending: Bool
    let alignment: Alignment
    let action: () -> Void

    public init(
        _ title: String,
        isActive: Bool,
        isAscending: Bool,
        alignment: Alignment = .leading,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.isActive = isActive
        self.isAscending = isAscending
        self.alignment = alignment
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if alignment == .trailing { Spacer(minLength: 0) }
                Text(title)
                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                if isActive {
                    Image(systemName: isAscending ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MonoPodTheme.accentColor)
                }
                if alignment == .leading { Spacer(minLength: 0) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(MonoPodTheme.Motion.quick, value: isActive)
        .animation(MonoPodTheme.Motion.quick, value: isAscending)
    }
}
