import Foundation

public struct SysInfoResult: Sendable {
    public var modelNumStr: String
    public var firewireGUID: Data
    public var serialNumber: String
    public var buildID: String
    public var boardHwName: String
    public var modelName: String
    public var generation: String
    public var usbProductID: Int?
    public var detectionSource: String

    public init(
        modelNumStr: String,
        firewireGUID: Data,
        serialNumber: String,
        buildID: String,
        boardHwName: String = "",
        modelName: String,
        generation: String,
        usbProductID: Int? = nil,
        detectionSource: String = ""
    ) {
        self.modelNumStr = modelNumStr
        self.firewireGUID = firewireGUID
        self.serialNumber = serialNumber
        self.buildID = buildID
        self.boardHwName = boardHwName
        self.modelName = modelName
        self.generation = generation
        self.usbProductID = usbProductID
        self.detectionSource = detectionSource
    }

    public static let unknown = SysInfoResult(
        modelNumStr: "",
        firewireGUID: Data(),
        serialNumber: "",
        buildID: "",
        boardHwName: "",
        modelName: "iPod Classic",
        generation: "5th/6th Gen",
        usbProductID: nil,
        detectionSource: "Fallback"
    )
}

public enum SysInfoParser {
    private static let firewireGUIDByteCount = 8
    private static let extendedGUIDKeys = ["FireWireGUID", "firewireGuid", "firewireGUID", "FirewireGuid", "FireWireId"]

    /// Apple USB Vendor ID (`0x05AC`)
    public static let appleUSBVendorID: Int = 0x05AC

    /// Known Apple iPod USB Product IDs (from Linux `usb.ids` and `libgpod`)
    public static let knownIPodUSBProductIDs: Set<Int> = [
        0x1201, // iPod 3G
        0x1202, // iPod 2G
        0x1203, // iPod 4G (Click Wheel)
        0x1204, // iPod Photo / Color (4G)
        0x1205, // iPod Mini (1G/2G)
        0x1209, // iPod Video (5G/5.5G)
        0x120A, // iPod Nano (1G)
        0x1260, // iPod Nano (2G)
        0x1261, // iPod Classic (6G/6.5G/7G)
        0x1262, // iPod Nano (3G)
        0x1263, // iPod Nano (4G)
        0x1265, // iPod Nano (5G)
        0x1266, // iPod Nano (6G)
        0x1267, // iPod Nano (7G)
        0x1300, // iPod Shuffle (1G)
        0x1301, // iPod Shuffle (2G)
        0x1302, // iPod Shuffle (3G)
        0x1303  // iPod Shuffle (4G)
    ]

    /// Canonical Apple serial number last-3-character suffix table (from `libgpod` `itdb_device.c` & Apple specs)
    private static let serialSuffixModelTable: [String: (modelNum: String, modelName: String, generation: String)] = [
        // iPod 1G / 2G
        "LG6": ("M8541", "iPod (1st Gen)", "1st Generation (2001)"),
        "NAM": ("M8541", "iPod (1st Gen)", "1st Generation (2001)"),
        "MJ2": ("M8737", "iPod (2nd Gen)", "2nd Generation (2002)"),
        "ML1": ("M8738", "iPod (2nd Gen)", "2nd Generation (2002)"),
        "MME": ("M8741", "iPod (2nd Gen)", "2nd Generation (2002)"),
        // iPod 3G
        "NRH": ("M8976", "iPod (3rd Gen)", "3rd Generation (2003)"),
        "NLY": ("M8946", "iPod (3rd Gen)", "3rd Generation (2003)"),
        "NM7": ("M8948", "iPod (3rd Gen)", "3rd Generation (2003)"),
        // iPod 4G / Photo
        "PQ5": ("M9282", "iPod (4th Gen)", "4th Generation (2004)"),
        "PQ7": ("M9268", "iPod (4th Gen)", "4th Generation (2004)"),
        "R5Q": ("M9585", "iPod Photo (4th Gen)", "4th Generation Photo (2004)"),
        "R5R": ("M9586", "iPod Photo (4th Gen)", "4th Generation Photo (2004)"),
        "S2X": ("M9829", "iPod Photo (4th Gen)", "4th Generation Photo (2005)"),
        // iPod Mini 1G / 2G
        "PFW": ("M9160", "iPod Mini (1st Gen)", "Mini 1G (2004)"),
        "PRC": ("M9434", "iPod Mini (1st Gen)", "Mini 1G (2004)"),
        "QKL": ("M9435", "iPod Mini (1st Gen)", "Mini 1G (2004)"),
        "S41": ("M9800", "iPod Mini (2nd Gen)", "Mini 2G (2005)"),
        "S43": ("M9802", "iPod Mini (2nd Gen)", "Mini 2G (2005)"),
        "S45": ("M9804", "iPod Mini (2nd Gen)", "Mini 2G (2005)"),
        "S47": ("M9806", "iPod Mini (2nd Gen)", "Mini 2G (2005)"),
        // iPod Video 5G (Late 2005)
        "SZ9": ("MA002", "iPod Video (5th Gen)", "5th Generation (2005)"),
        "TXK": ("MA146", "iPod Video (5th Gen)", "5th Generation (2005)"),
        "SZA": ("MA003", "iPod Video (5th Gen)", "5th Generation (2005)"),
        "TXM": ("MA147", "iPod Video (5th Gen)", "5th Generation (2005)"),
        // iPod Video 5.5G (Late 2006)
        "V9K": ("MA444", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9L": ("MA444", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9M": ("MA446", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9N": ("MA446", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9P": ("MA448", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9Q": ("MA448", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9R": ("MA450", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "V9S": ("MA450", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "W9G": ("MA452", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "WU9": ("MA444", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "WUA": ("MA446", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "WUB": ("MA448", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "WUC": ("MA450", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        "X3N": ("MA450", "iPod Video (5.5th Gen)", "5.5th Generation (Late 2006)"),
        // iPod Classic 6G (2007 - 80GB / 160GB)
        "Y5N": ("MB029", "iPod Classic (6th Gen)", "6th Generation (2007)"),
        "YMU": ("MB147", "iPod Classic (6th Gen)", "6th Generation (2007)"),
        "YMV": ("MB145", "iPod Classic (6th Gen)", "6th Generation (2007)"),
        "YMX": ("MB150", "iPod Classic (6th Gen)", "6th Generation (2007)"),
        // iPod Classic 6.5G (Late 2008 - 120GB)
        "2C5": ("MB562", "iPod Classic (120GB)", "6.5th Generation (Late 2008)"),
        "2C7": ("MB565", "iPod Classic (120GB)", "6.5th Generation (Late 2008)"),
        // iPod Classic 7G (Late 2009 - 160GB Slim)
        "9ZS": ("MC293", "iPod Classic (160GB)", "7th Generation (Late 2009)"),
        "9ZU": ("MC297", "iPod Classic (160GB)", "7th Generation (Late 2009)"),
        // iPod Nano 1G
        "SZB": ("MA004", "iPod Nano (1st Gen)", "Nano 1G"),
        "SZC": ("MA005", "iPod Nano (1st Gen)", "Nano 1G"),
        "SZT": ("MA099", "iPod Nano (1st Gen)", "Nano 1G"),
        "SZV": ("MA107", "iPod Nano (1st Gen)", "Nano 1G"),
        "UNA": ("MA350", "iPod Nano (1st Gen)", "Nano 1G"),
        "UNB": ("MA352", "iPod Nano (1st Gen)", "Nano 1G"),
        // iPod Nano 2G
        "V8T": ("MA477", "iPod Nano (2nd Gen)", "Nano 2G"),
        "V8U": ("MA426", "iPod Nano (2nd Gen)", "Nano 2G"),
        "V8W": ("MA428", "iPod Nano (2nd Gen)", "Nano 2G"),
        "V8X": ("MA487", "iPod Nano (2nd Gen)", "Nano 2G"),
        "V8Y": ("MA489", "iPod Nano (2nd Gen)", "Nano 2G"),
        "V8Z": ("MA497", "iPod Nano (2nd Gen)", "Nano 2G"),
        // iPod Nano 3G
        "Y0P": ("MB249", "iPod Nano (3rd Gen)", "Nano 3G"),
        "Y0R": ("MB253", "iPod Nano (3rd Gen)", "Nano 3G"),
        "YXR": ("MB257", "iPod Nano (3rd Gen)", "Nano 3G"),
        "YXT": ("MB261", "iPod Nano (3rd Gen)", "Nano 3G"),
        "YXV": ("MB253", "iPod Nano (3rd Gen)", "Nano 3G"),
        "YXX": ("MB261", "iPod Nano (3rd Gen)", "Nano 3G"),
        // iPod Nano 4G
        "37P": ("MB598", "iPod Nano (4th Gen)", "Nano 4G"),
        "37Q": ("MB732", "iPod Nano (4th Gen)", "Nano 4G"),
        "37H": ("MB735", "iPod Nano (4th Gen)", "Nano 4G"),
        "37K": ("MB739", "iPod Nano (4th Gen)", "Nano 4G"),
        "37L": ("MB742", "iPod Nano (4th Gen)", "Nano 4G"),
        "5B7": ("MB903", "iPod Nano (4th Gen)", "Nano 4G"),
        // iPod Nano 5G
        "71V": ("MC027", "iPod Nano (5th Gen)", "Nano 5G"),
        "71Y": ("MC031", "iPod Nano (5th Gen)", "Nano 5G"),
        "721": ("MC034", "iPod Nano (5th Gen)", "Nano 5G"),
        "726": ("MC037", "iPod Nano (5th Gen)", "Nano 5G"),
        "72A": ("MC040", "iPod Nano (5th Gen)", "Nano 5G"),
        "72F": ("MC046", "iPod Nano (5th Gen)", "Nano 5G"),
        // iPod Nano 6G
        "CMN": ("MC525", "iPod Nano (6th Gen)", "Nano 6G"),
        "DDW": ("MC688", "iPod Nano (6th Gen)", "Nano 6G"),
        "DDX": ("MC689", "iPod Nano (6th Gen)", "Nano 6G"),
        // iPod Nano 7G
        "F0G": ("MD481", "iPod Nano (7th Gen)", "Nano 7G"),
        "F0H": ("MD480", "iPod Nano (7th Gen)", "Nano 7G"),
        "F0J": ("MD477", "iPod Nano (7th Gen)", "Nano 7G"),
        "F0K": ("MD478", "iPod Nano (7th Gen)", "Nano 7G"),
        // iPod Shuffle 1G
        "RS9": ("M9724", "iPod Shuffle (1st Gen)", "Shuffle 1st Generation"),
        "SFW": ("M9725", "iPod Shuffle (1st Gen)", "Shuffle 1st Generation"),
        // iPod Shuffle 2G
        "VTE": ("MA564", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        "1ZH": ("MB225", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        "1ZK": ("MB227", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        "1ZM": ("MB229", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        "1ZP": ("MB231", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        "1ZR": ("MB233", "iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation"),
        // iPod Shuffle 3G
        "4NZ": ("MB867", "iPod Shuffle (3rd Gen)", "Shuffle 3rd Generation"),
        "522": ("MC164", "iPod Shuffle (3rd Gen)", "Shuffle 3rd Generation"),
        "A1S": ("MC306", "iPod Shuffle (3rd Gen)", "Shuffle 3rd Generation"),
        // iPod Shuffle 4G
        "CMJ": ("MC584", "iPod Shuffle (4th Gen)", "Shuffle 4th Generation"),
        "CMK": ("MC585", "iPod Shuffle (4th Gen)", "Shuffle 4th Generation"),
        "DYK": ("MD773", "iPod Shuffle (4th Gen)", "Shuffle 4th Generation")
    ]

    public static func parse(data: Data) -> SysInfoResult {
        let content = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
        return parse(content: content)
    }

    public static func parse(content: String) -> SysInfoResult {
        var fields: [String: String] = [:]

        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let separator: Character = trimmed.contains(":") || !trimmed.contains("=") ? ":" : "="
            let parts = trimmed.split(separator: separator, maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2 {
                fields[parts[0].lowercased()] = parts[1]
            }
        }

        let modelNumStr = fields["modelnumstr"] ?? ""
        let serialNumber = fields["pszserialnumber"] ?? fields["serialnumber"] ?? ""
        let boardHwName = fields["boardhwname"] ?? ""
        let buildID = fields["visiblebuildid"] ?? fields["buildid"] ?? ""
        let firewireGUID = parseHexGUID(fields["firewireguid"] ?? "")

        var result = SysInfoResult(
            modelNumStr: modelNumStr,
            firewireGUID: firewireGUID,
            serialNumber: serialNumber,
            buildID: buildID,
            boardHwName: boardHwName,
            modelName: "",
            generation: "",
            usbProductID: nil,
            detectionSource: ""
        )
        enrichResolution(&result)
        return result
    }

    public static func mergeExtended(plistData: Data, into result: inout SysInfoResult) {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            return
        }
        if result.firewireGUID.isEmpty {
            for key in extendedGUIDKeys {
                guard let guidString = plist[key] as? String else { continue }
                let guid = parseHexGUID(guidString)
                if !guid.isEmpty {
                    result.firewireGUID = guid
                    break
                }
            }
        }
        if result.serialNumber.isEmpty, let serial = plist["SerialNumber"] as? String, !serial.isEmpty {
            result.serialNumber = serial
        }
        if result.modelNumStr.isEmpty, let model = plist["ModelNumStr"] as? String, !model.isEmpty {
            result.modelNumStr = model
        }
        if result.buildID.isEmpty {
            if let visibleBuild = plist["VisibleBuildID"] as? String, !visibleBuild.isEmpty {
                result.buildID = visibleBuild
            } else if let rawBuild = plist["BuildID"] as? String, !rawBuild.isEmpty {
                result.buildID = rawBuild
            }
        }
        enrichResolution(&result, extendedSource: true)
    }

    /// Re-evaluates `modelName`, `generation`, `modelNumStr` (if inferred from serial), and `detectionSource`
    /// using the priority chain: ModelNumStr → Serial Suffix → USB Product ID → Fallback.
    public static func enrichResolution(_ result: inout SysInfoResult, usbProductID: Int? = nil, extendedSource: Bool = false) {
        if let usbProductID {
            result.usbProductID = usbProductID
        }

        if !result.modelNumStr.isEmpty {
            let resolved = resolveModelFromModelNumStr(result.modelNumStr)
            if let resolved {
                result.modelName = resolved.modelName
                result.generation = resolved.generation
                result.detectionSource = extendedSource ? "SysInfoExtended" : "SysInfo"
                return
            }
        }

        if let fromSerial = resolveModelFromSerialNumber(result.serialNumber) {
            if result.modelNumStr.isEmpty {
                result.modelNumStr = fromSerial.modelNum
            }
            result.modelName = fromSerial.modelName
            result.generation = fromSerial.generation
            result.detectionSource = "Serial Suffix"
            return
        }

        if let pid = result.usbProductID, let fromUSB = resolveModelFromUSBProductID(pid) {
            result.modelName = fromUSB.modelName
            result.generation = fromUSB.generation
            result.detectionSource = String(format: "USB PID 0x%04X", pid)
            return
        }

        if !result.modelNumStr.isEmpty {
            result.modelName = "iPod (\(result.modelNumStr))"
            result.generation = "iPod Family"
            result.detectionSource = extendedSource ? "SysInfoExtended" : "SysInfo"
        } else {
            result.modelName = "iPod"
            result.generation = "Classic / Video"
            result.detectionSource = "Fallback"
        }
    }

    public static func resolveModelFromSerialNumber(_ serialNumber: String) -> (modelNum: String, modelName: String, generation: String)? {
        let trimmed = serialNumber.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count >= 8 else { return nil }
        let suffix = String(trimmed.suffix(3))
        return serialSuffixModelTable[suffix]
    }

    public static func resolveModelFromUSBProductID(_ productID: Int) -> (modelName: String, generation: String)? {
        switch productID {
        case 0x1201: return ("iPod (3rd Gen)", "3rd Generation (2003)")
        case 0x1202: return ("iPod (2nd Gen)", "2nd Generation (2002)")
        case 0x1203: return ("iPod (4th Gen)", "4th Generation (2004)")
        case 0x1204: return ("iPod Photo (4th Gen)", "4th Generation Photo (2004)")
        case 0x1205: return ("iPod Mini", "Mini 2G (2005)")
        case 0x1209: return ("iPod Video (5th Gen)", "5th Generation")
        case 0x120A: return ("iPod Nano (1st Gen)", "Nano 1G")
        case 0x1260: return ("iPod Nano (2nd Gen)", "Nano 2G")
        case 0x1261: return ("iPod Classic", "6th/7th Generation")
        case 0x1262: return ("iPod Nano (3rd Gen)", "Nano 3G")
        case 0x1263: return ("iPod Nano (4th Gen)", "Nano 4G")
        case 0x1265: return ("iPod Nano (5th Gen)", "Nano 5G")
        case 0x1266: return ("iPod Nano (6th Gen)", "Nano 6G")
        case 0x1267: return ("iPod Nano (7th Gen)", "Nano 7G")
        case 0x1300: return ("iPod Shuffle (1st Gen)", "Shuffle 1st Generation")
        case 0x1301: return ("iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation")
        case 0x1302: return ("iPod Shuffle (3rd Gen)", "Shuffle 3rd Generation")
        case 0x1303: return ("iPod Shuffle (4th Gen)", "Shuffle 4th Generation")
        default: return nil
        }
    }

    public static func parseHexGUID(_ input: String) -> Data {
        var hex = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if hex.lowercased().hasPrefix("0x") {
            hex = String(hex.dropFirst(2))
        }
        hex.removeAll { $0 == ":" || $0 == "-" || $0 == " " }

        let digits = Array(hex.utf8.prefix(firewireGUIDByteCount * 2))
        guard digits.count == firewireGUIDByteCount * 2 else { return Data() }

        var bytes = Data(capacity: firewireGUIDByteCount)
        for pairStart in stride(from: 0, to: digits.count, by: 2) {
            guard let high = hexValue(digits[pairStart]), let low = hexValue(digits[pairStart + 1]) else {
                return Data()
            }
            bytes.append(high << 4 | low)
        }
        return bytes
    }

    private static func hexValue(_ character: UInt8) -> UInt8? {
        switch character {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return character - UInt8(ascii: "0")
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return character - UInt8(ascii: "a") + 10
        case UInt8(ascii: "A")...UInt8(ascii: "F"): return character - UInt8(ascii: "A") + 10
        default: return nil
        }
    }

    public static func resolveModel(modelNumStr: String) -> (modelName: String, generation: String) {
        if let resolved = resolveModelFromModelNumStr(modelNumStr) {
            return resolved
        }
        if modelNumStr.isEmpty {
            return ("iPod", "Classic / Video")
        }
        return ("iPod (\(modelNumStr))", "iPod Family")
    }

    private static func resolveModelFromModelNumStr(_ modelNumStr: String) -> (modelName: String, generation: String)? {
        var prefix = String(modelNumStr.prefix(5)).uppercased()
        if prefix.hasPrefix("X") || prefix.hasPrefix("P") {
            prefix = "M" + prefix.dropFirst()
        }
        guard !prefix.isEmpty else { return nil }

        switch prefix {
        case "M8541", "M8697", "M8709":
            return ("iPod (1st Gen)", "1st Generation (2001)")
        case "M8737", "M8738", "M8740", "M8741":
            return ("iPod (2nd Gen)", "2nd Generation (2002)")
        case "M8976", "M8946", "M8948", "M9244", "M9245", "M9460":
            return ("iPod (3rd Gen)", "3rd Generation (2003)")
        case "M9282", "M9268", "MA079", "MA127":
            return ("iPod (4th Gen)", "4th Generation (2004)")
        case "M9585", "M9586", "M9829", "M9830":
            return ("iPod Photo (4th Gen)", "4th Generation Photo (2004-2005)")
        case "MA002", "MA146", "MA003", "MA147":
            return ("iPod Video (5th Gen)", "5th Generation")
        case "MA444", "MA446", "MA448", "MA450", "MA452", "MA453":
            return ("iPod Video (5.5th Gen)", "5.5th Generation")
        case "MB029", "MB147", "MB145", "MB150":
            return ("iPod Classic (6th Gen)", "6th Generation (2007)")
        case "MB565", "MB562", "MB564":
            return ("iPod Classic (120GB)", "6.5th Generation (Late 2008)")
        case "MC293", "MC297":
            return ("iPod Classic (160GB)", "7th Generation (Late 2009)")
        case "M9160", "M9434", "M9435", "M9436", "M9437":
            return ("iPod Mini (1st Gen)", "Mini 1G")
        case "M9800", "M9801", "M9802", "M9803", "M9804", "M9805", "M9806", "M9807":
            return ("iPod Mini (2nd Gen)", "Mini 2G")
        case "MA004", "MA005", "MA099", "MA107", "MA350", "MA352", "MA354":
            return ("iPod Nano (1st Gen)", "Nano 1G")
        case "MA426", "MA428", "MA477", "MA487", "MA489", "MA497":
            return ("iPod Nano (2nd Gen)", "Nano 2G")
        case "MB249", "MB253", "MB257", "MB261":
            return ("iPod Nano (3rd Gen)", "Nano 3G")
        case "MB598", "MB601", "MB732", "MB735", "MB739", "MB742", "MB745", "MB748", "MB751", "MB903", "MB905", "MB907":
            return ("iPod Nano (4th Gen)", "Nano 4G")
        case "MC027", "MC031", "MC034", "MC037", "MC040", "MC043", "MC046", "MC049", "MC050":
            return ("iPod Nano (5th Gen)", "Nano 5G")
        case "MC525", "MC526", "MC688", "MC689", "MC690", "MC691", "MC692", "MC693", "MC694", "MC695", "MC696", "MC697":
            return ("iPod Nano (6th Gen)", "Nano 6G")
        case "MD475", "MD476", "MD477", "MD478", "MD479", "MD480", "MD481", "ME971", "MKN22":
            return ("iPod Nano (7th Gen)", "Nano 7G")
        case "M9724", "M9725":
            return ("iPod Shuffle (1st Gen)", "Shuffle 1st Generation")
        case "MA564", "MA947", "MA949", "MA951", "MA953", "MB225", "MB227", "MB229", "MB231", "MB233", "MB518", "MB520", "MB522", "MB524":
            return ("iPod Shuffle (2nd Gen)", "Shuffle 2nd Generation")
        case "MB867", "MC164", "MC306", "MC323", "MC331", "MC381":
            return ("iPod Shuffle (3rd Gen)", "Shuffle 3rd Generation")
        case "MC584", "MC585", "MC749", "MC750", "MC751", "MD773", "MD775", "MD778", "MD781", "MKM72":
            return ("iPod Shuffle (4th Gen)", "Shuffle 4th Generation")
        default:
            return nil
        }
    }
}
