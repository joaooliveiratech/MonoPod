import Foundation
import AppKit

public enum ArtworkWriterError: LocalizedError, Sendable {
    case fileNotFound(URL)
    case unsupportedFormat(String)
    case corruptedTag(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileNotFound(let url):
            return "Arquivo de áudio não encontrado: \(url.lastPathComponent)"
        case .unsupportedFormat(let ext):
            return "Formato de áudio não suportado para capa: .\(ext)"
        case .corruptedTag(let msg):
            return "Tag corrompida: \(msg)"
        case .writeFailed(let msg):
            return "Falha ao gravar capa: \(msg)"
        }
    }
}

public enum ArtworkWriter: Sendable {

    /// Embeds or removes album artwork in an audio file on disk (.mp3, .m4a, .m4b, .alac, .aac)
    public static func writeArtwork(_ imageData: Data?, to fileURL: URL) throws {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            throw ArtworkWriterError.fileNotFound(fileURL)
        }

        let ext = fileURL.pathExtension.lowercased()
        if ext == "mp3" {
            try writeID3Artwork(imageData, to: fileURL)
        } else if ext == "m4a" || ext == "alac" || ext == "aac" || ext == "mp4" || ext == "m4v" || ext == "mov" || ext == "m4b" {
            try writeMP4Artwork(imageData, to: fileURL)
        } else {
            throw ArtworkWriterError.unsupportedFormat(ext)
        }
    }

    // MARK: - MP3 / ID3v2.3 APIC Writing

    public static func writeID3Artwork(_ imageData: Data?, to fileURL: URL) throws {
        let fileData = try Data(contentsOf: fileURL)

        var existingTagSize = 0
        var retainedFramesData = Data()

        let hasID3 = fileData.count >= 10 &&
            fileData[0] == 0x49 && fileData[1] == 0x44 && fileData[2] == 0x33

        if hasID3 {
            let majorVersion = fileData[3]
            let rawTagSize = AudioTagUtils.synchsafeToInt(fileData[6], fileData[7], fileData[8], fileData[9])
            existingTagSize = 10 + Int(rawTagSize)
            guard existingTagSize <= fileData.count else {
                throw ArtworkWriterError.corruptedTag("Tamanho da tag ID3 excede arquivo.")
            }

            var offset = 10
            while offset + 10 <= existingTagSize {
                if fileData[offset] == 0 { break } // Padding area
                let frameID = String(decoding: fileData[offset..<(offset + 4)], as: UTF8.self)

                let rawSize: UInt32
                if majorVersion == 4 {
                    rawSize = AudioTagUtils.synchsafeToInt(fileData[offset + 4], fileData[offset + 5], fileData[offset + 6], fileData[offset + 7])
                } else {
                    rawSize = fileData.withUnsafeBytes { ptr in
                        ptr.loadUnaligned(fromByteOffset: offset + 4, as: UInt32.self).bigEndian
                    }
                }
                let frameSize = Int(rawSize)
                let fullFrameSize = 10 + frameSize

                guard offset + fullFrameSize <= existingTagSize else { break }

                // Retain all frames EXCEPT APIC
                if frameID != "APIC" {
                    retainedFramesData.append(fileData[offset..<(offset + fullFrameSize)])
                }

                offset += fullFrameSize
            }
        }

        // Build new APIC frame if image data provided
        if let imageData, !imageData.isEmpty {
            let isPNG = imageData.count >= 8 &&
                imageData[0] == 0x89 && imageData[1] == 0x50 && imageData[2] == 0x4E && imageData[3] == 0x47
            let mimeType = isPNG ? "image/png" : "image/jpeg"

            var apicPayload = Data()
            apicPayload.append(0x00) // Encoding = ISO-8859-1
            apicPayload.append(contentsOf: mimeType.utf8)
            apicPayload.append(0x00) // Null terminator
            apicPayload.append(0x03) // Picture type = Cover (front)
            apicPayload.append(0x00) // Empty description null terminator
            apicPayload.append(imageData)

            var apicFrame = Data()
            apicFrame.append(contentsOf: "APIC".utf8)
            let frameSize = UInt32(apicPayload.count).bigEndian
            withUnsafeBytes(of: frameSize) { apicFrame.append(contentsOf: $0) }
            apicFrame.append(contentsOf: [0x00, 0x00]) // Flags
            apicFrame.append(apicPayload)

            retainedFramesData.append(apicFrame)
        }

        let paddingSize = retainedFramesData.isEmpty ? 0 : 2048
        let totalPayloadSize = retainedFramesData.count + paddingSize

        var newTagHeader = Data()
        newTagHeader.append(contentsOf: [0x49, 0x44, 0x33]) // "ID3"
        newTagHeader.append(contentsOf: [0x03, 0x00])       // ID3v2.3
        newTagHeader.append(0x00)                           // Flags
        newTagHeader.append(AudioTagUtils.intToSynchsafe(UInt32(totalPayloadSize)))

        var newFile = Data()
        if !retainedFramesData.isEmpty {
            newFile.reserveCapacity(10 + totalPayloadSize + (fileData.count - existingTagSize))
            newFile.append(newTagHeader)
            newFile.append(retainedFramesData)
            newFile.append(Data(count: paddingSize))
        }

        let audioStart = existingTagSize
        if audioStart < fileData.count {
            newFile.append(fileData.subdata(in: audioStart..<fileData.count))
        }

        try newFile.write(to: fileURL, options: .atomic)
    }

    // MARK: - MP4 / M4A / ALAC / AAC covr Writing

    public static func writeMP4Artwork(_ imageData: Data?, to fileURL: URL) throws {
        let fileData = try Data(contentsOf: fileURL)

        guard let moovInfo = AudioTagUtils.findTopLevelAtom(data: fileData, fourCC: "moov") else {
            throw ArtworkWriterError.corruptedTag("Átomo 'moov' não encontrado no arquivo MP4.")
        }

        let moovRange = moovInfo.range
        let moovData = fileData.subdata(in: moovRange)

        let newMoovData = try buildModifiedMoovWithArtwork(moovData: moovData, imageData: imageData)
        let delta = newMoovData.count - moovData.count

        var adjustedMoov = newMoovData
        if delta != 0 {
            AudioTagUtils.adjustChunkOffsets(in: &adjustedMoov, delta: delta)
        }

        var newFileData = Data()
        newFileData.reserveCapacity(fileData.count + delta)
        newFileData.append(fileData.subdata(in: 0..<moovRange.lowerBound))
        newFileData.append(adjustedMoov)
        newFileData.append(fileData.subdata(in: moovRange.upperBound..<fileData.count))

        try newFileData.write(to: fileURL, options: .atomic)
    }

    private static func buildModifiedMoovWithArtwork(moovData: Data, imageData: Data?) throws -> Data {
        guard moovData.count >= 8 else {
            throw ArtworkWriterError.corruptedTag("Átomo 'moov' inválido.")
        }

        let moovPayload = moovData.subdata(in: 8..<moovData.count)
        let udtaRange = AudioTagUtils.findChildAtomRange(data: moovPayload, fourCC: "udta")

        var udtaPayload: Data
        if let r = udtaRange {
            udtaPayload = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            udtaPayload = Data()
        }

        let metaRange = AudioTagUtils.findChildAtomRange(data: udtaPayload, fourCC: "meta")
        var metaPayload: Data
        if let r = metaRange {
            let start = r.lowerBound + 12
            metaPayload = udtaPayload.subdata(in: min(start, r.upperBound)..<r.upperBound)
        } else {
            metaPayload = Data()
        }

        let ilstRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "ilst")
        var ilstPayload: Data
        if let r = ilstRange {
            ilstPayload = metaPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
        } else {
            ilstPayload = Data()
        }

        // Remove existing covr atom
        AudioTagUtils.removeAtom(data: &ilstPayload, fourCC: "covr")

        // Add new covr atom if artwork non-empty
        if let imageData, !imageData.isEmpty {
            let isPNG = imageData.count >= 8 &&
                imageData[0] == 0x89 && imageData[1] == 0x50 && imageData[2] == 0x4E && imageData[3] == 0x47
            let typeFlag: UInt32 = isPNG ? 14 : 13 // 13 = JPEG, 14 = PNG

            let dataAtomSize = UInt32(16 + imageData.count)
            var dataAtom = Data()
            withUnsafeBytes(of: dataAtomSize.bigEndian) { dataAtom.append(contentsOf: $0) }
            dataAtom.append(contentsOf: "data".utf8)
            withUnsafeBytes(of: typeFlag.bigEndian) { dataAtom.append(contentsOf: $0) }
            dataAtom.append(contentsOf: [0x00, 0x00, 0x00, 0x00]) // locale = 0
            dataAtom.append(imageData)

            let covrAtomSize = UInt32(8 + dataAtom.count)
            var covrAtom = Data()
            withUnsafeBytes(of: covrAtomSize.bigEndian) { covrAtom.append(contentsOf: $0) }
            covrAtom.append(contentsOf: "covr".utf8)
            covrAtom.append(dataAtom)

            ilstPayload.append(covrAtom)
        }

        let newIlstAtom = AudioTagUtils.buildAtom(fourCC: "ilst", payload: ilstPayload)

        let defaultHdlrData = Data([
            0x00, 0x00, 0x00, 0x21, // 33 bytes length
            0x68, 0x64, 0x6C, 0x72, // 'hdlr'
            0x00, 0x00, 0x00, 0x00, // version + flags
            0x00, 0x00, 0x00, 0x00, // pre-defined
            0x6D, 0x64, 0x69, 0x72, // 'mdir'
            0x61, 0x70, 0x70, 0x6C, // 'appl'
            0x00, 0x00, 0x00, 0x00, // component flags
            0x00, 0x00, 0x00, 0x00, // component flags mask
            0x00                    // component name
        ])

        var newMetaPayload = Data([0x00, 0x00, 0x00, 0x00])
        if let hdlrRange = AudioTagUtils.findChildAtomRange(data: metaPayload, fourCC: "hdlr") {
            newMetaPayload.append(metaPayload.subdata(in: hdlrRange))
        } else {
            newMetaPayload.append(defaultHdlrData)
        }
        newMetaPayload.append(newIlstAtom)
        let newMetaAtom = AudioTagUtils.buildAtom(fourCC: "meta", payload: newMetaPayload)

        var newUdtaPayload = Data()
        if let r = udtaRange {
            var existingUdta = moovPayload.subdata(in: (r.lowerBound + 8)..<r.upperBound)
            AudioTagUtils.removeAtom(data: &existingUdta, fourCC: "meta")
            newUdtaPayload.append(existingUdta)
        }
        newUdtaPayload.append(newMetaAtom)
        let newUdtaAtom = AudioTagUtils.buildAtom(fourCC: "udta", payload: newUdtaPayload)

        var newMoovPayload = moovPayload
        if let r = udtaRange {
            newMoovPayload.replaceSubrange(r, with: newUdtaAtom)
        } else {
            newMoovPayload.append(newUdtaAtom)
        }

        return AudioTagUtils.buildAtom(fourCC: "moov", payload: newMoovPayload)
    }
}
