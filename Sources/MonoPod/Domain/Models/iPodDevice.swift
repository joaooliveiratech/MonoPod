import Foundation

public struct iPodDevice: Identifiable, Sendable, Hashable {
    public let id: UUID
    public var name: String
    public var mountPath: URL
    public var modelName: String
    public var modelNumber: String
    public var generation: String
    public var firewireGUID: Data
    public var serialNumber: String
    public var buildID: String
    public var filesystemFormat: String
    public var totalSpaceBytes: Int64
    public var freeSpaceBytes: Int64
    public var hashingScheme: UInt16
    public var usbProductID: Int?
    public var detectionSource: String
    public var library: iPodLibrary?

    public init(
        id: UUID = UUID(),
        name: String,
        mountPath: URL,
        modelName: String = "iPod Classic",
        modelNumber: String = "",
        generation: String = "5th/6th Gen",
        firewireGUID: Data = Data(),
        serialNumber: String = "",
        buildID: String = "",
        filesystemFormat: String = "Mac OS Extended (HFS+)",
        totalSpaceBytes: Int64 = 0,
        freeSpaceBytes: Int64 = 0,
        hashingScheme: UInt16 = 1,
        usbProductID: Int? = nil,
        detectionSource: String = "",
        library: iPodLibrary? = nil
    ) {
        self.id = id
        self.name = name
        self.mountPath = mountPath
        self.modelName = modelName
        self.modelNumber = modelNumber
        self.generation = generation
        self.firewireGUID = firewireGUID
        self.serialNumber = serialNumber
        self.buildID = buildID
        self.filesystemFormat = filesystemFormat
        self.totalSpaceBytes = totalSpaceBytes
        self.freeSpaceBytes = freeSpaceBytes
        self.hashingScheme = hashingScheme
        self.usbProductID = usbProductID
        self.detectionSource = detectionSource
        self.library = library
    }

    public var usedSpaceBytes: Int64 {
        max(0, totalSpaceBytes - freeSpaceBytes)
    }

    public var usagePercentage: Double {
        guard totalSpaceBytes > 0 else { return 0.0 }
        return Double(usedSpaceBytes) / Double(totalSpaceBytes)
    }

    public var formattedTotalSpace: String {
        ByteCountFormatter.string(fromByteCount: totalSpaceBytes, countStyle: .file)
    }

    public var formattedFreeSpace: String {
        ByteCountFormatter.string(fromByteCount: freeSpaceBytes, countStyle: .file)
    }

    public var formattedUsedSpace: String {
        ByteCountFormatter.string(fromByteCount: usedSpaceBytes, countStyle: .file)
    }

    public var firewireGUIDString: String {
        firewireGUID.map { String(format: "%02X", $0) }.joined()
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(mountPath)
        hasher.combine(serialNumber)
        hasher.combine(freeSpaceBytes)
        hasher.combine(totalSpaceBytes)
        hasher.combine(name)
        hasher.combine(modelNumber)
        hasher.combine(library?.tracks.count ?? -1)
        hasher.combine(library?.playlists.count ?? -1)
    }

    public static func == (lhs: iPodDevice, rhs: iPodDevice) -> Bool {
        lhs.mountPath == rhs.mountPath &&
        lhs.serialNumber == rhs.serialNumber &&
        lhs.freeSpaceBytes == rhs.freeSpaceBytes &&
        lhs.totalSpaceBytes == rhs.totalSpaceBytes &&
        lhs.name == rhs.name &&
        lhs.modelNumber == rhs.modelNumber &&
        lhs.library?.tracks.count == rhs.library?.tracks.count &&
        lhs.library?.playlists.count == rhs.library?.playlists.count
    }

    public var hardwareProfile: iPodHardwareProfile {
        iPodHardwareDatabase.profile(for: self)
    }
}
