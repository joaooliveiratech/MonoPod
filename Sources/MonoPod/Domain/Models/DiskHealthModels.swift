import Foundation
import SwiftUI

/// Overall health evaluation of the iPod disk storage.
public enum DiskHealthStatus: String, Sendable, CaseIterable {
    case healthy = "healthy"
    case warning = "warning"
    case critical = "critical"
    case unknown = "unknown"

    public func localizedTitle(isPortuguese: Bool) -> String {
        switch self {
        case .healthy:
            return isPortuguese ? "100% Saudável / Íntegro" : "100% Healthy / Good"
        case .warning:
            return isPortuguese ? "Atenção: Setores Reallocados" : "Warning: Reallocated Sectors"
        case .critical:
            return isPortuguese ? "Crítico: Falha Iminente do HD" : "Critical: Impending Drive Failure"
        case .unknown:
            return isPortuguese ? "Diagnóstico Pendente" : "Diagnosis Pending"
        }
    }

    public var systemIcon: String {
        switch self {
        case .healthy: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .critical: return "xmark.octagon.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }

    public var color: Color {
        switch self {
        case .healthy: return .green
        case .warning: return .orange
        case .critical: return .red
        case .unknown: return .secondary
        }
    }
}

/// Underlying storage technology installed in the iPod.
public enum DiskStorageTechnology: String, Sendable, CaseIterable {
    case flashMod = "flashMod"
    case mechanicalHDD = "mechanicalHDD"
    case unknown = "unknown"

    public func displayName(isPortuguese: Bool) -> String {
        switch self {
        case .flashMod:
            return isPortuguese ? "Adaptador Flash / SD Card (iFlash)" : "Flash Mod / SD Card (iFlash)"
        case .mechanicalHDD:
            return isPortuguese ? "HD Mecânico Original (1.8\" HDD)" : "Original Mechanical Drive (1.8\" HDD)"
        case .unknown:
            return isPortuguese ? "Armazenamento Interno" : "Internal Storage"
        }
    }

    public var systemIcon: String {
        switch self {
        case .flashMod: return "sdcard.fill"
        case .mechanicalHDD: return "internaldrive.fill"
        case .unknown: return "internaldrive"
        }
    }

    public func descriptionText(isPortuguese: Bool) -> String {
        switch self {
        case .flashMod:
            return isPortuguese
                ? "Adaptador iFlash ou cartão SD/CF instalado. Silencioso, sem partes móveis e 100% resistente a impactos."
                : "iFlash or SD/CF memory card adapter installed. Silent, zero moving parts, and 100% shock-resistant."
        case .mechanicalHDD:
            return isPortuguese
                ? "Disco rígido mecânico original de 1.8 polegadas com pratos magnéticos rotativos e cabeças móveis de leitura."
                : "Original 1.8-inch mechanical hard drive with spinning magnetic platters and moving actuator heads."
        case .unknown:
            return isPortuguese
                ? "Mídia de armazenamento padrão conectada via barramento USB/FireWire."
                : "Standard storage media connected via USB/FireWire bus."
        }
    }
}

/// Source from which the S.M.A.R.T. / health attributes were gathered.
public enum SmartDataSource: String, Sendable {
    case hardwareDirect = "hardwareDirect"
    case diskutilSystem = "diskutilSystem"
    case deviceDiagnosticLog = "deviceDiagnosticLog"
    case manualDiagnosticEntry = "manualDiagnosticEntry"
    case surfaceScan = "surfaceScan"

    public func localizedLabel(isPortuguese: Bool) -> String {
        switch self {
        case .hardwareDirect:
            return isPortuguese ? "Comandos Diretos de Hardware (S.M.A.R.T.)" : "Direct Hardware Commands (S.M.A.R.T.)"
        case .diskutilSystem:
            return isPortuguese ? "Subsistema de Armazenamento macOS" : "macOS Storage Subsystem"
        case .deviceDiagnosticLog:
            return isPortuguese ? "Registro de Diagnóstico do iPod (HDSMARTData)" : "iPod Diagnostic Log (HDSMARTData)"
        case .manualDiagnosticEntry:
            return isPortuguese ? "Entrada Manual (Menu de Diagnóstico do iPod)" : "Manual Input (iPod Diagnostic Screen)"
        case .surfaceScan:
            return isPortuguese ? "Varredura de Superfície de Leitura" : "Read Surface Integrity Scan"
        }
    }
}

/// Detailed S.M.A.R.T. metrics read from the iPod hard disk / flash adapter.
public struct DiskSmartAttributes: Sendable, Hashable {
    /// Whether actual hardware diagnostic / SMART values have been obtained (via smartctl, on-device HDSMARTData.txt, or manual input).
    public var isVerified: Bool

    /// Count of reallocated bad sectors (ID 05 / "Reallocs")
    public var reallocatedSectors: Int

    /// Count of unstable sectors pending reallocation (ID C5 / 197 / "Pending Sectors")
    public var pendingSectors: Int

    /// Power-on hours (ID 09 / "PowerOn Hours")
    public var powerOnHours: Int

    /// Current drive temperature in Celsius (ID C2 / 194 / "Temp: Current")
    public var temperatureCelsius: Int?

    /// Minimum recorded temperature in Celsius ("Temp: Min")
    public var temperatureMinCelsius: Int?

    /// Maximum recorded temperature in Celsius ("Temp: Max")
    public var temperatureMaxCelsius: Int?

    /// Emergency head retract events ("Retracts")
    public var retractsCount: Int

    /// Spindle start/stop or power cycles ("Start/Stops")
    public var startStopCycles: Int

    /// I/O read errors detected during communications
    public var readErrorsCount: Int

    /// I/O read retries detected during communications
    public var readRetriesCount: Int

    /// When these attributes were captured
    public var timestamp: Date

    /// Source of information
    public var source: SmartDataSource

    public init(
        isVerified: Bool = true,
        reallocatedSectors: Int = 0,
        pendingSectors: Int = 0,
        powerOnHours: Int = 0,
        temperatureCelsius: Int? = nil,
        temperatureMinCelsius: Int? = nil,
        temperatureMaxCelsius: Int? = nil,
        retractsCount: Int = 0,
        startStopCycles: Int = 0,
        readErrorsCount: Int = 0,
        readRetriesCount: Int = 0,
        timestamp: Date = Date(),
        source: SmartDataSource = .deviceDiagnosticLog
    ) {
        self.isVerified = isVerified
        self.reallocatedSectors = reallocatedSectors
        self.pendingSectors = pendingSectors
        self.powerOnHours = powerOnHours
        self.temperatureCelsius = temperatureCelsius
        self.temperatureMinCelsius = temperatureMinCelsius
        self.temperatureMaxCelsius = temperatureMaxCelsius
        self.retractsCount = retractsCount
        self.startStopCycles = startStopCycles
        self.readErrorsCount = readErrorsCount
        self.readRetriesCount = readRetriesCount
        self.timestamp = timestamp
        self.source = source
    }

    /// Placeholder representing storage when hardware SMART commands have not been read or logged.
    public static var unverified: DiskSmartAttributes {
        DiskSmartAttributes(
            isVerified: false,
            reallocatedSectors: 0,
            pendingSectors: 0,
            powerOnHours: 0,
            temperatureCelsius: nil,
            temperatureMinCelsius: nil,
            temperatureMaxCelsius: nil,
            retractsCount: 0,
            startStopCycles: 0,
            readErrorsCount: 0,
            readRetriesCount: 0,
            timestamp: Date(),
            source: .diskutilSystem
        )
    }

    public func formattedPowerOnHours(isPortuguese: Bool) -> String {
        guard isVerified else {
            return "—"
        }
        guard powerOnHours > 0 else {
            return isPortuguese ? "Menos de 1 hora" : "Under 1 hour"
        }
        let days = powerOnHours / 24
        if days > 0 {
            let daysText = isPortuguese ? "\(days) dias" : "\(days) days"
            return "\(powerOnHours) hrs (~\(daysText))"
        }
        return "\(powerOnHours) hrs"
    }

    public var formattedTemperature: String {
        guard isVerified, let temp = temperatureCelsius, temp > 0 else { return "—" }
        let fahrenheit = Int(Double(temp) * 1.8 + 32.0)
        return "\(temp) °C (\(fahrenheit) °F)"
    }

    public var formattedTempRange: String? {
        guard isVerified, let minT = temperatureMinCelsius, let maxT = temperatureMaxCelsius, minT > 0, maxT > 0 else {
            return nil
        }
        return "Min: \(minT) °C / Max: \(maxT) °C"
    }
}

/// Result of a real-time surface read integrity benchmark.
public struct DiskSurfaceScanResult: Sendable, Hashable {
    public let totalBlocksTested: Int
    public let badBlocksCount: Int
    public let averageLatencyMs: Double
    public let maxLatencyMs: Double
    public let readSpeedMBps: Double
    public let durationSeconds: Double
    public let passed: Bool
    public let timestamp: Date

    public init(
        totalBlocksTested: Int,
        badBlocksCount: Int,
        averageLatencyMs: Double,
        maxLatencyMs: Double,
        readSpeedMBps: Double,
        durationSeconds: Double,
        passed: Bool,
        timestamp: Date = Date()
    ) {
        self.totalBlocksTested = totalBlocksTested
        self.badBlocksCount = badBlocksCount
        self.averageLatencyMs = averageLatencyMs
        self.maxLatencyMs = maxLatencyMs
        self.readSpeedMBps = readSpeedMBps
        self.durationSeconds = durationSeconds
        self.passed = passed
        self.timestamp = timestamp
    }
}

/// Real-time low-level storage driver statistics gathered directly from macOS kernel (IOBlockStorageDriver).
public struct DiskIOStorageStatistics: Sendable, Hashable {
    public let readErrors: Int
    public let writeErrors: Int
    public let readRetries: Int
    public let writeRetries: Int
    public let bytesRead: Int64
    public let bytesWritten: Int64
    public let readOps: Int
    public let writeOps: Int
    public let totalReadTimeNs: Int64
    public let totalWriteTimeNs: Int64

    public init(
        readErrors: Int = 0,
        writeErrors: Int = 0,
        readRetries: Int = 0,
        writeRetries: Int = 0,
        bytesRead: Int64 = 0,
        bytesWritten: Int64 = 0,
        readOps: Int = 0,
        writeOps: Int = 0,
        totalReadTimeNs: Int64 = 0,
        totalWriteTimeNs: Int64 = 0
    ) {
        self.readErrors = readErrors
        self.writeErrors = writeErrors
        self.readRetries = readRetries
        self.writeRetries = writeRetries
        self.bytesRead = bytesRead
        self.bytesWritten = bytesWritten
        self.readOps = readOps
        self.writeOps = writeOps
        self.totalReadTimeNs = totalReadTimeNs
        self.totalWriteTimeNs = totalWriteTimeNs
    }

    public var totalErrors: Int {
        readErrors + writeErrors + readRetries + writeRetries
    }

    public var isFaultFree: Bool {
        totalErrors == 0
    }

    public var formattedBytesRead: String {
        ByteCountFormatter.string(fromByteCount: bytesRead, countStyle: .file)
    }

    public var formattedBytesWritten: String {
        ByteCountFormatter.string(fromByteCount: bytesWritten, countStyle: .file)
    }
}

/// Comprehensive diagnostics and S.M.A.R.T. report for an iPod disk.
public struct DiskDiagnosticReport: Sendable, Hashable {
    public var bsdName: String
    public var volumeMountPath: URL
    public var deviceModel: String
    public var serialNumber: String
    public var mediaName: String
    public var busProtocol: String
    public var storageTechnology: DiskStorageTechnology
    public var totalBytes: Int64
    public var freeBytes: Int64
    public var healthStatus: DiskHealthStatus
    public var smartAttributes: DiskSmartAttributes
    public var surfaceScanResult: DiskSurfaceScanResult?
    public var ioStorageStatistics: DiskIOStorageStatistics?

    public init(
        bsdName: String = "",
        volumeMountPath: URL,
        deviceModel: String = "",
        serialNumber: String = "",
        mediaName: String = "",
        busProtocol: String = "USB",
        storageTechnology: DiskStorageTechnology = .unknown,
        totalBytes: Int64 = 0,
        freeBytes: Int64 = 0,
        healthStatus: DiskHealthStatus = .unknown,
        smartAttributes: DiskSmartAttributes = DiskSmartAttributes(),
        surfaceScanResult: DiskSurfaceScanResult? = nil,
        ioStorageStatistics: DiskIOStorageStatistics? = nil
    ) {
        self.bsdName = bsdName
        self.volumeMountPath = volumeMountPath
        self.deviceModel = deviceModel
        self.serialNumber = serialNumber
        self.mediaName = mediaName
        self.busProtocol = busProtocol
        self.storageTechnology = storageTechnology
        self.totalBytes = totalBytes
        self.freeBytes = freeBytes
        self.healthStatus = healthStatus
        self.smartAttributes = smartAttributes
        self.surfaceScanResult = surfaceScanResult
        self.ioStorageStatistics = ioStorageStatistics
    }

    /// Evaluates recommendations based on drive health and technology.
    public func recommendations(isPortuguese: Bool) -> [String] {
        var items: [String] = []

        switch healthStatus {
        case .healthy:
            if storageTechnology == .flashMod {
                items.append(isPortuguese
                    ? "Adaptador iFlash e cartões de memória operando com 100% de integridade, zero setores com falha e velocidade consistente."
                    : "iFlash adapter and memory cards operating at 100% integrity, zero bad sectors, and solid read performance.")
                items.append(isPortuguese
                    ? "Excelente tolerância a vibrações e impactos físicos ao caminhar ou praticar esportes."
                    : "Outstanding tolerance to vibration and physical shocks while walking or exercising.")
            } else {
                items.append(isPortuguese
                    ? "O HD mecânico original está com todos os setores saudáveis (0 Reallocs, 0 Pendentes). Continue aproveitando seu iPod!"
                    : "The original mechanical hard drive has all healthy sectors (0 Reallocs, 0 Pending). Keep enjoying your iPod!")
                items.append(isPortuguese
                    ? "Dica: Evite movimentos bruscos enquanto o disco estiver girando (durante sincronizações ou ao carregar músicas na RAM)."
                    : "Tip: Avoid sudden shocks while the drive platter is spinning (during syncing or buffering tracks into RAM).")
            }

        case .warning:
            items.append(isPortuguese
                ? "Foram detectados \(smartAttributes.reallocatedSectors) setores remapeados (Reallocs). O disco já apresentou setores ilegíveis que foram isolados."
                : "Detected \(smartAttributes.reallocatedSectors) reallocated bad sectors (Reallocs). The drive has already remapped damaged areas.")
            items.append(isPortuguese
                ? "Recomendamos exportar um backup da biblioteca (Ajustes ▸ Manutenção ▸ Exportar Backup) periodicamente."
                : "We recommend exporting a library backup (Settings ▸ Maintenance ▸ Export Backup) periodically.")
            if storageTechnology == .mechanicalHDD {
                items.append(isPortuguese
                    ? "Se o número de reallocs continuar crescendo, considere um mod iFlash (SD/microSD) para renovar a vida útil do aparelho."
                    : "If reallocs continue growing, consider an iFlash mod (SD/microSD) to give your iPod a fresh, indestructible life.")
            }

        case .critical:
            if smartAttributes.pendingSectors > 0 {
                items.append(isPortuguese
                    ? "URGENTE: \(smartAttributes.pendingSectors) setores pendentes detectados! Esses setores estão instáveis e causam travamentos ao tocar músicas neles armazenadas."
                    : "URGENT: \(smartAttributes.pendingSectors) pending sectors detected! These sectors are unstable and will cause skips or freezes when reading.")
            }
            if smartAttributes.reallocatedSectors >= 10 {
                items.append(isPortuguese
                    ? "Taxa crítica de setores danificados (\(smartAttributes.reallocatedSectors) reallocs). A superfície magnética está se degradando."
                    : "Critical bad sector rate (\(smartAttributes.reallocatedSectors) reallocs). The magnetic platter surface is actively degrading.")
            }
            items.append(isPortuguese
                ? "Faça backup IMEDIATO das músicas antes que o disco falhe completamente (utilize o botão Exportar / Sincronização Reversa)."
                : "Back up your music IMMEDIATELY before the drive ceases functioning (use Export / Reverse Sync).")
            items.append(isPortuguese
                ? "Substitua o HD por um adaptador iFlash Quad/Dual com cartão microSD para salvar o iPod."
                : "Replace the hard drive with an iFlash Quad/Dual adapter and microSD card to restore the iPod.")

        case .unknown:
            if let io = ioStorageStatistics, io.isFaultFree {
                items.append(isPortuguese
                    ? "O driver I/O do macOS confirma zero erros de leitura/gravação no barramento USB. O disco está respondendo com integridade perfeita."
                    : "macOS kernel driver reports zero read/write errors on the USB bus. Storage is communicating with 100% integrity.")
            }
            items.append(isPortuguese
                ? "O macOS não expõe comandos S.M.A.R.T. diretos por USB para o iPod. Nenhum registro prévio foi encontrado em /iPod_Control/Device/HDSMARTData.txt."
                : "macOS does not expose direct S.M.A.R.T. commands over USB for iPods. No previous diagnostic log was found in /iPod_Control/Device/HDSMARTData.txt.")
            items.append(isPortuguese
                ? "Execute a 'Varredura de Superfície' abaixo para testar blocos e verificar integridade de leitura em tempo real."
                : "Run the 'Surface Read Scan' below to benchmark block integrity and detect read errors in real time.")
            items.append(isPortuguese
                ? "Ou acesse o Modo de Diagnóstico no iPod (veja o guia abaixo) e clique em 'Registrar Valores do iPod' para gravar os atributos."
                : "Or boot into Diagnostic Mode on your iPod (see guide below) and click 'Log Values from iPod' to persist the attributes.")
        }

        if let temp = smartAttributes.temperatureCelsius, temp >= 48 {
            items.append(isPortuguese
                ? "Atenção à temperatura elevada (\(temp) °C). Evite sincronizações prolongadas sob luz solar direta."
                : "High drive temperature warning (\(temp) °C). Avoid syncing in direct sunlight or hot environments.")
        }

        return items
    }
}
