import Foundation

public struct SysInfoResult: Sendable {
    public var modelNumStr: String
    public var firewireGUID: Data
    public var serialNumber: String
    public var buildID: String
    public var modelName: String
    public var generation: String

    public static let unknown = SysInfoResult(
        modelNumStr: "",
        firewireGUID: Data(),
        serialNumber: "",
        buildID: "",
        modelName: "iPod Classic",
        generation: "5th/6th Gen"
    )
}

public enum SysInfoParser {
    private static let firewireGUIDByteCount = 8
    private static let extendedGUIDKeys = ["FireWireGUID", "firewireGuid", "firewireGUID", "FirewireGuid", "FireWireId"]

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
        let (modelName, generation) = resolveModel(modelNumStr: modelNumStr)

        return SysInfoResult(
            modelNumStr: modelNumStr,
            firewireGUID: parseHexGUID(fields["firewireguid"] ?? ""),
            serialNumber: fields["pszserialnumber"] ?? fields["serialnumber"] ?? "",
            buildID: fields["visiblebuildid"] ?? fields["buildid"] ?? "",
            modelName: modelName,
            generation: generation
        )
    }

    public static func mergeExtended(plistData: Data, into result: inout SysInfoResult) {
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            return
        }
        for key in extendedGUIDKeys {
            guard let guidString = plist[key] as? String else { continue }
            let guid = parseHexGUID(guidString)
            if !guid.isEmpty {
                result.firewireGUID = guid
                break
            }
        }
        if let serial = plist["SerialNumber"] as? String {
            result.serialNumber = serial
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
        var prefix = String(modelNumStr.prefix(5)).uppercased()
        if prefix.hasPrefix("X") || prefix.hasPrefix("P") {
            prefix = "M" + prefix.dropFirst()
        }

        switch prefix {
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
        case "M9800", "M9801", "M9802", "M9803":
            return ("iPod Mini (2nd Gen)", "Mini 2G")
        case "M9160", "M9434", "M9435", "M9436", "M9437":
            return ("iPod Mini (1st Gen)", "Mini 1G")
        case "MA350", "MA352", "MA354":
            return ("iPod Nano (1st Gen)", "Nano 1G")
        case "MA426", "MA428", "MA477", "MA487", "MA489":
            return ("iPod Nano (2nd Gen)", "Nano 2G")
        case "MB249", "MB253", "MB257", "MB261":
            return ("iPod Nano (3rd Gen)", "Nano 3G")
        case "MB598", "MB601", "MB732", "MB735", "MB739", "MB742", "MB745", "MB748", "MB751":
            return ("iPod Nano (4th Gen)", "Nano 4G")
        case "MC027", "MC031", "MC034", "MC037", "MC040", "MC043", "MC046", "MC049", "MC050":
            return ("iPod Nano (5th Gen)", "Nano 5G")
        default:
            if modelNumStr.isEmpty {
                return ("iPod", "Classic / Video")
            }
            return ("iPod (\(modelNumStr))", "iPod Family")
        }
    }
}
