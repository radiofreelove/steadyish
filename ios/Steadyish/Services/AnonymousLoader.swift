import Foundation

/// Sends requests that say nothing about who is asking.
///
/// No cookies, no cache, no stored passwords and no redirects, so a request
/// can only ever reach the address the app was built with.
final class AnonymousLoader: NSObject, ByteLoading, URLSessionTaskDelegate {
    private let session: URLSession

    /// Tests pass `protocols` to answer requests themselves.
    init(protocols: [AnyClass] = []) {
        let setup = URLSessionConfiguration.ephemeral
        setup.httpCookieStorage = nil
        setup.httpCookieAcceptPolicy = .never
        setup.httpShouldSetCookies = false
        setup.urlCredentialStorage = nil
        setup.urlCache = nil
        setup.requestCachePolicy = .reloadIgnoringLocalCacheData
        setup.timeoutIntervalForRequest = 20
        setup.timeoutIntervalForResource = 120
        if !protocols.isEmpty { setup.protocolClasses = protocols }
        session = URLSession(configuration: setup)
    }

    func load(_ url: URL, limit: Int) async throws -> Data {
        let (data, response) = try await session.data(from: url, delegate: self)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw LoadProblem.status(status) }
        guard data.count <= limit else { throw LoadProblem.tooLarge }
        return data
    }

    /// Refuses every redirect. The redirect itself then counts as the answer.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
