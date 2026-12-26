import Foundation
import Testing

@testable import Steadyish

/// A speaker that makes no sound and remembers what it was told.
@MainActor
final class FakeSpeaker: SoundSystem {
    var onEvent: (@MainActor (SoundEvent) -> Void)?
    var refuses = false
    private(set) var opened: [Track] = []
    private(set) var panel: NowPlaying?
    private(set) var isActive = false

    enum Kind: Equatable { case recording(Data), voice([String]) }

    final class Track: Playback {
        let kind: Kind
        var position: TimeInterval = 0
        var isPlaying = false
        var duration: TimeInterval? { if case .recording = kind { 90 } else { nil } }

        init(_ kind: Kind) { self.kind = kind }

        func play() { isPlaying = true }
        func pause() { isPlaying = false }
        func rewind() { position = 0 }
        func seek(to time: TimeInterval) {
            guard let duration else { return }
            position = min(max(time, 0), duration)
        }
        func stop() { isPlaying = false }
    }

    func activate() throws {
        if refuses { throw CocoaError(.featureUnsupported) }
        isActive = true
    }

    func deactivate() { isActive = false }

    func open(recording: Data) throws -> any Playback {
        opened.append(Track(.recording(recording)))
        return opened[opened.count - 1]
    }

    func open(paragraphs: [String]) -> any Playback {
        opened.append(Track(.voice(paragraphs)))
        return opened[opened.count - 1]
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
        speaker.onEvent?(.command(.skipForward(15)))
        #expect(player.position == 15)
        #expect(speaker.panel?.position == 15)
        speaker.onEvent?(.command(.seek(60)))
        #expect(player.position == 60)
        #expect(speaker.panel?.position == 60)
        speaker.onEvent?(.command(.skipBackward(15)))
        #expect(player.position == 45)
        #expect(speaker.panel?.position == 45)
    }

    @Test("skips and seeks within bounds while playing and while paused")
    func skipsAndSeeks() async {
        await playing()
        player.skip(by: 15)
        #expect(player.position == 15)
        #expect(speaker.panel?.position == 15)
        player.skip(by: -30)
        #expect(player.position == 0)
        player.seek(to: 120)
        #expect(player.position == 90)
        player.seek(to: -5)
        #expect(player.position == 0)

        player.toggle()
        #expect(player.stage(for: reset) == .paused)
        player.skip(by: 15)
        #expect(player.position == 15)
        #expect(player.stage(for: reset) == .paused)
        #expect(speaker.panel?.position == 15)
        #expect(speaker.panel?.isPlaying == false)
        player.seek(to: 42)
        #expect(player.position == 42)
        #expect(speaker.panel?.position == 42)
    }

    @Test("device voice ignores skip and seek")
    func deviceVoiceIgnoresSeek() throws {
        let silent = try Self.reset(1, clip: nil)
        player.readAloud(silent)
        player.skip(by: 15)
        player.seek(to: 30)
        #expect(player.duration == nil)
        #expect(player.position == 0)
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

    @Test("a device that refuses to play says so")
    func speakerFails() async {
        speaker.refuses = true
        await playing()
        #expect(player.stage(for: reset) == .failed(.refused))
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
