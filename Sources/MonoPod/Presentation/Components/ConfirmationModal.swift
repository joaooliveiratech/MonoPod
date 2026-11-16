import SwiftUI

public struct ConfirmationModal<Content: View>: View {
    public let title: String
    public let message: String
    public let cancelTitle: String
    public let confirmTitle: String
    public let isDestructive: Bool
    public let onConfirm: () -> Void
    public let onCancel: () -> Void
    @ViewBuilder public var details: () -> Content

    public init(
        title: String,
        message: String,
        confirmTitle: String? = nil,
        cancelTitle: String? = nil,
        isDestructive: Bool = false,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        @ViewBuilder details: @escaping () -> Content = { EmptyView() }
    ) {
        self.title = title
        self.message = message
        self.confirmTitle = confirmTitle ?? LocalizationManager.shared.tr(.confirm)
        self.cancelTitle = cancelTitle ?? LocalizationManager.shared.tr(.cancel)
        self.isDestructive = isDestructive
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        self.details = details
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: MonoPodTheme.sheetSpacing) {
            HStack(alignment: .top, spacing: 14) {
                MonoPodIconTile(
                    systemImage: isDestructive ? "exclamationmark.triangle.fill" : "questionmark",
                    tint: isDestructive ? Color(nsColor: .systemRed) : MonoPodTheme.accentColor,
                    size: MonoPodTheme.sheetIconSize
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(size: 15, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(message)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            details()

            HStack(spacing: 8) {
                Spacer()

                Button(cancelTitle, action: onCancel)
                    .buttonStyle(LiquidGlassButton())
                    .keyboardShortcut(.cancelAction)

                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(LiquidGlassButton(isProminent: true, isDestructive: isDestructive))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(MonoPodTheme.sheetPadding)
        .frame(width: MonoPodTheme.SheetSize.compact.width)
    }
}
