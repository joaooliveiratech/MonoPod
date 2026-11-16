import Foundation

public nonisolated final class BinaryWriter: @unchecked Sendable {
    public private(set) var data: Data

    public var count: Int {
        data.count
    }

    public init(capacity: Int = 4096) {
        self.data = Data(capacity: capacity)
    }

    public func writeUInt8(_ value: UInt8) {
        data.append(value)
    }

    public func writeUInt16(_ value: UInt16) {
        writeInteger(value)
    }

    public func writeUInt32(_ value: UInt32) {
        writeInteger(value)
    }

    public func writeInt32(_ value: Int32) {
        writeInteger(value)
    }

    public func writeUInt64(_ value: UInt64) {
        writeInteger(value)
    }

    public func writeBytes(_ bytes: Data) {
        data.append(bytes)
    }

    public func writeFourCC(_ code: String) {
        let bytes = Array(code.utf8.prefix(4))
        data.append(contentsOf: bytes)
        data.append(contentsOf: repeatElement(0x20 as UInt8, count: 4 - bytes.count))
    }

    public func writeZeros(count: Int) {
        guard count > 0 else { return }
        data.append(contentsOf: repeatElement(0 as UInt8, count: count))
    }

    public func padWithZeros(from start: Int, toLength length: Int) {
        writeZeros(count: length - (data.count - start))
    }

    public func writeUTF16LE(_ string: String) {
        if let utf16Data = string.data(using: .utf16LittleEndian) {
            data.append(utf16Data)
        }
    }

    public func patchUInt8(at offset: Int, value: UInt8) {
        guard offset >= 0, offset < data.count else { return }
        data[offset] = value
    }

    public func patchUInt32(at offset: Int, value: UInt32) {
        patchInteger(value, at: offset)
    }

    public func patchUInt64(at offset: Int, value: UInt64) {
        patchInteger(value, at: offset)
    }

    public func patchLength(at offset: Int, since start: Int) {
        patchUInt32(at: offset, value: UInt32(clamping: data.count - start))
    }

    private func writeInteger<T: FixedWidthInteger>(_ value: T) {
        withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
    }

    private func patchInteger<T: FixedWidthInteger>(_ value: T, at offset: Int) {
        guard offset >= 0, offset + MemoryLayout<T>.size <= data.count else { return }
        data.withUnsafeMutableBytes { $0.storeBytes(of: value.littleEndian, toByteOffset: offset, as: T.self) }
    }
}
