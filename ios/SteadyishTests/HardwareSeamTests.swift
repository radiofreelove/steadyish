import AVFoundation
import CoreHaptics
import Foundation
import os
import Testing

@testable import Steadyish

/// Checks the thin layer over Apple's hardware as far as a machine without a
/// motor or a speaker can. Nothing here needs either one.
@MainActor
@Suite("Motor, speaker and network")
struct HardwareSeamTests {
    private let score: HapticScore

    init() throws {
        score = HapticScore(pattern: try bundledEdition().resets[0].hapticPattern)
    }

    // MARK: Motor

    @Test("a swell becomes one long event under its own intensity curve")
    func swells() throws {
        let swell = try #require(score.swells.dropFirst(2).first)
        let event = swell.event
        #expect(event.type == .hapticContinuous)
        #expect(event.relativeTime == Double(swell.startMs) / 1000)
        #expect(event.duration == Double(swell.durationMs) / 1000)
        #expect(value(.hapticIntensity, of: event) == Float(swell.intensityMilli) / 1000)
        #expect(value(.hapticSharpness, of: event) == Float(HapticEnvelope.sharpnessMilli) / 1000)

        let curve = swell.curve
        #expect(curve.parameterID == .hapticIntensityControl)
        #expect(curve.relativeTime == event.relativeTime)
        #expect(curve.controlPoints.map(\.relativeTime) == swell.points.map { Double($0.ms) / 1000 })
        #expect(curve.controlPoints.map(\.value) == swell.points.map { Float($0.levelMilli) / 1000 })
    }

    @Test("a tap becomes one short event")
    func taps() throws {
        let tap = try #require(score.taps.last)
        #expect(tap.event.type == .hapticTransient)
        #expect(tap.event.relativeTime == Double(tap.atMs) / 1000)
        #expect(value(.hapticIntensity, of: tap.event) == Float(tap.intensityMilli) / 1000)
    }

    @Test("Core Haptics accepts every reset in the app, whole or resumed")
    func patterns() throws {
        for reset in try bundledEdition().resets {
            let score = HapticScore(pattern: reset.hapticPattern)
            #expect(try score.patterns().count == 2)
            #expect(try score.rest(fromMs: reset.hapticPattern.cycleMs).patterns().count == 2)
            #expect(try score.rest(fromMs: reset.hapticPattern.totalMs).patterns().isEmpty)
        }
    }

    private func value(_ id: CHHapticEvent.ParameterID, of event: CHHapticEvent) -> Float? {
        event.eventParameters.first { $0.parameterID == id }?.value
    }

    // MARK: Speaker

    @Test("the session plays through the mute switch and does not mix")
    func audioSession() throws {
        try DeviceSpeaker().configure()
        let session = AVAudioSession.sharedInstance()
        #expect(session.category == .playback)
        #expect(session.mode == .spokenAudio)
        #expect(session.categoryOptions.isEmpty)
    }

    @Test("bytes that are no recording do not open")
    func refusesNoise() {
        #expect(throws: (any Error).self) {
            try DeviceSpeaker().open(recording: Data("noise".utf8))
        }
    }

    // MARK: Network

    @Test("a request carries no cookies, no query and nothing about the reader")
    func anonymousRequest() async throws {
        let url = try #require(URL(string: SiteConfig.editionFeed))
        let echo = try await AnonymousLoader(protocols: [EchoProtocol.self]).load(url, limit: 10_000)
        let request = try JSONDecoder().decode([String: String].self, from: echo)
        #expect(request["method"] == "GET")
        #expect(request["url"] == SiteConfig.editionFeed)
        #expect(request["body"] == "none")
        for header in ["Cookie", "Authorization", "If-None-Match", "Referer", "X-Device"] {
            #expect(request[header] == nil)
        }
    }

    @Test("an answer that is too long, or not a plain yes, is refused")
    func refusedAnswers() async throws {
        let loader = AnonymousLoader(protocols: [EchoProtocol.self])
        let url = try #require(URL(string: SiteConfig.editionFeed))
        await #expect(throws: LoadProblem.tooLarge) { try await loader.load(url, limit: 3) }
        await #expect(throws: LoadProblem.tooLarge) { try await loader.load(url, limit: -1) }
        let missing = try #require(URL(string: "\(SiteConfig.website)/404"))
        await #expect(throws: LoadProblem.status(404)) { try await loader.load(missing, limit: 10_000) }
        let moved = try #require(URL(string: "\(SiteConfig.website)/301"))
        await #expect(throws: LoadProblem.status(301)) { try await loader.load(moved, limit: 10_000) }
    }

    @Test("a header claiming too many bytes is refused before any body arrives")
    func oversizedHeaderStopsLoading() async throws {
        OversizedHeaderProtocol.state.withLock { $0 = .init() }
        let loader = AnonymousLoader(protocols: [OversizedHeaderProtocol.self])
        let url = try #require(URL(string: SiteConfig.editionFeed))
        await #expect(throws: LoadProblem.tooLarge) { try await loader.load(url, limit: 16) }
        for _ in 0..<100 {
            if OversizedHeaderProtocol.state.withLock({ $0.stopped }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let snapshot = OversizedHeaderProtocol.state.withLock { $0 }
        #expect(snapshot.stopped)
        #expect(!snapshot.finished)
    }

    @Test("a chunked stream over the limit is cut off before it finishes")
    func chunkedStreamStopsBeforeCompletion() async throws {
        ChunkedOverflowProtocol.state.withLock { $0 = .init() }
        let loader = AnonymousLoader(protocols: [ChunkedOverflowProtocol.self])
        let url = try #require(URL(string: SiteConfig.editionFeed))
        await #expect(throws: LoadProblem.tooLarge) { try await loader.load(url, limit: 10) }
        for _ in 0..<100 {
            if ChunkedOverflowProtocol.state.withLock({ $0.stopped }) { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        let snapshot = ChunkedOverflowProtocol.state.withLock { $0 }
        #expect(snapshot.stopped)
        #expect(!snapshot.finished)
        #expect(snapshot.chunksSent < ChunkedOverflowProtocol.totalChunks)
    }
}

/// Answers a request with a description of itself.
private final class EchoProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let client else { return }
        let status = Int(url.lastPathComponent) ?? 200
        var seen = request.allHTTPHeaderFields ?? [:]
        seen["method"] = request.httpMethod
        seen["url"] = url.absoluteString
        seen["body"] = request.httpBody == nil && request.httpBodyStream == nil ? "none" : "some"
        let headers = status == 301 ? ["Location": "https://example.com/elsewhere"] : [:]
        guard let response = HTTPURLResponse(
            url: url, statusCode: status, httpVersion: nil, headerFields: headers
        ) else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client.urlProtocol(self, didLoad: (try? JSONEncoder().encode(seen)) ?? Data())
        client.urlProtocolDidFinishLoading(self)
    }
}

/// Sends a 200 response whose Content-Length exceeds the caller's limit and
/// withholds the body so only a header check finishes promptly.
private final class OversizedHeaderProtocol: URLProtocol, @unchecked Sendable {
    struct State: Sendable {
        var stopped = false
        var finished = false
    }

    static let state = OSAllocatedUnfairLock(initialState: State())

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let client else { return }
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: [
                "Content-Type": "application/json",
                "X-Content-Type-Options": "nosniff",
                "Content-Length": "10000",
            ]
        ) else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }

    override func stopLoading() {
        Self.state.withLock { $0.stopped = true }
    }
}

/// Streams chunks without a Content-Length header so the loader must count
/// bytes as they arrive and cancel before the full body completes.
private final class ChunkedOverflowProtocol: URLProtocol, @unchecked Sendable {
    struct State: Sendable {
        var stopped = false
        var finished = false
        var chunksSent = 0
    }

    static let totalChunks = 100
    static let chunkSize = 8
    static let state = OSAllocatedUnfairLock(initialState: State())
    private let feedTask = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let client else { return }
        guard let response = HTTPURLResponse(
            url: url,
            statusCode: 200,
            httpVersion: "HTTP/1.1",
            headerFields: nil
        ) else { return }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)

        let chunk = Data(repeating: 0x61, count: Self.chunkSize)
        for _ in 0..<2 {
            guard !Self.state.withLock({ $0.stopped }) else { return }
            Self.state.withLock { $0.chunksSent += 1 }
            client.urlProtocol(self, didLoad: chunk)
        }

        let ref = WeakProtocolRef(value: self)
        let chunkSize = Self.chunkSize
        let totalChunks = Self.totalChunks
        let task = Task.detached { @Sendable in
            let streamChunk = Data(repeating: 0x61, count: chunkSize)
            for _ in 2..<totalChunks {
                try? await Task.sleep(for: .milliseconds(50))
                guard let proto = ref.value, !Task.isCancelled else { return }
                let shouldSend = ChunkedOverflowProtocol.state.withLock { state -> Bool in
                    guard !state.stopped else { return false }
                    state.chunksSent += 1
                    return true
                }
                guard shouldSend, let client = proto.client else { return }
                client.urlProtocol(proto, didLoad: streamChunk)
            }
            guard let proto = ref.value, !Task.isCancelled else { return }
            let shouldFinish = ChunkedOverflowProtocol.state.withLock { state -> Bool in
                guard !state.stopped else { return false }
                state.finished = true
                return true
            }
            if shouldFinish {
                proto.client?.urlProtocolDidFinishLoading(proto)
            }
        }
        if Self.state.withLock({ $0.stopped }) {
            task.cancel()
        } else {
            feedTask.withLock { $0 = task }
        }
    }

    private struct WeakProtocolRef: @unchecked Sendable {
        weak var value: ChunkedOverflowProtocol?
    }

    override func stopLoading() {
        Self.state.withLock { $0.stopped = true }
        let task = feedTask.withLock { task -> Task<Void, Never>? in
            let current = task
            task = nil
            return current
        }
        task?.cancel()
    }
}
