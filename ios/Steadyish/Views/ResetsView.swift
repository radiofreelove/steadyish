import SwiftUI

/// Tab 2: pick the moment, then slow down for a minute or three.
///
/// A reset opens inside the tab and takes all of it. The dock goes away until it
/// is closed.
struct ResetsView: View {
    @Environment(\.look) private var look
    @AccessibilityFocusState private var focusedMoment: String?
    /// Whether the tab is open. The moments and the open reset each hide
    /// themselves, so that VoiceOver never finds the moments behind a reset.
    let isShown: Bool
    let model: AppModel
    let smallPrint: SmallPrint?

    var body: some View {
        ZStack {
            moments.shown(isShown && model.openReset == nil)
            if let reset = model.openReset {
                Instrument(model: model, reset: reset)
                    .shown(isShown)
                    .id(reset.id)
                    .transition(.opacity)
            }
        }
        .animation(look.settle, value: model.openReset?.id)
        .onChange(of: model.openReset?.id) { closed, open in
            if open == nil { focusedMoment = closed }
        }
    }

    private var moments: some View {
        ZonePage(zone: look.colors.resets) { height in
            PageOpening(
                title: AppCopy.tabResets,
                lead: UIText.resetsLead,
                smallPrint: smallPrint,
                height: height
            ) { recovery in
                if recovery == .openComfort { model.sheet = .comfort }
            }
            Moments(model: model, focus: $focusedMoment).padding(.top, Space.loose)
            Reading { Words(AppCopy.disclaimer, .note, .soft) }.padding(.top, Space.loose)
        }
    }
}

private struct Moments: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let model: AppModel
    let focus: AccessibilityFocusState<String?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ChoiceBar(
                name: UIText.resetOrder,
                choices: ResetOrder.allCases,
                selection: model.resetOrder,
                title: { $0.label },
                select: { model.send(.selectResetOrder($0)) }
            )
            .padding(.bottom, Space.base)
            CardGrid(items: model.orderedResets, columns: columns) { reset in
                MomentKey(
                    reset: reset,
                    isPinned: model.favoriteResetIDs.contains(reset.id)
                ) { model.open(reset) }
                    .accessibilityFocused(focus, equals: reset.id)
                    .accessibilityIdentifier("reset.\(reset.id)")
            }
        }
    }

    private var columns: Int {
        LayoutRules.columns(
            width: ground.room, scaleMilli: look.scaleMilli, cell: LayoutLimits.resetCell, limits: 2...4
        )
    }
}

/// A whole card that goes down like a key: how long, which moment, and the idea
/// behind it.
private struct MomentKey: View {
    let reset: ResetItem
    let isPinned: Bool
    let open: @MainActor () -> Void

    private static let padding: CGFloat = 13

    var body: some View {
        Button(action: open) { Face(reset: reset, isPinned: isPinned) }
            .buttonStyle(SlabStyle())
            .accessibilityLabel(spoken)
    }

    private var spoken: String {
        var parts = [
            reset.title,
            reset.subtitle,
            UIText.seconds.filling(reset.durationSeconds),
            reset.evidenceMechanism.label,
        ]
        if isPinned { parts.append(UIText.keptOnTop) }
        return parts.joined(separator: ", ")
    }

    /// What is written on it.
    private struct Face: View {
        @Environment(\.look) private var look
        @Environment(\.ground) private var ground
        let reset: ResetItem
        let isPinned: Bool

        var body: some View {
            // Alone in its row, a card has the seconds beside the words.
            if ground.room + 2 * MomentKey.padding > 240, !look.stacks { row } else { column }
        }

        private var column: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .bottom, spacing: 6) {
                    seconds(
                        look.grown(48, upTo: 88),
                        room: min(look.grown(94, upTo: 170), ground.room - 6 - look.grown(24, upTo: 74))
                    )
                    unit
                }
                title.padding(.top, Space.snug)
                Spacer(minLength: Space.snug)
                idea
            }
        }

        private var row: some View {
            let beside: CGFloat = 104
            return HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: Space.tight) {
                    seconds(48, room: beside - Space.snug)
                    unit
                }
                .frame(width: beside, alignment: .leading)
                VStack(alignment: .leading, spacing: Space.snug) {
                    title
                    idea
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .room(ground.room - beside)
            }
            .frame(maxHeight: .infinity)
        }

        private func seconds(_ size: CGFloat, room: CGFloat) -> some View {
            FittedLine(text: "\(reset.durationSeconds)", size: size, ink: .accent).room(room)
        }

        private var unit: some View { Words(UIText.secondsUnit, .stamp, .accent) }

        private var title: some View {
            VStack(alignment: .leading, spacing: Space.tight) {
                Words(reset.title, .moment)
                Words(reset.subtitle, .note, .soft)
            }
        }

        private var idea: some View {
            let pin = look.grown(18, upTo: 44)
            return HStack(spacing: 6) {
                if isPinned { GlyphIcon(.pinFilled, size: pin, .accent) }
                Words(reset.evidenceMechanism.label, .stamp, .soft)
                    .transformEnvironment(\.ground) { $0.room -= isPinned ? pin + 6 : 0 }
            }
        }
    }

    private struct SlabStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            Slab(isPressed: configuration.isPressed, label: configuration.label)
        }

        private struct Slab<Label: View>: View {
            @Environment(\.look) private var look
            @Environment(\.ground) private var ground
            let isPressed: Bool
            let label: Label

            var body: some View {
                let slab = ground.zone.slab
                let sink = isPressed ? ControlSize.keyTravel : 0
                label
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(MomentKey.padding)
                    .offset(y: sink)
                    .padding(.bottom, ControlSize.keySide)
                    .background {
                        ThickBody(
                            fill: slab.fill, lit: slab.lit, thick: slab.thick, radius: Radius.slab, sink: sink
                        )
                    }
                    .contentShape(.rect)
                    .standing(on: .slab, inset: 2 * MomentKey.padding)
                    .animation(look.answer, value: sink)
            }
        }
    }
}
