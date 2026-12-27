import Foundation
import Testing

@testable import Steadyish

/// A motor that writes down what it was asked to do.
@MainActor
final class FakeMotor: HapticMotor {
    var isSupported = true
    var refuses = false
    var onLost: (@MainActor () -> Void)?
    var onInterrupted: (@MainActor () -> Void)?
    private(set) var played: [HapticScore] = []
    private(set) var isRunning = false

    func play(_ score: HapticScore) throws {
        if refuses { throw CocoaError(.featureUnsupported) }
        played.append(score)
        isRunning = true
    }

    func stop() { isRunning = false }
}

@MainActor
@Suite("Pocket Stone")
struct PocketStoneTests {
    /// Three breaths of 3 + 1 + 5 + 1 seconds.
    let pattern = HapticPattern(
        cycles: 3, inhaleMs: 3000, topUpInhaleMs: 1000, exhaleMs: 5000, pauseMs: 1000,
        intensityMilli: 600
    )
    let motor = FakeMotor()
    let clock = FakeClock()
    let stone: PocketStoneEngine

    @MainActor
    final class FakeClock {
        var ms = 0
        var awake = false
    }

    init() {
        let clock = clock
        stone = PocketStoneEngine(
            pattern: pattern,
            motor: motor,
            now: { .milliseconds(clock.ms) },
            keepAwake: { clock.awake = $0 }
        )
    }

    @Test("runs while the thumb rests on it, and stops when the thumb lifts")
    func holdAndLift() {
        #expect(stone.stage == .ready)
        stone.press()
        #expect(stone.stage == .running)
        #expect(motor.isRunning && clock.awake)
        clock.ms = 3500
        #expect(stone.frame.phase == .topUp)
        #expect(stone.frame.breath == 1)
        stone.lift()
        #expect(stone.stage == .paused)
        #expect(!motor.isRunning && !clock.awake)
        clock.ms = 60_000
        #expect(stone.frame.breath == 1)
    }

    @Test("carries on from the start of the breath it stopped in")
    func resumesWholeBreath() {
        stone.press()
        clock.ms = 14_000
        stone.lift()
        #expect(stone.frame.breath == 2)
        #expect(stone.frame.phase == .inhale)
        #expect(stone.frame.fullnessMilli == 0)
        clock.ms = 90_000
        stone.press()
        clock.ms = 91_000
        #expect(stone.frame.breath == 2)
        #expect(stone.frame.phaseProgressMilli == 333)
        // The motor gets two breaths, not three, and starts with an inhale.
        #expect(motor.played.last?.taps.count == 4)
        #expect(motor.played.last?.swells.first?.startMs == 0)
    }

    @Test("ends by itself, and a new press starts from the top")
    func finishes() {
        stone.press()
        clock.ms = 29_999
        stone.tick()
        #expect(stone.stage == .running)
        clock.ms = 30_000
        stone.tick()
        #expect(stone.stage == .finished)
        #expect(!motor.isRunning && !clock.awake)
        stone.lift()
        #expect(stone.stage == .finished)
        stone.press()
        #expect(stone.stage == .running)
        #expect(stone.frame.breath == 1)
    }

    @Test("can run without holding, and a touch does not end that")
    func handsFree() {
        stone.startWithoutHolding()
        #expect(stone.stage == .running)
        stone.press()
        stone.lift()
        #expect(stone.stage == .running)
        stone.pause()
        #expect(stone.stage == .paused)
        // After a pause the thumb is in charge again.
        stone.press()
        stone.lift()
        #expect(stone.stage == .paused)
    }

    @Test("knows when a thumb is holding it, so the page can stay put")
    func isHeld() {
        #expect(!stone.isHeld)
        stone.press()
        #expect(stone.isHeld)
        stone.lift()
        #expect(!stone.isHeld)
        stone.startWithoutHolding()
        #expect(stone.stage == .running && !stone.isHeld)
    }

    @Test("fills on the way in, tops up, and empties on the way out")
    func fullness() {
        let frames = [0, 1500, 3500, 6500, 9500].map { PacerFrame(pattern: pattern, elapsedMs: $0) }
        #expect(frames.map(\.fullnessMilli) == [0, 428, 928, 500, 0])
        // With Reduce Motion the stone goes straight to where each part ends.
        #expect(frames.map(\.stillMilli) == [857, 857, 1000, 0, 0])
    }

    @Test("starts over with the first breath and needs no thumb for it")
    func startsOver() {
        stone.press()
        clock.ms = 15_000
        stone.lift()
        stone.startOver()
        #expect(stone.stage == .running && !stone.isHeld)
        #expect(stone.frame.breath == 1)
        #expect(motor.played.last?.taps.count == 6)
        clock.ms = 45_000
        stone.tick()
        #expect(stone.stage == .finished)
        stone.startOver()
        #expect(stone.stage == .running)
        #expect(stone.frame.breath == 1)
    }

    @Test("goes back to the beginning and waits there")
    func rewinds() {
        stone.startWithoutHolding()
        clock.ms = 15_000
        stone.rewind()
        #expect(stone.stage == .ready)
        #expect(stone.frame.breath == 1)
        #expect(!motor.isRunning && !clock.awake)
    }

    @Test("picks the motor up again when iOS restarts it")
    func recoversMotor() {
        stone.press()
        clock.ms = 4000
        motor.onLost?()
        #expect(stone.stage == .running)
        // The exhale that is under way starts now; the next breath comes six seconds later.
        #expect(motor.played.count == 2)
        #expect(motor.played.last?.swells.map(\.startMs).prefix(2) == [0, 6000])
        stone.lift()
        motor.onLost?()
        #expect(motor.played.count == 2)
    }

    @Test("pauses for a phone call")
    func interruption() {
        stone.startWithoutHolding()
        clock.ms = 2000
        motor.onInterrupted?()
        #expect(stone.stage == .paused)
    }

    @Test("still paces with light when nothing can be felt")
    func withoutMotor() {
        motor.isSupported = false
        #expect(!stone.canBeFelt)
        stone.press()
        #expect(stone.stage == .running)
        #expect(motor.played.isEmpty)

        motor.isSupported = true
        motor.refuses = true
        stone.lift()
        stone.press()
        #expect(stone.stage == .running)
        clock.ms = 4500
        #expect(stone.frame.phase == .exhale)
    }

    @Test("a new pattern stops the old one")
    func loadsAnother() {
        stone.press()
        clock.ms = 5000
        stone.load(pattern)
        #expect(stone.stage == .ready)
        #expect(!motor.isRunning)
        #expect(stone.frame.breath == 1)
    }

    @Test("tells the app when it starts, so a recording can stop")
    func announcesStart() {
        var starts = 0
        stone.onStart = { starts += 1 }
        stone.press()
        stone.press()
        #expect(starts == 1)
    }

    @Test("toggleHandsFree cycles ready, running, paused, and finished cleanly")
    func toggleHandsFreeTransitions() {
        #expect(stone.stage == .ready)

        stone.toggleHandsFree()
        #expect(stone.stage == .running && !stone.isHeld)

        clock.ms = 14_000
        stone.toggleHandsFree()
        #expect(stone.stage == .paused)
        #expect(stone.shouldAnnouncePause)
        #expect(stone.frame.breath == 2)

        stone.toggleHandsFree()
        #expect(stone.stage == .running && !stone.isHeld)
        #expect(!stone.shouldAnnouncePause)
        #expect(stone.frame.breath == 2)

        clock.ms = 34_000
        stone.tick()
        #expect(stone.stage == .finished)
        #expect(!stone.shouldAnnouncePause)

        stone.toggleHandsFree()
        #expect(stone.stage == .running && !stone.isHeld)
        #expect(stone.frame.breath == 1)
    }

    @Test("distinguishes user pauses from silent handoff pauses")
    func pauseAnnouncementFlag() {
        stone.startWithoutHolding()
        #expect(!stone.shouldAnnouncePause)

        stone.pause()
        #expect(stone.stage == .paused)
        #expect(stone.shouldAnnouncePause)

        stone.startWithoutHolding()
        #expect(!stone.shouldAnnouncePause)

        stone.pause(announce: false)
        #expect(stone.stage == .paused)
        #expect(!stone.shouldAnnouncePause)

        stone.press()
        stone.lift()
        #expect(stone.stage == .paused)
        #expect(stone.shouldAnnouncePause)

        stone.rewind()
        #expect(stone.stage == .ready)
        #expect(!stone.shouldAnnouncePause)
    }
}
