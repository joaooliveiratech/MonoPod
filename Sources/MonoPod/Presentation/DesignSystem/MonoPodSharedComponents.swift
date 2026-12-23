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
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .transition(.opacity)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay(
                        Image(systemName: fallbackSymbol)
                            .font(.system(size: min(size.width, size.height) * 0.38, weight: .medium))
                            .foregroundStyle(tint.opacity(0.65))
                    )
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
        .animation(MonoPodTheme.Motion.quick, value: image != nil)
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
                    .font(.system(size: 8.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
            Capsule(style: .continuous)
                .fill(tint.opacity(0.14))
        )
    }
}

/// Unified sortable column header shared across SongListView and AlbumsView.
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
                        .font(.system(size: 8.5, weight: .bold))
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

/// Groups sibling Liquid Glass toolbar controls in a native macOS 27 GlassEffectContainer.
public struct MonoPodGlassToolbarGroup<Content: View>: View {
    let spacing: CGFloat
    let content: Content

    public init(spacing: CGFloat = 6, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        GlassEffectContainer(spacing: spacing) {
            HStack(spacing: spacing) {
                content
            }
        }
    }
}
