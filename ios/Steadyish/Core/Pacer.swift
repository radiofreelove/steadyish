import Foundation

/// Where a pacing pattern is at one instant.
///
/// The haptics, the ring and the words all read this one clock.
struct PacerFrame: Equatable, Sendable {
    let phase: HapticPhase
    let breath: Int
    let phaseProgressMilli: Int
    let turnMilli: Int
    let finished: Bool

    init(pattern: HapticPattern, elapsedMs: Int) {
        let last = pattern.totalMs - 1
        let clock = min(max(elapsedMs, 0), last)
        let inTurn = clock % pattern.cycleMs
        var start = 0
        var found = (phase: HapticPhase.pause, progress: 1000)
        for (phase, ms) in pattern.phases {
            if inTurn < start + ms {
                found = (phase, (inTurn - start) * 1000 / ms)
                break
            }
            start += ms
        }
        phase = found.phase
        breath = clock / pattern.cycleMs + 1
        phaseProgressMilli = found.progress
        turnMilli = inTurn * 1000 / pattern.cycleMs
        finished = elapsedMs > last
    }

    /// How full the lungs are, in thousandths. The stone glows with it.
    var fullnessMilli: Int {
        switch phase {
        case .inhale: phaseProgressMilli
        case .topUp: 1000
        case .exhale: 1000 - phaseProgressMilli
        case .pause: 0
        }
    }
}

extension HapticPattern {
    /// The four parts of one breath, in order.
    var phases: [(HapticPhase, Int)] {
        [(.inhale, inhaleMs), (.topUp, topUpInhaleMs), (.exhale, exhaleMs), (.pause, pauseMs)]
    }

    var cycleMs: Int { inhaleMs + topUpInhaleMs + exhaleMs + pauseMs }

    var totalMs: Int { cycleMs * cycles }
}

/// One long, smooth vibration.
struct HapticSwell: Equatable, Sendable {
    struct Point: Equatable, Sendable {
        let ms: Int
        let levelMilli: Int
    }

    let startMs: Int
    let durationMs: Int
    let intensityMilli: Int
    let points: [Point]
}

/// One soft tap that says "change direction now".
struct HapticTap: Equatable, Sendable {
    let atMs: Int
    let intensityMilli: Int
    let sharpnessMilli: Int
}

/// A pattern written out for a vibration motor.
///
/// Swells and taps stay apart because Core Haptics applies a curve to every
/// event in the same pattern, and that would mute the taps.
struct HapticScore: Equatable, Sendable {
    let swells: [HapticSwell]
    let taps: [HapticTap]

    init(pattern: HapticPattern) {
        var swells: [HapticSwell] = []
        var taps: [HapticTap] = []
        var clock = 0
        for _ in 0..<max(pattern.cycles, 0) {
            for (phase, ms) in pattern.phases where ms > 0 {
                let curve = Self.curve(phase, ms)
                if !curve.isEmpty {
                    let peak = phase == .exhale
                        ? pattern.intensityMilli * HapticEnvelope.exhalePercent / 100
                        : pattern.intensityMilli
                    swells.append(
                        HapticSwell(
                            startMs: clock,
                            durationMs: ms,
                            intensityMilli: peak,
                            points: curve
                        )
                    )
                    if phase != .topUp {
                        taps.append(
                            HapticTap(
                                atMs: clock,
                                intensityMilli:
                                    pattern.intensityMilli * HapticEnvelope.tapPercent / 100,
                                sharpnessMilli: HapticEnvelope.tapSharpnessMilli
                            )
                        )
                    }
                }
                clock += ms
            }
        }
        self.swells = swells
        self.taps = taps
    }

    private init(swells: [HapticSwell], taps: [HapticTap]) {
        self.swells = swells
        self.taps = taps
    }

    /// Everything that starts at `ms` or later, moved up so it begins now.
    func rest(fromMs ms: Int) -> HapticScore {
        HapticScore(
            swells: swells.filter { $0.startMs >= ms }.map {
                HapticSwell(
                    startMs: $0.startMs - ms,
                    durationMs: $0.durationMs,
                    intensityMilli: $0.intensityMilli,
                    points: $0.points
                )
            },
            taps: taps.filter { $0.atMs >= ms }.map {
                HapticTap(
                    atMs: $0.atMs - ms,
                    intensityMilli: $0.intensityMilli,
                    sharpnessMilli: $0.sharpnessMilli
                )
            }
        )
    }

    private static func curve(_ phase: HapticPhase, _ ms: Int) -> [HapticSwell.Point] {
        let levels: [(Int, Int)] = switch phase {
        case .inhale:
            [(0, HapticEnvelope.inhaleStartMilli), (ms / 2, HapticEnvelope.middleMilli), (ms, 1000)]
        case .topUp:
            [(0, HapticEnvelope.topUpStartMilli), (ms, 1000)]
        case .exhale:
            [(0, 1000), (ms / 2, HapticEnvelope.middleMilli), (ms, HapticEnvelope.exhaleEndMilli)]
        case .pause:
            []
        }
        return levels.map { HapticSwell.Point(ms: $0.0, levelMilli: $0.1) }
    }
}
