import Foundation
import AppKit

public final class LoggerService: Sendable {
    public static let shared = LoggerService()

    private let fileQueue = DispatchQueue(label: "com.monopod.logger", qos: .utility)
    private let logDirectory: URL
    public let logFileURL: URL
    private let maxLogSizeBytes = 5 * 1024 * 1024

    private init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.logDirectory = home.appendingPathComponent("Library/Logs/MonoPod", isDirectory: true)
        self.logFileURL = logDirectory.appendingPathComponent("monopod.log")

        try? FileManager.default.createDirectory(at: logDirectory, withIntermediateDirectories: true)
        log(level: "INFO", category: "Startup", message: "MonoPod v\(MonoPodVersion.appVersion) started.")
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
        let timestamp = Date.now.formatted(
            .iso8601
                .year().month().day()
                .dateSeparator(.dash)
                .dateTimeSeparator(.space)
                .time(includingFractionalSeconds: true)
                .timeSeparator(.colon)
        )
        let line = "\(timestamp) [\(level)] [\(category)] \(message)\n"
        let logURL = self.logFileURL
        let logDir = self.logDirectory
        let maxSize = self.maxLogSizeBytes

        fileQueue.async {
            if let attrs = try? FileManager.default.attributesOfItem(atPath: logURL.path),
               let size = attrs[.size] as? Int,
               size > maxSize {
                let oldURL = logDir.appendingPathComponent("monopod.old.log")
                try? FileManager.default.removeItem(at: oldURL)
                try? FileManager.default.moveItem(at: logURL, to: oldURL)
            }

            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: logURL.path) {
                if let handle = try? FileHandle(forWritingTo: logURL) {
                    defer { try? handle.close() }
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                }
            } else {
                try? data.write(to: logURL, options: .atomic)
            }
        }
    }

    public func openLogsFolder() {
        if FileManager.default.fileExists(atPath: logFileURL.path) {
            NSWorkspace.shared.activateFileViewerSelecting([logFileURL])
        } else {
            NSWorkspace.shared.open(logDirectory)
        }
    }
}
