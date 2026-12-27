import Foundation
import Observation
import os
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

    @Test("computes milliseconds until the next non-zero phase boundary")
    func nextBoundaryDelayMath() {
        #expect(pattern.msUntilNextBoundary(after: -50) == 3050)
        #expect(pattern.msUntilNextBoundary(after: 0) == 3000)
        #expect(pattern.msUntilNextBoundary(after: 1500) == 1500)
        #expect(pattern.msUntilNextBoundary(after: 2999) == 1)
        #expect(pattern.msUntilNextBoundary(after: 3000) == 1000)
        #expect(pattern.msUntilNextBoundary(after: 4000) == 5000)
        #expect(pattern.msUntilNextBoundary(after: 9000) == 1000)
        #expect(pattern.msUntilNextBoundary(after: 10_000) == 3000)
        #expect(pattern.msUntilNextBoundary(after: 29_000) == 1000)
        #expect(pattern.msUntilNextBoundary(after: 29_999) == 1)
        #expect(pattern.msUntilNextBoundary(after: 30_000) == 0)
        #expect(pattern.msUntilNextBoundary(after: 35_000) == 0)

        let threePhase = HapticPattern(
            cycles: 2, inhaleMs: 4000, topUpInhaleMs: 0, exhaleMs: 6000, pauseMs: 2000,
            intensityMilli: 600
        )
        #expect(threePhase.msUntilNextBoundary(after: 0) == 4000)
        #expect(threePhase.msUntilNextBoundary(after: 4000) == 6000)
        #expect(threePhase.msUntilNextBoundary(after: 10_000) == 2000)
        #expect(threePhase.msUntilNextBoundary(after: 12_000) == 4000)
        #expect(threePhase.msUntilNextBoundary(after: 24_000) == 0)

        let twoPhase = HapticPattern(
            cycles: 2, inhaleMs: 4000, topUpInhaleMs: 0, exhaleMs: 6000, pauseMs: 0,
            intensityMilli: 600
        )
        #expect(twoPhase.msUntilNextBoundary(after: 0) == 4000)
        #expect(twoPhase.msUntilNextBoundary(after: 4000) == 6000)
        #expect(twoPhase.msUntilNextBoundary(after: 10_000) == 4000)
        #expect(twoPhase.msUntilNextBoundary(after: 14_000) == 6000)
        #expect(twoPhase.msUntilNextBoundary(after: 20_000) == 0)
    }

    @MainActor
    private final class SleepProbe {
        weak var engine: PocketStoneEngine?
        var delays: [Duration] = []
        var transitions: [(HapticPhase, Int)] = []
        var stepChanged: [Bool] = []
        var wakeups = 0
        var discreteChanges = 0
        var pendingChange: OSAllocatedUnfairLock<Bool>?
        var advances: [Int]
        var stepIndex = 0

        init(advances: [Int] = []) {
            self.advances = advances
        }

        func finishPending() {
            guard let previous = pendingChange else { return }
            let didChange = previous.withLock { $0 }
            stepChanged.append(didChange)
            if didChange { discreteChanges += 1 }
            pendingChange = nil
        }

        func armObservation() {
            guard let engine else { return }
            let changed = OSAllocatedUnfairLock(initialState: false)
            withObservationTracking {
                _ = engine.phase
                _ = engine.breath
            } onChange: {
                changed.withLock { $0 = true }
            }
            pendingChange = changed
        }
    }

    @Test("schedules wakeups on exact phase boundaries and stops at totalMs")
    func schedulesExactBoundaries() async {
        let localClock = FakeClock()
        let localMotor = FakeMotor()
        let probe = SleepProbe()

        let engine = PocketStoneEngine(
            pattern: pattern,
            motor: localMotor,
            now: { .milliseconds(localClock.ms) },
            keepAwake: { localClock.awake = $0 },
            sleep: { delay in
                if let current = probe.engine, !probe.delays.isEmpty {
                    probe.transitions.append((current.phase, current.breath))
                }
                probe.delays.append(delay)
                await Task.yield()
                localClock.ms += Int(delay / .milliseconds(1))
            }
        )
        probe.engine = engine

        #expect(engine.phase == .inhale && engine.breath == 1)
        engine.startWithoutHolding()
        while engine.stage == .running { await Task.yield() }

        let expectedDelays = [3000, 1000, 5000, 1000, 3000, 1000, 5000, 1000, 3000, 1000, 5000, 1000]
            .map(Duration.milliseconds)
        #expect(probe.delays == expectedDelays)
        #expect(engine.stage == .finished)
        #expect(engine.phase == engine.frame.phase)
        #expect(engine.breath == engine.frame.breath)
        #expect(probe.transitions.count == 11)
        #expect(probe.transitions.first?.0 == .topUp && probe.transitions.first?.1 == 1)
        #expect(probe.transitions.last?.0 == .pause && probe.transitions.last?.1 == 3)
    }

    @Test("recalculates remaining delay on early wakeups without firing discrete updates")
    func handlesEarlyWakeupsSafely() async {
        let localClock = FakeClock()
        let localMotor = FakeMotor()
        // Wake at 1500ms (mid-inhale), 2999ms (1ms early), 2999ms (sub-ms early), then 3000ms (boundary).
        let probe = SleepProbe(advances: [1500, 1499, 0, 1])

        let engine = PocketStoneEngine(
            pattern: pattern,
            motor: localMotor,
            now: { .milliseconds(localClock.ms) },
            keepAwake: { localClock.awake = $0 },
            sleep: { delay in
                probe.finishPending()
                probe.delays.append(delay)
                guard probe.stepIndex < probe.advances.count else {
                    probe.engine?.pause()
                    return
                }
                let advance = probe.advances[probe.stepIndex]
                probe.stepIndex += 1
                await Task.yield()
                localClock.ms += advance
                probe.armObservation()
            }
        )
        probe.engine = engine

        engine.startWithoutHolding()
        while engine.stage == .running { await Task.yield() }

        #expect(probe.delays == [
            .milliseconds(3000),
            .milliseconds(1500),
            .milliseconds(1),
            .milliseconds(1),
            .milliseconds(1000),
        ])
        #expect(probe.stepChanged == [false, false, false, true])
        #expect(engine.stage == .paused)
    }

    @Test("does not emit discrete phase or breath updates between boundaries")
    func noDiscreteUpdatesBetweenBoundaries() {
        stone.press()
        defer { stone.rewind() }

        for midPhaseMs in [1, 500, 1500, 2999] {
            clock.ms = midPhaseMs
            #expect(!observeDiscreteChange(on: stone) { stone.tick() })
            #expect(stone.phase == .inhale && stone.breath == 1)
        }

        clock.ms = 3000
        #expect(observeDiscreteChange(on: stone) { stone.tick() })
        #expect(stone.phase == .topUp && stone.breath == 1)

        clock.ms = 3500
        #expect(!observeDiscreteChange(on: stone) { stone.tick() })
        #expect(stone.phase == .topUp && stone.breath == 1)

        clock.ms = 4000
        #expect(observeDiscreteChange(on: stone) { stone.tick() })
        #expect(stone.phase == .exhale && stone.breath == 1)

        clock.ms = 10_000
        #expect(observeDiscreteChange(on: stone) { stone.tick() })
        #expect(stone.phase == .inhale && stone.breath == 2)
    }

    @Test("keeps discrete phase and breath synchronized across pause, resume, rewind, startOver, and load")
    func discreteStateSynchronization() {
        #expect(stone.phase == .inhale && stone.breath == 1)
        stone.press()
        clock.ms = 14_500
        stone.tick()
        #expect(stone.phase == .exhale && stone.breath == 2)
        #expect(stone.phase == stone.frame.phase && stone.breath == stone.frame.breath)

        // Pausing rewinds to the start of breath 2.
        stone.pause()
        #expect(stone.stage == .paused)
        #expect(stone.phase == .inhale && stone.breath == 2)
        #expect(stone.phase == stone.frame.phase && stone.breath == stone.frame.breath)

        // Resuming continues from breath 2.
        clock.ms = 50_000
        stone.startWithoutHolding()
        #expect(stone.phase == .inhale && stone.breath == 2)
        clock.ms = 53_000
        stone.tick()
        #expect(stone.phase == .topUp && stone.breath == 2)

        // Rewinding returns to breath 1, inhale.
        stone.rewind()
        #expect(stone.stage == .ready && stone.phase == .inhale && stone.breath == 1)

        // Finishing and starting over resets discrete state immediately.
        stone.press()
        clock.ms = 85_000
        stone.tick()
        #expect(stone.stage == .finished)
        #expect(stone.phase == stone.frame.phase && stone.breath == pattern.cycles)

        stone.startOver()
        #expect(stone.stage == .running && stone.phase == .inhale && stone.breath == 1)
        #expect(stone.phase == stone.frame.phase && stone.breath == stone.frame.breath)

        // Loading a pattern whose first non-zero phase is exhale synchronizes immediately.
        let exhaleFirst = HapticPattern(
            cycles: 2, inhaleMs: 0, topUpInhaleMs: 0, exhaleMs: 4000, pauseMs: 1000,
            intensityMilli: 600
        )
        stone.load(exhaleFirst)
        #expect(stone.stage == .ready && stone.phase == .exhale && stone.breath == 1)
        #expect(stone.phase == stone.frame.phase && stone.breath == stone.frame.breath)
    }

    @Test("updates discrete state only on phase boundaries across all 12 seeded resets")
    func seededResetsExactBoundaryCounts() async throws {
        let edition = try bundledEdition()
        #expect(edition.resets.count == 12)

        for reset in edition.resets {
            let pattern = reset.hapticPattern
            let localClock = FakeClock()
            let localMotor = FakeMotor()
            let probe = SleepProbe()

            let engine = PocketStoneEngine(
                pattern: pattern,
                motor: localMotor,
                now: { .milliseconds(localClock.ms) },
                keepAwake: { localClock.awake = $0 },
                sleep: { delay in
                    probe.finishPending()
                    probe.wakeups += 1
                    await Task.yield()
                    localClock.ms += Int(delay / .milliseconds(1))
                    probe.armObservation()
                }
            )
            probe.engine = engine

            engine.startWithoutHolding()
            while engine.stage == .running { await Task.yield() }
            probe.finishPending()

            let expectedSegments = pattern.cycles * pattern.phases.filter { $0.1 > 0 }.count
            #expect(probe.wakeups == expectedSegments)
            #expect(probe.discreteChanges == expectedSegments - 1)
            #expect(engine.stage == .finished)
            #expect(engine.phase == engine.frame.phase)
            #expect(engine.breath == engine.frame.breath)
        }
    }

    private func observeDiscreteChange(
        on engine: PocketStoneEngine,
        during action: () -> Void
    ) -> Bool {
        let changed = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = engine.phase
            _ = engine.breath
        } onChange: {
            changed.withLock { $0 = true }
        }
        action()
        return changed.withLock { $0 }
    }

    @Test("paces visually with zero motor calls when vibration is turned off")
    func visualOnlyWhenMuted() {
        stone.hapticsEnabled = false
        #expect(stone.isMotorSupported)
        #expect(!stone.canBeFelt)

        stone.press()
        #expect(stone.stage == .running)
        #expect(clock.awake)
        #expect(!motor.isRunning)
        #expect(motor.played.isEmpty)

        clock.ms = 4000
        #expect(stone.frame.phase == .exhale)

        motor.onLost?()
        #expect(motor.played.isEmpty)
        #expect(!motor.isRunning)
    }

    @Test("stops the motor mid-run when muted, and resumes it when turned back on")
    func togglesHapticsMidRun() {
        stone.startWithoutHolding()
        #expect(motor.isRunning)
        #expect(motor.played.count == 1)

        clock.ms = 4000
        stone.hapticsEnabled = false
        #expect(stone.stage == .running)
        #expect(!stone.canBeFelt)
        #expect(!motor.isRunning)
        #expect(motor.played.count == 1)

        stone.hapticsEnabled = true
        #expect(stone.canBeFelt)
        #expect(motor.isRunning)
        #expect(motor.played.count == 2)
        #expect(motor.played.last?.swells.map(\.startMs).prefix(2) == [0, 6000])

        stone.pause()
        stone.hapticsEnabled = false
        stone.hapticsEnabled = true
        #expect(!motor.isRunning)
        #expect(motor.played.count == 2)
    }
}
