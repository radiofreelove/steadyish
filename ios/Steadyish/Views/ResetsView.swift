import SwiftUI

/// Tab 2: pick the moment, then slow down for a minute or three.
///
/// The page of one reset opens inside the tab, so the dock and 988 stay where
/// they are.
struct ResetsView: View {
    @Environment(\.theme) private var theme
    @AccessibilityFocusState private var focusedRow: String?
    /// Whether the tab is open. The list and the open reset each hide
    /// themselves, because an outer `accessibilityHidden(false)` would undo an
    /// inner `true` and hand VoiceOver the list behind an open reset.
    let isShown: Bool
    let model: AppModel

    var body: some View {
        ZStack {
            list.shown(isShown && model.openReset == nil)
            if let reset = model.openReset {
                ResetPage(model: model, reset: reset)
                    .shown(isShown)
                    .id(reset.id)
                    .transition(.opacity)
            }
        }
        .animation(theme.settle, value: model.openReset?.id)
        .onChange(of: model.openReset?.id) { closed, open in
            if open == nil { focusedRow = closed }
        }
    }

    private var list: some View {
        Page(title: AppCopy.tabResets, lead: UIText.resetsLead, model: model) {
            Card {
                RuledRows(items: model.state.resets(in: model.edition)) { reset in
                    Button { model.open(reset) } label: { row(reset) }
                        .buttonStyle(RowButtonStyle())
                        .accessibilityFocused($focusedRow, equals: reset.id)
                        .accessibilityIdentifier("reset.\(reset.id)")
                }
            }
        }
    }

    private func row(_ reset: ResetItem) -> some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Headline(reset.title, .cardTitle, isHeading: false)
            Text(reset.subtitle).foregroundStyle(theme.textSecondary)
            if model.state.personal.favoriteResets.contains(reset.id) {
                HStack(spacing: Space.tight) {
                    Image(systemName: "pin.fill").accessibilityHidden(true)
                    Text(UIText.keptOnTop)
                }
                .textStyle(.status)
                .foregroundStyle(theme.accentSecondary)
            }
        }
    }
}

private struct ResetPage: View {
    @Environment(\.theme) private var theme
    @AccessibilityFocusState private var titleIsFocused: Bool
    let model: AppModel
    let reset: ResetItem

    private var isPinned: Bool { model.state.personal.favoriteResets.contains(reset.id) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.loose) {
                Button { model.closeReset() } label: {
                    HStack(spacing: Space.tight) {
                        Image(systemName: "chevron.backward").accessibilityHidden(true)
                        Text(UIText.allResets)
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .keyboardShortcut("[", modifiers: .command)
                PageTitle(title: reset.title, lead: reset.subtitle)
                    .accessibilityElement(children: .combine)
                    .accessibilityFocused($titleIsFocused)
                VStack(spacing: Space.base) {
                    PocketStoneView(stone: model.stone)
                    PacerControls(stone: model.stone)
                }
                SpokenVersion(model: model, reset: reset)
                MarginNote(label: UIText.skepticNote, text: reset.skepticNote, color: theme.accentSecondary)
                ActionRow {
                    Button(UIText.whyItMightHelp) { model.sheet = .glossary }
                        .buttonStyle(QuietButtonStyle())
                } other: {
                    LinkButton(
                        title: UIText.seeStudy,
                        address: reset.citationUrl,
                        subject: reset.evidenceMechanism.label,
                        style: QuietButtonStyle()
                    )
                }
                pin
            }
            .readingColumn()
        }
        .accessibilityIdentifier("page")
        // A thumb on the stone wanders a little. The page must not follow it.
        .scrollDisabled(model.stone.isHeld)
        .simultaneousGesture(swipeBack)
        .accessibilityAction(.escape) { model.closeReset() }
        .task { titleIsFocused = true }
    }

    private var pin: some View {
        Button { model.send(.toggleFavoriteReset(reset.id)) } label: {
            HStack(spacing: Space.tight) {
                Image(systemName: isPinned ? "pin.fill" : "pin")
                Text(isPinned ? UIText.keptOnTop : UIText.keepOnTop)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityAddTraits(isPinned ? .isSelected : [])
    }

    /// The usual swipe from the left edge.
    private var swipeBack: some Gesture {
        DragGesture(minimumDistance: 30).onEnded { swipe in
            let isSideways = abs(swipe.translation.height) < swipe.translation.width / 2
            if swipe.startLocation.x < 24, swipe.translation.width > 80, isSideways { model.closeReset() }
        }
    }
}
