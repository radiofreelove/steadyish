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
        let size = LayoutRules.stone(
            room: room, height: height, scaleMilli: look.scaleMilli, isBeside: isBeside
        )
        let between = Space.section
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
            let subtitleIsAbove = LayoutRules.subtitleIsAbove(height: height, scaleMilli: look.scaleMilli)
            title(room: room).padding(.bottom, Space.tight)
            if subtitleIsAbove { subtitle }
            PocketStoneView(stone: model.stone, size: size).frame(maxWidth: .infinity)
            PhaseWord(stone: model.stone).padding(.top, Space.hair)
            if !subtitleIsAbove { subtitle.padding(.top, Space.base) }
        }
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

/// What to do right now, large enough to read without looking for it, how far
/// along the breaths are, and a control for a free hand.
private struct PhaseWord: View {
    @Environment(\.look) private var look
    let stone: PocketStoneEngine

    var body: some View {
        let size = LayoutRules.phaseWord(scaleMilli: look.scaleMilli)
        Paced(stone: stone) { frame in
            VStack(alignment: .leading, spacing: Space.snug) {
                // The stone tells VoiceOver. A longer word gets smaller letters,
                // and the page below it stays where it is.
                FittedLine(text: stone.word(for: frame), size: size)
                    .frame(height: size * 0.8, alignment: .leading)
                    .accessibilityHidden(true)
                Marks(marks: look.isStill ? parts(frame) : breaths(frame))
                StageControl(stone: stone, count: stone.count(in: frame))
            }
        }
    }

    /// One mark for each breath.
    private func breaths(_ frame: PacerFrame) -> [Marks.Mark] {
        let done = switch stone.stage {
        case .ready: 0
        case .running: frame.breath
        case .paused: frame.breath - 1
        case .finished: stone.pattern.cycles
        }
        return (1...stone.pattern.cycles).map { Marks.Mark(share: 1, isLit: $0 <= done) }
    }

    /// With Reduce Motion the stone holds still through each part of a breath.
    /// So there is a mark for each part, as wide as the part is long.
    private func parts(_ frame: PacerFrame) -> [Marks.Mark] {
        stone.pattern.phases.filter { $0.1 > 0 }.map { phase, ms in
            Marks.Mark(share: CGFloat(ms), isLit: stone.stage == .running && phase == frame.phase)
        }
    }
}

/// A row of marks, thin or bright.
private struct Marks: View {
    struct Mark: Equatable {
        let share: CGFloat
        let isLit: Bool
    }

    @Environment(\.ground) private var ground
    let marks: [Mark]

    var body: some View {
        let gap: CGFloat = 5
        let point = (ground.room - gap * CGFloat(marks.count - 1)) / marks.map(\.share).reduce(0, +)
        HStack(spacing: gap) {
            ForEach(marks.indices, id: \.self) { index in
                let mark = marks[index]
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(Color(rgb: mark.isLit ? ground.zone.sign.fill : ground.zone.field.edge))
                    .frame(width: point * mark.share, height: mark.isLit ? 12 : 4)
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

// MARK: - The control

/// Runs the pacer without a thumb. It has the shape of the lit tab, which is
/// gone while a reset is open.
private struct StageControl: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let stone: PocketStoneEngine
    /// How far along the breaths are.
    let count: String

    var body: some View {
        if look.stacks {
            VStack(alignment: .leading, spacing: Space.snug) {
                ForEach(keys(in: stone.stage).reversed(), id: \.title) { $0 }
                note(in: stone.stage)
            }
        } else {
            // Every state takes up its room, and one of them is shown. So the key
            // stays under the thumb while the words beside it change.
            ZStack(alignment: .top) {
                ForEach(PocketStoneEngine.Stage.allCases, id: \.self) { stage in
                    if stage == stone.stage { row(in: stage) } else { row(in: stage).hidden() }
                }
            }
        }
    }

    private func row(in stage: PocketStoneEngine.Stage) -> some View {
        let room = ground.room
        let all = keys(in: stage)
        func width(_ keys: [StageKey]) -> CGFloat {
            keys.reduce(0) { $0 + $1.width(look, room: room) + Space.tight }
        }
        // The first choice that leaves enough room for the words beside the keys.
        let oneInWords = all.dropLast().map { $0.withoutWords() } + all.suffix(1)
        let keys = if room - width(all) >= look.grown(120, upTo: 180) {
            all
        } else if room - width(oneInWords) >= look.grown(76, upTo: 114) {
            oneInWords
        } else {
            all.map { $0.withoutWords() }
        }
        return ThumbRow(alignment: .top) {
            note(in: stage)
                .frame(maxWidth: .infinity, minHeight: ControlSize.dockTab, alignment: .leading)
                .room(room - width(keys))
        } thumb: {
            HStack(spacing: Space.tight) {
                ForEach(look.isRightHanded ? keys : keys.reversed(), id: \.title) { $0 }
            }
            .fixedSize()
        }
    }

    /// What to do with the thumb, or how far along the breaths are. The stone
    /// tells VoiceOver.
    private func note(in stage: PocketStoneEngine.Stage) -> some View {
        Words(stage == .ready ? stone.hint : count, .note, .soft).accessibilityHidden(true)
    }

    /// The last one is what most people want next.
    private func keys(in stage: PocketStoneEngine.Stage) -> [StageKey] {
        let again = StageKey(title: UIText.startOver, glyph: .restart, isMain: stage == .finished) {
            stone.startOver()
        }
        return switch stage {
        case .ready:
            [StageKey(title: UIText.startPacer, label: UIText.startHandsFree, glyph: .play) {
                stone.startWithoutHolding()
            }]
        case .running:
            [StageKey(title: UIText.pausePacer, glyph: .pause) { stone.pause() }]
        case .paused:
            [again, StageKey(title: UIText.resumePacer, glyph: .play) { stone.startWithoutHolding() }]
        case .finished:
            [again]
        }
    }
}

private struct StageKey: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let title: String
    /// What VoiceOver says, if that is more than `title`.
    var label: String?
    let glyph: Glyph
    /// Whether it is what most people want next.
    var isMain = true
    var showsWords = true
    let action: @MainActor () -> Void

    private static let padding: CGFloat = 22

    var body: some View {
        let paint = isMain ? ground.zone.sign : ground.zone.quiet
        Button(action: action) {
            HStack(spacing: Space.tight) {
                GlyphIcon(glyph, size: Self.mark(look))
                if showsWords { Words(title, .control).room(ground.room - extra(look)) }
            }
            .padding(EdgeInsets(horizontal: showsWords ? Self.padding : 0, vertical: Space.tight))
            .frame(
                minWidth: ControlSize.dockTab,
                maxWidth: look.stacks ? .infinity : nil,
                minHeight: ControlSize.dockTab
            )
        }
        .buttonStyle(FlatStyle(text: paint.text, fill: paint.fill, pressedFill: paint.lit))
        .accessibilityLabel(label ?? title)
    }

    private static func mark(_ look: Look) -> CGFloat { look.grown(22, upTo: 44) }

    /// Everything on the key but the words.
    private func extra(_ look: Look) -> CGFloat { 2 * Self.padding + Self.mark(look) + Space.tight }

    /// How wide it is with its words on one line.
    func width(_ look: Look, room: CGFloat) -> CGFloat {
        guard showsWords else { return ControlSize.dockTab }
        let extra = extra(look)
        return look.length(of: title, in: .control, room: room - extra).rounded(.up) + extra
    }

    func withoutWords() -> StageKey {
        var key = self
        key.showsWords = false
        return key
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
