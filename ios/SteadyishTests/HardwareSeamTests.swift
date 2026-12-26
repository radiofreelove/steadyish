import AVFoundation
import CoreHaptics
import Foundation
import MediaPlayer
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

    @Test("lock screen skip and scrub commands are enabled only for timed recordings")
    func remoteSeekCommandsFollowDuration() {
        let speaker = DeviceSpeaker()
        let center = MPRemoteCommandCenter.shared()
        #expect(center.skipBackwardCommand.preferredIntervals == [15])
        #expect(center.skipForwardCommand.preferredIntervals == [15])

        speaker.show(NowPlaying(title: "Reset", duration: 90, position: 15, isPlaying: true))
        #expect(center.skipBackwardCommand.isEnabled)
        #expect(center.skipForwardCommand.isEnabled)
        #expect(center.changePlaybackPositionCommand.isEnabled)

        speaker.show(NowPlaying(title: "Reset", duration: nil, position: 0, isPlaying: true))
        #expect(!center.skipBackwardCommand.isEnabled)
        #expect(!center.skipForwardCommand.isEnabled)
        #expect(!center.changePlaybackPositionCommand.isEnabled)

        speaker.show(nil)
        #expect(!center.skipBackwardCommand.isEnabled)
        #expect(!center.skipForwardCommand.isEnabled)
        #expect(!center.changePlaybackPositionCommand.isEnabled)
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
        let missing = try #require(URL(string: "\(SiteConfig.website)/404"))
        await #expect(throws: LoadProblem.status(404)) { try await loader.load(missing, limit: 10_000) }
        let moved = try #require(URL(string: "\(SiteConfig.website)/301"))
        await #expect(throws: LoadProblem.status(301)) { try await loader.load(moved, limit: 10_000) }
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
