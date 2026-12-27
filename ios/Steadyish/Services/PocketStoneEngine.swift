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
    private(set) var phase: HapticPhase
    private(set) var breath: Int
    var hapticsEnabled = true {
        didSet {
            guard hapticsEnabled != oldValue else { return }
            if hapticsEnabled {
                if stage == .running { playRest() }
            } else {
                motor.stop()
            }
        }
    }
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
    @ObservationIgnored private let sleep: @MainActor (Duration) async throws -> Void

    init(
        pattern: HapticPattern,
        motor: any HapticMotor,
        now: @escaping @MainActor () -> Duration,
        keepAwake: @escaping @MainActor (Bool) -> Void,
        sleep: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        let initial = PacerFrame(pattern: pattern, elapsedMs: 0)
        self.pattern = pattern
        self.phase = initial.phase
        self.breath = initial.breath
        self.motor = motor
        self.now = now
        self.keepAwake = keepAwake
        self.sleep = sleep
        motor.onLost = { [weak self] in
            if self?.stage == .running { self?.playRest() }
        }
        motor.onInterrupted = { [weak self] in self?.pause() }
    }

    /// True when the device has a haptic motor.
    var isMotorSupported: Bool { motor.isSupported }

    /// False on an iPad or when vibration is turned off. The stone still paces there.
    var canBeFelt: Bool { motor.isSupported && hapticsEnabled }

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
        syncDiscreteState()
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

    /// Advances discrete phase and breath state on boundaries and ends the pattern once its time is up.
    func tick() {
        guard stage == .running else { return }
        if elapsedMs >= pattern.totalMs {
            halt(at: pattern.totalMs, .finished)
            return
        }
        syncDiscreteState()
    }

    // MARK: Clock

    private func run() {
        if stage == .finished { bankedMs = 0 }
        shouldAnnouncePause = false
        startedAt = now()
        stage = .running
        syncDiscreteState()
        keepAwake(true)
        playRest()
        let sleep = self.sleep
        ending = Task { [weak self] in
            while let left = self?.nextWakeDelay {
                try? await sleep(left)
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
        syncDiscreteState()
        motor.stop()
        keepAwake(false)
    }

    private func syncDiscreteState() {
        let current = frame
        if phase != current.phase { phase = current.phase }
        if breath != current.breath { breath = current.breath }
    }

    private var nextWakeDelay: Duration? {
        guard stage == .running else { return nil }
        return .milliseconds(max(pattern.msUntilNextBoundary(after: elapsedMs), 1))
    }

    private func playRest() {
        guard canBeFelt else { return }
        try? motor.play(HapticScore(pattern: pattern).rest(fromMs: elapsedMs))
    }
}
