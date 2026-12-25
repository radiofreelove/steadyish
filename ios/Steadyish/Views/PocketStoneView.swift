import SwiftUI

/// The stone a thumb rests on.
///
/// Steps rise out of it as a breath comes in and sink back as it goes out, so it
/// can be followed from the corner of an eye. It pulses with the breath too, so
/// it works in a dark room with the sound off.
struct PocketStoneView: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @GestureState private var isTouched = false
    let stone: PocketStoneEngine
    let size: CGFloat

    var body: some View {
        Gliding(value: isTouched ? 1 : 0) { press in
            Paced(stone: stone) { frame in
                Gliding(value: fullness(frame)) { fullness in
                    StonePicture(
                        paint: look.colors.stone,
                        thumbSide: look.thumbSide,
                        size: size,
                        press: press,
                        fullness: fullness
                    )
                }
                // While it runs, the clock moves it. When it stops, it sinks back.
                .animation(look.settle, value: stone.stage == .running)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(UIText.pacerLabel)
                .accessibilityValue(spoken(frame))
                .accessibilityHint(stone.hint)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { toggle() }
                .accessibilityIdentifier("pocket-stone")
                .onChange(of: frame.phase) { _, phase in
                    if phase == .inhale || phase == .exhale { announce(phase.word) }
                }
            }
        }
        .animation(look.answer, value: isTouched)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0).updating($isTouched) { _, isTouched, _ in isTouched = true }
        )
        .onChange(of: isTouched) {
            if isTouched { stone.press() } else { stone.lift() }
        }
        .onChange(of: stone.stage) { _, stage in
            switch stage {
            case .running: announce(stone.frame.phase.word)
            case .finished: AccessibilityNotification.Announcement(UIText.pacerDone).post()
            case .ready, .paused: break
            }
        }
    }

    /// With Reduce Motion nothing glides. The stone goes straight to where this
    /// part of the breath ends.
    private func fullness(_ frame: PacerFrame) -> CGFloat {
        guard stone.stage == .running else { return 0 }
        return CGFloat(look.isStill ? frame.stillMilli : frame.fullnessMilli)
    }

    // MARK: VoiceOver

    private func spoken(_ frame: PacerFrame) -> String {
        let word = stone.word(for: frame)
        guard stone.stage == .running else { return word }
        return "\(word), \(stone.count(in: frame))"
    }

    /// A double tap starts and pauses. Holding still works too.
    private func toggle() {
        switch stone.stage {
        case .running: stone.pause()
        case .finished: stone.startOver()
        case .ready, .paused: stone.startWithoutHolding()
        }
    }

    private func announce(_ word: String) {
        guard voiceOverIsOn, stone.stage == .running else { return }
        AccessibilityNotification.Announcement(word).post()
    }
}

extension PocketStoneEngine {
    /// What to do right now.
    func word(for frame: PacerFrame) -> String {
        switch stage {
        case .ready: UIText.holdToStart
        case .running: frame.phase.word
        case .paused: UIText.paused
        case .finished: UIText.pacerDone
        }
    }

    func count(in frame: PacerFrame) -> String {
        UIText.breathCount.filling(frame.breath, pattern.cycles)
    }

    /// How to start it on this device.
    var hint: String { canBeFelt ? AppCopy.pocketStoneHold : AppCopy.pocketStoneFallback }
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

/// Redraws something along with a breath, and not at all while nothing runs.
///
/// Thirty pictures a second are plenty for something this slow, and they spare
/// the battery.
struct Paced<Content: View>: View {
    @Environment(\.look) private var look
    let stone: PocketStoneEngine
    @ViewBuilder let content: (PacerFrame) -> Content

    var body: some View {
        TimelineView(
            .animation(minimumInterval: look.isStill ? 0.2 : 1 / 30, paused: stone.stage != .running)
        ) { _ in
            content(stone.frame)
        }
    }
}

/// Moves a number to where it should be, and draws every step of the way.
private struct Gliding<Content: View>: View, Animatable {
    var value: CGFloat
    @ViewBuilder let content: (CGFloat) -> Content

    nonisolated var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    var body: some View { content(value) }
}

/// The stone at one moment.
private struct StonePicture: View {
    let paint: StonePaint
    let thumbSide: ThumbSide
    let size: CGFloat
    /// How far a thumb pushes it down, from 0 to 1.
    let press: CGFloat
    /// How full the lungs are, from 0 to 1000.
    let fullness: CGFloat

    var body: some View {
        // Its shadow falls past the edge of the stone.
        let margin = size * 0.12
        Canvas { context, _ in
            context.translateBy(x: margin, y: margin)
            StonePen(
                paint: paint, thumbSide: thumbSide, whole: size, press: press, fullnessMilli: Int(fullness.rounded())
            )
            .draw(in: context)
        }
        .padding(-margin)
        .frame(width: size, height: size)
    }
}

/// Draws the stone in eight steps. One light shines on it, from the upper corner
/// on the far side of the thumb.
private struct StonePen {
    let paint: StonePaint
    let thumbSide: ThumbSide
    let whole: CGFloat
    let press: CGFloat
    let fullnessMilli: Int

    private var unit: CGFloat { whole / ControlSize.stone }
    /// The way the shadows fall.
    private var side: CGFloat { thumbSide == .right ? 1 : -1 }

    func draw(in canvas: GraphicsContext) {
        let steps = StoneShape.steps.indices.map { StoneShape.step($0, thumbSide: thumbSide) }
        let edges = steps.map(edge)
        blurred(canvas, 9).fill(
            edges[0].offsetBy(dx: side * 5 * unit, dy: 17 * unit),
            with: .color(Color(rgb: paint.shadow).opacity(0.55))
        )
        canvas.fill(
            edges[0].offsetBy(dx: 0, dy: 9 * unit * (1 - press * 0.75)),
            with: .color(Color(rgb: paint.coldWall))
        )
        var stone = canvas
        stone.translateBy(x: 0, y: 6 * unit * press)
        for index in steps.indices {
            draw(steps[index], edges[index], at: index, inside: index > 0 ? edges[index - 1] : nil, on: stone)
        }
    }

    private func draw(_ step: StoneStep, _ edge: Path, at index: Int, inside outer: Path?, on stone: GraphicsContext) {
        let depth = CGFloat(index) / CGFloat(StoneShape.steps.count - 1)
        let relief = StoneShape.relief(index, fullnessMilli: fullnessMilli)
        let (lift, warmth) = (relief.lift, relief.warmth)
        let face = Color.mix(
            Color.mix(paint.coldRim, paint.coldCore, depth),
            Color.mix(paint.warmRim, paint.warmCore, depth),
            warmth
        )
        let wall = Color.mix(paint.coldWall, paint.warmWall, warmth)
        let isRaised = lift > 0
        if let outer, isRaised {
            // Its shadow and its side fall on the step around it.
            let height = StoneShape.rise * whole * lift * (1 - press * 0.7)
            var ledge = stone
            ledge.clip(to: outer)
            blurred(ledge, 3).fill(
                edge.offsetBy(dx: side * 4.5 * unit * lift, dy: height + 6.5 * unit * lift),
                with: .color(Color(rgb: Color.mix(paint.shadow, paint.warmShade, warmth)).opacity(0.62 * lift))
            )
            ledge.fill(
                edge.offsetBy(dx: 0, dy: height),
                with: lit(step, [Color.mix(wall, face, 0.35), Color.mix(wall, face, 0.175), wall].map(Color.init(rgb:)))
            )
        }
        let tones = isRaised
            ? [Color.mix(face, paint.light, 0.24), face, Color.mix(face, wall, 0.26)]
            : [Color.mix(face, paint.shadow, 0.2), face, Color.mix(face, paint.light, 0.07)]
        stone.fill(edge, with: lit(step, tones.map(Color.init(rgb:))))
        if outer != nil, !isRaised {
            // The step around it throws a shadow into the well.
            var well = stone
            well.clip(to: edge)
            var around = Path(edge.boundingRect.insetBy(dx: -20 * unit, dy: -20 * unit))
            around.addPath(edge.offsetBy(dx: side * 3.2 * unit * -lift, dy: 7 * unit * -lift))
            blurred(well, 2.6).fill(
                around,
                with: .color(Color(rgb: paint.shadow).opacity(0.8 * -lift)),
                style: FillStyle(eoFill: true)
            )
        }
        // A step that stands out catches the light on its near edge, a sunk one
        // on its far edge.
        let glow = Color(rgb: Color.mix(face, paint.light, 0.85))
        let strength = 0.3 + 0.7 * abs(lift)
        let light = isRaised ? [0.95, 0.18, 0] : [0, 0.1, 0.75]
        stone.stroke(edge, with: lit(step, light.map { glow.opacity($0 * strength) }), lineWidth: 1.5 * unit)
    }

    /// Runs three colors across a step, away from the light.
    private func lit(_ step: StoneStep, _ colors: [Color]) -> GraphicsContext.Shading {
        let (x, y) = (step.centerX * whole, step.centerY * whole)
        let (across, down) = (side * step.radiusX * whole, step.radiusY * whole)
        return .linearGradient(
            Gradient(colors: colors),
            startPoint: CGPoint(x: x - 0.72 * across, y: y - 0.95 * down),
            endPoint: CGPoint(x: x + 0.62 * across, y: y + 0.95 * down)
        )
    }

    private func blurred(_ context: GraphicsContext, _ radius: CGFloat) -> GraphicsContext {
        var soft = context
        soft.addFilter(.blur(radius: radius * unit))
        return soft
    }

    private func edge(_ step: StoneStep) -> Path {
        Path { path in
            path.addLines(step.outline(120).map { CGPoint(x: $0.x * whole, y: $0.y * whole) })
            path.closeSubpath()
        }
    }
}
