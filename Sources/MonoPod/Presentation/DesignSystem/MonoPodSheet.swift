import SwiftUI

public struct MonoPodIconTile: View {
    let systemImage: String
    let tint: Color
    let size: CGFloat

    public init(systemImage: String, tint: Color = MonoPodTheme.accentColor, size: CGFloat = MonoPodTheme.rowIconSize) {
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: size * 0.25, style: .continuous)
            .fill(tint.gradient)
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: systemImage)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .accessibilityHidden(true)
    }
}

public struct MonoPodSheet<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String?
    let systemImage: String
    let tint: Color
    let size: MonoPodTheme.SheetSize
    let height: CGFloat?
    let scrolls: Bool
    let content: Content
    let footer: Footer

    public init(
        title: String,
        subtitle: String? = nil,
        systemImage: String,
        tint: Color = MonoPodTheme.accentColor,
        size: MonoPodTheme.SheetSize = .regular,
        height: CGFloat? = nil,
        scrolls: Bool = false,
        @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Footer
    ) {
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
        self.size = size
        self.height = height
        self.scrolls = scrolls
        self.content = content()
        self.footer = footer()
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            body(content)
            Divider()
            HStack(spacing: 8) {
                footer
            }
            .padding(.horizontal, MonoPodTheme.sheetPadding)
            .padding(.vertical, 14)
        }
        .frame(width: size.width, height: height)
        .fixedSize(horizontal: false, vertical: !scrolls && height == nil)
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.modalRadius, style: .continuous))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            MonoPodIconTile(systemImage: systemImage, tint: tint, size: MonoPodTheme.sheetIconSize)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, MonoPodTheme.sheetPadding)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private func body(_ content: Content) -> some View {
        if scrolls {
            ScrollView {
                content
                    .padding(MonoPodTheme.sheetPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)
        } else {
            content
                .padding(MonoPodTheme.sheetPadding)
                .frame(maxWidth: .infinity, maxHeight: height == nil ? nil : .infinity, alignment: .topLeading)
        }
    }
}

public struct MonoPodSection<Content: View>: View {
    let title: String?
    let footnote: String?
    let content: Content

    public init(_ title: String? = nil, footnote: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footnote = footnote
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }

            VStack(spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                    .fill(.quinary)
            )
            .overlay(
                RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                    .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
            )

            if let footnote {
                Text(footnote)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

public struct MonoPodRow<Trailing: View>: View {
    let systemImage: String?
    let tint: Color
    let title: String
    let subtitle: String?
    let trailing: Trailing

    public init(
        systemImage: String? = nil,
        tint: Color = MonoPodTheme.accentColor,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.systemImage = systemImage
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: 10) {
            if let systemImage {
                MonoPodIconTile(systemImage: systemImage, tint: tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            trailing
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
    }
}

public extension MonoPodRow where Trailing == EmptyView {
    init(systemImage: String? = nil, tint: Color = MonoPodTheme.accentColor, title: String, subtitle: String? = nil) {
        self.init(systemImage: systemImage, tint: tint, title: title, subtitle: subtitle) { EmptyView() }
    }
}

public struct MonoPodRowDivider: View {
    let inset: CGFloat

    public init(inset: CGFloat = 12) {
        self.inset = inset
    }

    public var body: some View {
        Divider().padding(.leading, inset)
    }
}

public struct MonoPodFieldLabel: View {
    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
    }
}

public struct MonoPodEmptyState<Actions: View>: View {
    let systemImage: String
    let title: String
    let message: String?
    let actions: Actions

    public init(systemImage: String, title: String, message: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.systemImage = systemImage
        self.title = title
        self.message = message
        self.actions = actions()
    }

    public var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 40, weight: .regular))
                .foregroundStyle(.tertiary)
                .padding(.bottom, 4)

            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)

            if let message, !message.isEmpty {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                    .fixedSize(horizontal: false, vertical: true)
            }

            actions
                .padding(.top, 6)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

public extension MonoPodEmptyState where Actions == EmptyView {
    init(systemImage: String, title: String, message: String? = nil) {
        self.init(systemImage: systemImage, title: title, message: message) { EmptyView() }
    }
}
