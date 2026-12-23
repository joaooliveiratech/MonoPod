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

    deinit {
        volumesWatchSource?.cancel()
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

    /// Refreshes disk capacity metrics (`totalSpaceBytes` and `freeSpaceBytes`) for the currently selected iPod off the main thread.
    public func refreshSelectedDeviceStorage() {
        guard let current = selectedDevice else { return }
        let mountPath = current.mountPath
        Task { [weak self] in
            let metrics: (total: Int64?, free: Int64?) = await Task.detached(priority: .utility) {
                guard let attrs = try? FileManager.default.attributesOfFileSystem(forPath: mountPath.path) else {
                    return (nil, nil)
                }
                let total = (attrs[.systemSize] as? NSNumber)?.int64Value
                let free = (attrs[.systemFreeSize] as? NSNumber)?.int64Value
                return (total, free)
            }.value
            guard let self, var selected = self.selectedDevice, Self.isSameMount(selected.mountPath, mountPath) else {
                return
            }
            if let total = metrics.total, total > 0 {
                selected.totalSpaceBytes = total
            }
            if let free = metrics.free {
                selected.freeSpaceBytes = free
            }
            if selected != self.selectedDevice {
                self.selectedDevice = selected
            }
        }
    }

    private func applyScanResult(_ probed: [iPodDevice]) {
        var foundDevices = probed.map(adoptingExistingState)

        // Preserve any custom non-/Volumes folders explicitly opened by the user if still accessible.
        let probedPaths = Set(foundDevices.map { $0.mountPath.standardizedFileURL.path })
        for existing in connectedDevices {
            let stdPath = existing.mountPath.standardizedFileURL.path
            if !probedPaths.contains(stdPath),
               !stdPath.hasPrefix("/Volumes/"),
               FileManager.default.fileExists(atPath: existing.mountPath.appendingPathComponent("iPod_Control").path) {
                foundDevices.append(existing)
            }
        }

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
            usbProductID: probed.usbProductID ?? existing.usbProductID,
            detectionSource: probed.detectionSource.isEmpty ? existing.detectionSource : probed.detectionSource,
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

        if let extendedData = try? Data(contentsOf: deviceDirectory.appendingPathComponent("SysInfoExtended")) {
            SysInfoParser.mergeExtended(plistData: extendedData, into: &sysInfo)
        }

        // Only correlate host USB IOKit info with real removable volumes (never arbitrary local folders).
        if isEjectableVolume(url) {
            let usbInfo = findConnectedAppleIPodUSBInfo()
            if sysInfo.firewireGUID.isEmpty, let usbSerial = usbInfo.serialNumber {
                let parsedGUID = SysInfoParser.parseHexGUID(usbSerial)
                if parsedGUID.count == 8 {
                    sysInfo.firewireGUID = parsedGUID
                    persistFirewireGUID(usbSerial, modelNumber: sysInfo.modelNumStr, sysInfoURL: sysInfoURL)
                    LoggerService.shared.info("Recovered FireWire GUID 0x\(usbSerial) from USB IOKit for \(volumeName)", category: "Device")
                }
            }

            if let pid = usbInfo.productID {
                SysInfoParser.enrichResolution(&sysInfo, usbProductID: pid)
            }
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
            freeSpaceBytes: freeSpace,
            usbProductID: sysInfo.usbProductID,
            detectionSource: sysInfo.detectionSource
        )
    }

    public nonisolated static func persistFirewireGUID(_ guid: String, modelNumber: String, sysInfoURL: URL) {
        let trimmedGUID = guid.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SysInfoParser.parseHexGUID(trimmedGUID).count == 8 else { return }
        let content: String
        if let existing = try? String(contentsOf: sysInfoURL, encoding: .utf8), !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            guard !existing.lowercased().contains("firewireguid") else { return }
            content = existing.trimmingCharacters(in: .newlines) + "\nFirewireGuid: 0x\(trimmedGUID)\n"
        } else {
            try? FileManager.default.createDirectory(at: sysInfoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            var lines = ["FirewireGuid: 0x\(trimmedGUID)"]
            if !modelNumber.isEmpty {
                lines.append("ModelNumStr: \(modelNumber)")
            }
            content = lines.joined(separator: "\n") + "\n"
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

    /// Asynchronous safe eject that runs NSWorkspace / diskutil I/O off the main thread.
    @discardableResult
    public func ejectAsync(device: iPodDevice) async -> Bool {
        libraryLoadTask?.cancel()
        let path = device.mountPath.path
        let mountURL = device.mountPath
        let name = device.name
        LoggerService.shared.info("Ejecting \(name) at \(path)", category: "Eject")

        let outcome: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            guard Self.isEjectableVolume(mountURL) else {
                LoggerService.shared.info("\(path) is not a removable volume mount point; disconnecting without unmounting", category: "Eject")
                return .success(())
            }

            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: mountURL)
                LoggerService.shared.info("NSWorkspace eject succeeded for \(name)", category: "Eject")
                return .success(())
            } catch {
                LoggerService.shared.warn("NSWorkspace eject failed: \(error.localizedDescription). Falling back to diskutil eject", category: "Eject")
                if Self.runDiskutil(["eject", path]) {
                    LoggerService.shared.info("diskutil eject succeeded for \(name)", category: "Eject")
                    return .success(())
                }
                LoggerService.shared.warn("diskutil eject failed. Trying diskutil unmount force", category: "Eject")
                if Self.runDiskutil(["unmount", "force", path]) {
                    Self.runDiskutil(["eject", path])
                    LoggerService.shared.info("Forced unmount succeeded for \(name)", category: "Eject")
                    return .success(())
                }
                LoggerService.shared.error("All eject attempts failed for \(path): \(error.localizedDescription)", category: "Eject")
                return .failure(error)
            }
        }.value

        switch outcome {
        case .success:
            finishEject(device: device)
            return true
        case .failure(let error):
            lastError = error.localizedDescription
            return false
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

    public nonisolated static func isEjectableVolume(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isVolumeKey, .volumeIsRootFileSystemKey, .volumeIsInternalKey]) else {
            return false
        }
        return values.isVolume == true && values.volumeIsRootFileSystem != true && values.volumeIsInternal != true
    }

    @discardableResult
    private nonisolated static func runDiskutil(_ arguments: [String], timeoutSeconds: TimeInterval = 15) -> Bool {
        let process = Process()
        process.executableURL = diskutilURL
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        do {
            try process.run()
            let semaphore = DispatchSemaphore(value: 0)
            process.terminationHandler = { _ in semaphore.signal() }
            if semaphore.wait(timeout: .now() + timeoutSeconds) == .timedOut {
                process.terminate()
                LoggerService.shared.error("diskutil \(arguments.joined(separator: " ")) timed out after \(Int(timeoutSeconds))s", category: "Eject")
                return false
            }
            let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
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

    public struct AppleIPodUSBInfo: Sendable {
        public let serialNumber: String?
        public let productID: Int?
    }

    private nonisolated static let hexCharacterSet = CharacterSet(charactersIn: "0123456789abcdefABCDEF")

    public nonisolated static func findConnectedAppleIPodUSBInfo() -> AppleIPodUSBInfo {
        var fallbackSerial: String?

        for className in ["IOUSBHostDevice", "IOUSBDevice"] {
            guard let matchingDict = IOServiceMatching(className) as NSMutableDictionary? else { continue }
            // IOKit requires property filters to be nested inside kIOPropertyMatchKey ("IOPropertyMatch");
            // setting "idVendor" at the top level of IOServiceMatching returns 0 services on macOS.
            matchingDict[kIOPropertyMatchKey] = ["idVendor": appleUSBVendorID]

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

                let productID = (IORegistryEntryCreateCFProperty(service, "idProduct" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? NSNumber)?.intValue

                var validSerial: String?
                for propertyName in ["kUSBSerialNumberString", "USB Serial Number", "iSerialNumberString"] {
                    guard let serial = IORegistryEntryCreateCFProperty(service, propertyName as CFString, kCFAllocatorDefault, 0)?
                        .takeRetainedValue() as? String else { continue }
                    let trimmed = serial.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.count == 16 && trimmed.rangeOfCharacter(from: hexCharacterSet.inverted) == nil {
                        validSerial = trimmed
                        break
                    }
                }

                if let productID, SysInfoParser.knownIPodUSBProductIDs.contains(productID) {
                    return AppleIPodUSBInfo(serialNumber: validSerial, productID: productID)
                }

                if fallbackSerial == nil, let validSerial {
                    fallbackSerial = validSerial
                }
            }
        }

        return AppleIPodUSBInfo(serialNumber: fallbackSerial, productID: nil)
    }

    public nonisolated static func findAppleUSBSerialNumber() -> String? {
        findConnectedAppleIPodUSBInfo().serialNumber
    }
}
