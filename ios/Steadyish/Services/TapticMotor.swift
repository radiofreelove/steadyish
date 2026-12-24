import CoreHaptics

/// Plays scores on the Taptic Engine, in silence and with the mute switch on.
@MainActor
final class TapticMotor: HapticMotor {
    let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    var onLost: (@MainActor () -> Void)?
    var onInterrupted: (@MainActor () -> Void)?

    private var engine: CHHapticEngine?
    private var players: [any CHHapticPatternPlayer] = []

    func play(_ score: HapticScore) throws {
        stop()
        let engine = try engine ?? makeEngine()
        self.engine = engine
        try engine.start()
        players = try score.patterns().map { try engine.makePlayer(with: $0) }
        // One shared start time keeps the taps on the swells.
        let start = engine.currentTime + 0.05
        for player in players { try player.start(atTime: start) }
    }

    func stop() {
        for player in players { try? player.stop(atTime: CHHapticTimeImmediate) }
        players = []
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        // Both handlers run on a background thread. Without @Sendable they
        // would count as main-actor code, and Swift 6 would trap.
        engine.resetHandler = { @Sendable [weak self] in
            Task { @MainActor in
                self?.players = []
                self?.onLost?()
            }
        }
        engine.stoppedHandler = { @Sendable [weak self] reason in
            guard reason == .audioSessionInterrupt || reason == .applicationSuspended else { return }
            Task { @MainActor in self?.onInterrupted?() }
        }
        return engine
    }
}

extension HapticScore {
    /// The swells and the taps, as one Core Haptics pattern each.
    func patterns() throws -> [CHHapticPattern] {
        var patterns: [CHHapticPattern] = []
        if !swells.isEmpty {
            patterns.append(
                try CHHapticPattern(events: swells.map(\.event), parameterCurves: swells.map(\.curve))
            )
        }
        if !taps.isEmpty {
            patterns.append(try CHHapticPattern(events: taps.map(\.event), parameters: []))
        }
        return patterns
    }
}

extension HapticSwell {
    var event: CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                .init(parameterID: .hapticIntensity, value: share(intensityMilli)),
                .init(parameterID: .hapticSharpness, value: share(HapticEnvelope.sharpnessMilli)),
            ],
            relativeTime: seconds(startMs),
            duration: seconds(durationMs)
        )
    }

    /// Multiplies the intensity while the swell plays.
    var curve: CHHapticParameterCurve {
        CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: points.map {
                .init(relativeTime: seconds($0.ms), value: share($0.levelMilli))
            },
            relativeTime: seconds(startMs)
        )
    }
}

extension HapticTap {
    var event: CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: share(intensityMilli)),
                .init(parameterID: .hapticSharpness, value: share(sharpnessMilli)),
            ],
            relativeTime: seconds(atMs)
        )
    }
}

private func seconds(_ ms: Int) -> TimeInterval { TimeInterval(ms) / 1000 }
private func share(_ milli: Int) -> Float { Float(milli) / 1000 }
