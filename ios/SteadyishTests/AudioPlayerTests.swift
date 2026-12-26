import Foundation
import Testing

@testable import Steadyish

/// A speaker that makes no sound and remembers what it was told.
@MainActor
final class FakeSpeaker: SoundSystem {
    var onEvent: (@MainActor (SoundEvent) -> Void)?
    var refuses = false
    var openFails = false
    var playSucceeds = true
    private(set) var opened: [Track] = []
    private(set) var panel: NowPlaying?
    private(set) var isActive = false
    private(set) var log: [String] = []

    enum Kind: Equatable { case recording(Data), voice([String]) }

    final class Track: Playback {
        let kind: Kind
        var position: TimeInterval = 0
        var isPlaying = false
        private let onPlay: @MainActor () -> Bool
        var duration: TimeInterval? { if case .recording = kind { 90 } else { nil } }

        init(_ kind: Kind, onPlay: @escaping @MainActor () -> Bool) {
            self.kind = kind
            self.onPlay = onPlay
        }

        func play() -> Bool {
            let started = onPlay()
            isPlaying = started
            return started
        }

        func pause() { isPlaying = false }
        func rewind() { position = 0 }
        func stop() { isPlaying = false }
    }

    func activate() throws {
        log.append("activate")
        if refuses { throw CocoaError(.featureUnsupported) }
        isActive = true
    }

    func deactivate() { isActive = false }

    func open(recording: Data) throws -> any Playback {
        if openFails { throw CocoaError(.fileReadCorruptFile) }
        let track = Track(.recording(recording)) { [weak self] in
            self?.log.append("play")
            return self?.playSucceeds ?? false
        }
        opened.append(track)
        return track
    }

    func open(paragraphs: [String]) -> any Playback {
        let track = Track(.voice(paragraphs)) { [weak self] in
            self?.log.append("play")
            return self?.playSucceeds ?? false
        }
        opened.append(track)
        return track
    }

    func show(_ nowPlaying: NowPlaying?) { panel = nowPlaying }
}

@MainActor
@Suite("Spoken resets")
struct AudioPlayerTests {
    let folder: ScratchFolder
    let site = FakeSite()
    let speaker = FakeSpeaker()
    let clock = Clock()
    let player: AudioPlayerService
    let reset: ResetItem
    let clip = Data("a recording, as far as anybody here can tell".utf8)

    @MainActor
    final class Clock { var seconds = 0 }

    init() throws {
        folder = try ScratchFolder()
        let clock = clock
        player = AudioPlayerService(
            clips: EditionFetcher(loader: site, folder: folder.url),
            speaker: speaker,
            now: { .seconds(clock.seconds) }
        )
        reset = try Self.reset(0, clip: clip)
    }

    private static func reset(_ index: Int, clip: Data?) throws -> ResetItem {
        let bundled = try bundledEdition().resets[index]
        let audio = clip.map { data in
            AudioAsset(
                url: AudioAsset.address(clipID: bundled.id, sha256: Digest.hex(data)),
                sha256: Digest.hex(data),
                durationSeconds: 90,
                bytes: data.count,
                voiceId: "steadyish-dry-warm-v1",
                codec: "aac-lc-64k-mono-48k"
            )
        }
        return ResetItem(
            id: bundled.id, situation: bundled.situation, title: bundled.title,
            subtitle: bundled.subtitle, durationSeconds: bundled.durationSeconds,
            evidenceMechanism: bundled.evidenceMechanism, skepticNote: bundled.skepticNote,
            citationUrl: bundled.citationUrl, hapticPattern: bundled.hapticPattern,
            audio: audio, transcript: bundled.transcript
        )
    }

    private func playing() async {
        await site.serve(.success(clip), at: reset.audio?.url ?? "")
        await player.play(reset)
    }

    @Test("fetches the clip, plays it, and fills the lock screen")
    func plays() async {
        await playing()
        #expect(player.stage(for: reset) == .playing)
        #expect(speaker.isActive)
        #expect(speaker.opened.map(\.kind) == [.recording(clip)])
        #expect(speaker.opened.first?.isPlaying == true)
        #expect(speaker.panel == NowPlaying(
            title: reset.title, duration: 90, position: 0, isPlaying: true
        ))
    }

    @Test("says what went wrong, and opens nothing", arguments: [
        (URLError(.notConnectedToInternet) as any Error, FetchProblem.offline),
        (LoadProblem.status(404), .missing),
    ])
    func reportsProblems(error: any Error, problem: FetchProblem) async {
        await site.serve(.failure(error), at: reset.audio?.url ?? "")
        await player.play(reset)
        #expect(player.stage(for: reset) == .failed(problem))
        #expect(speaker.opened.isEmpty)
        #expect(!speaker.isActive)
    }

    @Test("a clip that does not match the guide is never opened")
    func refusesWrongClip() async {
        await site.serve(.success(Data("swapped".utf8)), at: reset.audio?.url ?? "")
        await player.play(reset)
        #expect(player.stage(for: reset) == .failed(.refused))
        #expect(speaker.opened.isEmpty)
    }

    @Test("pauses, carries on, and starts over")
    func controls() async {
        await playing()
        speaker.opened.first?.position = 30
        player.toggle()
        #expect(player.stage(for: reset) == .paused)
        #expect(speaker.panel?.isPlaying == false)
        #expect(speaker.panel?.position == 30)
        player.toggle()
        #expect(player.stage(for: reset) == .playing)
        #expect(player.position == 30)
        player.startOver()
        #expect(player.position == 0)
        #expect(player.stage(for: reset) == .playing)
    }

    @Test("stops talking at once", arguments: [
        SoundEvent.interrupted, .headphonesUnplugged, .voiceOverStarted, .command(.pause),
    ])
    func yields(event: SoundEvent) async {
        await playing()
        speaker.onEvent?(event)
        #expect(player.stage(for: reset) == .paused)
        #expect(speaker.opened.first?.isPlaying == false)
    }

    @Test("lets VoiceOver speak, except right after Play was pressed")
    func yieldsToVoiceOver() async {
        await playing()
        clock.seconds = 1
        speaker.onEvent?(.voiceOverMoved)
        #expect(player.stage(for: reset) == .playing)
        clock.seconds = 3
        speaker.onEvent?(.voiceOverMoved)
        #expect(player.stage(for: reset) == .paused)
    }

    @Test("answers the lock screen")
    func remoteCommands() async {
        await playing()
        speaker.onEvent?(.command(.toggle))
        #expect(player.stage(for: reset) == .paused)
        speaker.onEvent?(.command(.play))
        #expect(player.stage(for: reset) == .playing)
    }

    @Test("gives the sound back when it is done")
    func finishes() async {
        await playing()
        speaker.onEvent?(.finished)
        #expect(player.stage(for: reset) == .idle)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
        // A late lock screen tap has nothing to play.
        speaker.onEvent?(.command(.play))
        #expect(player.stage(for: reset) == .idle)
    }

    @Test("reads aloud with the device's own voice, without a connection")
    func readsAloud() async throws {
        let silent = try Self.reset(1, clip: nil)
        player.readAloud(silent)
        #expect(player.stage(for: silent) == .playing)
        #expect(player.usesDeviceVoice)
        #expect(speaker.opened.map(\.kind) == [
            .voice(silent.paragraphs),
        ])
        #expect(speaker.panel?.duration == nil)
        #expect(await site.requests.isEmpty)
    }

    @Test("a transcript splits into short paragraphs and loses no word")
    func paragraphs() throws {
        for reset in try bundledEdition().resets {
            #expect(reset.paragraphs.joined(separator: "\n\n") == reset.transcript)
            #expect(reset.paragraphs.allSatisfy { (1...400).contains($0.count) })
        }
    }

    @Test("one voice at a time")
    func replaces() async throws {
        await playing()
        let other = try Self.reset(1, clip: nil)
        player.readAloud(other)
        #expect(player.stage(for: reset) == .idle)
        #expect(speaker.opened.first?.isPlaying == false)
        #expect(player.stage(for: other) == .playing)
    }

    @Test("leaving during a download keeps the clip and stays quiet")
    func leavesQuietly() async {
        await site.serve(.success(clip), at: reset.audio?.url ?? "")
        await site.hold()
        async let playing: Void = player.play(reset)
        while await site.requests.isEmpty { await Task.yield() }
        #expect(player.stage(for: reset) == .fetching)
        player.stop()
        await site.release()
        await playing
        #expect(player.stage(for: reset) == .idle)
        #expect(speaker.opened.isEmpty)
        #expect(folder.files.count == 1)
    }

    @Test("a device that refuses to play enters local playback failure, not signature refused")
    func speakerFails() async {
        speaker.refuses = true
        await playing()
        #expect(player.stage(for: reset) == .playbackFailed)
        #expect(!player.usesDeviceVoice)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)

        // Retrying succeeds once the audio session is free.
        speaker.refuses = false
        await player.play(reset)
        #expect(player.stage(for: reset) == .playing)
        #expect(speaker.panel?.isPlaying == true)
    }

    @Test("read-aloud activation failure enters local playback failure and recovers on retry")
    func readAloudSpeakerFails() async throws {
        let silent = try Self.reset(1, clip: nil)
        speaker.refuses = true
        player.readAloud(silent)
        #expect(player.stage(for: silent) == .playbackFailed)
        #expect(player.usesDeviceVoice)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)

        speaker.refuses = false
        player.readAloud(silent)
        #expect(player.stage(for: silent) == .playing)
        #expect(speaker.panel?.isPlaying == true)
    }

    @Test("a decoder open failure enters local playback failure, not signature refused")
    func openFails() async {
        speaker.openFails = true
        await playing()
        #expect(player.stage(for: reset) == .playbackFailed)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
    }

    @Test("when playback.play() returns false on start, does not enter playing or publish NowPlaying")
    func playReturnsFalseOnStart() async {
        var starts = 0
        player.onStart = { starts += 1 }
        speaker.playSucceeds = false
        await playing()
        #expect(player.stage(for: reset) == .playbackFailed)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
        #expect(starts == 0)
    }

    @Test("when read-aloud playback.play() returns false, cleans up session and does not enter playing")
    func readAloudPlayReturnsFalse() async throws {
        let silent = try Self.reset(1, clip: nil)
        speaker.playSucceeds = false
        player.readAloud(silent)
        #expect(player.stage(for: silent) == .playbackFailed)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
    }

    @Test("manual resume after interruption reactivates the audio session before calling play()")
    func resumeReactivatesSession() async {
        await playing()
        speaker.onEvent?(.interrupted)
        #expect(player.stage(for: reset) == .paused)

        let countBeforeResume = speaker.log.count
        player.resume()
        #expect(player.stage(for: reset) == .playing)
        #expect(Array(speaker.log.dropFirst(countBeforeResume)) == ["activate", "play"])
        #expect(speaker.isActive)
        #expect(speaker.panel?.isPlaying == true)
    }

    @Test("resume fails cleanly when speaker activation throws")
    func resumeActivationFails() async {
        await playing()
        speaker.onEvent?(.interrupted)
        #expect(player.stage(for: reset) == .paused)

        speaker.refuses = true
        player.resume()
        #expect(player.stage(for: reset) == .playbackFailed)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
    }

    @Test("resume fails cleanly when playback.play() returns false")
    func resumePlayReturnsFalse() async {
        await playing()
        speaker.onEvent?(.interrupted)
        #expect(player.stage(for: reset) == .paused)

        speaker.playSucceeds = false
        player.resume()
        #expect(player.stage(for: reset) == .playbackFailed)
        #expect(speaker.panel == nil)
        #expect(!speaker.isActive)
    }

    @Test("tells the app when it starts, so the pacer can stop")
    func announcesStart() async {
        var starts = 0
        player.onStart = { starts += 1 }
        await playing()
        player.toggle()
        player.toggle()
        #expect(starts == 2)
    }
}
