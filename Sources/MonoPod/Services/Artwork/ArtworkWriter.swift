import Foundation

public enum ArtworkWriterError: LocalizedError, Sendable {
    case fileNotFound(URL)
    case unsupportedFormat(String)
    case corruptedTag(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            return "Audio file not found: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            return "Unsupported audio format for artwork: .\(ext)"
        case .corruptedTag(let msg):
            return "Corrupted tag: \(msg)"
        case .writeFailed(let msg):
            return "Failed to write artwork: \(msg)"
        }
    }
}

public enum ArtworkWriter: Sendable {
    private static let mp4Extensions: Set<String> = ["m4a", "alac", "aac", "mp4", "m4v", "mov", "m4b"]

    public static func writeArtwork(_ imageData: Data?, to fileURL: URL) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw ArtworkWriterError.fileNotFound(fileURL)
        }

        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            try writeID3Artwork(imageData, to: fileURL)
        } else if mp4Extensions.contains(ext) {
            try writeMP4Artwork(imageData, to: fileURL)
        } else {
            throw ArtworkWriterError.unsupportedFormat(ext)
        }
    }

    public static func writeID3Artwork(_ imageData: Data?, to fileURL: URL) throws {
        let newFrame: Data
        if let imageData, !imageData.isEmpty {
            newFrame = try AudioTagUtils.id3PictureFrame(imageData: imageData)
        } else {
            newFrame = Data()
        }

        try AudioTagUtils.rewriteID3Tag(
            at: fileURL,
            discardingUnsupportedTag: false,
            removingFrames: { $0 == "APIC" },
            appending: newFrame,
            padding: 2048,
            omitTagWhenEmpty: true
        )
    }

    public static func writeMP4Artwork(_ imageData: Data?, to fileURL: URL) throws {
        try AudioTagUtils.rewriteMP4ItemList(at: fileURL) { ilstPayload in
            var updated = AudioTagUtils.removeChildAtom(from: ilstPayload, fourCC: "covr")
            if let imageData, !imageData.isEmpty {
                let isPNG = imageData.count >= 8 &&
                    imageData[0] == 0x89 && imageData[1] == 0x50 &&
                    imageData[2] == 0x4E && imageData[3] == 0x47
                let dataType: UInt32 = isPNG ? 14 : 13
                var dataPayload = Data()
                var typeBE = dataType.bigEndian
                withUnsafeBytes(of: &typeBE) { dataPayload.append(contentsOf: $0) }
                dataPayload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
                dataPayload.append(imageData)

                let dataAtom = AudioTagUtils.buildAtom(fourCC: "data", payload: dataPayload)
                let covrAtom = AudioTagUtils.buildAtom(fourCC: "covr", payload: dataAtom)
                updated.append(covrAtom)
            }
            ilstPayload = updated
        }
    }
}
