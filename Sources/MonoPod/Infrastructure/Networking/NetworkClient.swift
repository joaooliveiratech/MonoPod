import Foundation

public enum NetworkError: Error, LocalizedError, Sendable {
    case invalidURL
    case invalidResponse
    case httpStatus(Int)

    public var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Invalid URL"
        case .invalidResponse:
            return "Invalid server response"
        case .httpStatus(let code):
            return "HTTP error \(code)"
        }
    }
}

public enum ConditionalFetchResult: Sendable {
    case notModified
    case modified(data: Data, etag: String?, lastModified: String?)
}

public final class NetworkClient: Sendable {
    public static let shared = NetworkClient()

    public static var userAgent: String {
        "MonoPod/\(MonoPodVersion.current) (https://github.com/joaooliveiratech/MonoPod)"
    }

    public let session: URLSession
    public let downloadSession: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 45
        config.waitsForConnectivity = false
        config.urlCache = URLCache(
            memoryCapacity: 20 * 1024 * 1024,
            diskCapacity: 100 * 1024 * 1024,
            diskPath: "MonoPodURLCache"
        )
        config.httpAdditionalHeaders = [
            "User-Agent": Self.userAgent
        ]
        self.session = URLSession(configuration: config)

        let dlConfig = URLSessionConfiguration.default
        dlConfig.timeoutIntervalForRequest = 30
        dlConfig.timeoutIntervalForResource = 600
        dlConfig.waitsForConnectivity = true
        dlConfig.httpAdditionalHeaders = [
            "User-Agent": Self.userAgent
        ]
        self.downloadSession = URLSession(configuration: dlConfig)
    }

    public static func buildURL(base: String, queryItems: [URLQueryItem]) -> URL? {
        guard var components = URLComponents(string: base) else { return nil }
        components.queryItems = queryItems
        return components.url
    }

    public func fetchData(
        from url: URL,
        accept: String? = nil,
        extraHeaders: [String: String] = [:],
        timeout: TimeInterval? = nil,
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url, cachePolicy: cachePolicy)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if let accept {
            request.setValue(accept, forHTTPHeaderField: "Accept")
        }
        for (key, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: key)
        }
        if let timeout {
            request.timeoutInterval = timeout
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            throw NetworkError.httpStatus(http.statusCode)
        }
        return (data, http)
    }

    public func fetchJSON<T: Decodable>(
        _ type: T.Type,
        from url: URL,
        extraHeaders: [String: String] = [:],
        timeout: TimeInterval? = nil,
        decoder: JSONDecoder = JSONDecoder()
    ) async throws -> T {
        let (data, _) = try await fetchData(
            from: url,
            accept: "application/json",
            extraHeaders: extraHeaders,
            timeout: timeout
        )
        return try decoder.decode(type, from: data)
    }

    public func fetchConditional(
        from url: URL,
        etag: String? = nil,
        lastModified: String? = nil,
        accept: String? = nil,
        timeout: TimeInterval = 20
    ) async throws -> ConditionalFetchResult {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        if let accept {
            request.setValue(accept, forHTTPHeaderField: "Accept")
        }
        if let etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        if let lastModified, !lastModified.isEmpty {
            request.setValue(lastModified, forHTTPHeaderField: "If-Modified-Since")
        }
        request.timeoutInterval = timeout

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }
        if http.statusCode == 304 {
            return .notModified
        }
        guard (200...299).contains(http.statusCode) else {
            throw NetworkError.httpStatus(http.statusCode)
        }
        return .modified(
            data: data,
            etag: http.value(forHTTPHeaderField: "ETag"),
            lastModified: http.value(forHTTPHeaderField: "Last-Modified")
        )
    }
}
