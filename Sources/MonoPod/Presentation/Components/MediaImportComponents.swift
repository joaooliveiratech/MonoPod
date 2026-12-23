import SwiftUI
import UniformTypeIdentifiers

@MainActor
enum ImportFileCollector {
    static let audioExtensions: Set<String> = ["mp3", "m4a", "m4b", "aac", "wav", "aiff", "alac", "flac", "ogg", "oga", "opus", "wma", "cue"]
    static let videoExtensions: Set<String> = ["mp4", "m4v", "mov", "mkv", "avi", "wmv", "flv", "webm", "mpg", "mpeg", "ts"]
    nonisolated static let maxPosterBytes = 20 * 1024 * 1024

    static func contentTypes(for extensions: Set<String>) -> [UTType] {
        extensions.sorted().compactMap { UTType(filenameExtension: $0) }
    }

    static func fileURLs(from providers: [NSItemProvider]) async -> [URL] {
        var urls: [URL] = []
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            if let url = await loadURL(from: provider), url.isFileURL {
                urls.append(url.standardizedFileURL)
            }
        }
        return urls
    }

    static func webURL(from providers: [NSItemProvider]) async -> URL? {
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            if let url = await loadURL(from: provider), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" {
                return url
            }
        }
        return nil
    }

    static func collect(_ urls: [URL], allowedExtensions: Set<String>) async -> [URL] {
        await Task.detached(priority: .userInitiated) {
            expand(urls, allowedExtensions: allowedExtensions)
        }.value
    }

    static func readImageData(at url: URL) async -> Data? {
        await Task.detached(priority: .userInitiated) {
            guard url.isFileURL,
                  let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize,
                  size > 0, size <= maxPosterBytes else {
                return nil
            }
            return try? Data(contentsOf: url, options: .mappedIfSafe)
        }.value
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                continuation.resume(returning: url)
            }
        }
    }

    private nonisolated static func expand(_ urls: [URL], allowedExtensions: Set<String>) -> [URL] {
        let fileManager = FileManager.default
        var collected: [URL] = []
        var seen = Set<URL>()

        func appendIfAllowed(_ url: URL) {
            guard allowedExtensions.contains(url.pathExtension.lowercased()) else { return }
            let standardized = url.standardizedFileURL
            if seen.insert(standardized).inserted {
                collected.append(standardized)
            }
        }

        for url in urls where url.isFileURL {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: url.path, isDirectory: &isDirectory) else { continue }
            guard isDirectory.boolValue else {
                appendIfAllowed(url)
                continue
            }
            guard let enumerator = fileManager.enumerator(
                at: url,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }
            while let fileURL = enumerator.nextObject() as? URL {
                if (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                    appendIfAllowed(fileURL)
                }
            }
        }

        let sorted = collected.sorted {
            $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
        }

        // If a .cue sheet is present, exclude the single-file album it references so it isn't imported twice
        let cueFiles = sorted.filter { $0.pathExtension.lowercased() == "cue" }
        guard !cueFiles.isEmpty else { return sorted }

        var referencedAudioFiles = Set<URL>()
        for cueURL in cueFiles {
            if let doc = CueSheetParser.parseFile(at: cueURL),
               let refURL = CueSheetParser.resolveAudioFile(for: cueURL, document: doc) {
                referencedAudioFiles.insert(refURL.standardizedFileURL)
            }
        }
        return sorted.filter { !referencedAudioFiles.contains($0.standardizedFileURL) }
    }
}

struct ImportDropZone: View {
    let systemImage: String
    let title: String
    let message: String
    let buttonTitle: String
    var isCompact: Bool = false
    let acceptedTypes: [UTType]
    let onChoose: () -> Void
    let onDrop: ([NSItemProvider]) -> Void

    @State private var isTargeted = false

    var body: some View {
        Group {
            if isCompact {
                compactLayout
            } else {
                regularLayout
            }
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .fill(isTargeted ? AnyShapeStyle(MonoPodTheme.accentColor.opacity(0.08)) : AnyShapeStyle(.quinary))
        )
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous)
                .strokeBorder(
                    isTargeted ? MonoPodTheme.accentColor : MonoPodTheme.prominentBorder,
                    style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [6, 4])
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: MonoPodTheme.cardRadius, style: .continuous))
        .onDrop(of: acceptedTypes, isTargeted: $isTargeted) { providers in
            onDrop(providers)
            return true
        }
        .animation(.easeOut(duration: 0.15), value: isTargeted)
    }

    private var symbol: some View {
        Image(systemName: systemImage)
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(isTargeted ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.secondary))
            .accessibilityHidden(true)
    }

    private var regularLayout: some View {
        VStack(spacing: 8) {
            symbol
                .font(.system(size: 32, weight: .regular))
                .padding(.bottom, 4)

            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)

            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button(buttonTitle, action: onChoose)
                .buttonStyle(LiquidGlassButton())
                .padding(.top, 4)
        }
        .padding(24)
        .frame(minHeight: 176)
    }

    private var compactLayout: some View {
        HStack(spacing: 12) {
            symbol
                .font(.system(size: 20, weight: .regular))
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(buttonTitle, action: onChoose)
                .buttonStyle(LiquidGlassButton())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct ImportFileRow<Leading: View, Trailing: View>: View {
    static var height: CGFloat { 36 }

    let fileName: String
    let removeLabel: String
    let onRemove: (() -> Void)?
    let leading: Leading
    let trailing: Trailing

    init(
        fileName: String,
        removeLabel: String,
        onRemove: (() -> Void)? = nil,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.fileName = fileName
        self.removeLabel = removeLabel
        self.onRemove = onRemove
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            leading
                .frame(minWidth: 20, alignment: .leading)

            Text(fileName)
                .font(.system(size: 13))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 8)

            trailing

            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "minus.circle.fill")
                        .font(.system(size: 13))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(removeLabel)
                .accessibilityLabel(removeLabel)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: Self.height)
    }
}

struct ImportFileListSection<Rows: View>: View {
    let title: String
    let clearTitle: String
    let itemCount: Int
    let maxListHeight: CGFloat?
    let onClear: () -> Void
    let rows: Rows

    init(
        title: String,
        clearTitle: String,
        itemCount: Int,
        maxListHeight: CGFloat? = nil,
        onClear: @escaping () -> Void,
        @ViewBuilder rows: () -> Rows
    ) {
        self.title = title
        self.clearTitle = clearTitle
        self.itemCount = itemCount
        self.maxListHeight = maxListHeight
        self.onClear = onClear
        self.rows = rows()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(clearTitle, action: onClear)
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(MonoPodTheme.accentColor)
            }
            .padding(.horizontal, 4)

            list
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                        .fill(.quinary)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous)
                        .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
                )
                .clipShape(RoundedRectangle(cornerRadius: MonoPodTheme.groupRadius, style: .continuous))
        }
    }

    @ViewBuilder
    private var list: some View {
        if let maxListHeight {
            ScrollView {
                LazyVStack(spacing: 0) {
                    rows
                }
            }
            .frame(height: min(CGFloat(itemCount) * (ImportFileRow<EmptyView, EmptyView>.height + 1), maxListHeight))
        } else {
            VStack(spacing: 0) {
                rows
            }
        }
    }
}

struct SheetProgressStatus: View {
    let title: String
    let detail: String?
    let progress: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if let progress {
                    Text(min(max(progress, 0), 1), format: .percent.precision(.fractionLength(0)))
                        .font(.system(size: 12))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }

            if let progress {
                ProgressView(value: min(max(progress, 0), 1))
                    .progressViewStyle(.linear)
                    .tint(MonoPodTheme.accentColor)
            } else {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(MonoPodTheme.accentColor)
            }

            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SheetSearchField: View {
    let prompt: String
    let clearLabel: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .help(clearLabel)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(
            RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                .fill(.quinary)
        )
        .overlay(
            RoundedRectangle(cornerRadius: MonoPodTheme.controlRadius, style: .continuous)
                .strokeBorder(MonoPodTheme.subtleBorder, lineWidth: 0.5)
        )
    }
}

struct SheetChecklistRow: View {
    let isSelected: Bool
    let title: String
    let subtitle: String
    let trailing: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15))
                    .foregroundStyle(isSelected ? AnyShapeStyle(MonoPodTheme.accentColor) : AnyShapeStyle(.tertiary))

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                Text(trailing)
                    .font(.system(size: 11))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(isSelected ? MonoPodTheme.accentColor.opacity(0.08) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SheetInlineMessage: View {
    enum Kind {
        case error
        case success
        case info
    }

    let kind: Kind
    let text: String

    private var systemImage: String {
        switch kind {
        case .error: return "exclamationmark.triangle.fill"
        case .success: return "checkmark.circle.fill"
        case .info: return "info.circle.fill"
        }
    }

    private var tint: Color {
        switch kind {
        case .error: return Color(nsColor: .systemRed)
        case .success: return Color(nsColor: .systemGreen)
        case .info: return Color(nsColor: .secondaryLabelColor)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11))
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(kind == .error ? tint : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FormatBadge: View {
    let text: String
    var tint: Color? = nil

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(tint.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: MonoPodTheme.badgeRadius, style: .continuous)
                    .fill(tint.map { $0.opacity(0.12) } ?? Color.primary.opacity(0.06))
            )
    }
}

struct RemoteArtworkThumbnail: View {
    let url: URL?
    let size: CGFloat
    let placeholderSymbol: String

    private var cornerRadius: CGFloat {
        size >= 96 ? MonoPodTheme.cardRadius : MonoPodTheme.smallRadius
    }

    private var webURL: URL? {
        guard let url, let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        return url
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(.quaternary)

            if let webURL {
                AsyncImage(url: webURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .scaledToFill()
                    } else {
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }

    private var placeholder: some View {
        Image(systemName: placeholderSymbol)
            .font(.system(size: size * 0.38))
            .foregroundStyle(.tertiary)
    }
}
