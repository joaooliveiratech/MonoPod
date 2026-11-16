import Testing
import Foundation
@testable import MonoPod

@Suite("SysInfoParserTests")
struct SysInfoParserTests {
    @Test("Parse real sample SysInfo content")
    func testParseSampleSysInfo() {
        let content = """
        ModelNumStr: MA444
        FirewireGuid: 0x000A270014B4B9A1
        pszSerialNumber: 8K6231ABCDE
        visibleBuildID: 1.3
        buildID: 0x01308000
        """

        let result = SysInfoParser.parse(content: content)
        #expect(result.modelNumStr == "MA444")
        #expect(result.modelName == "iPod Video (5.5th Gen)")
        #expect(result.generation == "5.5th Generation")
        #expect(result.serialNumber == "8K6231ABCDE")
        #expect(result.buildID == "1.3")
        #expect(result.firewireGUID.count == 8)

        let expectedBytes: [UInt8] = [0x00, 0x0A, 0x27, 0x00, 0x14, 0xB4, 0xB9, 0xA1]
        #expect(Array(result.firewireGUID) == expectedBytes)
    }

    @Test("Parse GUID formats and case insensitivity")
    func testGuidVariations() {
        let guid1 = SysInfoParser.parseHexGUID("0x0011223344556677")
        #expect(guid1.count == 8)
        #expect(Array(guid1) == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77])

        let guid2 = SysInfoParser.parseHexGUID("00:11:22:33:44:55:66:77")
        #expect(guid2.count == 8)
        #expect(Array(guid2) == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77])

        let guid3 = SysInfoParser.parseHexGUID("00 11 22 33 44 55 66 77")
        #expect(guid3.count == 8)
        #expect(Array(guid3) == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77])

        let contentCamel = """
        FireWireGuid: 0x0011223344556677
        ModelNumStr: MB565
        """
        let resCamel = SysInfoParser.parse(content: contentCamel)
        #expect(Array(resCamel.firewireGUID) == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77])

        let contentUpper = """
        FIREWIREGUID=0x0011223344556677
        MODELNUMSTR=MB565
        """
        let resUpper = SysInfoParser.parse(content: contentUpper)
        #expect(Array(resUpper.firewireGUID) == [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77])
        #expect(resUpper.modelNumStr == "MB565")
    }

    @Test("Parse xB565 iPod Classic 120GB correctly")
    func testParseXB565() {
        let (model, gen) = SysInfoParser.resolveModel(modelNumStr: "xB565")
        #expect(model == "iPod Classic (120GB)")
        #expect(gen == "6.5th Generation (Late 2008)")
    }
}
