import Foundation
import AVFoundation
import AppKit

public struct TVMazeShowResult: Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let summary: String
    public let premieredYear: Int?
    public let posterURL: URL?
    public let mediumPosterURL: URL?

    public init(id: Int, name: String, summary: String, premieredYear: Int?, posterURL: URL?, mediumPosterURL: URL?) {
        self.id = id
        self.name = name
        self.summary = summary
        self.premieredYear = premieredYear
        self.posterURL = posterURL
        self.mediumPosterURL = mediumPosterURL
    }
}

public struct TVMazeEpisodeResult: Sendable {
    public let id: Int
    public let name: String
    public let season: Int
    public let number: Int
    public let summary: String
    public let imageURL: URL?

    public init(id: Int, name: String, season: Int, number: Int, summary: String, imageURL: URL?) {
        self.id = id
        self.name = name
        self.season = season
        self.number = number
        self.summary = summary
        self.imageURL = imageURL
    }
}

public struct VideoExtractedMetadata: Sendable {
    public var title: String
    public var durationMs: Int
    public var width: Int
    public var height: Int
    public var frameRate: Float
    public var fileSize: UInt32
    public var fileFormat: String

    public var durationSeconds: Double {
        Double(durationMs) / 1000.0
    }

    public init(
        title: String,
        durationMs: Int,
        width: Int,
        height: Int,
        frameRate: Float,
        fileSize: UInt32,
        fileFormat: String
    ) {
        self.title = title
        self.durationMs = durationMs
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.fileSize = fileSize
        self.fileFormat = fileFormat
    }
}

public enum VideoMetadataService {

    // MARK: - Frame Thumbnail Generator (AVAssetImageGenerator)

    /// Captures a crisp still frame from the video at a given time or at 10% into the duration
    public static func captureFrame(from videoURL: URL, atSeconds: Double? = nil) async throws -> NSImage {
        guard FileManager.default.fileExists(atPath: videoURL.path) else {
            throw VideoConversionError.fileNotFound(videoURL)
        }

        let asset = AVURLAsset(url: videoURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 800, height: 800)

        let targetTime: CMTime
        if let atSeconds {
            targetTime = CMTime(seconds: atSeconds, preferredTimescale: 600)
        } else {
            let dur = (try? await asset.load(.duration).seconds) ?? 10.0
            let sec = min(dur * 0.1, 15.0)
            targetTime = CMTime(seconds: max(1.0, sec), preferredTimescale: 600)
        }

        let (cgImage, _) = try await generator.image(at: targetTime)
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    /// Captures JPEG data for embedding into file or iPod Artwork
    public static func captureFrameData(from videoURL: URL, atSeconds: Double? = nil) async throws -> Data {
        let image = try await captureFrame(from: videoURL, atSeconds: atSeconds)
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else {
            throw VideoConversionError.processFailed("Não foi possível codificar o frame capturado.")
        }
        return jpeg
    }

    // MARK: - Metadata Extraction

    public static func extractMetadata(from videoURL: URL) async throws -> VideoExtractedMetadata {
        guard FileManager.default.fileExists(atPath: videoURL.path) else {
            throw VideoConversionError.fileNotFound(videoURL)
        }

        let asset = AVURLAsset(url: videoURL)
        let durationSec = (try? await asset.load(.duration).seconds) ?? 0
        let durationMs = Int(durationSec * 1000)

        var w = 0
        var h = 0
        var fps: Float = 0

        if let track = try? await asset.loadTracks(withMediaType: .video).first {
            if let size = try? await track.load(.naturalSize) {
                w = Int(size.width)
                h = Int(size.height)
            }
            if let f = try? await track.load(.nominalFrameRate) {
                fps = f
            }
        }

        let size = (try? FileManager.default.attributesOfItem(atPath: videoURL.path)[.size] as? Int64) ?? 0
        let ext = videoURL.pathExtension.lowercased()

        var title = videoURL.deletingPathExtension().lastPathComponent
        if let commonItems = try? await asset.load(.commonMetadata) {
            for item in commonItems {
                if item.commonKey == .commonKeyTitle, let s = try? await item.load(.stringValue), !s.isEmpty {
                    title = s
                    break
                }
            }
        }

        return VideoExtractedMetadata(
            title: title,
            durationMs: durationMs,
            width: w,
            height: h,
            frameRate: fps,
            fileSize: UInt32(min(Int64(UInt32.max), size)),
            fileFormat: ext
        )
    }

    // MARK: - TVMaze API (Public, Zero Auth)

    public static func searchTVShows(query: String) async throws -> [TVMazeShowResult] {
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://api.tvmaze.com/search/shows?q=\(encoded)") else {
            return []
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return []
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        var results: [TVMazeShowResult] = []
        for item in json {
            guard let show = item["show"] as? [String: Any],
                  let id = show["id"] as? Int,
                  let name = show["name"] as? String else {
                continue
            }

            let rawSummary = (show["summary"] as? String) ?? ""
            let cleanSummary = rawSummary
                .replacingOccurrences(of: "<p>", with: "")
                .replacingOccurrences(of: "</p>", with: "")
                .replacingOccurrences(of: "<b>", with: "")
                .replacingOccurrences(of: "</b>", with: "")
                .replacingOccurrences(of: "<i>", with: "")
                .replacingOccurrences(of: "</i>", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            var premieredYear: Int? = nil
            if let premiered = show["premiered"] as? String, let y = Int(premiered.prefix(4)) {
                premieredYear = y
            }

            var origURL: URL? = nil
            var medURL: URL? = nil
            if let images = show["image"] as? [String: Any] {
                if let orig = images["original"] as? String { origURL = URL(string: orig) }
                if let med = images["medium"] as? String { medURL = URL(string: med) }
            }

            results.append(TVMazeShowResult(
                id: id,
                name: name,
                summary: cleanSummary,
                premieredYear: premieredYear,
                posterURL: origURL ?? medURL,
                mediumPosterURL: medURL ?? origURL
            ))
        }

        return results
    }

    public static func fetchEpisode(showID: Int, season: Int, episode: Int) async throws -> TVMazeEpisodeResult? {
        guard let url = URL(string: "https://api.tvmaze.com/shows/\(showID)/episodebynumber?season=\(season)&number=\(episode)") else {
            return nil
        }

        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            return nil
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? Int,
              let name = json["name"] as? String else {
            return nil
        }

        let rawSummary = (json["summary"] as? String) ?? ""
        let cleanSummary = rawSummary
            .replacingOccurrences(of: "<p>", with: "")
            .replacingOccurrences(of: "</p>", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var imgURL: URL? = nil
        if let images = json["image"] as? [String: Any], let orig = images["original"] as? String {
            imgURL = URL(string: orig)
        }

        return TVMazeEpisodeResult(
            id: id,
            name: name,
            season: season,
            number: episode,
            summary: cleanSummary,
            imageURL: imgURL
        )
    }

    public static func downloadImageData(from url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw VideoConversionError.processFailed("Falha ao baixar imagem do pôster.")
        }
        return data
    }
}
