import Testing
import Foundation
@testable import MonoPod

@Suite("Hash58Tests")
struct Hash58Tests {
    @Test("Key generation is deterministic and 64 bytes")
    func testKeyGeneration() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        let key = try Hash58.generateKey(firewireID: fwID)
        #expect(key.count == 64)

        let key2 = try Hash58.generateKey(firewireID: fwID)
        #expect(key == key2)
    }

    @Test("Write Hash58 on mock mhbd buffer")
    func testWriteHash58() throws {
        let fwID = Data([0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1])
        var mockDb = Data("mhbd".utf8)
        mockDb.append(Data(repeating: 0x55, count: 250)) // size > 0x6C

        let dbIdMarker = Data([0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08])
        mockDb.replaceSubrange(0x18..<0x20, with: dbIdMarker)

        try Hash58.writeHash58(itdbData: &mockDb, firewireID: fwID)

        #expect(mockDb[0x30] == 0x01)
        #expect(mockDb[0x31] == 0x00)
        #expect(mockDb.subdata(in: 0x18..<0x20) == dbIdMarker)

        let writtenHash = mockDb.subdata(in: 0x58..<0x6C)
        #expect(writtenHash.count == 20)
        #expect(writtenHash != Data(repeating: 0, count: 20))
    }
}
