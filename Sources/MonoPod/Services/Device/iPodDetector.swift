import AppKit
import Foundation
import Combine
import IOKit

@MainActor
public final class iPodDetector: ObservableObject {
    @Published public private(set) var connectedDevices: [iPodDevice] = []
    @Published public var selectedDevice: iPodDevice? {
        didSet {
            guard let selected = selectedDevice else { return }
            if let index = connectedDevices.firstIndex(where: { Self.isSameMount($0.mountPath, selected.mountPath) }),
               connectedDevices[index] != selected {
                connectedDevices[index] = selected
            }
        }
    }
    @Published public private(set) var isLoadingLibrary: Bool = false
    @Published public var lastError: String?

    private nonisolated static let appleUSBVendorID = 1452
    private nonisolated static let diskutilURL = URL(fileURLWithPath: "/usr/sbin/diskutil")
    private nonisolated static let volumesURL = URL(fileURLWithPath: "/Volumes", isDirectory: true)

    private var cancellables = Set<AnyCancellable>()
    private let parser = iTunesDBParser()
    private var scanTask: Task<Void, Never>?
    private var mountRetryTask: Task<Void, Never>?
    private var libraryLoadTask: Task<Void, Never>?
    private var volumesDescriptor: Int32 = -1
    private var volumesWatchSource: DispatchSourceFileSystemObject?

    public init() {
        startMonitoring()
        scanVolumes()
    }

    private func startMonitoring() {
        let workspaceCenter = NSWorkspace.shared.notificationCenter

        workspaceCenter.publisher(for: NSWorkspace.didMountNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.handleMountNotification()
            }
            .store(in: &cancellables)

        workspaceCenter.publisher(for: NSWorkspace.didUnmountNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                self?.handleUnmountNotification(notification)
            }
            .store(in: &cancellables)

        workspaceCenter.publisher(for: NSWorkspace.didRenameVolumeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scanVolumes()
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.scanVolumes()
            }
            .store(in: &cancellables)

        startVolumesDirectoryWatcher()
    }

    /// Watches `/Volumes` directly via kernel `kqueue` (`DispatchSourceFileSystemObject`) so iPod
    /// connection/mount events are detected immediately without waiting for `NSWorkspace` latency.
    private func startVolumesDirectoryWatcher() {
        let fd = open(Self.volumesURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        volumesDescriptor = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .attrib, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleMountNotification()
            }
        }
        source.setCancelHandler {
            close(fd)
        }
        source.resume()
        volumesWatchSource = source
    }

    private func handleMountNotification() {
        scanVolumes()
        mountRetryTask?.cancel()
        mountRetryTask = Task { [weak self] in
            for delay in [Duration.milliseconds(250), .milliseconds(800), .milliseconds(1600)] {
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled else { return }
                self?.scanVolumes()
            }
        }
    }

    private func handleUnmountNotification(_ notification: Notification) {
        if let unmountedURL = notification.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL {
            removeDevice(mountedAt: unmountedURL)
        }
        scanVolumes()
    }

    public func scanVolumes() {
        scanTask?.cancel()
        scanTask = Task { [weak self] in
            let probed = await Self.probeAllVolumes()
            guard let self, !Task.isCancelled else { return }
            self.applyScanResult(probed)
        }
    }

    /// Refreshes disk capacity metrics (`totalSpaceBytes` and `freeSpaceBytes`) for the currently selected iPod.
    public func refreshSelectedDeviceStorage() {
        guard var current = selectedDevice else { return }
        let fileManager = FileManager.default
        guard let attrs = try? fileManager.attributesOfFileSystem(forPath: current.mountPath.path) else { return }
        if let total = (attrs[.systemSize] as? NSNumber)?.int64Value, total > 0 {
            current.totalSpaceBytes = total
        }
        if let free = (attrs[.systemFreeSize] as? NSNumber)?.int64Value {
            current.freeSpaceBytes = free
        }
        if current != selectedDevice {
            selectedDevice = current
        }
    }

    private func applyScanResult(_ probed: [iPodDevice]) {
        let foundDevices = probed.map(adoptingExistingState)
        let mountPathsChanged = Set(connectedDevices.map(\.mountPath.path)) != Set(foundDevices.map(\.mountPath.path))
            || foundDevices.count != connectedDevices.count
        let metadataChanged = connectedDevices != foundDevices

        if mountPathsChanged || metadataChanged {
            connectedDevices = foundDevices
        }

        if let currentSelected = selectedDevice,
           let updatedSelected = foundDevices.first(where: { Self.isSameMount($0.mountPath, currentSelected.mountPath) }) {
            if updatedSelected != currentSelected {
                selectedDevice = updatedSelected
            }
            if selectedDevice?.library == nil && !isLoadingLibrary {
                loadLibraryAsync()
            }
            return
        }

        selectedDevice = foundDevices.first
        if selectedDevice != nil {
            loadLibraryAsync()
        }
    }

    private func adoptingExistingState(_ probed: iPodDevice) -> iPodDevice {
        let existing = connectedDevices.first { Self.isSameMount($0.mountPath, probed.mountPath) }
            ?? selectedDevice.flatMap { Self.isSameMount($0.mountPath, probed.mountPath) ? $0 : nil }
        guard let existing else { return probed }
        return iPodDevice(
            id: existing.id,
            name: probed.name,
            mountPath: probed.mountPath,
            modelName: probed.modelName.isEmpty ? existing.modelName : probed.modelName,
            modelNumber: probed.modelNumber.isEmpty ? existing.modelNumber : probed.modelNumber,
            generation: probed.generation.isEmpty ? existing.generation : probed.generation,
            firewireGUID: probed.firewireGUID.isEmpty ? existing.firewireGUID : probed.firewireGUID,
            serialNumber: probed.serialNumber.isEmpty ? existing.serialNumber : probed.serialNumber,
            buildID: probed.buildID.isEmpty ? existing.buildID : probed.buildID,
            filesystemFormat: probed.filesystemFormat,
            totalSpaceBytes: probed.totalSpaceBytes > 0 ? probed.totalSpaceBytes : existing.totalSpaceBytes,
            freeSpaceBytes: probed.freeSpaceBytes,
            library: existing.library
        )
    }

    private func removeDevice(mountedAt mountURL: URL) {
        connectedDevices.removeAll { Self.isSameMount($0.mountPath, mountURL) }
        if let selected = selectedDevice, Self.isSameMount(selected.mountPath, mountURL) {
            libraryLoadTask?.cancel()
            isLoadingLibrary = false
            selectedDevice = connectedDevices.first
            if selectedDevice != nil {
                loadLibraryAsync()
            }
        }
    }

    private nonisolated static func isSameMount(_ lhs: URL, _ rhs: URL) -> Bool {
        lhs.standardizedFileURL.path == rhs.standardizedFileURL.path
    }

    private nonisolated static func itunesDBURL(for mountPath: URL) -> URL {
        mountPath
            .appendingPathComponent("iPod_Control", isDirectory: true)
            .appendingPathComponent("iTunes", isDirectory: true)
            .appendingPathComponent("iTunesDB")
    }

    private nonisolated static func probeAllVolumes() async -> [iPodDevice] {
        let volumes = (try? FileManager.default.contentsOfDirectory(
            at: volumesURL,
            includingPropertiesForKeys: [.volumeNameKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        return volumes.compactMap(probeVolume)
    }

    private nonisolated static func probeVolume(at url: URL) -> iPodDevice? {
        let fileManager = FileManager.default
        let ipodControl = url.appendingPathComponent("iPod_Control", isDirectory: true)
        let deviceDirectory = ipodControl.appendingPathComponent("Device", isDirectory: true)

        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: ipodControl.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }

        let resourceValues = try? url.resourceValues(forKeys: [
            .volumeNameKey,
            .volumeLocalizedFormatDescriptionKey,
            .volumeTypeNameKey
        ])
        let volumeName = resourceValues?.volumeName ?? url.lastPathComponent
        let filesystemFormat = [resourceValues?.volumeLocalizedFormatDescription, resourceValues?.volumeTypeName]
            .compactMap { $0 }
            .first { !$0.isEmpty } ?? "Mac OS Extended (HFS+)"

        let fileSystemAttributes = try? fileManager.attributesOfFileSystem(forPath: url.path)
        let totalSpace = (fileSystemAttributes?[.systemSize] as? NSNumber)?.int64Value ?? 0
        let freeSpace = (fileSystemAttributes?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0

        let sysInfoURL = deviceDirectory.appendingPathComponent("SysInfo")
        var sysInfo = (try? Data(contentsOf: sysInfoURL)).map(SysInfoParser.parse(data:)) ?? .unknown

        if sysInfo.firewireGUID.isEmpty,
           let extendedData = try? Data(contentsOf: deviceDirectory.appendingPathComponent("SysInfoExtended")) {
            SysInfoParser.mergeExtended(plistData: extendedData, into: &sysInfo)
        }

        if sysInfo.firewireGUID.isEmpty, let usbSerial = findAppleUSBSerialNumber() {
            sysInfo.firewireGUID = SysInfoParser.parseHexGUID(usbSerial)
            persistFirewireGUID(usbSerial, modelNumber: sysInfo.modelNumStr, sysInfoURL: sysInfoURL)
        }

        return iPodDevice(
            name: volumeName,
            mountPath: url,
            modelName: sysInfo.modelName,
            modelNumber: sysInfo.modelNumStr,
            generation: sysInfo.generation,
            firewireGUID: sysInfo.firewireGUID,
            serialNumber: sysInfo.serialNumber,
            buildID: sysInfo.buildID,
            filesystemFormat: filesystemFormat,
            totalSpaceBytes: totalSpace,
            freeSpaceBytes: freeSpace
        )
    }

    private nonisolated static func persistFirewireGUID(_ guid: String, modelNumber: String, sysInfoURL: URL) {
        let content: String
        if let existing = try? String(contentsOf: sysInfoURL, encoding: .utf8) {
            guard !existing.lowercased().contains("firewireguid") else { return }
            content = existing.trimmingCharacters(in: .newlines) + "\nFirewireGuid: 0x\(guid)\n"
        } else {
            try? FileManager.default.createDirectory(at: sysInfoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            content = "FirewireGuid: 0x\(guid)\nModelNumStr: \(modelNumber)\n"
        }
        try? content.write(to: sysInfoURL, atomically: true, encoding: .utf8)
    }

    public func loadLibraryAsync() {
        libraryLoadTask?.cancel()

        guard let device = selectedDevice else {
            isLoadingLibrary = false
            return
        }

        isLoadingLibrary = true
        let databaseURL = Self.itunesDBURL(for: device.mountPath)
        let parser = self.parser

        libraryLoadTask = Task { [weak self] in
            let result = await Task.detached(priority: .userInitiated) { () throws -> iPodLibrary? in
                guard FileManager.default.fileExists(atPath: databaseURL.path) else { return nil }
                return try parser.parse(data: Data(contentsOf: databaseURL))
            }.result

            guard let self, !Task.isCancelled else { return }
            self.isLoadingLibrary = false

            switch result {
            case .success(let library):
                guard let library,
                      let selected = self.selectedDevice,
                      Self.isSameMount(selected.mountPath, device.mountPath) else { return }
                self.selectedDevice?.library = library
            case .failure(let error):
                self.lastError = LocalizationManager.shared.language == .portuguese
                    ? "Erro ao ler iTunesDB: \(error.localizedDescription)"
                    : "Error reading iTunesDB: \(error.localizedDescription)"
            }
        }
    }

    public func selectCustomFolder(url: URL) {
        Task { [weak self] in
            let probed = await Task.detached(priority: .userInitiated) { Self.probeVolume(at: url) }.value
            guard let self else { return }
            guard let probed else {
                self.lastError = LocalizationManager.shared.language == .portuguese
                    ? "A pasta selecionada não contém uma estrutura válida de iPod (iPod_Control)."
                    : "The selected folder does not contain a valid iPod structure (iPod_Control)."
                return
            }
            let device = self.adoptingExistingState(probed)
            if !self.connectedDevices.contains(where: { Self.isSameMount($0.mountPath, device.mountPath) }) {
                self.connectedDevices.append(device)
            }
            self.selectedDevice = device
            self.loadLibraryAsync()
        }
    }

    @discardableResult
    public func eject(device: iPodDevice) -> Bool {
        libraryLoadTask?.cancel()
        let path = device.mountPath.path
        LoggerService.shared.info("Ejecting \(device.name) at \(path)", category: "Eject")

        guard Self.isEjectableVolume(device.mountPath) else {
            LoggerService.shared.info("\(path) is not a removable volume mount point; disconnecting without unmounting", category: "Eject")
            finishEject(device: device)
            return true
        }

        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: device.mountPath)
            LoggerService.shared.info("NSWorkspace eject succeeded for \(device.name)", category: "Eject")
            finishEject(device: device)
            return true
        } catch {
            LoggerService.shared.warn("NSWorkspace eject failed: \(error.localizedDescription). Falling back to diskutil eject", category: "Eject")

            if Self.runDiskutil(["eject", path]) {
                LoggerService.shared.info("diskutil eject succeeded for \(device.name)", category: "Eject")
                finishEject(device: device)
                return true
            }

            LoggerService.shared.warn("diskutil eject failed. Trying diskutil unmount force", category: "Eject")
            if Self.runDiskutil(["unmount", "force", path]) {
                Self.runDiskutil(["eject", path])
                LoggerService.shared.info("Forced unmount succeeded for \(device.name)", category: "Eject")
                finishEject(device: device)
                return true
            }

            lastError = error.localizedDescription
            LoggerService.shared.error("All eject attempts failed for \(path): \(error.localizedDescription)", category: "Eject")
            return false
        }
    }

    private func finishEject(device: iPodDevice) {
        removeDevice(mountedAt: device.mountPath)
        isLoadingLibrary = false
        scanVolumes()
    }

    private nonisolated static func isEjectableVolume(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isVolumeKey, .volumeIsRootFileSystemKey, .volumeIsInternalKey]) else {
            return false
        }
        return values.isVolume == true && values.volumeIsRootFileSystem != true && values.volumeIsInternal != true
    }

    @discardableResult
    private nonisolated static func runDiskutil(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = diskutilURL
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            LoggerService.shared.debug(
                "diskutil \(arguments.joined(separator: " ")) -> exit \(process.terminationStatus): \(output.trimmingCharacters(in: .whitespacesAndNewlines))",
                category: "Eject"
            )
            return process.terminationStatus == 0
        } catch {
            LoggerService.shared.error("Failed to run diskutil: \(error.localizedDescription)", category: "Eject")
            return false
        }
    }

    public nonisolated static func findAppleUSBSerialNumber() -> String? {
        for className in ["IOUSBHostDevice", "IOUSBDevice"] {
            guard let matchingDict = IOServiceMatching(className) as NSMutableDictionary? else { continue }
            matchingDict["idVendor"] = appleUSBVendorID

            var iterator: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, matchingDict, &iterator) == KERN_SUCCESS,
                  iterator != 0 else { continue }
            defer { IOObjectRelease(iterator) }

            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }

                for propertyName in ["kUSBSerialNumberString", "USB Serial Number", "iSerialNumberString"] {
                    guard let serial = IORegistryEntryCreateCFProperty(service, propertyName as CFString, kCFAllocatorDefault, 0)?
                        .takeRetainedValue() as? String else { continue }
                    let trimmed = serial.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.count == 16 && trimmed.rangeOfCharacter(from: CharacterSet.alphanumerics.inverted) == nil {
                        return trimmed
                    }
                }
            }
        }
        return nil
    }
}
