import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Tab 3: today's short list, texts to copy, and five minutes off-topic.
struct ShieldView: View {
    private enum Part: CaseIterable {
        case today, texts, stillUs

        var title: String {
            switch self {
            case .today: UIText.partToday
            case .texts: UIText.partTexts
            case .stillUs: UIText.stillUsTitle
            }
        }
    }

    @Environment(\.theme) private var theme
    @State private var part = Part.today
    @AccessibilityFocusState private var textsAreFocused: Bool
    let model: AppModel

    var body: some View {
        ScrollViewReader { scroll in
            Page(title: AppCopy.tabShield, lead: UIText.shieldLead, model: model) {
                ChoiceBar(
                    name: AppCopy.tabShield,
                    choices: Part.allCases,
                    selection: part,
                    title: \.title,
                    select: { part = $0 }
                )
                .id("parts")
                switch part {
                case .today:
                    TriagePart(model: model) {
                        part = .texts
                        scroll.scrollTo("parts", anchor: .top)
                        textsAreFocused = true
                    }
                case .texts:
                    TextsPart(model: model).accessibilityFocused($textsAreFocused)
                case .stillUs:
                    StillUsPart(prompts: model.edition.stillUsPrompts)
                }
            }
        }
    }
}

// MARK: - Today

/// Two things, one to hand off, and one to let go. There is no third.
private struct TriagePart: View {
    @Environment(\.theme) private var theme
    let model: AppModel
    let findText: () -> Void

    private var card: TriageCard { model.state.personal.triage }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            SectionTitle(AppCopy.triageTitle)
            Card {
                VStack(alignment: .leading, spacing: Space.snug) {
                    urgent(0, card.first, hint: UIText.urgentFirst)
                    urgent(1, card.second, hint: UIText.urgentSecond)
                }
                .padding(theme.cardPadding)
                theme.hairline.frame(height: 1)
                handOff.padding(theme.cardPadding)
                theme.hairline.frame(height: 1)
                leaveUndone.padding(theme.cardPadding)
            }
            Text(model.isKeeping ? UIText.staysHere : UIText.notKept)
                .foregroundStyle(model.isKeeping ? theme.textSecondary : theme.accent)
            clearing
        }
    }

    private func urgent(_ slot: Int, _ item: TriageItem, hint: String) -> some View {
        TriageLine(
            item: item,
            label: hint,
            edit: { model.send(.editUrgent(slot: slot, text: $0)) },
            toggle: { model.send(.toggleUrgent(slot: slot)) }
        )
    }

    private var handOff: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(UIText.delegateLabel).textStyle(.strong)
            TriageLine(
                item: card.delegate,
                label: UIText.delegateHint,
                edit: { model.send(.editDelegate($0)) },
                toggle: { model.send(.toggleDelegate) }
            )
            Button(UIText.findText, action: findText).buttonStyle(QuietButtonStyle())
        }
    }

    private var leaveUndone: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(AppCopy.triageDropLabel).textStyle(.strong).foregroundStyle(theme.accentSecondary)
            LineField(
                label: AppCopy.triageDropLabel,
                hint: UIText.leaveHint,
                value: card.leaveUndone,
                onChange: { model.send(.editLeaveUndone($0)) }
            )
        }
    }

    @ViewBuilder private var clearing: some View {
        if model.state.clearedTriage != nil {
            HStack(spacing: Space.base) {
                Text(UIText.cardCleared)
                Button(UIText.undo) { model.send(.undoReset) }.buttonStyle(QuietButtonStyle())
            }
        } else if !card.isBlank {
            Button(UIText.resetTomorrow) {
                model.send(.resetForTomorrow)
                AccessibilityNotification.Announcement(UIText.cardCleared).post()
            }
            .buttonStyle(QuietButtonStyle())
        }
    }
}

private struct TriageLine: View {
    @Environment(\.theme) private var theme
    let item: TriageItem
    let label: String
    let edit: (String) -> Void
    let toggle: () -> Void

    var body: some View {
        let line = theme.stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.hair))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.tight))
        line {
            // An empty line has nothing to check off, so VoiceOver skips its box.
            if item.isBlank {
                box.disabled(true).accessibilityHidden(true)
            } else {
                box
            }
            LineField(label: label, hint: label, value: item.text, onChange: edit)
        }
    }

    private var box: some View {
        Toggle(item.text, isOn: Binding(get: { item.done }, set: { _ in toggle() }))
            .toggleStyle(BoxToggleStyle(showsLabel: false))
    }
}

// MARK: - Texts

private struct TextsPart: View {
    @State private var copiedID: String?
    let model: AppModel

    private var values: [ScriptToken: String] { model.state.personal.fillValues }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            VStack(alignment: .leading, spacing: Space.base) {
                SectionTitle(UIText.textsTitle)
                Blanks(values: values) { model.send(.setFillValue($0, $1)) }
            }
            ForEach(ScriptCategory.allCases, id: \.self) { category in
                let scripts = model.edition.shieldScripts.filter { $0.category == category }
                if !scripts.isEmpty {
                    VStack(alignment: .leading, spacing: Space.base) {
                        SectionTitle(category.label)
                        ForEach(scripts) { script in
                            ScriptCard(
                                script: script,
                                filled: FilledScript(body: script.body, values: values),
                                copiedID: $copiedID
                            )
                        }
                    }
                }
            }
        }
        // The confirmation belongs to the words that were copied.
        .onChange(of: values) { copiedID = nil }
    }
}

/// The three things a text may ask for. They stay on the device.
private struct Blanks: View {
    @Environment(\.theme) private var theme
    let values: [ScriptToken: String]
    let fill: (ScriptToken, String) -> Void

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.base) {
                ForEach(ScriptToken.allCases, id: \.self) { token in
                    LineField(label: label(token), value: values[token] ?? "") { fill(token, $0) }
                }
                Text(UIText.staysHere).foregroundStyle(theme.textSecondary)
            }
            .padding(theme.cardPadding)
        }
    }

    private func label(_ token: ScriptToken) -> String {
        switch token {
        case .name: UIText.theirName
        case .partner: UIText.partnerName
        case .day: UIText.whichDay
        }
    }
}

private struct ScriptCard: View {
    @Environment(\.theme) private var theme
    let script: ShieldScript
    let filled: FilledScript
    @Binding var copiedID: String?

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Space.snug) {
                Headline(script.title, .cardTitle)
                Text(script.promptHint).foregroundStyle(theme.textSecondary)
                Text(marked)
                if !filled.missing.isEmpty {
                    Text(UIText.stillBlank.filling(filled.missing.map(\.placeholder).formatted(.list(type: .and))))
                        .textStyle(.note)
                        .foregroundStyle(theme.textSecondary)
                }
                ActionRow {
                    Button(UIText.copyText, action: copy)
                        .buttonStyle(MainButtonStyle())
                        .accessibilityLabel("\(UIText.copyText), \(script.title)")
                } other: {
                    ShareLink(item: filled.text) { Text(UIText.shareText) }
                        .buttonStyle(QuietButtonStyle())
                        .accessibilityLabel("\(UIText.shareText), \(script.title)")
                }
                if copiedID == script.id {
                    Text(AppCopy.scriptCopied).foregroundStyle(theme.accentSecondary)
                }
            }
            .padding(theme.cardPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("script.\(script.id)")
    }

    /// Filled blanks get the color of the bubble, empty ones a gray box.
    private var marked: AttributedString {
        filled.pieces.reduce(into: AttributedString()) { text, piece in
            var look = AttributeContainer()
            if piece.token != nil {
                look[AttributeScopes.SwiftUIAttributes.BackgroundColorAttribute.self] =
                    piece.filled ? theme.vial : theme.inset
                look[AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute.self] =
                    piece.filled ? theme.vialMark : theme.accent
            }
            text += AttributedString(piece.text, attributes: look)
        }
    }

    /// Keeps the text off the shared clipboard of the reader's other devices.
    private func copy() {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: filled.text]],
            options: [.localOnly: true]
        )
        copiedID = script.id
        AccessibilityNotification.Announcement(AppCopy.scriptCopied).post()
    }
}

// MARK: - Still us

/// A new question every day, and another one whenever today's is no good.
private struct StillUsPart: View {
    @Environment(\.theme) private var theme
    @State private var skipped = 0
    let prompts: [StillUsPrompt]

    var body: some View {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 0
        let prompt = prompts[(day + skipped) % prompts.count]
        VStack(alignment: .leading, spacing: Space.base) {
            SectionTitle(UIText.stillUsTitle)
            Text(UIText.stillUsLead).foregroundStyle(theme.textSecondary)
            Card {
                VStack(alignment: .leading, spacing: Space.snug) {
                    Headline(prompt.title, .cardTitle)
                    Text(prompt.body).textStyle(.lead)
                    Text(UIText.minutes.filling(prompt.minutes))
                        .textStyle(.status)
                        .foregroundStyle(theme.textSecondary)
                    ActionRow {
                        Button(UIText.anotherPrompt) { skipped += 1 }.buttonStyle(QuietButtonStyle())
                    } other: {}
                }
                .padding(theme.cardPadding)
            }
        }
    }
}
