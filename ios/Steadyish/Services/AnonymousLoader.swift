import Foundation
import os

/// Sends requests that say nothing about who is asking.
///
/// No cookies, no cache, no stored passwords and no redirects, so a request
/// can only ever reach the address the app was built with.
final class AnonymousLoader: NSObject, ByteLoading {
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

    private struct TaskSlot: @unchecked Sendable {
        var task: URLSessionDataTask?
    }

    func load(_ url: URL, limit: Int) async throws -> Data {
        let taskBox = OSAllocatedUnfairLock(initialState: TaskSlot())
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let task = session.dataTask(with: url)
                let delegate = BoundedDataDelegate(limit: limit, continuation: continuation)
                task.delegate = delegate
                let cancelledEarly = taskBox.withLock { slot -> Bool in
                    if slot.task == nil && Task.isCancelled { return true }
                    slot.task = task
                    return false
                }
                if cancelledEarly {
                    delegate.finish(.failure(CancellationError()))
                    return
                }
                task.resume()
            }
        } onCancel: {
            let task = taskBox.withLock { slot -> TaskSlot in
                let current = slot
                slot.task = nil
                return current
            }
            task.task?.cancel()
        }
    }
}

/// Streams a response through `URLSessionDataDelegate` so oversized headers
/// cancel immediately before any body bytes arrive, and oversized chunked
/// streams cancel as soon as accumulated bytes exceed `limit`.
private final class BoundedDataDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private struct State {
        var data = Data()
        var continuation: CheckedContinuation<Data, any Error>?
        var resumed = false
    }

    private let limit: Int
    private let state: OSAllocatedUnfairLock<State>

    init(limit: Int, continuation: CheckedContinuation<Data, any Error>) {
        self.limit = limit
        state = OSAllocatedUnfairLock(initialState: State(continuation: continuation))
    }

    func finish(_ result: Result<Data, any Error>) {
        let continuation = state.withLock { state -> CheckedContinuation<Data, any Error>? in
            guard !state.resumed, let cont = state.continuation else { return nil }
            state.resumed = true
            state.continuation = nil
            state.data = Data()
            return cont
        }
        continuation?.resume(with: result)
    }

    /// Refuses every redirect. The redirect itself then counts as the answer.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            completionHandler(.cancel)
            finish(.failure(LoadProblem.status(status)))
            return
        }
        guard limit >= 0, response.expectedContentLength <= Int64(limit) else {
            completionHandler(.cancel)
            finish(.failure(LoadProblem.tooLarge))
            return
        }
        if response.expectedContentLength > 0 {
            let reserve = min(Int(response.expectedContentLength), limit)
            state.withLock { $0.data.reserveCapacity(reserve) }
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
        let exceeded = state.withLock { state -> Bool in
            if state.resumed { return false }
            if chunk.count > limit - state.data.count { return true }
            state.data.append(chunk)
            return false
        }
        if exceeded {
            dataTask.cancel()
            finish(.failure(LoadProblem.tooLarge))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let outcome = state.withLock { state -> (CheckedContinuation<Data, any Error>, Result<Data, any Error>)? in
            guard !state.resumed, let cont = state.continuation else { return nil }
            state.resumed = true
            state.continuation = nil
            let result: Result<Data, any Error> = error.map(Result.failure) ?? .success(state.data)
            state.data = Data()
            return (cont, result)
        }
        if let (cont, result) = outcome {
            cont.resume(with: result)
        }
    }
}
