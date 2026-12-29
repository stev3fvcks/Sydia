import Foundation

/// A minimal HTTP response value used by the repository client.
public struct HTTPResponse: Sendable {
    public var statusCode: Int
    /// Lowercased header names.
    public var headers: [String: String]
    public var body: Data
    public var url: URL?

    public init(statusCode: Int, headers: [String: String] = [:], body: Data = Data(), url: URL? = nil) {
        self.statusCode = statusCode
        self.headers = headers
        self.body = body
        self.url = url
    }
}

/// Abstraction over HTTP so repository logic can be tested with fixtures.
///
/// The requirement is callback based so `SydiaCore` compiles for iOS 12.
/// Modern callers (iOS 13+/macOS 10.15+) also get an `async` convenience via
/// the extension below.
public protocol HTTPClient: Sendable {
    func get(
        _ url: URL,
        headers: [String: String],
        completion: @escaping @Sendable (Result<HTTPResponse, Error>) -> Void
    )
}

private final class HTTPResultBox: @unchecked Sendable {
    var result: Result<HTTPResponse, Error>?
}

public extension HTTPClient {
    /// Synchronous bridge for legacy callers (call from a background queue).
    func getSync(_ url: URL, headers: [String: String]) throws -> HTTPResponse {
        let semaphore = DispatchSemaphore(value: 0)
        let box = HTTPResultBox()
        get(url, headers: headers) { result in
            box.result = result
            semaphore.signal()
        }
        semaphore.wait()
        guard let result = box.result else {
            throw URLError(.unknown)
        }
        return try result.get()
    }

    @available(iOS 13.0, macOS 10.15, *)
    func get(_ url: URL, headers: [String: String]) async throws -> HTTPResponse {
        try await withCheckedThrowingContinuation { continuation in
            get(url, headers: headers) { result in
                continuation.resume(with: result)
            }
        }
    }
}

/// The production client, backed by `URLSession` with no persistent HTTP cache
/// (Sydia manages its own index cache and ETags).
public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init(timeout: TimeInterval = 30) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout * 4
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.urlCache = nil
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Sydia/0.1 (iOS; +https://github.com/stev3fvcks/Sydia)",
        ]
        self.session = URLSession(configuration: configuration)
    }

    public func get(
        _ url: URL,
        headers: [String: String],
        completion: @escaping @Sendable (Result<HTTPResponse, Error>) -> Void
    ) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let task = session.dataTask(with: request) { data, response, error in
            if let error {
                completion(.failure(error))
                return
            }
            guard let http = response as? HTTPURLResponse else {
                completion(.failure(URLError(.badServerResponse)))
                return
            }
            var responseHeaders: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let key = key as? String {
                    responseHeaders[key.lowercased()] = "\(value)"
                }
            }
            completion(.success(HTTPResponse(
                statusCode: http.statusCode,
                headers: responseHeaders,
                body: data ?? Data(),
                url: http.url
            )))
        }
        task.resume()
    }
}
