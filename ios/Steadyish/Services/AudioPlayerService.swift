import Foundation
import Observation

/// Something that can be heard: a recording, or the device reading a text.
@MainActor
protocol Playback: AnyObject {
    /// Nil when nobody knows, as with the device's own voice.
    var duration: TimeInterval? { get }
    var position: TimeInterval { get }
    /// Current and total paragraphs while the device reads aloud, or nil for recordings.
    var speechProgress: (current: Int, total: Int)? { get }

    func play() -> Bool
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
    enum Command: Equatable, Sendable { case play, pause, toggle, seek(TimeInterval) }

    case finished
    /// A phone call, an alarm or another app.
    case interrupted
    case headphonesUnplugged
    /// Somebody just turned VoiceOver on.
    case voiceOverStarted
    /// VoiceOver moved to another element and is about to read it.
    case voiceOverMoved
    /// A button or scrubber on the lock screen or on the headphones.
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
        case playbackFailed
    }

    private(set) var usesDeviceVoice = false
    private var stage = Stage.idle
    private var reset: ResetItem?

    @ObservationIgnored var onStart: (@MainActor () -> Void)?
    @ObservationIgnored private var playback: (any Playback)?
    @ObservationIgnored private var fetchTask: Task<Data, any Error>?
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

    var isPlaying: Bool { stage == .playing }
    var isPaused: Bool { stage == .paused }
    var position: TimeInterval { playback?.position ?? 0 }
    var duration: TimeInterval? { playback?.duration }
    var speechProgress: (current: Int, total: Int)? { playback?.speechProgress }

    // MARK: Controls

    /// Plays the recording, fetching it first if this device has no copy.
    func play(_ reset: ResetItem) async {
        guard let audio = reset.audio else { return }
        stop()
        self.reset = reset
        usesDeviceVoice = false
        let task = Task<Data, any Error> {
            let isCached = await clips.hasClip(audio)
            try Task.checkCancellation()
            if !isCached {
                stage = .fetching
            }
            return try await clips.fetchVerifiedAudio(for: audio)
        }
        fetchTask = task
        do {
            let clip = try await task.value
            guard fetchTask == task, !Task.isCancelled else { return }
            fetchTask = nil
            begin { try speaker.open(recording: clip) }
        } catch is CancellationError {
            if fetchTask == task { fetchTask = nil }
        } catch let error as FetchProblem {
            guard fetchTask == task, !Task.isCancelled else { return }
            fetchTask = nil
            stage = .failed(error)
        } catch {
            guard fetchTask == task, !Task.isCancelled else { return }
            fetchTask = nil
            stage = .failed(.offline)
        }
    }

    /// Cancels an active audio download and returns immediately to idle.
    func cancelFetch() {
        fetchTask?.cancel()
        fetchTask = nil
        if stage == .fetching { stage = .idle }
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
        do {
            try speaker.activate()
            start()
        } catch {
            failPlayback()
        }
    }

    func seek(to time: TimeInterval) {
        guard let playback, let duration = playback.duration else { return }
        let clamped = min(max(time, 0), duration)
        playback.seek(to: clamped)
        updatePanel()
    }

    func startOver() {
        guard playback != nil else { return }
        playback?.rewind()
        start()
    }

    func stop() {
        guard stage != .idle || fetchTask != nil else { return }
        fetchTask?.cancel()
        fetchTask = nil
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
            failPlayback()
        }
    }

    private func start() {
        guard playback?.play() == true else {
            failPlayback()
            return
        }
        startedAt = now()
        stage = .playing
        updatePanel()
        onStart?()
    }

    private func failPlayback() {
        playback?.stop()
        playback = nil
        speaker.show(nil)
        speaker.deactivate()
        stage = .playbackFailed
    }

    private func handle(_ event: SoundEvent) {
        switch event {
        case .finished: stop()
        case .interrupted, .headphonesUnplugged, .voiceOverStarted, .command(.pause): pause()
        case .voiceOverMoved: if now() - startedAt > Self.settling { pause() }
        case .command(.play): resume()
        case .command(.toggle): toggle()
        case .command(.seek(let time)): seek(to: time)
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
