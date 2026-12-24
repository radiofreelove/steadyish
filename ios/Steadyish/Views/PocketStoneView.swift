import SwiftUI

/// A thumb rest that breathes.
///
/// It vibrates in, vibrates out and goes quiet, so it works in a dark room with
/// the sound off. The bubble on the ring travels through the same breath. The
/// words sit below, because a thumb on the stone would cover them.
struct PocketStoneView: View {
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @GestureState private var thumb: CGPoint?
    let stone: PocketStoneEngine

    var body: some View {
        // With Reduce Motion the ring only changes from one part to the next.
        TimelineView(
            .animation(minimumInterval: theme.isStill ? 0.2 : nil, paused: stone.stage != .running)
        ) { _ in
            let frame = stone.frame
            VStack(spacing: Space.base) {
                dial(frame)
                words(frame)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(UIText.pacerLabel)
            .accessibilityValue("\(headline(frame)). \(detail(frame))")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { toggle() }
            .accessibilityIdentifier("pocket-stone")
            .onChange(of: frame.phase) { _, phase in
                if phase == .inhale || phase == .exhale { announce(phase.word) }
            }
        }
        .onChange(of: thumb != nil) { _, isDown in
            if isDown { stone.press() } else { stone.lift() }
        }
        .onChange(of: stone.stage) { _, stage in
            switch stage {
            case .running: announce(stone.frame.phase.word)
            case .finished: AccessibilityNotification.Announcement(UIText.pacerDone).post()
            case .ready, .paused: break
            }
        }
    }

    // MARK: Drawing

    private func dial(_ frame: PacerFrame) -> some View {
        GeometryReader { proxy in
            let unit = proxy.size.width / ControlSize.ring
            ZStack {
                BreathRing(pattern: stone.pattern, frame: frame, unit: unit)
                Stone(thumb: thumb, glow: glow(frame), unit: unit)
                    .frame(width: ControlSize.stone * unit, height: ControlSize.stone * unit)
                    .contentShape(.rect(cornerRadius: Radius.stone * unit))
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .updating($thumb) { value, thumb, _ in thumb = value.location }
                    )
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: ControlSize.ring)
    }

    private func glow(_ frame: PacerFrame) -> Double {
        if theme.isStill { return thumb == nil ? 0 : 0.5 }
        return stone.stage == .running ? Double(frame.fullnessMilli) / 1000 : 0
    }

    // MARK: Words

    private func words(_ frame: PacerFrame) -> some View {
        VStack(spacing: Space.hair) {
            Text(headline(frame)).textStyle(.cardTitle)
            Text(detail(frame)).foregroundStyle(theme.textSecondary)
        }
        .multilineTextAlignment(.center)
    }

    private func headline(_ frame: PacerFrame) -> String {
        switch stone.stage {
        case .ready: UIText.holdToStart
        case .running: frame.phase.word
        case .paused: UIText.paused
        case .finished: UIText.pacerDone
        }
    }

    private func detail(_ frame: PacerFrame) -> String {
        if stone.stage == .ready {
            return stone.canBeFelt ? AppCopy.pocketStoneHold : AppCopy.pocketStoneFallback
        }
        return UIText.breathCount.filling(frame.breath, stone.pattern.cycles)
    }

    // MARK: VoiceOver

    /// A double tap starts and pauses. Holding still works too.
    private func toggle() {
        if stone.stage == .running { stone.pause() } else { stone.startWithoutHolding() }
    }

    private func announce(_ word: String) {
        guard voiceOverIsOn, stone.stage == .running else { return }
        AccessibilityNotification.Announcement(word).post()
    }
}

/// The same controls for anyone who does not want to hold.
struct PacerControls: View {
    @Environment(\.theme) private var theme
    let stone: PocketStoneEngine

    var body: some View {
        let row = theme.stacks
            ? AnyLayout(VStackLayout(spacing: Space.tight))
            : AnyLayout(HStackLayout(spacing: Space.tight))
        row {
            switch stone.stage {
            case .ready:
                Button(UIText.startHandsFree) { stone.startWithoutHolding() }
            case .running:
                Button(UIText.pausePacer) { stone.pause() }
            case .paused:
                Button(UIText.startOver) { stone.startOver() }
                Button(UIText.resumePacer) { stone.startWithoutHolding() }
            case .finished:
                Button(UIText.startOver) { stone.startOver() }
            }
        }
        .buttonStyle(QuietButtonStyle())
        .frame(maxWidth: .infinity)
    }
}

extension HapticPhase {
    var word: String {
        switch self {
        case .inhale: UIText.breatheIn
        case .topUp: UIText.topUp
        case .exhale: UIText.breatheOut
        case .pause: UIText.rest
        }
    }
}

/// One breath, bent into a round spirit level. Each tick ends one part of it.
private struct BreathRing: View {
    @Environment(\.theme) private var theme
    let pattern: HapticPattern
    let frame: PacerFrame
    let unit: CGFloat

    var body: some View {
        let width = ControlSize.ringWidth * unit
        ZStack {
            Circle().strokeBorder(theme.inset, lineWidth: width)
            arc(from: litRange.lowerBound, to: litRange.upperBound, width: width)
            ForEach(Array(ends.enumerated()), id: \.offset) { _, turn in
                theme.textSecondary
                    .frame(width: 2 * unit, height: width + 6 * unit)
                    .offset(y: -(ControlSize.ring * unit - width) / 2)
                    .rotationEffect(.degrees(turn * 360))
            }
            Circle().strokeBorder(theme.controlBorder, lineWidth: 1.5)
            Circle().inset(by: width).stroke(theme.controlBorder, lineWidth: 1.5)
            if !theme.isStill {
                Circle()
                    .fill(theme.bubble)
                    .strokeBorder(theme.vialEdge, lineWidth: 1.5)
                    .frame(width: width - 5 * unit, height: width - 5 * unit)
                    .offset(y: -(ControlSize.ring * unit - width) / 2)
                    .rotationEffect(.degrees(Double(frame.turnMilli) * 0.36))
            }
        }
    }

    private func arc(from start: Double, to end: Double, width: CGFloat) -> some View {
        Circle()
            .inset(by: width / 2)
            .trim(from: start, to: end)
            .stroke(theme.vial, lineWidth: width)
            .rotationEffect(.degrees(-90))
    }

    /// Where each part ends, as a share of one turn.
    private var ends: [Double] {
        var clock = 0
        return pattern.phases.filter { $0.1 > 0 }.map { _, ms in
            clock += ms
            return Double(clock) / Double(pattern.cycleMs)
        }
    }

    /// Everything so far, or only the current part when motion is reduced.
    private var litRange: ClosedRange<Double> {
        let turn = Double(frame.turnMilli) / 1000
        guard theme.isStill else { return 0...turn }
        let end = ends.first { $0 > turn } ?? 1
        let start = ends.last { $0 <= turn } ?? 0
        return start...end
    }
}

/// A machined block with a dish for a thumb. The dish warms up where the thumb
/// is, and with each breath in.
private struct Stone: View {
    @Environment(\.theme) private var theme
    let thumb: CGPoint?
    let glow: Double
    let unit: CGFloat

    var body: some View {
        let side = ControlSize.stone * unit
        let rim = 9 * unit
        let block = RoundedRectangle(cornerRadius: Radius.stone * unit, style: .continuous)
        let dish = RoundedRectangle(cornerRadius: Radius.stone * unit - rim, style: .continuous)
        block
            .fill(
                LinearGradient(
                    colors: [theme.stoneHigh, theme.stoneLow],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay {
                dish
                    .fill(
                        LinearGradient(
                            colors: [theme.stoneLow, theme.stoneHigh],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay {
                        RadialGradient(
                            colors: [theme.vial.opacity(0.55 * glow), theme.vial.opacity(0)],
                            center: UnitPoint(
                                x: (thumb?.x ?? side / 2) / side,
                                y: (thumb?.y ?? side / 2) / side
                            ),
                            startRadius: 0,
                            endRadius: 120 * unit
                        )
                        .clipShape(dish)
                    }
                    .padding(rim)
            }
            .overlay(block.strokeBorder(theme.controlBorder, lineWidth: 1))
            .shadow(
                color: theme.stoneLow.opacity(thumb == nil ? 0.45 : 0.25),
                radius: (thumb == nil ? 14 : 5) * unit,
                y: (thumb == nil ? 9 : 3) * unit
            )
            .scaleEffect(thumb == nil || theme.isStill ? 1 : 0.985)
            .animation(theme.answer, value: thumb == nil)
    }
}
