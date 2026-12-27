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
                ) { recovery in
                    if recovery == .openComfort { model.sheet = .comfort }
                }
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
    @State private var scriptCategory: ScriptCategory?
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
                    scriptCategory = .concreteErrandDelegation
                    find(.texts)
                }
                .frame(width: slate).room(slate)
                StillUs(prompts: model.edition.stillUsPrompts).frame(width: pile).room(pile)
            }
            Texts(model: model, category: $scriptCategory, titleIsFocused: $textsAreFocused).id(Place.texts)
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
                    scriptCategory = .concreteErrandDelegation
                    part = .texts
                    find(.parts)
                }
            case .texts: Texts(model: model, category: $scriptCategory, titleIsFocused: $textsAreFocused)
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

    private var card: TriageCard { model.triage }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            slate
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
                    glyph: .texts,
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
        if model.clearedTriage != nil {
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
    var glyph: Glyph?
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

    /// The key at the start, with its number or glyph until it is done. An empty
    /// line has nothing to check off, so VoiceOver skips it.
    private var key: some View {
        let sign = ground.zone.sign
        return Button(action: toggle) {
            Group {
                if item.done {
                    GlyphIcon(.check, size: 34)
                } else if let number {
                    FittedLine(text: "\(number)", size: 32).room(34)
                } else if let glyph {
                    GlyphIcon(glyph, size: 28)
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
    let model: AppModel
    @Binding var category: ScriptCategory?
    let titleIsFocused: AccessibilityFocusState<Bool>.Binding

    private var values: [ScriptToken: String] { model.fillValues }
    private var delegatedItem: String {
        model.triage.delegate.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var shownCategories: [ScriptCategory] { category.map { [$0] } ?? ScriptCategory.allCases }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(UIText.textsTitle, .section, isHeading: true).accessibilityFocused(titleIsFocused)
                Board {
                    Blanks(
                        values: values,
                        note: model.smallPrint(of: .shield).words,
                        fill: { model.send(.setFillValue($0, $1)) },
                        clear: {
                            copiedID = nil
                            model.send(.clearFillValues)
                        }
                    )
                }
                ChoiceBar(
                    name: UIText.category,
                    choices: [nil] + ScriptCategory.allCases.map(Optional.some),
                    selection: category,
                    title: { $0?.label ?? UIText.allCategories },
                    select: { category = $0 }
                )
                .padding(.top, Space.hair)
                if category == .concreteErrandDelegation, !delegatedItem.isEmpty {
                    Patch(
                        role: .slab,
                        corners: RectangleCornerRadii(Radius.key),
                        padding: EdgeInsets(horizontal: 14, vertical: 10)
                    ) {
                        Words(UIText.fromToday.filling(delegatedItem), .note, .soft)
                    }
                }
            }
            ForEach(shownCategories, id: \.self) { kind in
                let scripts = model.edition.shieldScripts.filter { $0.category == kind }
                if !scripts.isEmpty {
                    PageSection(title: kind.label) { cards(scripts) }
                }
            }
        }
        // The confirmation belongs to the words that were copied.
        .onChange(of: values) { copiedID = nil }
    }

    private func cards(_ scripts: [ShieldScript]) -> some View {
        let columns = LayoutRules.columns(
            width: ground.room, scaleMilli: look.scaleMilli, cell: LayoutLimits.cardCell, limits: 1...3
        )
        return VStack(alignment: .leading, spacing: 0) {
            CardGrid(items: scripts, columns: columns, gap: Space.base) { script in
                MessageCard(
                    model: model,
                    script: script,
                    filled: FilledScript(body: script.body, values: values),
                    copiedID: $copiedID
                )
            }
        }
    }
}

/// The three things that go into the texts.
private struct Blanks: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let values: [ScriptToken: String]
    let note: String
    let fill: (ScriptToken, String) -> Void
    let clear: @MainActor () -> Void

    private var hasValues: Bool { values.values.contains { !$0.isEmpty } }

    var body: some View {
        let isRow = ground.room >= 600 && !look.stacks
        let gap = Space.base
        let layout = isRow
            ? AnyLayout(HStackLayout(alignment: .top, spacing: gap))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: gap))
        VStack(alignment: .leading, spacing: gap) {
            header
            layout {
                ForEach(ScriptToken.allCases, id: \.self) { token in
                    LineField(label: label(token), value: values[token] ?? "") { fill(token, $0) }
                }
            }
            .room(isRow ? (ground.room - 2 * gap) / 3 : ground.room)
            Words(note, .note, .soft)
        }
    }

    @ViewBuilder private var header: some View {
        let title = Words(UIText.blanksTitle, .card, isHeading: true)
        if hasValues {
            let clearKey = ActionKey(title: UIText.clearBlanks, action: .tap(clear))
            let keyWidth = clearKey.width(look, room: ground.room)
            let titleRoom = ground.room - keyWidth - Space.tight
            if !look.stacks, titleRoom >= 80 {
                ThumbRow {
                    title
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .room(titleRoom)
                } thumb: {
                    clearKey.fixedSize(horizontal: true, vertical: false)
                }
            } else {
                VStack(alignment: .leading, spacing: Space.tight) {
                    title
                    clearKey.wide()
                }
            }
        } else {
            title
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

/// A text that is ready to send, in the bubble it will arrive in.
struct MessageCard: View {
    private enum PendingAction: Equatable {
        case copy, share
    }

    @Environment(\.look) private var look
    @FocusState private var isEditorFocused: Bool
    @State private var pendingWarning: PendingAction?

    let model: AppModel
    let script: ShieldScript
    let filled: FilledScript
    @Binding var copiedID: String?

    private var isEditing: Bool { model.isEditingScript(script.id) }
    private var savedDraft: String? { model.scriptDraft(for: script.id) }
    private var hasCustomDraft: Bool { savedDraft != nil }
    private var isCopied: Bool { copiedID == script.id }
    private var outgoingText: String { savedDraft ?? filled.text }
    private var isEmptyDraft: Bool { ScriptFill.isBlank(outgoingText) }
    private var draftBinding: Binding<String> {
        Binding(
            get: { model.scriptDraft(for: script.id) ?? filled.text },
            set: { model.updateScriptDraft($0, for: script.id) }
        )
    }
    private var bubbleCorners: RectangleCornerRadii {
        RectangleCornerRadii(topLeading: 18, bottomLeading: 5, bottomTrailing: 18, topTrailing: 18)
    }

    static func remainingTokens(
        filled: FilledScript,
        isEditing: Bool,
        draft: String
    ) -> [ScriptToken] {
        if isEditing {
            return ScriptFill.remainingTokens(in: draft)
        }
        if filled.pieces.contains(where: { $0.filled && $0.text.contains("[") }) {
            return ScriptFill.remainingTokens(in: filled.text)
        }
        return filled.missing
    }

    private func warningText(for remaining: [ScriptToken]) -> String? {
        guard !isEmptyDraft, !remaining.isEmpty else { return nil }
        let list = remaining.map(\.placeholder).formatted(.list(type: .and))
        return (isEditing ? UIText.stillBlankEditing : UIText.stillBlank).filling(list)
    }

    var body: some View {
        let remaining = Self.remainingTokens(
            filled: filled,
            isEditing: isEditing || hasCustomDraft,
            draft: outgoingText
        )
        let warning = warningText(for: remaining)
        Board(padding: EdgeInsets(14)) {
            WithGround { slab in
                VStack(alignment: .leading, spacing: Space.tight) {
                    Words(script.title, .card, isHeading: true)
                    Words(script.promptHint, .note, .soft)
                    Patch(
                        corners: bubbleCorners,
                        padding: EdgeInsets(horizontal: 14, vertical: 13)
                    ) {
                        if isEditing {
                            WithGround { well in
                                TextEditor(text: draftBinding)
                                    .focused($isEditorFocused)
                                    .scrollContentBackground(.hidden)
                                    .lettered(
                                        look.setting(
                                            of: outgoingText.isEmpty ? filled.text : outgoingText,
                                            in: .body,
                                            room: well.room
                                        )
                                    )
                                    .foregroundStyle(well.color(.text))
                                    .tint(well.color(.accent))
                                    .frame(minHeight: look.grown(120, upTo: 220))
                                    .accessibilityLabel(script.title)
                                    .toolbar {
                                        ToolbarItemGroup(placement: .keyboard) {
                                            if isEditorFocused {
                                                Spacer()
                                                Button(UIText.done) {
                                                    isEditorFocused = false
                                                }
                                                .fontWeight(.semibold)
                                                .tint(slab.color(.accent))
                                            }
                                        }
                                    }
                            }
                        } else if let savedDraft {
                            MessageText(filled: FilledScript(body: savedDraft, values: [:]))
                        } else {
                            MessageText(filled: filled)
                        }
                    }
                    .overlay {
                        if isEditing {
                            UnevenRoundedRectangle(cornerRadii: bubbleCorners, style: .continuous)
                                .strokeBorder(slab.color(.accent), lineWidth: 2)
                                .allowsHitTesting(false)
                        }
                    }
                    .padding(.top, 2)
                    if isEmptyDraft {
                        Words(UIText.emptyDraftNote, .note, .soft)
                    } else if let warning {
                        Words(
                            warning,
                            pendingWarning != nil ? .strong : .note,
                            (pendingWarning != nil || isEditing) ? .accent : .soft
                        )
                    }
                    editControl
                    // In a row of cards, the keys of all of them are in one line.
                    Spacer(minLength: Space.hair)
                    if isCopied { Words(AppCopy.scriptCopied, .strong, .accent).padding(.bottom, Space.hair) }
                    keys(remaining: remaining, warning: warning)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("script.\(script.id)")
        .onChange(of: outgoingText) {
            pendingWarning = nil
            if isCopied { copiedID = nil }
        }
    }

    @ViewBuilder private var editControl: some View {
        let resetKey = ActionKey(
            title: UIText.resetText,
            label: "\(UIText.resetText), \(script.title)",
            glyph: .restart,
            action: .tap(resetEdit)
        )
        if isEditing {
            let doneKey = ActionKey(
                title: UIText.done,
                label: "\(UIText.done), \(script.title)",
                isMain: true,
                action: .tap(finishEditing)
            )
            KeyRow(main: doneKey, other: resetKey)
        } else if hasCustomDraft {
            let editKey = ActionKey(
                title: UIText.editText,
                label: "\(UIText.editText), \(script.title)",
                action: .tap(startEditing)
            )
            KeyRow(main: editKey, other: resetKey)
        } else {
            KeyRow(
                main: ActionKey(
                    title: UIText.editBeforeSending,
                    label: "\(UIText.editBeforeSending), \(script.title)",
                    action: .tap(startEditing)
                )
            )
        }
    }

    private func keys(remaining: [ScriptToken], warning: String?) -> some View {
        let copyAction: ActionKey.Action = remaining.isEmpty || pendingWarning == .copy
            ? .tap(copy)
            : .tap { warn(.copy, warning: warning) }
        let copyTitle = pendingWarning == .copy
            ? UIText.copyAnyway
            : (isCopied ? UIText.copied : UIText.copyText)
        let copyLabel = pendingWarning == .copy
            ? "\(UIText.copyAnyway), \(script.title)"
            : "\(UIText.copyText), \(script.title)"

        let shareAction: ActionKey.Action = remaining.isEmpty || pendingWarning == .share
            ? .share(outgoingText) { pendingWarning = nil }
            : .tap { warn(.share, warning: warning) }
        let shareTitle = pendingWarning == .share ? UIText.shareAnyway : UIText.shareText
        let shareLabel = "\(shareTitle), \(script.title)"

        let copyKey = ActionKey(
            title: copyTitle,
            label: copyLabel,
            glyph: pendingWarning == .copy ? nil : (isCopied ? .check : nil),
            isMain: true,
            isOn: pendingWarning == .copy ? nil : (isCopied ? true : nil),
            action: copyAction
        )
        let shareKey = ActionKey(
            title: shareTitle,
            label: shareLabel,
            isMain: false,
            action: shareAction
        )
        return KeyRow(main: copyKey, other: shareKey)
            .disabled(isEmptyDraft)
    }

    private func startEditing() {
        model.startEditingScript(script)
        pendingWarning = nil
    }

    private func finishEditing() {
        isEditorFocused = false
        model.finishEditingScript(script)
        pendingWarning = nil
    }

    private func resetEdit() {
        isEditorFocused = false
        model.resetScriptDraft(script.id)
        pendingWarning = nil
        if isCopied { copiedID = nil }
    }

    private func warn(_ action: PendingAction, warning: String?) {
        guard !isEmptyDraft else { return }
        pendingWarning = action
        if let warning {
            AccessibilityNotification.Announcement(warning).post()
        }
    }

    /// Keeps the text off the shared clipboard of the reader's other devices.
    private func copy() {
        guard !isEmptyDraft else { return }
        UIPasteboard.general.setItems(
            [[UTType.utf8PlainText.identifier: outgoingText]],
            options: [.localOnly: true]
        )
        pendingWarning = nil
        copiedID = script.id
        AccessibilityNotification.Announcement(AppCopy.scriptCopied).post()
    }
}

/// A pre-rendered placeholder chip bitmap and its baseline alignment offset.
struct CachedChip {
    let image: UIImage
    let baselineOffset: CGFloat
}

/// Bounded main-actor cache of rendered placeholder chip bitmaps so typing in
/// Shield blanks reuses static `[Name]`, `[Partner]`, and `[Day]` plates instead
/// of rasterizing CoreGraphics images on every keystroke.
@MainActor
final class ChipCache {
    struct Key: Hashable {
        let word: String
        let postscriptName: String
        let weight: CGFloat
        let letterWidth: CGFloat
        let size: CGFloat
        let fillRGB: UInt32
        let accentRGB: UInt32
        let displayScale: CGFloat
    }

    static let shared = ChipCache()
    static let defaultLimit = 64
    static let horizontalPadding: CGFloat = 7

    private let limit: Int
    private var entries: [Key: CachedChip] = [:]
    private var insertionOrder: [Key] = []

    private(set) var buildCount = 0

    var count: Int { entries.count }

    init(limit: Int = defaultLimit) {
        self.limit = max(limit, 1)
    }

    func chip(
        for word: String,
        look: Look,
        block: SurfacePaint,
        room: CGFloat,
        displayScale: CGFloat
    ) -> CachedChip {
        let setting = look.setting(of: word, in: .status, room: room - 2 * Self.horizontalPadding)
        let scale = max(displayScale, 1)
        let key = Key(
            word: word,
            postscriptName: setting.face.postscriptName,
            weight: setting.weight,
            letterWidth: setting.letterWidth,
            size: setting.size,
            fillRGB: block.fill,
            accentRGB: block.accent,
            displayScale: scale
        )
        if let hit = entries[key] {
            return hit
        }
        buildCount += 1
        let rendered = Self.render(
            word: word,
            setting: setting,
            fillRGB: block.fill,
            accentRGB: block.accent,
            displayScale: scale
        )
        if entries.count >= limit, let oldest = insertionOrder.first {
            insertionOrder.removeFirst()
            entries.removeValue(forKey: oldest)
        }
        entries[key] = rendered
        insertionOrder.append(key)
        return rendered
    }

    func removeAll() {
        entries.removeAll()
        insertionOrder.removeAll()
    }

    static func render(
        word: String,
        setting: Setting,
        fillRGB: UInt32,
        accentRGB: UInt32,
        displayScale: CGFloat
    ) -> CachedChip {
        let sides = horizontalPadding
        let font = setting.font
        let letters = NSAttributedString(
            string: word,
            attributes: [.font: font, .foregroundColor: UIColor(Color(rgb: accentRGB))]
        )
        let plate = CGRect(
            x: 0,
            y: 0,
            width: letters.size().width.rounded(.up) + 2 * sides,
            height: font.lineHeight.rounded(.up) + 2
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(displayScale, 1)
        let picture = UIGraphicsImageRenderer(size: plate.size, format: format).image { _ in
            UIColor(Color(rgb: fillRGB)).setFill()
            UIBezierPath(roundedRect: plate, cornerRadius: Radius.plate).fill()
            letters.draw(at: CGPoint(x: sides, y: 1))
        }
        return CachedChip(image: picture, baselineOffset: font.descender - 1)
    }
}

/// A message with its blanks. An empty one is a dark chip nobody can overlook. A
/// filled one is underlined, so a wrong name is easy to spot.
private struct MessageText: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @Environment(\.displayScale) private var displayScale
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
                let part: Text
                if piece.token == nil {
                    part = Text(verbatim: piece.text)
                } else if !piece.filled {
                    part = chip(piece.text)
                } else {
                    part = Text(verbatim: piece.text).font(name).underline(true, color: ground.color(.accent))
                }
                return Text("\(text)\(part)")
            }
            .lettered(normal.resized(to: size))
            .foregroundStyle(ground.color(.text))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(filled.text)
    }

    /// A line of text can carry a picture, but no plate behind some of its
    /// letters. So an empty blank is drawn first.
    private func chip(_ word: String) -> Text {
        let cached = ChipCache.shared.chip(
            for: word,
            look: look,
            block: ground.zone.block,
            room: ground.room,
            displayScale: displayScale
        )
        return Text(Image(uiImage: cached.image)).baselineOffset(cached.baselineOffset)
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
            KeyRow(
                main: ActionKey(title: UIText.anotherPrompt, glyph: .restart, isMain: true, action: .tap(skip)),
                other: ActionKey(title: UIText.shareText, glyph: .share, action: .share(prompt.shareText))
            )
            if skipped > 0 {
                KeyRow(main: ActionKey(title: UIText.previousPrompt, glyph: .back, action: .tap(previous)))
            }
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

    private func previous() {
        guard skipped > 0 else { return }
        withAnimation(look.settle) { skipped -= 1 }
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

extension StillUsPrompt {
    /// Plain text handed to the system share sheet.
    var shareText: String {
        "\(title)\n\(body)"
    }
}
