import SwiftUI

/// An open reset. The stone is the page, and everything else waits around it.
struct Instrument: View {
    @Environment(\.look) private var look
    @AccessibilityFocusState private var titleIsFocused: Bool
    let model: AppModel
    let reset: ResetItem

    var body: some View {
        // A thumb on the stone wanders a little. The page must not follow it.
        ZonePage(zone: look.colors.resets, isLocked: model.stone.isHeld) { height in
            Stage(model: model, reset: reset, height: height, titleIsFocused: $titleIsFocused)
        }
        .simultaneousGesture(swipeBack)
        .accessibilityAction(.escape) { model.closeReset() }
        .task { titleIsFocused = true }
    }

    /// The usual swipe from the left edge.
    private var swipeBack: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { swipe in
            let isSideways = abs(swipe.translation.height) < swipe.translation.width / 2
            if swipe.startLocation.x < 24, swipe.translation.width > 80, isSideways { model.closeReset() }
        }
    }
}

/// Everything on the page of a reset. In a wide or a low window the stone lies
/// where the thumb is, with the words beside it.
private struct Stage: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let model: AppModel
    let reset: ResetItem
    let height: CGFloat
    let titleIsFocused: AccessibilityFocusState<Bool>.Binding

    var body: some View {
        let room = ground.room
        let isBeside = LayoutRules.stoneIsBeside(room: room, height: height, scaleMilli: look.scaleMilli)
        let size = LayoutRules.stone(room: room, height: height, isBeside: isBeside)
        let between = Space.section
        PageHeader(
            stamp: "\(UIText.seconds.filling(reset.durationSeconds))\n\(reset.evidenceMechanism.label)",
            model: model
        )
        Group {
            if isBeside {
                let words = room - between - size
                ThumbRow(spacing: between) {
                    VStack(alignment: .leading, spacing: 0) {
                        title(room: words)
                        subtitle.padding(.top, Space.tight)
                        PhaseWord(stone: model.stone).padding(.top, Space.loose)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .room(words)
                } thumb: {
                    PocketStoneView(stone: model.stone, size: size)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    title(room: room)
                    // Large text would push the stone off the screen.
                    if !look.stacks { subtitle.padding(.top, Space.tight) }
                    PocketStoneView(stone: model.stone, size: size).frame(maxWidth: .infinity)
                    PhaseWord(stone: model.stone).padding(.top, Space.hair)
                    if look.stacks { subtitle.padding(.top, Space.tight) }
                }
            }
        }
        .padding(.top, Space.tight)
        // These two keep their place in the code when the phone is turned, so a
        // transcript somebody is reading stays open.
        let half = isBeside ? (room - between) / 2 : nil
        let notes = isBeside
            ? AnyLayout(HStackLayout(alignment: .top, spacing: between))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.loose))
        notes {
            SpokenStrip(model: model, reset: reset).frame(width: half)
            Footnotes(model: model, reset: reset).frame(width: half)
        }
        .room(half ?? room)
        .padding(.top, Space.base)
    }

    private func title(room: CGFloat) -> some View {
        PaintedTitle(
            text: reset.title,
            size: LayoutRules.stageTitle(room: room, height: height, scaleMilli: look.scaleMilli)
        )
        .accessibilityFocused(titleIsFocused)
    }

    private var subtitle: some View { Words(reset.subtitle, .body, .soft) }
}

/// What to do right now, large enough to read without looking for it, and how
/// far along the breaths are.
private struct PhaseWord: View {
    @Environment(\.look) private var look
    let stone: PocketStoneEngine

    var body: some View {
        let size = look.grown(60, upTo: 76)
        Paced(stone: stone) { frame in
            let runs = stone.stage == .running
            VStack(alignment: .leading, spacing: Space.snug) {
                // The stone tells VoiceOver. A longer word gets smaller letters,
                // and the page below it stays where it is.
                FittedLine(text: stone.word(for: frame), size: size)
                    .frame(height: size * 0.8, alignment: .leading)
                    .accessibilityHidden(true)
                Pips(done: breathsDone(frame), all: stone.pattern.cycles)
                if look.isStill, runs {
                    PartsOfABreath(pattern: stone.pattern, now: frame.phase)
                } else {
                    Words(runs ? stone.count(in: frame) : stone.hint, .note, .soft).accessibilityHidden(true)
                }
            }
        }
    }

    private func breathsDone(_ frame: PacerFrame) -> Int {
        switch stone.stage {
        case .ready: 0
        case .running: frame.breath
        case .paused: frame.breath - 1
        case .finished: stone.pattern.cycles
        }
    }
}

/// One mark for each breath. A finished one is tall and bright.
private struct Pips: View {
    @Environment(\.ground) private var ground
    let done: Int
    let all: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<all, id: \.self) { breath in
                let isDone = breath < done
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(rgb: isDone ? ground.zone.sign.fill : ground.zone.field.edge))
                    .frame(height: isDone ? 12 : 4)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// With Reduce Motion the stone holds still through each part of a breath, so the
/// parts are written out and the current one is marked.
private struct PartsOfABreath: View {
    @Environment(\.ground) private var ground
    let pattern: HapticPattern
    let now: HapticPhase

    var body: some View {
        let sides: CGFloat = 10
        Flow(spacing: Space.tight) {
            ForEach(pattern.phases.filter { $0.1 > 0 }.map(\.0), id: \.self) { phase in
                let paint = phase == now
                    ? (fill: ground.zone.sign.fill, text: ground.zone.sign.text)
                    : (fill: ground.zone.well.fill, text: ground.zone.well.text)
                Words(phase.word, .status)
                    .room(ground.room - 2 * sides)
                    .padding(EdgeInsets(horizontal: sides, vertical: 6))
                    .background(Color(rgb: paint.fill), in: .rect(cornerRadius: Radius.plate, style: .continuous))
                    .printed(paint.text)
            }
        }
        .accessibilityHidden(true)
    }
}

/// What a skeptic wants to know, below everything a tired person needs.
private struct Footnotes: View {
    let model: AppModel
    let reset: ResetItem

    var body: some View {
        let isPinned = model.state.personal.favoriteResets.contains(reset.id)
        VStack(alignment: .leading, spacing: Space.base) {
            LabeledText(label: UIText.skepticNote, text: reset.skepticNote, ink: .accent)
            KeyRow(
                main: ActionKey(title: UIText.whyItMightHelp, action: .tap { model.sheet = .glossary }),
                other: ActionKey(
                    title: UIText.seeStudy,
                    label: "\(UIText.seeStudy), \(reset.evidenceMechanism.label)",
                    action: .open(reset.citationUrl)
                )
            )
            KeyRow(
                main: ActionKey(
                    title: isPinned ? UIText.keptOnTop : UIText.keepOnTop,
                    glyph: isPinned ? .pinFilled : .pin,
                    isOn: isPinned,
                    action: .tap { model.send(.toggleFavoriteReset(reset.id)) }
                )
            )
        }
    }
}
