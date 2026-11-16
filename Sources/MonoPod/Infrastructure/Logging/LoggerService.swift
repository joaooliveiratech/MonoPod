import Foundation
import AppKit

public final class LoggerService: @unchecked Sendable {
    public static let shared = LoggerService()

    private let fileQueue = DispatchQueue(label: "com.monopod.logger", qos: .utility)
    private let logDirectory: URL
    public let logFileURL: URL
    private let maxLogSizeBytes: Int = 5 * 1024 * 1024 // 5 MB

    private let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        df.locale = Locale(identifier: "en_US_POSIX")
        return df
    }()

    private init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.logDirectory = home.appendingPathComponent("Library/Logs/MonoPod", isDirectory: true)
        self.logFileURL = logDirectory.appendingPathComponent("monopod.log")

        try? FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        log(level: "INFO", category: "Startup", message: "MonoPod v\(MonoPodVersion.appVersion) iniciado.")
    }

    public func info(_ message: String, category: String = "App") {
        log(level: "INFO", category: category, message: message)
    }

    public func warn(_ message: String, category: String = "App") {
        log(level: "WARN", category: category, message: message)
    }

    public func error(_ message: String, category: String = "App") {
        log(level: "ERROR", category: category, message: message)
    }

    public func debug(_ message: String, category: String = "App") {
        #if DEBUG
        log(level: "DEBUG", category: category, message: message)
        #endif
    }

    private func log(level: String, category: String, message: String) {
        let timestamp = dateFormatter.string(from: Date())
        let line = "\(timestamp) [\(level)] [\(category)] \(message)\n"

        fileQueue.async { [weak self] in
            guard let self else { return }
            self.rotateIfNeeded()

            if let data = line.data(using: .utf8) {
                if FileManager.default.fileExists(atPath: self.logFileURL.path) {
                    if let handle = try? FileHandle(forWritingTo: self.logFileURL) {
                        defer { try? handle.close() }
                        _ = try? handle.seekToEnd()
                        try? handle.write(contentsOf: data)
                    }
                } else {
                    try? data.write(to: self.logFileURL, options: .atomic)
                }
            }
        }
    }

    private func rotateIfNeeded() {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: logFileURL.path),
              let size = attrs[.size] as? Int,
              size > maxLogSizeBytes else {
            return
        }

        let oldURL = logDirectory.appendingPathComponent("monopod.old.log")
        try? FileManager.default.removeItem(at: oldURL)
        try? FileManager.default.moveItem(at: logFileURL, to: oldURL)
    }

    public func openLogsFolder() {
        if FileManager.default.fileExists(atPath: logFileURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([logFileURL])
        } else {
            NSWorkspace.shared.open(logDirectory)
        }
    }
}
