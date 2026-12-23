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

public struct MovieSearchResult: Identifiable, Sendable {
    public let id: Int
    public let title: String
    public let director: String
    public let genre: String
    public let summary: String
    public let releaseYear: Int?
    public let posterURL: URL?
    public let contentAdvisoryRating: String

    public init(
        id: Int,
        title: String,
        director: String,
        genre: String,
        summary: String,
        releaseYear: Int?,
        posterURL: URL?,
        contentAdvisoryRating: String = ""
    ) {
        self.id = id
        self.title = title
        self.director = director
        self.genre = genre
        self.summary = summary
        self.releaseYear = releaseYear
        self.posterURL = posterURL
        self.contentAdvisoryRating = contentAdvisoryRating
    }
}

public struct VideoExtractedMetadata: Sendable {
    public var title: String
    public var description: String
    public var genre: String
    public var year: Int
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
        description: String = "",
        genre: String = "",
        year: Int = 0,
        durationMs: Int,
        width: Int,
        height: Int,
        frameRate: Float,
        fileSize: UInt32,
        fileFormat: String
    ) {
        self.title = title
        self.description = description
        self.genre = genre
        self.year = year
        self.durationMs = durationMs
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.fileSize = fileSize
        self.fileFormat = fileFormat
    }
}

public enum VideoMetadataService {

    // MARK: - Frame Thumbnail Generator

    public static func captureFrame(from videoURL: URL, atSeconds: Double? = nil) async throws -> NSImage {
        let cgImage = try await captureCGFrame(from: videoURL, atSeconds: atSeconds)
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }

    public static func captureFrameData(from videoURL: URL, atSeconds: Double? = nil) async throws -> Data {
        let cgImage = try await captureCGFrame(from: videoURL, atSeconds: atSeconds)
        guard let jpeg = ImageProcessing.encodeJPEG(cgImage: cgImage, quality: 0.90) else {
            throw VideoConversionError.processFailed("Could not encode captured video frame.")
        }
        return jpeg
    }

    private static func captureCGFrame(from videoURL: URL, atSeconds: Double? = nil) async throws -> CGImage {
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
        return cgImage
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
                let transform = (try? await track.load(.preferredTransform)) ?? .identity
                let transformed = size.applying(transform)
                w = Int(abs(transformed.width).rounded())
                h = Int(abs(transformed.height).rounded())
            }
            if let f = try? await track.load(.nominalFrameRate) {
                fps = f
            }
        }

        let size = (try? FileManager.default.attributesOfItem(atPath: videoURL.path)[.size] as? Int64) ?? 0
        let ext = videoURL.pathExtension.lowercased()

        var title = videoURL.deletingPathExtension().lastPathComponent
        var description = ""
        var genre = ""
        var year = 0

        if let commonItems = try? await asset.load(.commonMetadata) {
            for item in commonItems {
                guard let s = try? await item.load(.stringValue), !s.isEmpty else { continue }
                switch item.commonKey {
                case .commonKeyTitle:
                    title = s
                case .commonKeyDescription:
                    description = HTMLTextCleaner.clean(s)
                case .commonKeyType:
                    if genre.isEmpty { genre = s }
                case .commonKeyCreationDate:
                    if year == 0, let parsedYear = Int(s.prefix(4)), parsedYear >= 1900 {
                        year = parsedYear
                    }
                default:
                    break
                }
            }
        }

        return VideoExtractedMetadata(
            title: title,
            description: description,
            genre: genre,
            year: year,
            durationMs: durationMs,
            width: w,
            height: h,
            frameRate: fps,
            fileSize: UInt32(min(Int64(UInt32.max), size)),
            fileFormat: ext
        )
    }

    // MARK: - iTunes Movie & TV Search API (Posters + Synopses + Genres)

    public static func searchMovies(query: String) async throws -> [MovieSearchResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = NetworkClient.buildURL(
                base: "https://itunes.apple.com/search",
                queryItems: [
                    URLQueryItem(name: "term", value: trimmed),
                    URLQueryItem(name: "media", value: "movie"),
                    URLQueryItem(name: "entity", value: "movie"),
                    URLQueryItem(name: "limit", value: "10")
                ]
              ) else {
            return []
        }

        let (data, _) = try await NetworkClient.shared.fetchData(from: url, accept: "application/json", timeout: 12)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["results"] as? [[String: Any]] else {
            return []
        }

        return items.compactMap { item -> MovieSearchResult? in
            guard let id = item["trackId"] as? Int,
                  let title = item["trackName"] as? String else { return nil }
            let director = (item["artistName"] as? String) ?? ""
            let genre = (item["primaryGenreName"] as? String) ?? ""
            let rawSummary = (item["longDescription"] as? String) ?? (item["shortDescription"] as? String) ?? ""
            let summary = HTMLTextCleaner.clean(rawSummary)
            let releaseYear = (item["releaseDate"] as? String).flatMap { Int($0.prefix(4)) }
            let rating = (item["contentAdvisoryRating"] as? String) ?? ""
            var posterURL: URL? = nil
            if let art100 = item["artworkUrl100"] as? String {
                let highRes = art100.replacingOccurrences(
                    of: #"\d+x\d+bb\.(jpg|png)"#,
                    with: "1200x1200bb.jpg",
                    options: .regularExpression
                )
                posterURL = URL(string: highRes) ?? URL(string: art100)
            }
            return MovieSearchResult(
                id: id,
                title: title,
                director: director,
                genre: genre,
                summary: summary,
                releaseYear: releaseYear,
                posterURL: posterURL,
                contentAdvisoryRating: rating
            )
        }
    }

    // MARK: - TVMaze API (Public, Zero Auth)

    public static func searchTVShows(query: String) async throws -> [TVMazeShowResult] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = NetworkClient.buildURL(
                base: "https://api.tvmaze.com/search/shows",
                queryItems: [URLQueryItem(name: "q", value: trimmed)]
              ) else {
            return []
        }

        let (data, _) = try await NetworkClient.shared.fetchData(from: url, accept: "application/json", timeout: 12)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return json.compactMap { item -> TVMazeShowResult? in
            guard let show = item["show"] as? [String: Any],
                  let id = show["id"] as? Int,
                  let name = show["name"] as? String else {
                return nil
            }

            let cleanSummary = HTMLTextCleaner.clean((show["summary"] as? String) ?? "")
            let premieredYear = (show["premiered"] as? String).flatMap { Int($0.prefix(4)) }
            let images = show["image"] as? [String: Any]
            let origURL = (images?["original"] as? String).flatMap(URL.init(string:))
            let medURL = (images?["medium"] as? String).flatMap(URL.init(string:))

            return TVMazeShowResult(
                id: id,
                name: name,
                summary: cleanSummary,
                premieredYear: premieredYear,
                posterURL: origURL ?? medURL,
                mediumPosterURL: medURL ?? origURL
            )
        }
    }

    public static func fetchEpisode(showID: Int, season: Int, episode: Int) async throws -> TVMazeEpisodeResult? {
        guard let url = NetworkClient.buildURL(
            base: "https://api.tvmaze.com/shows/\(showID)/episodebynumber",
            queryItems: [
                URLQueryItem(name: "season", value: String(season)),
                URLQueryItem(name: "number", value: String(episode))
            ]
        ) else {
            return nil
        }

        let (data, _) = try await NetworkClient.shared.fetchData(from: url, accept: "application/json", timeout: 12)
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? Int,
              let name = json["name"] as? String else {
            return nil
        }

        let cleanSummary = HTMLTextCleaner.clean((json["summary"] as? String) ?? "")
        let imgURL = ((json["image"] as? [String: Any])?["original"] as? String).flatMap(URL.init(string:))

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
        let (data, _) = try await NetworkClient.shared.fetchData(from: url, timeout: 15)
        return data
    }
}
