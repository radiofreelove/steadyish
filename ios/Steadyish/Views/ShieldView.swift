import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Tab 3: today's short list, texts to copy, and five minutes off-topic.
struct ShieldView: View {
    @Environment(\.look) private var look
    let model: AppModel
    let smallPrint: SmallPrint?

    var body: some View {
        ScrollViewReader { scroll in
            ZonePage(zone: look.colors.shield) { height in
                PageOpening(
                    title: AppCopy.tabShield,
                    lead: UIText.shieldLead,
                    smallPrint: smallPrint,
                    height: height
                )
                Console(model: model, scroll: scroll).padding(.top, Space.loose)
            }
        }
    }
}

/// The three parts of the shield. A wide page shows them all at once.
private struct Console: View {
    private enum Part: String, CaseIterable {
        case today, texts, stillUs

        var title: String {
            switch self {
            case .today: UIText.partToday
            case .texts: UIText.partTexts
            case .stillUs: UIText.stillUsTitle
            }
        }

        var glyph: Glyph {
            switch self {
            case .today: .today
            case .texts: .texts
            case .stillUs: .stillUs
            }
        }
    }

    /// Where the page scrolls to.
    private enum Place { case parts, texts }

    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @AccessibilityFocusState private var textsAreFocused: Bool
    @State private var part = Part.today
    @State private var textCategory: ScriptCategory?
    let model: AppModel
    let scroll: ScrollViewProxy

    var body: some View {
        if ground.room >= 700, !look.stacks { everything } else { onePart }
    }

    private var everything: some View {
        let between = Space.section
        let slate = (ground.room - between) * 0.56
        let pile = (ground.room - between) * 0.44
        return VStack(alignment: .leading, spacing: between) {
            HStack(alignment: .top, spacing: between) {
                Today(model: model) {
                    textCategory = .concreteErrandDelegation
                    find(.texts)
                }
                .frame(width: slate).room(slate)
                StillUs(prompts: model.edition.stillUsPrompts).frame(width: pile).room(pile)
            }
            Texts(model: model, selectedCategory: $textCategory, titleIsFocused: $textsAreFocused).id(Place.texts)
        }
    }

    private var onePart: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            SwitchKeys(
                choices: Part.allCases,
                selection: part,
                title: \.title,
                glyph: \.glyph,
                select: { part = $0 }
            )
            .id(Place.parts)
            switch part {
            case .today:
                Today(model: model) {
                    textCategory = .concreteErrandDelegation
                    part = .texts
                    find(.parts)
                }
            case .texts: Texts(model: model, selectedCategory: $textCategory, titleIsFocused: $textsAreFocused)
            case .stillUs: StillUs(prompts: model.edition.stillUsPrompts)
            }
        }
    }

    private func find(_ place: Place) {
        withAnimation(look.settle) { scroll.scrollTo(place, anchor: .top) }
        textsAreFocused = true
    }
}

// MARK: - Today

/// A slate with room for two things and one to hand off, and beside it a slot for
/// what can stay undone. There is no third thing.
private struct Today: View {
    let model: AppModel
    let findText: @MainActor () -> Void

    private var card: TriageCard { model.state.personal.triage }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            slate
            if !model.isKeeping { Words(UIText.notKept, .strong) }
            LeaveSlot(text: card.leaveUndone) { model.send(.editLeaveUndone($0)) }
            afterToday
        }
    }

    private var slate: some View {
        Board(role: .block, radius: Radius.panel, padding: EdgeInsets(Space.snug)) {
            VStack(alignment: .leading, spacing: 10) {
                Words(AppCopy.triageTitle, .section, isHeading: true)
                    .inset(EdgeInsets(top: 6, leading: 6, bottom: 2, trailing: 6))
                Bay(
                    item: card.first,
                    number: 1,
                    label: UIText.urgentFirst,
                    edit: { model.send(.editUrgent(slot: 0, text: $0)) },
                    toggle: { model.send(.toggleUrgent(slot: 0)) }
                )
                Bay(
                    item: card.second,
                    number: 2,
                    label: UIText.urgentSecond,
                    edit: { model.send(.editUrgent(slot: 1, text: $0)) },
                    toggle: { model.send(.toggleUrgent(slot: 1)) }
                )
                Words(UIText.delegateLabel, .label, .accent)
                    .inset(EdgeInsets(top: 6, leading: 6, bottom: 0, trailing: 6))
                Bay(
                    item: card.delegate,
                    label: UIText.delegateHint,
                    edit: { model.send(.editDelegate($0)) },
                    toggle: { model.send(.toggleDelegate) }
                )
                KeyRow(main: ActionKey(title: UIText.findText, glyph: .texts, action: .tap(findText)))
            }
        }
    }

    /// A clean slate for tomorrow, and yesterday's if that was a mistake.
    @ViewBuilder private var afterToday: some View {
        if model.state.clearedTriage != nil {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(UIText.cardCleared, .strong)
                KeyRow(main: ActionKey(title: UIText.undo, glyph: .restart, action: .tap { model.send(.undoReset) }))
            }
        } else if !card.isBlank {
            KeyRow(
                main: ActionKey(
                    title: UIText.resetTomorrow,
                    action: .tap {
                        model.send(.resetForTomorrow)
                        AccessibilityNotification.Announcement(UIText.cardCleared).post()
                    }
                )
            )
        }
    }
}

/// One line of the slate. Done, the whole bay lights up and the line is crossed
/// out.
private struct Bay: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let item: TriageItem
    var number: Int?
    let label: String
    let edit: (String) -> Void
    let toggle: @MainActor () -> Void

    private let padding: CGFloat = 8
    private let box: CGFloat = 60

    var body: some View {
        let sign = ground.zone.sign
        let layout = look.stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(spacing: Space.snug))
        layout {
            key
            LineField(label: label, hint: label, isStruck: item.done, value: item.text, onChange: edit)
                .transformEnvironment(\.ground) {
                    $0.room -= 2 * padding + (look.stacks ? 0 : box + Space.snug)
                    if item.done { $0.print = sign.text }
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(padding)
        .background(
            Color(rgb: item.done ? sign.fill : ground.zone.block.thick),
            in: .rect(cornerRadius: Radius.key, style: .continuous)
        )
        .animation(look.answer, value: item.done)
    }

    /// The key at the start, with its number until it is done. An empty line has
    /// nothing to check off, so VoiceOver skips it.
    private var key: some View {
        let sign = ground.zone.sign
        return Button(action: toggle) {
            Group {
                if item.done {
                    GlyphIcon(.check, size: 34)
                } else if let number {
                    FittedLine(text: "\(number)", size: 32).room(34)
                } else {
                    Color.clear
                }
            }
            .frame(width: 34, height: 34)
        }
        .buttonStyle(
            KeyStyle(
                paint: ground.zone.quiet,
                isOn: item.done,
                // On a lit bay the key is as dark as the letters.
                sign: KeyPaint(fill: sign.text, text: sign.fill, lit: sign.text, thick: sign.text),
                padding: EdgeInsets(0),
                minWidth: box,
                minHeight: 56
            )
        )
        .spokenAsSwitch(item.text, isOn: item.done, toggle: toggle)
        .disabled(item.isBlank)
        .hiddenFromVoiceOver(item.isBlank)
    }
}

/// What needs to be done today can wait here without being forgotten. The slot
/// is striped like a floor where nobody may park.
private struct LeaveSlot: View {
    @Environment(\.look) private var look
    let text: String
    let edit: (String) -> Void

    var body: some View {
        Board(radius: Radius.key, padding: EdgeInsets(horizontal: 16, vertical: 14), isHatched: true) {
            VStack(alignment: .leading, spacing: 0) {
                // The field says it to VoiceOver.
                Words(AppCopy.triageDropLabel, .label, .accent).accessibilityHidden(true)
                LineField(label: AppCopy.triageDropLabel, hint: UIText.leaveHint, value: text, onChange: edit)
            }
        }
        .inset(EdgeInsets(horizontal: look.stacks ? 0 : 8, vertical: 0))
        .leaning(-2.2)
    }
}

// MARK: - Texts

private struct Texts: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @State private var copiedID: String?
    @State private var editingScript: ShieldScript?
    let model: AppModel
    @Binding var selectedCategory: ScriptCategory?
    let titleIsFocused: AccessibilityFocusState<Bool>.Binding

    private var values: [ScriptToken: String] { model.state.personal.fillValues }

    private var visibleCategories: [ScriptCategory] {
        if let selectedCategory { [selectedCategory] } else { ScriptCategory.allCases }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(UIText.textsTitle, .section, isHeading: true).accessibilityFocused(titleIsFocused)
                CategoryFilter(selection: $selectedCategory)
                SavedDefaultsStrip(values: values, note: model.smallPrint(of: .shield).words)
            }
            ForEach(visibleCategories, id: \.self) { category in
                let scripts = model.edition.shieldScripts.filter { $0.category == category }
                if !scripts.isEmpty {
                    PageSection(title: category.label) { cards(scripts) }
                }
            }
        }
        // The confirmation belongs to the words that were copied.
        .onChange(of: values) { copiedID = nil }
        .sheet(item: $editingScript) { script in
            FillBlanksSheet(script: script, model: model, copiedID: $copiedID)
                .frame(width: TestSwitches.window?.width)
        }
    }

    private func cards(_ scripts: [ShieldScript]) -> some View {
        let columns = LayoutRules.columns(
            width: ground.room, scaleMilli: look.scaleMilli, cell: LayoutLimits.cardCell, limits: 1...3
        )
        return VStack(alignment: .leading, spacing: 0) {
            CardGrid(items: scripts, columns: columns, gap: Space.base) { script in
                MessageCard(
                    script: script,
                    filled: FilledScript(body: script.body, values: values),
                    copiedID: $copiedID,
                    editBlanks: { editingScript = script }
                )
            }
        }
    }
}

/// Tactile filter keys for All and the four script categories.
private struct CategoryFilter: View {
    private struct Choice: Identifiable {
        let category: ScriptCategory
        var id: ScriptCategory { category }
    }

    @Environment(\.look) private var look
    @Binding var selection: ScriptCategory?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            ActionKey(
                title: UIText.allCategories,
                isOn: selection == nil,
                isWide: true,
                action: .tap { selection = nil }
            )
            CardGrid(
                items: ScriptCategory.allCases.map(Choice.init),
                columns: look.stacks ? 1 : 2,
                gap: Space.tight
            ) { choice in
                ActionKey(
                    title: choice.category.label,
                    isOn: selection == choice.category,
                    isWide: true,
                    isTall: true,
                    action: .tap { selection = choice.category }
                )
            }
        }
    }
}

/// Compact summary of saved blank values above the script cards.
private struct SavedDefaultsStrip: View {
    let values: [ScriptToken: String]
    let note: String

    var body: some View {
        let pairs: [String] = ScriptToken.allCases.compactMap { token in
            let cleaned = ScriptFill.clean(values[token] ?? "")
            guard !cleaned.isEmpty else { return nil }
            return "\(token.label) \(cleaned)"
        }
        let line = pairs.isEmpty
            ? note
            : "\(UIText.savedBlanks.filling(pairs.joined(separator: " · "))) · \(note)"
        Words(line, .note, .soft)
    }
}

/// Card-scoped drawer showing only the blanks used by one text, a live preview,
/// and Copy text / Share keys.
private struct FillBlanksSheet: View {
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    let script: ShieldScript
    let model: AppModel
    @Binding var copiedID: String?

    private var values: [ScriptToken: String] { model.state.personal.fillValues }
    private var filled: FilledScript { FilledScript(body: script.body, values: values) }
    private var isCopied: Bool { copiedID == script.id }

    var body: some View {
        let zone = look.colors.house
        GeometryReader { proxy in
            VStack(spacing: 0) {
                bar(width: proxy.size.width)
                ZonePage(zone: zone, name: "sheet") { _ in
                    VStack(alignment: .leading, spacing: Space.base) {
                        VStack(alignment: .leading, spacing: Space.hair) {
                            Words(UIText.fillBlanks, .section, isHeading: true)
                            Words(script.title, .note, .soft)
                        }
                        Patch(
                            corners: RectangleCornerRadii(
                                topLeading: 18, bottomLeading: 5, bottomTrailing: 18, topTrailing: 18
                            ),
                            padding: EdgeInsets(horizontal: 14, vertical: 13)
                        ) {
                            MessageText(filled: filled)
                        }
                        ForEach(filled.tokens, id: \.self) { token in
                            VStack(alignment: .leading, spacing: Space.hair) {
                                LineField(
                                    label: token.label,
                                    maxScalars: WireLimits.maxFillScalars,
                                    value: values[token] ?? ""
                                ) { model.send(.setFillValue(token, $0)) }
                                Words(UIText.maxFillNote.filling(WireLimits.maxFillScalars), .note, .soft)
                            }
                        }
                        if isCopied { Words(AppCopy.scriptCopied, .strong, .accent) }
                        KeyRow(
                            main: ActionKey(
                                title: isCopied ? UIText.copied : UIText.copyText,
                                label: "\(UIText.copyText), \(script.title)",
                                glyph: isCopied ? .check : nil,
                                isMain: true,
                                isOn: isCopied ? true : nil,
                                action: .tap(copy)
                            ),
                            other: ActionKey(
                                title: UIText.shareText,
                                label: "\(UIText.shareText), \(script.title)",
                                action: .share(filled.text)
                            )
                        )
                    }
                }
            }
        }
        .background { Wall(zone: zone) }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func bar(width: CGFloat) -> some View {
        let margin = LayoutRules.margin(width: width, scaleMilli: look.scaleMilli)
        return TopRow {
        } keys: {
            ThumbRow(spacing: LayoutLimits.dockGap) {
                HelpPill {
                    dismiss()
                    model.sheet = .crisis
                }
            } thumb: {
                TrayKey(glyph: .close, label: UIText.close, showsLabel: true) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(EdgeInsets(top: Space.snug, leading: margin, bottom: Space.tight, trailing: margin))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bar")
    }

    private func copy() {
        MessageCard.copy(script: script, text: filled.text, copiedID: $copiedID)
    }
}

private extension ScriptToken {
    var label: String {
        switch self {
        case .name: UIText.theirName
        case .helper: UIText.updateHelper
        case .partner: UIText.partnerName
        case .day: UIText.whichDay
        }
    }
}

/// A text that is ready to send, in the bubble it will arrive in.
private struct MessageCard: View {
    let script: ShieldScript
    let filled: FilledScript
    @Binding var copiedID: String?
    let editBlanks: @MainActor () -> Void

    private var isCopied: Bool { copiedID == script.id }

    var body: some View {
        Board(padding: EdgeInsets(14)) {
            VStack(alignment: .leading, spacing: Space.tight) {
                Words(script.title, .card, isHeading: true)
                Words(script.promptHint, .note, .soft)
                Patch(
                    corners: RectangleCornerRadii(
                        topLeading: 18, bottomLeading: 5, bottomTrailing: 18, topTrailing: 18
                    ),
                    padding: EdgeInsets(horizontal: 14, vertical: 13)
                ) {
                    MessageText(filled: filled)
                }
                .padding(.top, 2)
                if !filled.missing.isEmpty {
                    Words(
                        UIText.stillBlank.filling(filled.missing.map(\.placeholder).formatted(.list(type: .and))),
                        .note,
                        .soft
                    )
                    .contentShape(.rect)
                    .onTapGesture(perform: editBlanks)
                }
                // In a row of cards, the keys of all of them are in one line.
                Spacer(minLength: Space.hair)
                if isCopied { Words(AppCopy.scriptCopied, .strong, .accent).padding(.bottom, Space.hair) }
                if !filled.tokens.isEmpty {
                    KeyRow(
                        main: ActionKey(
                            title: UIText.fillBlanks,
                            label: "\(UIText.fillBlanks), \(script.title)",
                            action: .tap(editBlanks)
                        )
                    )
                }
                keys
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("script.\(script.id)")
    }

    private var keys: some View {
        KeyRow(
            main: ActionKey(
                title: isCopied ? UIText.copied : UIText.copyText,
                label: "\(UIText.copyText), \(script.title)",
                glyph: isCopied ? .check : nil,
                isMain: true,
                isOn: isCopied ? true : nil,
                action: .tap { Self.copy(script: script, text: filled.text, copiedID: $copiedID) }
            ),
            other: ActionKey(
                title: UIText.shareText,
                label: "\(UIText.shareText), \(script.title)",
                action: .share(filled.text)
            )
        )
    }

    /// Keeps the text off the shared clipboard of the reader's other devices.
    static func copy(script: ShieldScript, text: String, copiedID: Binding<String?>) {
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: text]],
            options: [.localOnly: true]
        )
        copiedID.wrappedValue = script.id
        AccessibilityNotification.Announcement(AppCopy.scriptCopied).post()
    }
}

/// A message with its blanks. An empty one is a dark chip nobody can overlook. A
/// filled one is underlined, so a wrong name is easy to spot.
private struct MessageText: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let filled: FilledScript

    var body: some View {
        let normal = look.setting(of: filled.text, in: .body, room: ground.room)
        // Names are bold, and bold letters are wider. If one of them needs
        // smaller letters to stay in one piece, the whole message gets them.
        let bold = look.setting(of: filled.text, in: .strong, room: ground.room)
        let size = min(normal.size, bold.size)
        let name = Font(bold.resized(to: size).font as CTFont)
        filled.pieces
            .reduce(Text(verbatim: "")) { text, piece in
                if piece.token == nil { return text + Text(verbatim: piece.text) }
                if !piece.filled { return text + chip(piece.text) }
                return text + Text(verbatim: piece.text).font(name).underline(true, color: ground.color(.accent))
            }
            .lettered(normal.resized(to: size))
            .foregroundStyle(ground.color(.text))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(filled.text)
    }

    /// A line of text can carry a picture, but no plate behind some of its
    /// letters. So an empty blank is drawn first.
    private func chip(_ word: String) -> Text {
        let sides: CGFloat = 7
        let block = ground.zone.block
        let font = look.setting(of: word, in: .status, room: ground.room - 2 * sides).font
        let letters = NSAttributedString(
            string: word,
            attributes: [.font: font, .foregroundColor: UIColor(Color(rgb: block.accent))]
        )
        let plate = CGRect(
            x: 0, y: 0, width: letters.size().width.rounded(.up) + 2 * sides, height: font.lineHeight.rounded(.up) + 2
        )
        let picture = UIGraphicsImageRenderer(size: plate.size).image { _ in
            UIColor(Color(rgb: block.fill)).setFill()
            UIBezierPath(roundedRect: plate, cornerRadius: Radius.plate).fill()
            letters.draw(at: CGPoint(x: sides, y: 1))
        }
        return Text(Image(uiImage: picture)).baselineOffset(font.descender - 1)
    }
}

// MARK: - Still us

/// A new question every day on top of a pile, and another one whenever today's is
/// no good.
private struct StillUs: View {
    @Environment(\.look) private var look
    @State private var skipped = 0
    let prompts: [StillUsPrompt]

    var body: some View {
        let prompt = prompt
        let inset: CGFloat = look.stacks ? 0 : 8
        PageSection(title: UIText.stillUsTitle) {
            Words(UIText.stillUsLead)
            ZStack { card(prompt) }
                .background { if !look.stacks { restOfThePile } }
                .inset(EdgeInsets(inset))
            KeyRow(main: ActionKey(title: UIText.anotherPrompt, glyph: .restart, isMain: true, action: .tap(skip)))
        }
    }

    private var prompt: StillUsPrompt {
        let day = Calendar.current.ordinality(of: .day, in: .year, for: .now) ?? 0
        return prompts[(day + skipped) % prompts.count]
    }

    private func skip() {
        withAnimation(look.settle) { skipped += 1 }
        AccessibilityNotification.Announcement(prompt.title).post()
    }

    /// The top card slides off toward the thumb.
    private func card(_ prompt: StillUsPrompt) -> some View {
        Board(radius: 18, padding: EdgeInsets(18)) {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(prompt.title, .section, isHeading: true)
                Words(prompt.body, .lead)
                Words(UIText.minutes.filling(prompt.minutes), .status, .accent)
            }
        }
        .leaning(1.1)
        .id(prompt.id)
        .transition(
            .asymmetric(
                insertion: .identity,
                removal: .offset(x: look.isRightHanded ? 90 : -90).combined(with: .opacity)
            )
        )
    }

    /// It leans the other way.
    private var restOfThePile: some View {
        ForEach([3.4, -2.6], id: \.self) { degrees in
            Board { Color.clear }.leaning(degrees)
        }
        .accessibilityHidden(true)
    }
}
