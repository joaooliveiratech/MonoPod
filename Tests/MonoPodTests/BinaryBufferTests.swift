import Testing
import Foundation
@testable import MonoPod

@Suite("BinaryBufferTests")
struct BinaryBufferTests {
    @Test("Test little-endian reading and writing")
    func testEndianPrimitives() throws {
        let writer = BinaryWriter()
        writer.writeFourCC("mhbd")
        writer.writeUInt8(0x42)
        writer.writeUInt16(0x1234)
        writer.writeUInt32(0xAABBCCDD)
        writer.writeInt32(-42)
        writer.writeUInt64(0x0102030405060708)

        let reader = BinaryReader(data: writer.data)
        let magic = try reader.readFourCC()
        #expect(magic == "mhbd")

        let u8 = try reader.readUInt8()
        #expect(u8 == 0x42)

        let u16 = try reader.readUInt16()
        #expect(u16 == 0x1234)

        let u32 = try reader.readUInt32()
        #expect(u32 == 0xAABBCCDD)

        let i32 = try reader.readInt32()
        #expect(i32 == -42)

        let u64 = try reader.readUInt64()
        #expect(u64 == 0x0102030405060708)
    }

    @Test("Test patchUInt32 and strings")
    func testPatchAndStrings() throws {
        let writer = BinaryWriter()
        writer.writeUInt32(0) // placeholder
        let placeholderOffset = 0
        writer.writeUTF16LE("Apple Music")

        let totalLen = UInt32(writer.count)
        writer.patchUInt32(at: placeholderOffset, value: totalLen)

        let reader = BinaryReader(data: writer.data)
        let readLen = try reader.readUInt32()
        #expect(readLen == totalLen)

        let readStr = try reader.readUTF16String(byteCount: writer.count - 4)
        #expect(readStr == "Apple Music")
    }
}
