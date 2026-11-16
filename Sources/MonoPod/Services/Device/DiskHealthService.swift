import Foundation
import AppKit
import IOKit

/// Service responsible for querying, inspecting, parsing, and verifying iPod storage health (HDD / Flash).
public final class DiskHealthService: Sendable {
    public static let shared = DiskHealthService()

    private let diskutilURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
    private let smartctlCandidatePaths = [
        "/opt/homebrew/bin/smartctl",
        "/usr/local/bin/smartctl",
        "/usr/bin/smartctl"
    ]

    public init() {}

    // MARK: - Full Diagnostic Query

    /// Compiles a complete disk health report for the given iPod.
    public func queryDiskHealth(for device: iPodDevice) async -> DiskDiagnosticReport {
        let mountPath = device.mountPath

        // 1. Gather diskutil / system disk information
        let diskInfo = queryDiskutilInfo(for: mountPath)
        let bsdName = diskInfo.bsdName.isEmpty ? "disk" : diskInfo.bsdName
        let wholeDisk = diskInfo.wholeDisk.isEmpty ? bsdName : diskInfo.wholeDisk
        let mediaName = diskInfo.mediaName.isEmpty ? device.modelName : diskInfo.mediaName

        // 2. Query kernel I/O statistics if available
        let ioStats = queryIOKitStatistics(bsdDisk: wholeDisk) ?? queryIOKitStatistics(bsdDisk: bsdName)

        // 3. Try loading on-device diagnostic log from /iPod_Control/Device/HDSMARTData.txt
        let fileSmart = readDeviceDiagnosticFile(mountPath: mountPath)

        // 4. Try querying smartctl if available on the system
        let smartctlSmart = querySmartctl(bsdDisk: wholeDisk)

        // 5. Resolve the best available SMART attributes
        var resolvedSmart: DiskSmartAttributes
        if var s = smartctlSmart {
            s.isVerified = true
            // If device file also had temperatures or extra history, merge
            if let f = fileSmart {
                if s.temperatureMinCelsius == nil { s.temperatureMinCelsius = f.temperatureMinCelsius }
                if s.temperatureMaxCelsius == nil { s.temperatureMaxCelsius = f.temperatureMaxCelsius }
            }
            if let io = ioStats {
                s.readErrorsCount = max(s.readErrorsCount, io.readErrors)
                s.readRetriesCount = max(s.readRetriesCount, io.readRetries)
            }
            resolvedSmart = s
        } else if var f = fileSmart {
            f.isVerified = true
            if let io = ioStats {
                f.readErrorsCount = max(f.readErrorsCount, io.readErrors)
                f.readRetriesCount = max(f.readRetriesCount, io.readRetries)
            }
            resolvedSmart = f
        } else {
            // Check if diskutil smartDict has any actual SMART keys
            let hasSmartKeys = !diskInfo.smartDict.isEmpty &&
                (diskInfo.smartDict["REALLOCATED_SECTORS"] != nil || diskInfo.smartDict["REALLOCS"] != nil)

            if hasSmartKeys {
                let reallocs = (diskInfo.smartDict["REALLOCATED_SECTORS"] as? NSNumber)?.intValue
                    ?? (diskInfo.smartDict["REALLOCS"] as? NSNumber)?.intValue ?? 0
                let pending = (diskInfo.smartDict["PENDING_SECTORS"] as? NSNumber)?.intValue ?? 0
                let hours = (diskInfo.smartDict["POWER_ON_HOURS_0"] as? NSNumber)?.intValue
                    ?? (diskInfo.smartDict["POWER_ON_HOURS"] as? NSNumber)?.intValue ?? 0
                let temp = (diskInfo.smartDict["TEMPERATURE"] as? NSNumber)?.intValue

                resolvedSmart = DiskSmartAttributes(
                    isVerified: true,
                    reallocatedSectors: reallocs,
                    pendingSectors: pending,
                    powerOnHours: hours,
                    temperatureCelsius: temp.map { $0 > 200 ? $0 - 273 : $0 }, // Kelvin to Celsius if applicable
                    temperatureMinCelsius: nil,
                    temperatureMaxCelsius: nil,
                    retractsCount: 0,
                    startStopCycles: (diskInfo.smartDict["POWER_CYCLES_0"] as? NSNumber)?.intValue ?? 0,
                    readErrorsCount: ioStats?.readErrors ?? 0,
                    readRetriesCount: ioStats?.readRetries ?? 0,
                    timestamp: Date(),
                    source: .diskutilSystem
                )
            } else {
                // Standard USB mass storage on macOS without SAT SMART: mark as unverified
                var unverified = DiskSmartAttributes.unverified
                if let io = ioStats {
                    unverified.readErrorsCount = io.readErrors
                    unverified.readRetriesCount = io.readRetries
                }
                resolvedSmart = unverified
            }
        }

        // 5. Detect Storage Technology (iFlash / SD Mod vs Mechanical HDD)
        let technology = detectStorageTechnology(
            mediaName: mediaName,
            totalBytes: device.totalSpaceBytes,
            isSolidState: diskInfo.isSolidState,
            smart: resolvedSmart,
            deviceModel: device.modelName
        )

        // 6. Evaluate Overall Health Status
        let healthStatus = evaluateHealthStatus(
            smart: resolvedSmart,
            systemSMARTStatus: diskInfo.smartStatus,
            surfaceScan: nil,
            ioStats: ioStats
        )

        return DiskDiagnosticReport(
            bsdName: bsdName,
            volumeMountPath: mountPath,
            deviceModel: device.modelName,
            serialNumber: device.serialNumber,
            mediaName: mediaName,
            busProtocol: diskInfo.busProtocol,
            storageTechnology: technology,
            totalBytes: device.totalSpaceBytes,
            freeBytes: device.freeSpaceBytes,
            healthStatus: healthStatus,
            smartAttributes: resolvedSmart,
            surfaceScanResult: nil,
            ioStorageStatistics: ioStats
        )
    }

    // MARK: - Technology Detection

    /// Differentiates between original mechanical HDDs and flash modifications (iFlash, SD, CF, SSD).
    public func detectStorageTechnology(
        mediaName: String,
        totalBytes: Int64,
        isSolidState: Bool,
        smart: DiskSmartAttributes,
        deviceModel: String
    ) -> DiskStorageTechnology {
        if isSolidState {
            return .flashMod
        }

        let mediaLower = mediaName.lowercased()
        let modelLower = deviceModel.lowercased()

        // Flash indicator signatures
        let flashSignatures = [
            "iflash", "sd", "microsd", "cf", "compactflash", "sandisk",
            "samsung evo", "kingston", "kioxia", "transcend", "msata", "ssd", "generic storage device"
        ]
        if flashSignatures.contains(where: { mediaLower.contains($0) }) {
            return .flashMod
        }

        // iPod Nano and Shuffle are strictly solid state / NAND
        if modelLower.contains("nano") || modelLower.contains("shuffle") || modelLower.contains("touch") {
            return .flashMod
        }

        // Capacity check: Original iPod Classics never exceeded 160 GB
        // 200 GB, 256 GB, 512 GB, 1 TB, 2 TB are definitely flash mods
        let maxMechanicalBytes: Int64 = 175_000_000_000 // ~163 GiB
        if totalBytes > maxMechanicalBytes {
            return .flashMod
        }

        // Mechanical HDD signatures
        let hddSignatures = [
            "mk", "toshiba", "hitachi", "travelstar", "hdd", "1.8", "drive"
        ]
        if hddSignatures.contains(where: { mediaLower.contains($0) }) {
            return .mechanicalHDD
        }

        // If retracts or start/stops are notably high, it has a physical motor and heads
        if smart.retractsCount > 10 || smart.startStopCycles > 100 {
            return .mechanicalHDD
        }

        // Classic iPods by default were mechanical unless modded
        if modelLower.contains("classic") || modelLower.contains("video") || modelLower.contains("photo") || modelLower.contains("mini") {
            return .mechanicalHDD
        }

        return .unknown
    }

    // MARK: - Health Evaluation

    /// Calculates overall health status from SMART metrics and system status.
    public func evaluateHealthStatus(
        smart: DiskSmartAttributes,
        systemSMARTStatus: String,
        surfaceScan: DiskSurfaceScanResult?,
        ioStats: DiskIOStorageStatistics? = nil
    ) -> DiskHealthStatus {
        let sysLower = systemSMARTStatus.lowercased()
        if sysLower.contains("failing") || sysLower.contains("bad") {
            return .critical
        }

        if let scan = surfaceScan, scan.badBlocksCount > 0 {
            return .critical
        }

        if let io = ioStats, (io.readErrors > 0 || io.writeErrors > 0) {
            return .warning
        }

        if smart.isVerified {
            // Pending sectors are active unstable areas -> Critical failure risk
            if smart.pendingSectors > 0 {
                return .critical
            }

            // Reallocated bad sectors threshold
            if smart.reallocatedSectors >= 10 {
                return .critical
            }

            if smart.reallocatedSectors > 0 || smart.readErrorsCount > 0 {
                return .warning
            }

            return .healthy
        }

        // If SMART is unverified, but a surface scan was performed:
        if let scan = surfaceScan, scan.passed {
            return .healthy
        }

        // If system SMART explicitly verified (internal drives)
        if sysLower.contains("verified") {
            return .healthy
        }

        // If low-level macOS storage driver reports zero errors and has performed real I/O operations:
        if let io = ioStats, io.isFaultFree, io.readOps > 0 {
            return .healthy
        }

        return .unknown
    }

    // MARK: - On-Device File Parser & Serializer

    /// Reads diagnostic file from /iPod_Control/Device/HDSMARTData.txt or /iPod_Control/MonoPod/HDSMARTData.txt.
    public func readDeviceDiagnosticFile(mountPath: URL) -> DiskSmartAttributes? {
        let deviceDir = mountPath.appendingPathComponent("iPod_Control/Device", isDirectory: true)
        let monoPodDir = mountPath.appendingPathComponent("iPod_Control/MonoPod", isDirectory: true)
        let candidates = [
            deviceDir.appendingPathComponent("HDSMARTData.txt"),
            monoPodDir.appendingPathComponent("HDSMARTData.txt"),
            deviceDir.appendingPathComponent("hdsmartdata.txt"),
            monoPodDir.appendingPathComponent("hdsmartdata.txt"),
            deviceDir.appendingPathComponent("HDSMARTData"),
            deviceDir.appendingPathComponent("Diagnostic.log")
        ]

        for fileURL in candidates {
            guard FileManager.default.fileExists(atPath: fileURL.path),
                  let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
                continue
            }
            if let parsed = parseDiagnosticLog(content: content) {
                return parsed
            }
        }
        return nil
    }

    /// Parses text output matching iPod diagnostic mode HDSMARTData.
    public func parseDiagnosticLog(content: String) -> DiskSmartAttributes? {
        var retracts = 0
        var reallocs = 0
        var pending = 0
        var hours = 0
        var startStops = 0
        var tempCurrent: Int? = nil
        var tempMin: Int? = nil
        var tempMax: Int? = nil
        var foundAny = false

        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !trimmed.hasPrefix("#") else { continue }

            let lower = trimmed.lowercased()

            // Retracts: <val>
            if lower.hasPrefix("retract") {
                if let val = extractTrailingInt(from: trimmed) {
                    retracts = val
                    foundAny = true
                }
            }
            // Reallocs / Reallocated: <val>
            else if lower.hasPrefix("realloc") {
                if let val = extractTrailingInt(from: trimmed) {
                    reallocs = val
                    foundAny = true
                }
            }
            // Pending Sectors: <val>
            else if lower.hasPrefix("pending") {
                if let val = extractTrailingInt(from: trimmed) {
                    pending = val
                    foundAny = true
                }
            }
            // PowerOn Hours: <val>
            else if lower.hasPrefix("poweron") || lower.hasPrefix("power on") || lower.hasPrefix("hours") {
                if let val = extractTrailingInt(from: trimmed) {
                    hours = val
                    foundAny = true
                }
            }
            // Start/Stops: <val>
            else if lower.hasPrefix("start") || lower.hasPrefix("start/stop") {
                if let val = extractTrailingInt(from: trimmed) {
                    startStops = val
                    foundAny = true
                }
            }
            // Temp: Current <val>c Min <val>c Max <val>c
            else if lower.hasPrefix("temp") {
                parseTemperatureLine(line: trimmed, current: &tempCurrent, min: &tempMin, max: &tempMax)
                foundAny = true
            }
        }

        guard foundAny else { return nil }

        return DiskSmartAttributes(
            reallocatedSectors: reallocs,
            pendingSectors: pending,
            powerOnHours: hours,
            temperatureCelsius: tempCurrent,
            temperatureMinCelsius: tempMin,
            temperatureMaxCelsius: tempMax,
            retractsCount: retracts,
            startStopCycles: startStops,
            readErrorsCount: 0,
            timestamp: Date(),
            source: .deviceDiagnosticLog
        )
    }

    private func extractTrailingInt(from line: String) -> Int? {
        let components = line.split(whereSeparator: { $0 == ":" || $0 == "=" || $0 == " " })
        for item in components.reversed() {
            let cleaned = item.trimmingCharacters(in: CharacterSet.decimalDigits.inverted)
            if let number = Int(cleaned) {
                return number
            }
        }
        return nil
    }

    private func parseTemperatureLine(line: String, current: inout Int?, min: inout Int?, max: inout Int?) {
        let parts = line.split(separator: " ").map { String($0) }
        var i = 0
        while i < parts.count {
            let token = parts[i].lowercased()
            if (token == "current" || token == "cur") && i + 1 < parts.count {
                current = extractTrailingInt(from: parts[i + 1])
                i += 1
            } else if token == "min" && i + 1 < parts.count {
                min = extractTrailingInt(from: parts[i + 1])
                i += 1
            } else if token == "max" && i + 1 < parts.count {
                max = extractTrailingInt(from: parts[i + 1])
                i += 1
            } else if current == nil, let val = extractTrailingInt(from: parts[i]) {
                current = val
            }
            i += 1
        }
    }

    /// Serializes S.M.A.R.T. diagnostic attributes into text format compatible with iPod diagnostics.
    public func serializeDiagnosticLog(
        attributes: DiskSmartAttributes,
        technology: DiskStorageTechnology,
        health: DiskHealthStatus
    ) -> String {
        let formatter = ISO8601DateFormatter()
        let timestamp = formatter.string(from: attributes.timestamp)

        var lines: [String] = []
        lines.append("# MonoPod iPod Disk S.M.A.R.T. Diagnostic Report")
        lines.append("# Generated: \(timestamp)")
        lines.append("# Technology: \(technology.rawValue)")
        lines.append("# HealthStatus: \(health.rawValue)")
        lines.append("Retracts: \(attributes.retractsCount)")
        lines.append("Reallocs: \(attributes.reallocatedSectors)")
        lines.append("Pending Sectors: \(attributes.pendingSectors)")
        lines.append("PowerOn Hours: \(attributes.powerOnHours)")
        lines.append("Start/Stops: \(attributes.startStopCycles)")

        let curT = attributes.temperatureCelsius ?? 0
        let minT = attributes.temperatureMinCelsius ?? curT
        let maxT = attributes.temperatureMaxCelsius ?? curT
        lines.append("Temp: Current \(curT)c Min \(minT)c Max \(maxT)c")

        return lines.joined(separator: "\n") + "\n"
    }

    /// Writes diagnostic report to /iPod_Control/Device/HDSMARTData.txt and /iPod_Control/MonoPod/HDSMARTData.txt.
    public func saveDeviceDiagnosticFile(
        attributes: DiskSmartAttributes,
        technology: DiskStorageTechnology,
        health: DiskHealthStatus,
        mountPath: URL
    ) throws {
        let deviceDir = mountPath.appendingPathComponent("iPod_Control/Device", isDirectory: true)
        let monoPodDir = mountPath.appendingPathComponent("iPod_Control/MonoPod", isDirectory: true)
        let content = serializeDiagnosticLog(attributes: attributes, technology: technology, health: health)

        var savedAtLeastOnce = false
        var lastError: Error?

        for dir in [deviceDir, monoPodDir] {
            do {
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let fileURL = dir.appendingPathComponent("HDSMARTData.txt")
                try content.write(to: fileURL, atomically: true, encoding: .utf8)
                savedAtLeastOnce = true
            } catch {
                lastError = error
            }
        }

        if !savedAtLeastOnce, let err = lastError {
            throw err
        }
    }

    // MARK: - IOKit Storage Driver Kernel Statistics

    public typealias IOStorageStatistics = DiskIOStorageStatistics

    /// Queries low-level I/O statistics from IOBlockStorageDriver via IOKit.
    public func queryIOKitStatistics(bsdDisk: String) -> DiskIOStorageStatistics? {
        let cleanBsd = bsdDisk.replacingOccurrences(of: "/dev/", with: "")
        guard !cleanBsd.isEmpty else { return nil }
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, cleanBsd) as NSMutableDictionary? else { return nil }

        let mediaService = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard mediaService != 0 else { return nil }
        defer { IOObjectRelease(mediaService) }

        var current = mediaService
        IOObjectRetain(current)
        defer { IOObjectRelease(current) }

        var driverService: io_object_t = 0
        while current != 0 {
            var parent: io_object_t = 0
            let kr = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            if kr != KERN_SUCCESS || parent == 0 { break }

            var className = [CChar](repeating: 0, count: 128)
            IOObjectGetClass(parent, &className)
            let name = className.withUnsafeBufferPointer { ptr in
                ptr.baseAddress.map { String(cString: $0) } ?? ""
            }
            if name == "IOBlockStorageDriver" {
                driverService = parent
                break
            }

            IOObjectRelease(current)
            current = parent
        }

        guard driverService != 0 else { return nil }
        defer { IOObjectRelease(driverService) }

        guard let statsProp = IORegistryEntryCreateCFProperty(driverService, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        let readErrors = (statsProp["Errors (Read)"] as? NSNumber)?.intValue ?? 0
        let writeErrors = (statsProp["Errors (Write)"] as? NSNumber)?.intValue ?? 0
        let readRetries = (statsProp["Retries (Read)"] as? NSNumber)?.intValue ?? 0
        let writeRetries = (statsProp["Retries (Write)"] as? NSNumber)?.intValue ?? 0
        let bytesRead = (statsProp["Bytes (Read)"] as? NSNumber)?.int64Value ?? 0
        let bytesWritten = (statsProp["Bytes (Write)"] as? NSNumber)?.int64Value ?? 0
        let readOps = (statsProp["Operations (Read)"] as? NSNumber)?.intValue ?? 0
        let writeOps = (statsProp["Operations (Write)"] as? NSNumber)?.intValue ?? 0
        let totalReadTime = (statsProp["Total Time (Read)"] as? NSNumber)?.int64Value ?? 0
        let totalWriteTime = (statsProp["Total Time (Write)"] as? NSNumber)?.int64Value ?? 0

        return DiskIOStorageStatistics(
            readErrors: readErrors,
            writeErrors: writeErrors,
            readRetries: readRetries,
            writeRetries: writeRetries,
            bytesRead: bytesRead,
            bytesWritten: bytesWritten,
            readOps: readOps,
            writeOps: writeOps,
            totalReadTimeNs: totalReadTime,
            totalWriteTimeNs: totalWriteTime
        )
    }

    // MARK: - macOS diskutil & smartctl Integration

    /// Queries `diskutil info -plist <mountPath>` on macOS.
    public func queryDiskutilInfo(for mountPath: URL) -> (
        bsdName: String,
        wholeDisk: String,
        mediaName: String,
        busProtocol: String,
        isSolidState: Bool,
        smartStatus: String,
        smartDict: [String: Any]
    ) {
        let process = Process()
        process.executableURL = diskutilURL
        process.arguments = ["info", "-plist", mountPath.path]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
                return ("", "", "", "USB", false, "Not Supported", [:])
            }

            let bsd = plist["DeviceIdentifier"] as? String ?? ""
            let whole = plist["ParentWholeDisk"] as? String ?? bsd
            let media = plist["MediaName"] as? String ?? plist["IORegistryEntryName"] as? String ?? ""
            let bus = plist["BusProtocol"] as? String ?? "USB"
            let ssd = plist["SolidState"] as? Bool ?? false
            let status = plist["SMARTStatus"] as? String ?? "Not Supported"
            let dict = plist["SMARTDeviceSpecificKeysMayVaryNotGuaranteed"] as? [String: Any] ?? [:]

            return (bsd, whole, media, bus, ssd, status, dict)
        } catch {
            return ("", "", "", "USB", false, "Not Supported", [:])
        }
    }

    /// Queries `smartctl` utility if installed on macOS.
    public func querySmartctl(bsdDisk: String) -> DiskSmartAttributes? {
        guard let executablePath = smartctlCandidatePaths.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
            return nil
        }

        let diskTarget = bsdDisk.hasPrefix("/dev/") ? bsdDisk : "/dev/\(bsdDisk)"

        // Try standard json query first, then -d sat
        let argSets: [[String]] = [
            ["-j", "-a", diskTarget],
            ["-j", "-a", "-d", "sat", diskTarget],
            ["-j", "-a", "-d", "usbcypress", diskTarget]
        ]

        for args in argSets {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = args
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()

            guard (try? process.run()) != nil else { continue }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()

            if let parsed = parseSmartctlJSON(data: data) {
                return parsed
            }
        }
        return nil
    }

    /// Parses smartctl JSON output structure.
    public func parseSmartctlJSON(data: Data) -> DiskSmartAttributes? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        var reallocs = 0
        var pending = 0
        var hours = 0
        var temp: Int? = nil
        var retracts = 0
        var startStops = 0

        // Parse temperature block
        if let tempBlock = json["temperature"] as? [String: Any],
           let current = tempBlock["current"] as? Int {
            temp = current
        }

        // Parse power_on_time block
        if let powerBlock = json["power_on_time"] as? [String: Any],
           let h = powerBlock["hours"] as? Int {
            hours = h
        }

        // Parse ata_smart_attributes table
        if let ataAttributes = json["ata_smart_attributes"] as? [String: Any],
           let table = ataAttributes["table"] as? [[String: Any]] {
            for entry in table {
                let id = entry["id"] as? Int ?? 0
                let raw = (entry["raw"] as? [String: Any])?["value"] as? Int ?? 0

                switch id {
                case 5: // Reallocated Sector Count
                    reallocs = raw
                case 197: // Current Pending Sector Count
                    pending = raw
                case 9: // Power On Hours
                    if hours == 0 { hours = raw }
                case 194: // Temperature Celsius
                    if temp == nil { temp = raw }
                case 4, 12: // Start Stop / Power Cycles
                    if startStops == 0 { startStops = raw }
                case 193: // Load/Unload Cycles or Retracts
                    if retracts == 0 { retracts = raw }
                default:
                    break
                }
            }
            return DiskSmartAttributes(
                reallocatedSectors: reallocs,
                pendingSectors: pending,
                powerOnHours: hours,
                temperatureCelsius: temp,
                temperatureMinCelsius: nil,
                temperatureMaxCelsius: nil,
                retractsCount: retracts,
                startStopCycles: startStops,
                readErrorsCount: 0,
                timestamp: Date(),
                source: .hardwareDirect
            )
        }

        return nil
    }

    // MARK: - Surface & Sector Integrity Read Scanner

    /// Performs safe, read-only block integrity benchmarking on the iPod volume.
    public func performSurfaceScan(
        mountPath: URL,
        sampleBlocks: Int = 30,
        onProgress: @Sendable (Double, String) -> Void
    ) async throws -> DiskSurfaceScanResult {
        let startTime = CFAbsoluteTimeGetCurrent()

        // Find candidate files on disk to sample read blocks across storage
        let fileManager = FileManager.default
        var candidateURLs: [URL] = []

        // 1. Check iPod_Control/Music across subfolders F00..F49 (where actual music tracks reside)
        let musicURL = mountPath.appendingPathComponent("iPod_Control/Music", isDirectory: true)
        if let subdirs = try? fileManager.contentsOfDirectory(at: musicURL, includingPropertiesForKeys: nil, options: []) {
            for dir in subdirs {
                if let files = try? fileManager.contentsOfDirectory(
                    at: dir,
                    includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                    options: []
                ) {
                    for file in files {
                        if let vals = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                           vals.isRegularFile == true,
                           let size = vals.fileSize,
                           size > 16384 {
                            candidateURLs.append(file)
                        }
                    }
                }
                if candidateURLs.count >= sampleBlocks * 2 { break }
            }
        }

        // 2. Also check key iPod database and artwork files
        let databaseCandidates = [
            mountPath.appendingPathComponent("iPod_Control/iTunes/iTunesDB"),
            mountPath.appendingPathComponent("iPod_Control/Artwork/ArtworkDB"),
            mountPath.appendingPathComponent("iPod_Control/iTunes/iTunesSD"),
            mountPath.appendingPathComponent("iPod_Control/Device/SysInfo")
        ]
        for dbURL in databaseCandidates {
            if fileManager.fileExists(atPath: dbURL.path) {
                candidateURLs.append(dbURL)
            }
        }

        // 3. Fallback: general directory scan (without skipsHiddenFiles)
        if candidateURLs.isEmpty {
            let enumerator = fileManager.enumerator(
                at: mountPath,
                includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                options: []
            )
            while let fileURL = enumerator?.nextObject() as? URL {
                guard let values = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                      values.isRegularFile == true,
                      let size = values.fileSize,
                      size > 16384 else { continue }
                candidateURLs.append(fileURL)
                if candidateURLs.count >= sampleBlocks * 2 { break }
            }
        }

        let targetSamples = min(sampleBlocks, max(1, candidateURLs.count))
        var latenciesMs: [Double] = []
        var totalBytesRead: Int64 = 0
        var badBlocks = 0

        let blockSize = 131072 // 128 KB blocks

        for i in 0..<targetSamples {
            guard !Task.isCancelled else { break }

            let url = candidateURLs.isEmpty ? mountPath : candidateURLs[i % max(1, candidateURLs.count)]
            let progress = Double(i) / Double(targetSamples)
            let status = "Verificando bloco \(i + 1)/\(targetSamples): \(url.lastPathComponent)"
            onProgress(progress, status)

            let blockStart = CFAbsoluteTimeGetCurrent()
            do {
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }

                // Read 128 KB block
                let data = try handle.read(upToCount: blockSize) ?? Data()
                let elapsedMs = (CFAbsoluteTimeGetCurrent() - blockStart) * 1000.0
                latenciesMs.append(elapsedMs)
                totalBytesRead += Int64(data.count)

                // Brief pause to prevent saturating USB bus
                try? await Task.sleep(for: .milliseconds(15))
            } catch {
                badBlocks += 1
                latenciesMs.append(250.0) // Timeout latency penalty
            }
        }

        let totalDuration = max(0.01, CFAbsoluteTimeGetCurrent() - startTime)
        let avgLatency = latenciesMs.isEmpty ? 0.0 : latenciesMs.reduce(0, +) / Double(latenciesMs.count)
        let maxLatency = latenciesMs.max() ?? 0.0
        let speedMBps = (Double(totalBytesRead) / (1024.0 * 1024.0)) / totalDuration

        let passed = (badBlocks == 0)

        onProgress(1.0, passed ? "Varredura concluída com 100% de integridade." : "Varredura concluída com falhas de leitura.")

        return DiskSurfaceScanResult(
            totalBlocksTested: targetSamples,
            badBlocksCount: badBlocks,
            averageLatencyMs: avgLatency,
            maxLatencyMs: maxLatency,
            readSpeedMBps: speedMBps,
            durationSeconds: totalDuration,
            passed: passed,
            timestamp: Date()
        )
    }
}
