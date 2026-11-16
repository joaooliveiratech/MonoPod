import Testing
import Foundation
@testable import MonoPod

@Suite("DiskHealthTests")
struct DiskHealthTests {

    @Test("Parse authentic iPod Classic HDSMARTData text output")
    func testParseAuthenticHDSMARTData() {
        let sampleLog = """
        # iPod Diagnostic Output
        Retracts: 14
        Reallocs: 0
        Pending Sectors: 0
        PowerOn Hours: 842
        Start/Stops: 3200
        Temp: Current 31c Min 18c Max 46c
        """

        let attributes = DiskHealthService.shared.parseDiagnosticLog(content: sampleLog)
        #expect(attributes != nil)
        guard let attr = attributes else { return }

        #expect(attr.retractsCount == 14)
        #expect(attr.reallocatedSectors == 0)
        #expect(attr.pendingSectors == 0)
        #expect(attr.powerOnHours == 842)
        #expect(attr.startStopCycles == 3200)
        #expect(attr.temperatureCelsius == 31)
        #expect(attr.temperatureMinCelsius == 18)
        #expect(attr.temperatureMaxCelsius == 46)

        let health = DiskHealthService.shared.evaluateHealthStatus(
            smart: attr,
            systemSMARTStatus: "Verified",
            surfaceScan: nil
        )
        #expect(health == .healthy)
    }

    @Test("Parse failing HDD with critical pending sectors and high reallocs")
    func testParseFailingHDD() {
        let failingLog = """
        Retracts: 182
        Reallocs: 48
        Pending Sectors: 12
        PowerOn Hours: 4120
        Start/Stops: 12900
        Temp: Current 49c Min 20c Max 55c
        """

        let attributes = DiskHealthService.shared.parseDiagnosticLog(content: failingLog)
        #expect(attributes != nil)
        guard let attr = attributes else { return }

        #expect(attr.reallocatedSectors == 48)
        #expect(attr.pendingSectors == 12)
        #expect(attr.temperatureCelsius == 49)

        let health = DiskHealthService.shared.evaluateHealthStatus(
            smart: attr,
            systemSMARTStatus: "Verified",
            surfaceScan: nil
        )
        #expect(health == .critical)

        let report = DiskDiagnosticReport(
            volumeMountPath: URL(fileURLWithPath: "/Volumes/iPod"),
            deviceModel: "iPod Classic",
            storageTechnology: .mechanicalHDD,
            healthStatus: health,
            smartAttributes: attr
        )

        let ptRecs = report.recommendations(isPortuguese: true)
        #expect(ptRecs.contains { $0.contains("URGENTE") || $0.contains("pendentes") })
        #expect(ptRecs.contains { $0.contains("IMEDIATO") || $0.contains("backup") || $0.contains("iFlash") })

        let enRecs = report.recommendations(isPortuguese: false)
        #expect(enRecs.contains { $0.contains("URGENT") || $0.contains("pending") })
    }

    @Test("Evaluate warning state when reallocs are present without pending sectors")
    func testEvaluateWarningState() {
        let warningLog = """
        Retracts: 25
        Reallocs: 4
        Pending Sectors: 0
        PowerOn Hours: 1200
        Start/Stops: 4000
        Temp: Current 28c Min 15c Max 40c
        """

        let attributes = DiskHealthService.shared.parseDiagnosticLog(content: warningLog)
        #expect(attributes != nil)
        guard let attr = attributes else { return }

        let health = DiskHealthService.shared.evaluateHealthStatus(
            smart: attr,
            systemSMARTStatus: "Verified",
            surfaceScan: nil
        )
        #expect(health == .warning)
    }

    @Test("Serialize and deserialize diagnostic log roundtrip")
    func testSerializationRoundtrip() {
        let original = DiskSmartAttributes(
            reallocatedSectors: 2,
            pendingSectors: 0,
            powerOnHours: 350,
            temperatureCelsius: 29,
            temperatureMinCelsius: 16,
            temperatureMaxCelsius: 38,
            retractsCount: 8,
            startStopCycles: 920,
            readErrorsCount: 0,
            timestamp: Date(),
            source: .deviceDiagnosticLog
        )

        let serialized = DiskHealthService.shared.serializeDiagnosticLog(
            attributes: original,
            technology: .flashMod,
            health: .healthy
        )

        #expect(serialized.contains("Reallocs: 2"))
        #expect(serialized.contains("PowerOn Hours: 350"))
        #expect(serialized.contains("Temp: Current 29c"))

        let parsed = DiskHealthService.shared.parseDiagnosticLog(content: serialized)
        #expect(parsed != nil)
        guard let p = parsed else { return }

        #expect(p.reallocatedSectors == 2)
        #expect(p.pendingSectors == 0)
        #expect(p.powerOnHours == 350)
        #expect(p.temperatureCelsius == 29)
        #expect(p.temperatureMinCelsius == 16)
        #expect(p.temperatureMaxCelsius == 38)
        #expect(p.retractsCount == 8)
        #expect(p.startStopCycles == 920)
    }

    @Test("Detect Flash Mod vs Mechanical HDD technology")
    func testDetectStorageTechnology() {
        let service = DiskHealthService.shared
        let dummySmart = DiskSmartAttributes()

        // 1. Solid state flag is explicitly true
        let techSSD = service.detectStorageTechnology(
            mediaName: "Disk Device",
            totalBytes: 80_000_000_000,
            isSolidState: true,
            smart: dummySmart,
            deviceModel: "iPod Classic"
        )
        #expect(techSSD == .flashMod)

        // 2. Media name contains iFlash / SD
        let techIFlash = service.detectStorageTechnology(
            mediaName: "iFlash-Quad SD Adapter",
            totalBytes: 128_000_000_000,
            isSolidState: false,
            smart: dummySmart,
            deviceModel: "iPod Classic"
        )
        #expect(techIFlash == .flashMod)

        // 3. Huge capacity (> 160 GB, e.g. 512 GB)
        let tech512GB = service.detectStorageTechnology(
            mediaName: "Generic Storage Device",
            totalBytes: 512_000_000_000,
            isSolidState: false,
            smart: dummySmart,
            deviceModel: "iPod Classic (160GB)"
        )
        #expect(tech512GB == .flashMod)

        // 4. Toshiba 1.8" mechanical HDD signature
        let techToshiba = service.detectStorageTechnology(
            mediaName: "TOSHIBA MK1634GAL",
            totalBytes: 160_000_000_000,
            isSolidState: false,
            smart: dummySmart,
            deviceModel: "iPod Classic"
        )
        #expect(techToshiba == .mechanicalHDD)

        // 5. iPod Nano is always flash
        let techNano = service.detectStorageTechnology(
            mediaName: "Apple iPod Media",
            totalBytes: 8_000_000_000,
            isSolidState: false,
            smart: dummySmart,
            deviceModel: "iPod Nano (3rd Gen)"
        )
        #expect(techNano == .flashMod)
    }

    @Test("Write and read device diagnostic file in iPod directory structure")
    func testSaveAndReadDeviceDiagnosticFile() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let attributes = DiskSmartAttributes(
            reallocatedSectors: 0,
            pendingSectors: 0,
            powerOnHours: 145,
            temperatureCelsius: 27,
            temperatureMinCelsius: 19,
            temperatureMaxCelsius: 35,
            retractsCount: 3,
            startStopCycles: 180,
            readErrorsCount: 0,
            source: .manualDiagnosticEntry
        )

        try DiskHealthService.shared.saveDeviceDiagnosticFile(
            attributes: attributes,
            technology: .flashMod,
            health: .healthy,
            mountPath: tempDir
        )

        let loaded = DiskHealthService.shared.readDeviceDiagnosticFile(mountPath: tempDir)
        #expect(loaded != nil)
        guard let l = loaded else { return }

        #expect(l.reallocatedSectors == 0)
        #expect(l.pendingSectors == 0)
        #expect(l.powerOnHours == 145)
        #expect(l.temperatureCelsius == 27)
        #expect(l.retractsCount == 3)
    }

    @Test("Surface read scan benchmarks simulated volume")
    func testSurfaceReadScan() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sampleDir = tempDir.appendingPathComponent("iPod_Control/Music/F00", isDirectory: true)
        try FileManager.default.createDirectory(at: sampleDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Create a test file of 128 KB
        let testData = Data(repeating: 0x55, count: 131072)
        try testData.write(to: sampleDir.appendingPathComponent("track.mp3"))

        let scanResult = try await DiskHealthService.shared.performSurfaceScan(
            mountPath: tempDir,
            sampleBlocks: 5
        ) { _, _ in }

        #expect(scanResult.totalBlocksTested >= 1)
        #expect(scanResult.badBlocksCount == 0)
        #expect(scanResult.passed == true)
        #expect(scanResult.averageLatencyMs >= 0.0)
    }

    @Test("Attributes formatting and human-readable representations")
    func testFormattingHelpers() {
        let attr = DiskSmartAttributes(
            reallocatedSectors: 0,
            pendingSectors: 0,
            powerOnHours: 240,
            temperatureCelsius: 32,
            temperatureMinCelsius: 18,
            temperatureMaxCelsius: 42
        )

        let hoursPT = attr.formattedPowerOnHours(isPortuguese: true)
        #expect(hoursPT.contains("240 hrs (~10 dias)"))

        let hoursEN = attr.formattedPowerOnHours(isPortuguese: false)
        #expect(hoursEN.contains("240 hrs (~10 days)"))

        #expect(attr.formattedTemperature == "32 °C (89 °F)")
        #expect(attr.formattedTempRange == "Min: 18 °C / Max: 42 °C")
    }

    @Test("Unverified attributes return placeholder dashes and unknown health status")
    func testUnverifiedAttributesDisplay() {
        let unverified = DiskSmartAttributes.unverified
        #expect(!unverified.isVerified)

        #expect(unverified.formattedPowerOnHours(isPortuguese: true) == "—")
        #expect(unverified.formattedPowerOnHours(isPortuguese: false) == "—")
        #expect(unverified.formattedTemperature == "—")
        #expect(unverified.formattedTempRange == nil)

        let status = DiskHealthService.shared.evaluateHealthStatus(
            smart: unverified,
            systemSMARTStatus: "Not Supported",
            surfaceScan: nil
        )
        #expect(status == .unknown)

        let report = DiskDiagnosticReport(
            volumeMountPath: URL(fileURLWithPath: "/Volumes/iPod"),
            deviceModel: "iPod Classic",
            storageTechnology: .mechanicalHDD,
            healthStatus: status,
            smartAttributes: unverified
        )
        let recs = report.recommendations(isPortuguese: true)
        #expect(recs.contains { $0.contains("Varredura de Superfície") || $0.contains("Modo de Diagnóstico") })
    }

    @Test("Evaluate health status transition with surface scan result")
    func testEvaluateHealthStatusWithSurfaceScan() {
        let unverified = DiskSmartAttributes.unverified

        // Passed surface scan elevates unverified state to healthy
        let passedScan = DiskSurfaceScanResult(
            totalBlocksTested: 30,
            badBlocksCount: 0,
            averageLatencyMs: 1.2,
            maxLatencyMs: 4.5,
            readSpeedMBps: 22.0,
            durationSeconds: 1.5,
            passed: true
        )
        let passedHealth = DiskHealthService.shared.evaluateHealthStatus(
            smart: unverified,
            systemSMARTStatus: "Not Supported",
            surfaceScan: passedScan
        )
        #expect(passedHealth == .healthy)

        // Failed surface scan elevates unverified state to critical
        let failedScan = DiskSurfaceScanResult(
            totalBlocksTested: 30,
            badBlocksCount: 2,
            averageLatencyMs: 15.0,
            maxLatencyMs: 250.0,
            readSpeedMBps: 8.0,
            durationSeconds: 3.0,
            passed: false
        )
        let failedHealth = DiskHealthService.shared.evaluateHealthStatus(
            smart: unverified,
            systemSMARTStatus: "Not Supported",
            surfaceScan: failedScan
        )
        #expect(failedHealth == .critical)
    }

    @Test("Evaluate health status with verified SMART attributes")
    func testEvaluateHealthStatusWithVerifiedSMART() {
        // 1. Healthy: 0 reallocs, 0 pending
        let healthySmart = DiskSmartAttributes(
            isVerified: true,
            reallocatedSectors: 0,
            pendingSectors: 0,
            powerOnHours: 100
        )
        #expect(DiskHealthService.shared.evaluateHealthStatus(smart: healthySmart, systemSMARTStatus: "Verified", surfaceScan: nil) == .healthy)

        // 2. Warning: 3 reallocs, 0 pending
        let warningSmart = DiskSmartAttributes(
            isVerified: true,
            reallocatedSectors: 3,
            pendingSectors: 0,
            powerOnHours: 500
        )
        #expect(DiskHealthService.shared.evaluateHealthStatus(smart: warningSmart, systemSMARTStatus: "Verified", surfaceScan: nil) == .warning)

        // 3. Critical: >= 10 reallocs
        let criticalReallocs = DiskSmartAttributes(
            isVerified: true,
            reallocatedSectors: 15,
            pendingSectors: 0,
            powerOnHours: 1200
        )
        #expect(DiskHealthService.shared.evaluateHealthStatus(smart: criticalReallocs, systemSMARTStatus: "Verified", surfaceScan: nil) == .critical)

        // 4. Critical: > 0 pending sectors
        let criticalPending = DiskSmartAttributes(
            isVerified: true,
            reallocatedSectors: 0,
            pendingSectors: 1,
            powerOnHours: 800
        )
        #expect(DiskHealthService.shared.evaluateHealthStatus(smart: criticalPending, systemSMARTStatus: "Verified", surfaceScan: nil) == .critical)
    }

    @Test("Kernel I/O storage statistics model and health evaluation")
    func testKernelIOStorageStatistics() {
        let faultFreeIO = DiskIOStorageStatistics(
            readErrors: 0,
            writeErrors: 0,
            readRetries: 0,
            writeRetries: 0,
            bytesRead: 24_000_000,
            bytesWritten: 1_200_000,
            readOps: 600,
            writeOps: 150
        )
        #expect(faultFreeIO.isFaultFree == true)
        #expect(faultFreeIO.totalErrors == 0)

        // Fault-free I/O with verified reads elevates unverified SMART to healthy
        let unverified = DiskSmartAttributes.unverified
        let health = DiskHealthService.shared.evaluateHealthStatus(
            smart: unverified,
            systemSMARTStatus: "Not Supported",
            surfaceScan: nil,
            ioStats: faultFreeIO
        )
        #expect(health == .healthy)

        // I/O with errors triggers warning
        let faultyIO = DiskIOStorageStatistics(
            readErrors: 2,
            writeErrors: 0,
            readRetries: 1,
            writeRetries: 0,
            bytesRead: 10_000,
            bytesWritten: 0,
            readOps: 50,
            writeOps: 0
        )
        #expect(faultyIO.isFaultFree == false)
        #expect(faultyIO.totalErrors == 3)

        let faultyHealth = DiskHealthService.shared.evaluateHealthStatus(
            smart: unverified,
            systemSMARTStatus: "Not Supported",
            surfaceScan: nil,
            ioStats: faultyIO
        )
        #expect(faultyHealth == .warning)
    }
}
