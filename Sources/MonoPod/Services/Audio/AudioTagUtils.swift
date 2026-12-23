import Darwin
import Foundation

public enum AudioTagUtils {
    static let id3HeaderSize = 10
    static let maxSynchsafeValue = 0x0FFF_FFFF
    static let maxMoovAtomSize: UInt64 = 256 * 1024 * 1024
    private static let copyChunkSize = 1024 * 1024
    private static let chunkOffsetContainers: Set<String> = ["moov", "trak", "mdia", "minf", "stbl"]
    private static let defaultMetadataHandler = Data([
        0x00, 0x00, 0x00, 0x21,
        0x68, 0x64, 0x6C, 0x72,
        0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00,
        0x6D, 0x64, 0x69, 0x72,
        0x61, 0x70, 0x70, 0x6C,
        0x00, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00,
        0x00
    ])

    static func encodeFourCC(_ fourCC: String) -> Data {
        if let data = fourCC.data(using: .isoLatin1), data.count == 4 {
            return data
        }
        let utf = Data(fourCC.utf8)
        if utf.count >= 4 {
            return utf.prefix(4)
        }
        return utf + Data(repeating: 0x20, count: 4 - utf.count)
    }

    public static func buildAtom(fourCC: String, payload: Data) -> Data {
        var atom = Data()
        atom.reserveCapacity(8 + payload.count)
        appendUInt32BE(UInt32(8 + payload.count), to: &atom)
        atom.append(encodeFourCC(fourCC))
        atom.append(payload)
        return atom
    }

    public static func findTopLevelAtom(data: Data, fourCC: String) -> (range: Range<Int>, size: Int)? {
        guard let range = findChildAtomRange(data: data, fourCC: fourCC) else { return nil }
        return (range, range.count)
    }

    public static func findAtomRange(data: Data, range: Range<Int>, fourCC: String) -> Range<Int>? {
        findAtomRange(data: data, range: range, fourCCData: encodeFourCC(fourCC))
    }

    public static func removeChildAtom(from container: Data, fourCC: String) -> Data {
        var result = container
        while let range = findChildAtomRange(data: result, fourCC: fourCC) {
            result.removeSubrange(range)
        }
        return result
    }

    public static func findAtomRange(data: Data, range: Range<Int>, fourCCData: Data) -> Range<Int>? {
        guard let atom = atomRange(in: data, within: range, matching: fourCCData) else { return nil }
        return (atom.lowerBound + 8)..<atom.upperBound
    }

    public static func findChildAtomRange(data: Data, fourCC: String) -> Range<Int>? {
        atomRange(in: data, within: 0..<data.count, matching: encodeFourCC(fourCC))
    }

    public static func removeAtom(data: inout Data, fourCC: String) {
        removeAtom(data: &data, fourCCData: encodeFourCC(fourCC))
    }

    public static func removeAtom(data: inout Data, fourCCData: Data) {
        var cursor = 0
        while cursor + 8 <= data.count {
            let size = Int(readUInt32BE(data, at: cursor))
            guard size >= 8, cursor + size <= data.count else { break }
            if data[(cursor + 4)..<(cursor + 8)].elementsEqual(fourCCData) {
                data.removeSubrange(cursor..<(cursor + size))
                continue
            }
            cursor += size
        }
    }

    @discardableResult
    public static func adjustChunkOffsets(in moovData: inout Data, delta: Int, affectingOffsetsFrom threshold: Int = 0) -> Bool {
        guard delta != 0 else { return true }
        return adjustChunkOffsets(in: &moovData, within: 0..<moovData.count, delta: Int64(delta), threshold: Int64(threshold))
    }

    public static func synchsafeToInt(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) -> UInt32 {
        (UInt32(b0 & 0x7F) << 21) |
            (UInt32(b1 & 0x7F) << 14) |
            (UInt32(b2 & 0x7F) << 7) |
            UInt32(b3 & 0x7F)
    }

    public static func intToSynchsafe(_ value: UInt32) -> Data {
        Data([
            UInt8((value >> 21) & 0x7F),
            UInt8((value >> 14) & 0x7F),
            UInt8((value >> 7) & 0x7F),
            UInt8(value & 0x7F)
        ])
    }

    static func isPNG(_ imageData: Data) -> Bool {
        imageData.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    }

    static func isJPEG(_ imageData: Data) -> Bool {
        imageData.starts(with: [0xFF, 0xD8, 0xFF])
    }

    static func appendUInt32BE(_ value: UInt32, to data: inout Data) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    static func appendUInt16BE(_ value: UInt16, to data: inout Data) {
        withUnsafeBytes(of: value.bigEndian) { data.append(contentsOf: $0) }
    }

    static func readUInt32BE(_ data: Data, at offset: Int) -> UInt32 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian }
    }

    private static func readUInt64BE(_ data: Data, at offset: Int) -> UInt64 {
        data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self).bigEndian }
    }

    private static func atomRange(in data: Data, within range: Range<Int>, matching fourCCData: Data) -> Range<Int>? {
        var cursor = range.lowerBound
        let end = min(range.upperBound, data.count)
        while cursor + 8 <= end {
            let size = Int(readUInt32BE(data, at: cursor))
            guard size >= 8, cursor + size <= end else { break }
            if data[(cursor + 4)..<(cursor + 8)].elementsEqual(fourCCData) {
                return cursor..<(cursor + size)
            }
            cursor += size
        }
        return nil
    }

    private static func adjustChunkOffsets(in data: inout Data, within range: Range<Int>, delta: Int64, threshold: Int64) -> Bool {
        var cursor = range.lowerBound
        while cursor + 8 <= range.upperBound {
            let size = Int(readUInt32BE(data, at: cursor))
            guard size >= 8, cursor + size <= range.upperBound else { break }
            let atomEnd = cursor + size
            let fourCC = String(decoding: data[(cursor + 4)..<(cursor + 8)], as: UTF8.self)
            switch fourCC {
            case "stco":
                guard shiftChunkOffsets(in: &data, entryCountAt: cursor + 12, atomEnd: atomEnd, entryWidth: 4, delta: delta, threshold: threshold) else { return false }
            case "co64":
                guard shiftChunkOffsets(in: &data, entryCountAt: cursor + 12, atomEnd: atomEnd, entryWidth: 8, delta: delta, threshold: threshold) else { return false }
            case _ where chunkOffsetContainers.contains(fourCC):
                guard adjustChunkOffsets(in: &data, within: (cursor + 8)..<atomEnd, delta: delta, threshold: threshold) else { return false }
            default:
                break
            }
            cursor = atomEnd
        }
        return true
    }

    private static func shiftChunkOffsets(
        in data: inout Data,
        entryCountAt countOffset: Int,
        atomEnd: Int,
        entryWidth: Int,
        delta: Int64,
        threshold: Int64
    ) -> Bool {
        guard countOffset + 4 <= atomEnd else { return true }
        let declaredCount = Int(readUInt32BE(data, at: countOffset))
        let tableStart = countOffset + 4
        let entryCount = min(declaredCount, (atomEnd - tableStart) / entryWidth)
        for index in 0..<entryCount {
            let entryOffset = tableStart + index * entryWidth
            if entryWidth == 4 {
                let current = Int64(readUInt32BE(data, at: entryOffset))
                guard current >= threshold else { continue }
                let shifted = current + delta
                guard shifted >= 0, shifted <= Int64(UInt32.max) else { return false }
                data.withUnsafeMutableBytes { $0.storeBytes(of: UInt32(shifted).bigEndian, toByteOffset: entryOffset, as: UInt32.self) }
            } else {
                let raw = readUInt64BE(data, at: entryOffset)
                guard raw <= UInt64(Int64.max) else { return false }
                let current = Int64(raw)
                guard current >= threshold else { continue }
                let (shifted, overflow) = current.addingReportingOverflow(delta)
                guard !overflow, shifted >= 0 else { return false }
                data.withUnsafeMutableBytes { $0.storeBytes(of: UInt64(shifted).bigEndian, toByteOffset: entryOffset, as: UInt64.self) }
            }
        }
        return true
    }
}

extension AudioTagUtils {
    struct ID3Frame {
        let id: String
        let retainableFrame: Data?
        let payload: Data?
    }

    struct ID3Tag {
        let totalSize: Int
        let isSupportedVersion: Bool
        let frames: [ID3Frame]
    }

    static func readID3Tag(from handle: FileHandle, fileSize: UInt64) throws -> ID3Tag? {
        try handle.seek(toOffset: 0)
        guard let header = try handle.read(upToCount: id3HeaderSize),
              header.count == id3HeaderSize,
              header.starts(with: [0x49, 0x44, 0x33]) else {
            return nil
        }
        let majorVersion = header[3]
        let flags = header[5]
        guard header[6..<10].allSatisfy({ $0 < 0x80 }) else {
            throw ArtworkWriterError.corruptedTag("Invalid ID3 tag size")
        }
        let bodySize = Int(synchsafeToInt(header[6], header[7], header[8], header[9]))
        let footerSize = (majorVersion == 4 && flags & 0x10 != 0) ? id3HeaderSize : 0
        let totalSize = id3HeaderSize + bodySize + footerSize
        guard UInt64(totalSize) <= fileSize else {
            throw ArtworkWriterError.corruptedTag("ID3 tag exceeds file size")
        }
        let body = try handle.read(upToCount: bodySize) ?? Data()
        guard body.count == bodySize else {
            throw ArtworkWriterError.corruptedTag("Truncated ID3 tag")
        }
        let isSupported = majorVersion == 3 || majorVersion == 4
        let frames = isSupported ? parseID3Frames(body: body, majorVersion: majorVersion, tagFlags: flags) : []
        return ID3Tag(totalSize: totalSize, isSupportedVersion: isSupported, frames: frames)
    }

    static func rewriteID3Tag(
        at fileURL: URL,
        discardingUnsupportedTag: Bool,
        removingFrames shouldRemove: (String) -> Bool,
        appending newFrames: Data,
        padding: Int,
        omitTagWhenEmpty: Bool
    ) throws {
        let existing = try withReadHandle(fileURL) { handle, fileSize in
            try readID3Tag(from: handle, fileSize: fileSize)
        }
        if let existing, !existing.isSupportedVersion, !discardingUnsupportedTag {
            throw ArtworkWriterError.corruptedTag("Unsupported ID3 version")
        }

        var frames = Data()
        for frame in existing?.frames ?? [] where !shouldRemove(frame.id) {
            if let retained = frame.retainableFrame {
                frames.append(retained)
            }
        }
        frames.append(newFrames)

        var tag = Data()
        if !(frames.isEmpty && omitTagWhenEmpty) {
            let bodySize = frames.count + padding
            guard bodySize <= maxSynchsafeValue else {
                throw ArtworkWriterError.writeFailed("ID3 tag too large")
            }
            tag.reserveCapacity(id3HeaderSize + bodySize)
            tag.append(contentsOf: [0x49, 0x44, 0x33, 0x03, 0x00, 0x00])
            tag.append(intToSynchsafe(UInt32(bodySize)))
            tag.append(frames)
            tag.append(Data(count: padding))
        }

        try replaceBytes(in: fileURL, range: 0..<UInt64(existing?.totalSize ?? 0), with: tag)
    }

    static func id3Frame(id: String, payload: Data) throws -> Data {
        guard payload.count <= Int(UInt32.max) else {
            throw ArtworkWriterError.writeFailed("ID3 frame too large")
        }
        var frame = Data()
        frame.reserveCapacity(id3HeaderSize + payload.count)
        frame.append(encodeFourCC(id))
        appendUInt32BE(UInt32(payload.count), to: &frame)
        frame.append(contentsOf: [0x00, 0x00])
        frame.append(payload)
        return frame
    }

    static func id3PictureFrame(imageData: Data) throws -> Data {
        let mimeType = isPNG(imageData) ? "image/png" : "image/jpeg"
        var payload = Data([0x00])
        payload.append(contentsOf: mimeType.utf8)
        payload.append(contentsOf: [0x00, 0x03, 0x00])
        payload.append(imageData)
        return try id3Frame(id: "APIC", payload: payload)
    }

    static func id3UTF16Text(_ text: String) -> Data {
        var data = Data([0xFF, 0xFE])
        data.append(text.data(using: .utf16LittleEndian) ?? Data())
        return data
    }

    private static func parseID3Frames(body rawBody: Data, majorVersion: UInt8, tagFlags: UInt8) -> [ID3Frame] {
        var body = rawBody
        if majorVersion == 3 && tagFlags & 0x80 != 0 {
            body = removingUnsynchronisation(body)
        }

        var offset = 0
        if tagFlags & 0x40 != 0 {
            guard body.count >= 4 else { return [] }
            if majorVersion == 3 {
                offset = 4 + Int(readUInt32BE(body, at: 0))
            } else {
                offset = Int(synchsafeToInt(body[0], body[1], body[2], body[3]))
            }
        }

        var frames: [ID3Frame] = []
        while offset + id3HeaderSize <= body.count {
            let idBytes = body[offset..<(offset + 4)]
            guard idBytes.allSatisfy({ (0x41...0x5A).contains($0) || (0x30...0x39).contains($0) }) else { break }
            let id = String(decoding: idBytes, as: UTF8.self)

            let sizeBytes = body[(offset + 4)..<(offset + 8)]
            let frameSize: Int
            if majorVersion == 4 && sizeBytes.allSatisfy({ $0 < 0x80 }) {
                frameSize = Int(synchsafeToInt(body[offset + 4], body[offset + 5], body[offset + 6], body[offset + 7]))
            } else {
                frameSize = Int(readUInt32BE(body, at: offset + 4))
            }
            let payloadStart = offset + id3HeaderSize
            guard frameSize <= body.count - payloadStart else { break }
            let payloadEnd = payloadStart + frameSize
            let rawPayload = body.subdata(in: payloadStart..<payloadEnd)
            let formatFlags = body[offset + 9]

            if majorVersion == 3 {
                let isOpaque = formatFlags & 0xC0 != 0
                var payload: Data? = isOpaque ? nil : rawPayload
                if formatFlags & 0x20 != 0, let grouped = payload {
                    payload = grouped.count > 1 ? grouped.subdata(in: 1..<grouped.count) : nil
                }
                frames.append(ID3Frame(id: id, retainableFrame: body.subdata(in: offset..<payloadEnd), payload: payload))
            } else {
                let payload = decodedV24Payload(rawPayload, formatFlags: formatFlags)
                let converted = payload.map { id.hasPrefix("T") ? v23TextPayload($0) : $0 }
                frames.append(ID3Frame(id: id, retainableFrame: converted.flatMap { try? id3Frame(id: id, payload: $0) }, payload: payload))
            }
            offset = payloadEnd
        }
        return frames
    }

    private static func decodedV24Payload(_ raw: Data, formatFlags: UInt8) -> Data? {
        guard formatFlags & 0x0C == 0 else { return nil }
        var payload = formatFlags & 0x02 != 0 ? removingUnsynchronisation(raw) : raw
        if formatFlags & 0x01 != 0 {
            guard payload.count >= 4 else { return nil }
            payload = payload.subdata(in: 4..<payload.count)
        }
        return payload
    }

    private static func v23TextPayload(_ payload: Data) -> Data {
        guard let encoding = payload.first, encoding == 2 || encoding == 3 else { return payload }
        let textBytes = payload.dropFirst()
        let text = encoding == 3
            ? String(decoding: textBytes, as: UTF8.self)
            : (String(data: Data(textBytes), encoding: .utf16BigEndian) ?? "")
        return Data([0x01]) + id3UTF16Text(text)
    }

    private static func removingUnsynchronisation(_ data: Data) -> Data {
        var output = Data()
        output.reserveCapacity(data.count)
        var previousWasFF = false
        for byte in data {
            if previousWasFF && byte == 0x00 {
                previousWasFF = false
                continue
            }
            output.append(byte)
            previousWasFF = byte == 0xFF
        }
        return output
    }

    static func pictureData(fromAPICPayload payload: Data) -> (pictureType: UInt8, imageData: Data)? {
        guard payload.count > 4 else { return nil }
        let encoding = payload[0]
        var cursor = 1
        while cursor < payload.count && payload[cursor] != 0 {
            cursor += 1
        }
        cursor += 1
        guard cursor < payload.count else { return nil }
        let pictureType = payload[cursor]
        cursor += 1
        if encoding == 0x01 || encoding == 0x02 {
            while cursor + 1 < payload.count && !(payload[cursor] == 0 && payload[cursor + 1] == 0) {
                cursor += 2
            }
            cursor += 2
        } else {
            while cursor < payload.count && payload[cursor] != 0 {
                cursor += 1
            }
            cursor += 1
        }
        guard cursor < payload.count else { return nil }
        return (pictureType, payload.subdata(in: cursor..<payload.count))
    }
}

extension AudioTagUtils {
    static func rewriteMP4ItemList(at fileURL: URL, update: (inout Data) throws -> Void) throws {
        guard let moov = try withReadHandle(fileURL, { try readMoovAtom(from: $0, fileSize: $1) }) else {
            throw ArtworkWriterError.corruptedTag("Missing 'moov' atom")
        }
        let payload = moov.atom.subdata(in: moov.headerSize..<moov.atom.count)
        var newMoov = buildAtom(fourCC: "moov", payload: try rebuiltMoovPayload(payload, update: update))
        let delta = newMoov.count - moov.atom.count
        guard adjustChunkOffsets(in: &newMoov, delta: delta, affectingOffsetsFrom: Int(moov.range.upperBound)) else {
            throw ArtworkWriterError.corruptedTag("Chunk offset overflow")
        }
        try replaceBytes(in: fileURL, range: moov.range, with: newMoov)
    }

    static func embeddedArtwork(in fileURL: URL) -> Data? {
        switch fileURL.pathExtension.lowercased() {
        case "mp3":
            return try? withReadHandle(fileURL) { handle, fileSize in
                guard let tag = try readID3Tag(from: handle, fileSize: fileSize) else { return nil }
                let pictures = tag.frames
                    .filter { $0.id == "APIC" }
                    .compactMap { $0.payload.flatMap(pictureData(fromAPICPayload:)) }
                return (pictures.first { $0.pictureType == 3 } ?? pictures.first)?.imageData
            }
        case "m4a", "m4b", "m4p", "m4v", "mp4", "mov", "aac", "alac":
            guard let moov = try? withReadHandle(fileURL, { try readMoovAtom(from: $0, fileSize: $1) }) else { return nil }
            return coverArt(inMoovPayload: moov.atom.subdata(in: moov.headerSize..<moov.atom.count))
        default:
            return nil
        }
    }

    private static func coverArt(inMoovPayload moovPayload: Data) -> Data? {
        let metaContainer: Data
        if let udtaRange = findChildAtomRange(data: moovPayload, fourCC: "udta"),
           findChildAtomRange(data: atomPayload(moovPayload, udtaRange), fourCC: "meta") != nil {
            metaContainer = atomPayload(moovPayload, udtaRange)
        } else {
            metaContainer = moovPayload
        }
        guard let metaRange = findChildAtomRange(data: metaContainer, fourCC: "meta") else { return nil }
        let metaChildren = metaContainer.subdata(in: metaChildrenStart(in: metaContainer, metaRange: metaRange)..<metaRange.upperBound)
        guard let ilstRange = findChildAtomRange(data: metaChildren, fourCC: "ilst") else { return nil }
        let ilst = atomPayload(metaChildren, ilstRange)
        guard let covrRange = findChildAtomRange(data: ilst, fourCC: "covr") else { return nil }
        let covr = atomPayload(ilst, covrRange)
        guard let dataRange = findChildAtomRange(data: covr, fourCC: "data") else { return nil }
        let dataPayload = atomPayload(covr, dataRange)
        guard dataPayload.count > 8 else { return nil }
        return dataPayload.subdata(in: 8..<dataPayload.count)
    }

    private static func rebuiltMoovPayload(_ moovPayload: Data, update: (inout Data) throws -> Void) throws -> Data {
        let udtaRange = findChildAtomRange(data: moovPayload, fourCC: "udta")
        var udtaPayload = udtaRange.map { atomPayload(moovPayload, $0) } ?? Data()

        let metaRange = findChildAtomRange(data: udtaPayload, fourCC: "meta")
        var metaChildren = metaRange.map { udtaPayload.subdata(in: metaChildrenStart(in: udtaPayload, metaRange: $0)..<$0.upperBound) } ?? Data()

        let ilstRange = findChildAtomRange(data: metaChildren, fourCC: "ilst")
        var ilstPayload = ilstRange.map { atomPayload(metaChildren, $0) } ?? Data()
        try update(&ilstPayload)
        let newIlst = buildAtom(fourCC: "ilst", payload: ilstPayload)

        if let ilstRange {
            metaChildren.replaceSubrange(ilstRange, with: newIlst)
        } else {
            metaChildren.append(newIlst)
        }
        if findChildAtomRange(data: metaChildren, fourCC: "hdlr") == nil {
            metaChildren = defaultMetadataHandler + metaChildren
        }
        let newMeta = buildAtom(fourCC: "meta", payload: Data(count: 4) + metaChildren)

        if let metaRange {
            udtaPayload.replaceSubrange(metaRange, with: newMeta)
        } else {
            udtaPayload.append(newMeta)
        }
        let newUdta = buildAtom(fourCC: "udta", payload: udtaPayload)

        var newMoovPayload = moovPayload
        if let udtaRange {
            newMoovPayload.replaceSubrange(udtaRange, with: newUdta)
        } else {
            newMoovPayload.append(newUdta)
        }
        return newMoovPayload
    }

    private static func atomPayload(_ data: Data, _ range: Range<Int>) -> Data {
        data.subdata(in: (range.lowerBound + 8)..<range.upperBound)
    }

    private static func metaChildrenStart(in data: Data, metaRange: Range<Int>) -> Int {
        let payloadStart = metaRange.lowerBound + 8
        if payloadStart + 8 <= metaRange.upperBound,
           data[(payloadStart + 4)..<(payloadStart + 8)].elementsEqual("hdlr".utf8) {
            return payloadStart
        }
        return min(payloadStart + 4, metaRange.upperBound)
    }

    private struct MoovAtom {
        let range: Range<UInt64>
        let headerSize: Int
        let atom: Data
    }

    private static func readMoovAtom(from handle: FileHandle, fileSize: UInt64) throws -> MoovAtom? {
        var cursor: UInt64 = 0
        while cursor + 8 <= fileSize {
            try handle.seek(toOffset: cursor)
            guard let header = try handle.read(upToCount: 16), header.count >= 8 else { return nil }
            var atomSize = UInt64(readUInt32BE(header, at: 0))
            var headerSize = 8
            if atomSize == 1 {
                guard header.count == 16 else { return nil }
                atomSize = readUInt64BE(header, at: 8)
                headerSize = 16
            } else if atomSize == 0 {
                atomSize = fileSize - cursor
            }
            guard atomSize >= UInt64(headerSize), atomSize <= fileSize - cursor else { return nil }

            if header[4..<8].elementsEqual("moov".utf8) {
                guard atomSize <= maxMoovAtomSize else {
                    throw ArtworkWriterError.corruptedTag("'moov' atom too large")
                }
                try handle.seek(toOffset: cursor)
                guard let atom = try handle.read(upToCount: Int(atomSize)), atom.count == Int(atomSize) else { return nil }
                return MoovAtom(range: cursor..<(cursor + atomSize), headerSize: headerSize, atom: atom)
            }
            cursor += atomSize
        }
        return nil
    }
}

extension AudioTagUtils {
    static func withReadHandle<T>(_ fileURL: URL, _ body: (FileHandle, UInt64) throws -> T) throws -> T {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        let fileSize = try handle.seekToEnd()
        return try body(handle, fileSize)
    }

    static func replaceBytes(in fileURL: URL, range: Range<UInt64>, with replacement: Data) throws {
        let fileManager = FileManager.default
        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".\(fileURL.lastPathComponent).\(UUID().uuidString).tmp")
        guard fileManager.createFile(atPath: tempURL.path, contents: nil) else {
            throw ArtworkWriterError.writeFailed("Cannot create temporary file")
        }
        do {
            if let permissions = try? fileManager.attributesOfItem(atPath: fileURL.path)[.posixPermissions] {
                try? fileManager.setAttributes([.posixPermissions: permissions], ofItemAtPath: tempURL.path)
            }
            let source = try FileHandle(forReadingFrom: fileURL)
            defer { try? source.close() }
            let destination = try FileHandle(forWritingTo: tempURL)
            do {
                try copyBytes(from: source, to: destination, limit: range.lowerBound)
                try destination.write(contentsOf: replacement)
                try source.seek(toOffset: range.upperBound)
                try copyBytes(from: source, to: destination, limit: nil)
                try destination.synchronize()
                try destination.close()
            } catch {
                try? destination.close()
                throw error
            }
            guard rename(tempURL.path, fileURL.path) == 0 else {
                throw ArtworkWriterError.writeFailed(String(cString: strerror(errno)))
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
            throw error
        }
    }

    private static func copyBytes(from source: FileHandle, to destination: FileHandle, limit: UInt64?) throws {
        var remaining = limit
        while remaining.map({ $0 > 0 }) ?? true {
            let chunkSize = remaining.map { Int(min($0, UInt64(copyChunkSize))) } ?? copyChunkSize
            guard let chunk = try source.read(upToCount: chunkSize), !chunk.isEmpty else {
                if remaining != nil {
                    throw ArtworkWriterError.writeFailed("Unexpected end of file")
                }
                return
            }
            try destination.write(contentsOf: chunk)
            remaining = remaining.map { $0 - UInt64(chunk.count) }
        }
    }
}
