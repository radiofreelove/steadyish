import Foundation
import Observation

/// What the pacer needs from a vibration motor.
///
/// Simulators have no motor, so tests pass one that writes things down.
@MainActor
protocol HapticMotor: AnyObject {
    var isSupported: Bool { get }
    /// Called when iOS restarts the motor and it forgets what it was playing.
    var onLost: (@MainActor () -> Void)? { get set }
    /// Called when a phone call or another app takes over.
    var onInterrupted: (@MainActor () -> Void)? { get set }

    func play(_ score: HapticScore) throws
    func stop()
}

/// Runs one breathing pattern.
///
/// The stone, the words and the motor all follow this one clock, so they cannot
/// drift apart. If the motor is missing or fails, the stone and the words go on.
@MainActor
@Observable
final class PocketStoneEngine {
    enum Stage: CaseIterable, Sendable {
        case ready, running, paused, finished
    }

    private(set) var stage = Stage.ready
    private(set) var pattern: HapticPattern
    /// Time paced before the last pause, always a whole number of breaths.
    private var bankedMs = 0
    private var startedAt: Duration?
    private var needsThumb = true

    @ObservationIgnored var onStart: (@MainActor () -> Void)?
    /// Whether the most recent transition to `.paused` should be announced to VoiceOver.
    @ObservationIgnored private(set) var shouldAnnouncePause = false
    @ObservationIgnored private var ending: Task<Void, Never>?
    @ObservationIgnored private let motor: any HapticMotor
    @ObservationIgnored private let now: @MainActor () -> Duration
    @ObservationIgnored private let keepAwake: @MainActor (Bool) -> Void

    init(
        pattern: HapticPattern,
        motor: any HapticMotor,
        now: @escaping @MainActor () -> Duration,
        keepAwake: @escaping @MainActor (Bool) -> Void
    ) {
        self.pattern = pattern
        self.motor = motor
        self.now = now
        self.keepAwake = keepAwake
        motor.onLost = { [weak self] in
            if self?.stage == .running { self?.playRest() }
        }
        motor.onInterrupted = { [weak self] in self?.pause() }
    }

    /// False on an iPad, for example. The stone still paces there.
    var canBeFelt: Bool { motor.isSupported }

    /// True while a thumb keeps it going.
    var isHeld: Bool { stage == .running && needsThumb }

    var frame: PacerFrame { PacerFrame(pattern: pattern, elapsedMs: elapsedMs) }

    private var elapsedMs: Int {
        guard let startedAt else { return bankedMs }
        return bankedMs + Int((now() - startedAt) / .milliseconds(1))
    }

    // MARK: Controls

    func load(_ pattern: HapticPattern) {
        rewind()
        self.pattern = pattern
    }

    func press() {
        guard stage != .running else { return }
        needsThumb = true
        run()
    }

    func lift() {
        if needsThumb { pause() }
    }

    func startWithoutHolding() {
        needsThumb = false
        if stage != .running { run() }
    }

    /// Starts, pauses, resumes, or restarts the pacer without a thumb.
    func toggleHandsFree() {
        switch stage {
        case .running: pause()
        case .finished: startOver()
        case .ready, .paused: startWithoutHolding()
        }
    }

    /// Stops the clock at the start of the current breath, because nobody
    /// picks up again halfway through an exhale.
    func pause(announce: Bool = true) {
        guard stage == .running else { return }
        halt(at: elapsedMs / pattern.cycleMs * pattern.cycleMs, .paused, announcePause: announce)
    }

    /// Runs again from the first breath, without a thumb.
    func startOver() {
        rewind()
        startWithoutHolding()
    }

    /// Goes back to the beginning and waits there.
    func rewind() {
        halt(at: 0, .ready)
    }

    /// Ends the pattern once its time is up.
    func tick() {
        if stage == .running, elapsedMs >= pattern.totalMs {
            halt(at: pattern.totalMs, .finished)
        }
    }

    // MARK: Clock

    private func run() {
        if stage == .finished { bankedMs = 0 }
        shouldAnnouncePause = false
        startedAt = now()
        stage = .running
        keepAwake(true)
        playRest()
        ending = Task { [weak self] in
            while let left = self?.timeLeft {
                try? await Task.sleep(for: left)
                if Task.isCancelled { return }
                self?.tick()
            }
        }
        onStart?()
    }

    private func halt(at ms: Int, _ stage: Stage, announcePause: Bool = false) {
        ending?.cancel()
        ending = nil
        bankedMs = ms
        startedAt = nil
        shouldAnnouncePause = stage == .paused && announcePause
        self.stage = stage
        motor.stop()
        keepAwake(false)
    }

    private var timeLeft: Duration? {
        stage == .running ? .milliseconds(max(pattern.totalMs - elapsedMs, 1)) : nil
    }

    private func playRest() {
        guard motor.isSupported else { return }
        try? motor.play(HapticScore(pattern: pattern).rest(fromMs: elapsedMs))
    }
}
