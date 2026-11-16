import Foundation

public nonisolated final class BinaryReader: @unchecked Sendable {
    public let data: Data
    public private(set) var offset: Int

    public var remainingBytes: Int {
        max(0, data.count - offset)
    }

    public init(data: Data, offset: Int = 0) {
        self.data = data.startIndex == 0 ? data : Data(data)
        self.offset = min(max(0, offset), self.data.count)
    }

    public func seek(to newOffset: Int) {
        offset = min(max(0, newOffset), data.count)
    }

    public func readUInt8() throws -> UInt8 {
        try ensureAvailable(1)
        let byte = data[offset]
        offset += 1
        return byte
    }

    public func readUInt16() throws -> UInt16 {
        try readInteger()
    }

    public func readUInt32() throws -> UInt32 {
        try readInteger()
    }

    public func readInt32() throws -> Int32 {
        try readInteger()
    }

    public func readUInt64() throws -> UInt64 {
        try readInteger()
    }

    public func readBytes(_ count: Int) throws -> Data {
        try ensureAvailable(count)
        let slice = data.subdata(in: offset..<(offset + count))
        offset += count
        return slice
    }

    public func readFourCC() throws -> String {
        String(decoding: try readBytes(4), as: UTF8.self)
    }

    public func readUTF16String(byteCount: Int) throws -> String {
        let bytes = try readBytes(byteCount)
        return String(data: bytes, encoding: .utf16LittleEndian) ?? String(decoding: bytes, as: UTF8.self)
    }

    public func readSmartString(byteCount: Int, encoding: UInt32) throws -> String {
        guard byteCount > 0 else { return "" }
        let bytes = try readBytes(byteCount)

        let looksLikeUTF16 = byteCount >= 2 && (bytes[0] == 0 || bytes[1] == 0)
        if encoding == 1 || encoding == 2 || looksLikeUTF16,
           let decoded = String(data: bytes, encoding: .utf16LittleEndian) {
            let cleaned = Self.clean(decoded)
            if !cleaned.isEmpty {
                return cleaned
            }
        }

        if let decoded = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .isoLatin1) {
            return Self.clean(decoded)
        }
        return ""
    }

    private func readInteger<T: FixedWidthInteger>(_ type: T.Type = T.self) throws -> T {
        let size = MemoryLayout<T>.size
        try ensureAvailable(size)
        let raw = data.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: T.self) }
        offset += size
        return T(littleEndian: raw)
    }

    private func ensureAvailable(_ count: Int) throws {
        guard count >= 0, count <= remainingBytes else {
            throw BinaryReadError.unexpectedEOF(expected: count, available: remainingBytes)
        }
    }

    private static func clean(_ string: String) -> String {
        string.replacingOccurrences(of: "\0", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public nonisolated enum BinaryReadError: LocalizedError, Sendable {
    case unexpectedEOF(expected: Int, available: Int)
    case invalidHeader(expected: String, got: String)

    public var errorDescription: String? {
        switch self {
        case .unexpectedEOF(let expected, let available):
            return "Unexpected end of data: needed \(expected) bytes, but only \(available) available."
        case .invalidHeader(let expected, let got):
            return "Invalid chunk header: expected '\(expected)', got '\(got)'."
        }
    }
}
