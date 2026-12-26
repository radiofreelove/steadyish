import Foundation
import Observation

/// Something that can be heard: a recording, or the device reading a text.
@MainActor
protocol Playback: AnyObject {
    /// Nil when nobody knows, as with the device's own voice.
    var duration: TimeInterval? { get }
    var position: TimeInterval { get }

    func play()
    func pause()
    func rewind()
    func seek(to time: TimeInterval)
    func stop()
}

/// What the lock screen shows.
struct NowPlaying: Equatable, Sendable {
    let title: String
    let duration: TimeInterval?
    let position: TimeInterval
    let isPlaying: Bool
}

/// Something that happened outside the app's own buttons.
enum SoundEvent: Equatable, Sendable {
    enum Command: Equatable, Sendable {
        case play, pause, toggle
        case skipBackward(TimeInterval)
        case skipForward(TimeInterval)
        case seek(TimeInterval)
    }

    case finished
    /// A phone call, an alarm or another app.
    case interrupted
    case headphonesUnplugged
    /// Somebody just turned VoiceOver on.
    case voiceOverStarted
    /// VoiceOver moved to another element and is about to read it.
    case voiceOverMoved
    /// A button on the lock screen or on the headphones.
    case command(Command)
}

/// The device's audio system.
///
/// Build machines have no speaker, so tests pass one that makes no sound.
@MainActor
protocol SoundSystem: AnyObject {
    var onEvent: (@MainActor (SoundEvent) -> Void)? { get set }

    func activate() throws
    func deactivate()
    func open(recording: Data) throws -> any Playback
    func open(paragraphs: [String]) -> any Playback
    func show(_ nowPlaying: NowPlaying?)
}

/// Plays one spoken reset at a time.
///
/// Every reset can be heard. If there is no recording, or no connection to
/// fetch it, the device reads the transcript.
@MainActor
@Observable
final class AudioPlayerService {
    enum Stage: Equatable, Sendable {
        case idle, fetching, playing, paused
        case failed(FetchProblem)
    }

    private(set) var usesDeviceVoice = false
    private var stage = Stage.idle
    private var reset: ResetItem?
    private var positionRevision = 0

    @ObservationIgnored var onStart: (@MainActor () -> Void)?
    @ObservationIgnored private var playback: (any Playback)?
    @ObservationIgnored private var startedAt = Duration.zero
    @ObservationIgnored private let clips: EditionFetcher
    @ObservationIgnored private let speaker: any SoundSystem
    @ObservationIgnored private let now: @MainActor () -> Duration

    /// VoiceOver may read a button again right after it was pressed. That is
    /// not somebody moving on.
    private static let settling = Duration.seconds(2)

    init(clips: EditionFetcher, speaker: any SoundSystem, now: @escaping @MainActor () -> Duration) {
        self.clips = clips
        self.speaker = speaker
        self.now = now
        speaker.onEvent = { [weak self] in self?.handle($0) }
    }

    /// Where `reset` stands. Everything but the current one is idle.
    func stage(for reset: ResetItem) -> Stage {
        self.reset?.id == reset.id ? stage : .idle
    }

    var position: TimeInterval {
        _ = positionRevision
        return playback?.position ?? 0
    }
    var duration: TimeInterval? { playback?.duration }

    // MARK: Controls

    /// Plays the recording, fetching it first if this device has no copy.
    func play(_ reset: ResetItem) async {
        guard let audio = reset.audio else { return }
        stop()
        self.reset = reset
        usesDeviceVoice = false
        stage = .fetching
        do {
            let clip = try await clips.fetchVerifiedAudio(for: audio)
            guard stage(for: reset) == .fetching else { return }
            begin { try speaker.open(recording: clip) }
        } catch {
            if stage(for: reset) == .fetching { stage = .failed(error) }
        }
    }

    /// Lets the device read the transcript.
    func readAloud(_ reset: ResetItem) {
        stop()
        self.reset = reset
        usesDeviceVoice = true
        begin { speaker.open(paragraphs: reset.paragraphs) }
    }

    func toggle() {
        if stage == .playing { pause() } else { resume() }
    }

    func pause() {
        guard stage == .playing else { return }
        playback?.pause()
        stage = .paused
        updatePanel()
    }

    func resume() {
        guard stage == .paused else { return }
        start()
    }

    func startOver() {
        playback?.rewind()
        positionRevision += 1
        updatePanel()
    }

    func seek(to time: TimeInterval) {
        guard let playback, let duration = playback.duration else { return }
        playback.seek(to: min(max(time, 0), duration))
        positionRevision += 1
        updatePanel()
    }

    func skip(by seconds: TimeInterval) {
        guard let playback, let duration = playback.duration else { return }
        playback.seek(to: min(max(playback.position + seconds, 0), duration))
        positionRevision += 1
        updatePanel()
    }

    func stop() {
        guard stage != .idle else { return }
        playback?.stop()
        playback = nil
        stage = .idle
        speaker.show(nil)
        speaker.deactivate()
    }

    // MARK: Playback

    private func begin(_ open: () throws -> any Playback) {
        do {
            try speaker.activate()
            playback = try open()
            start()
        } catch {
            stop()
            stage = .failed(.refused)
        }
    }

    private func start() {
        startedAt = now()
        playback?.play()
        stage = .playing
        updatePanel()
        onStart?()
    }

    private func handle(_ event: SoundEvent) {
        switch event {
        case .finished: stop()
        case .interrupted, .headphonesUnplugged, .voiceOverStarted, .command(.pause): pause()
        case .voiceOverMoved: if now() - startedAt > Self.settling { pause() }
        case .command(.play): resume()
        case .command(.toggle): toggle()
        case .command(.skipBackward(let interval)): skip(by: -interval)
        case .command(.skipForward(let interval)): skip(by: interval)
        case .command(.seek(let position)): seek(to: position)
        }
    }

    private func updatePanel() {
        guard let reset, let playback else { return }
        speaker.show(
            NowPlaying(
                title: reset.title,
                duration: playback.duration,
                position: playback.position,
                isPlaying: stage == .playing
            )
        )
    }
}
