import SwiftUI

/// Tab 1: this week's cards, which end, and the field guide, which stays.
struct LifelinesView: View {
    @Environment(\.look) private var look
    let model: AppModel
    let smallPrint: SmallPrint?

    var body: some View {
        ZonePage(zone: look.colors.lifelines, onRefresh: { [model] in await Self.refreshGuide(model) }) { height in
            PageOpening(
                title: AppCopy.tabLifelines,
                lead: UIText.lifelinesLead,
                smallPrint: smallPrint,
                height: height,
                isBusy: model.isRefreshing
            ) { recovery in
                switch recovery {
                case .retryGuide: Task { await Self.refreshGuide(model) }
                case .openComfort: model.sheet = .comfort
                }
            }
            if model.retiredNotice > 0 {
                RetiredNotice(model: model).padding(.top, Space.loose)
            }
            if !model.edition.weeklyDrop.isEmpty {
                WeeklyDeck(model: model).padding(.top, Space.section)
            }
            FieldGuide(model: model).padding(.top, Space.section)
        }
        .onChange(of: model.tab) { previous, next in
            if previous == .lifelines && next != .lifelines {
                model.send(.dismissRemovedLifeline)
            }
        }
    }

    @MainActor
    private static func refreshGuide(_ model: AppModel) async {
        guard !model.isRefreshing else { return }
        await model.refresh()
        AccessibilityNotification.Announcement(model.smallPrint(of: .lifelines).words).post()
    }
}

/// Says that something the reader saved is gone.
private struct RetiredNotice: View {
    let model: AppModel

    var body: some View {
        let count = model.retiredNotice
        Board {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(count == 1 ? UIText.retiredOne : UIText.retiredMany.filling(count), .strong)
                KeyRow(main: ActionKey(title: UIText.gotIt, action: .tap { model.send(.dismissRetiredNotice) }))
            }
        }
    }
}

// MARK: - The weekly deck

/// At most four cards a week. Each has an index tab, a finished one gets a check
/// mark, and after the last one there is nothing left to scroll.
private struct WeeklyDeck: View {
    @Environment(\.look) private var look
    @AccessibilityFocusState private var headlineIsFocused: Bool
    /// The card the reader turned to.
    @State private var pick: String?
    @State private var showsRead = false
    let model: AppModel

    private var cards: [WeeklyDropItem] { model.edition.weeklyDrop }

    private var open: Int {
        cards.firstIndex { $0.id == pick } ?? cards.firstIndex { !isRead($0) } ?? 0
    }

    var body: some View {
        PageSection(title: UIText.weeklyDrop) {
            if model.isCaughtUp, !showsRead { theEnd } else { deck }
            Reading { Words(AppCopy.verificationFooter, .note, .soft) }
        }
    }

    private var theEnd: some View {
        Board {
            VStack(alignment: .leading, spacing: Space.base) {
                Reading { Words(AppCopy.weeklyDropEnd, .card) }
                KeyRow(main: ActionKey(title: UIText.showDropAgain, action: .tap { showsRead = true }))
            }
        }
        .leaning(-1.4)
    }

    private var deck: some View {
        let open = open
        let card = cards[open]
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.tight) {
                ForEach(cards.indices, id: \.self) { index in
                    IndexTab(
                        number: index + 1,
                        count: cards.count,
                        isOpen: index == open,
                        isDone: isRead(cards[index])
                    ) { pick = cards[index].id }
                }
            }
            .padding(.leading, Radius.slab)
            // The open tab is drawn over the edge of the card it belongs to.
            .zIndex(1)
            DropCard(card: card, isRead: isRead(card), headlineIsFocused: $headlineIsFocused) {
                finish(open)
            }
        }
    }

    private func isRead(_ card: WeeklyDropItem) -> Bool {
        model.readDrops.contains(card.id)
    }

    /// Turns to the next unread card, which may lie before this one.
    private func finish(_ index: Int) {
        withAnimation(look.settle) {
            model.send(.toggleDropRead(cards[index].id))
            pick = (cards[index...] + cards[..<index]).first { !isRead($0) }?.id
        }
        headlineIsFocused = true
    }
}

/// The tab of a card, with its number.
private struct IndexTab: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let number: Int
    let count: Int
    let isOpen: Bool
    let isDone: Bool
    let action: @MainActor () -> Void

    var body: some View {
        let paint = isOpen ? ground.zone.block : ground.zone.well
        let size = look.grown(22, upTo: 34)
        Button(action: action) {
            Group {
                if isDone {
                    GlyphIcon(.check, size: size + 4)
                } else {
                    FittedLine(text: "\(number)", size: size).room(size)
                }
            }
            .frame(width: 58, height: ControlSize.utility)
            .background(
                Color(rgb: paint.fill),
                in: UnevenRoundedRectangle(topLeadingRadius: 13, topTrailingRadius: 13, style: .continuous)
            )
            .printed(isOpen ? paint.accent : paint.text)
            // Lower than the lit edge of the card, so the open tab and its card
            // are one piece.
            .offset(y: isOpen ? 1.5 : 0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UIText.cardOf.filling(number, count))
        .accessibilityValue(isDone ? UIText.cardDone : "")
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

private struct DropCard: View {
    @Environment(\.look) private var look

    let card: WeeklyDropItem
    let isRead: Bool
    let headlineIsFocused: AccessibilityFocusState<Bool>.Binding
    let finish: @MainActor () -> Void

    var body: some View {
        Board(role: .block) {
            WithGround { ground in
                if ground.room >= 640, !look.stacks {
                    let half = (ground.room - Space.section) / 2
                    HStack(alignment: .top, spacing: Space.section) {
                        VStack(alignment: .leading, spacing: Space.base) {
                            news
                            keys
                        }
                        .frame(width: half, alignment: .leading)
                        VStack(alignment: .leading, spacing: Space.base) { details }
                            .frame(width: half, alignment: .leading)
                    }
                    .room(half)
                } else {
                    VStack(alignment: .leading, spacing: Space.base) {
                        news
                        details
                        keys
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drop.\(card.id)")
    }

    @ViewBuilder private var news: some View {
        Words("\(card.kind.label)\n\(card.badge)", .stamp, .soft)
        Words(card.headline, .card, isHeading: true).accessibilityFocused(headlineIsFocused)
        Words(card.whyThisHelpsAt40)
    }

    @ViewBuilder private var details: some View {
        ForEach(card.keyTakeaways, id: \.label) { LabeledText(label: $0.label, text: $0.text, ink: .accent) }
        LabeledText(label: UIText.skepticNote, text: card.skepticNote, ink: .accent)
        Words("\(card.primarySource.publisher), \(longDay(card.primarySource.publishedOn))", .stamp, .soft)
    }

    private var keys: some View {
        let source = ActionKey(
            title: UIText.readSource,
            label: "\(UIText.readSource), \(card.headline)",
            action: .open(card.primarySource.url)
        )
        let done = ActionKey(title: UIText.markRead, glyph: .check, isMain: true, action: .tap(finish))
        return isRead ? KeyRow(main: source) : KeyRow(main: done, other: source)
    }
}

// MARK: - The field guide

private struct FieldGuide: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let model: AppModel

    var body: some View {
        let saved = ActionKey(
            title: UIText.openSaved.filling(model.savedLifelineItems.count),
            glyph: .bookmark,
            action: .tap { model.sheet = .saved }
        )
        let title = Words(UIText.fieldGuide, .section, isHeading: true)
        let includesKids = model.includeKids
        let programs = model.visibleLifelines
        VStack(alignment: .leading, spacing: Space.base) {
            if look.stacks {
                title
                saved.wide()
            } else {
                ThumbRow {
                    title
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .room(ground.room - saved.width(look, room: ground.room) - Space.tight)
                } thumb: {
                    saved.fixedSize(horizontal: true, vertical: false)
                }
            }
            FieldGuideSearchBar(
                query: model.searchQuery,
                onChange: { model.send(.setSearchQuery($0)) },
                onClear: { model.send(.setSearchQuery("")) }
            )
            applyTimeFilter
            ChoiceBar(
                name: UIText.category,
                choices: [nil] + model.categories.map(Optional.some),
                selection: model.category,
                title: { category in
                    let label = category?.label ?? UIText.allCategories
                    let count = model.lifelineCount(for: category)
                    return UIText.categoryCount.filling(label, count)
                },
                select: { model.send(.selectCategory($0)) }
            )
            Board {
                VStack(alignment: .leading, spacing: Space.snug) {
                    Fold(title: UIText.statusLegend) {
                        StatusLegend()
                    }
                    LatchRow(label: AppCopy.kidsToggleLabel, isOn: includesKids) {
                        model.send(.setIncludeKids(!includesKids))
                    }
                    if model.openLifelineCount > 0 {
                        let openOnly = model.openOnly
                        LatchRow(
                            label: UIText.openOnlyCount.filling(model.openLifelineCount),
                            isOn: openOnly
                        ) {
                            model.send(.setOpenOnly(!openOnly))
                        }
                    } else {
                        Words(UIText.noConfirmedOpen, .note, .soft)
                    }
                }
            }
            RemovedProgramBanner(model: model)
            if programs.isEmpty {
                Board {
                    VStack(alignment: .leading, spacing: Space.base) {
                        Words(UIText.noMatchingPrograms, .strong)
                        KeyRow(
                            main: ActionKey(
                                title: UIText.clearFilters,
                                isMain: true,
                                action: .tap { model.send(.clearFieldGuideFilters) }
                            )
                        )
                    }
                }
            } else {
                if model.activeFilterCount > 0 {
                    activeFilterBar(shown: programs.count)
                }
                LazyVStack(alignment: .leading, spacing: 0) {
                    CardGrid(items: programs, columns: columns, gap: Space.base) {
                        ProgramCard(model: model, program: $0)
                    }
                }
            }
        }
    }

    private var applyTimeFilter: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Words(UIText.applyTime, .label, .soft)
            ChoiceBar(
                name: UIText.applyTime,
                choices: ApplyTimeFilter.allCases,
                selection: model.maxApplyTime,
                title: \.label,
                select: { model.send(.setMaxApplyTime($0)) }
            )
        }
    }

    @ViewBuilder private func activeFilterBar(shown: Int) -> some View {
        let count = model.activeFilterCount
        let summary = count == 1
            ? UIText.activeFilterOne.filling(shown, model.scopedLifelineCount)
            : UIText.activeFilterMany.filling(shown, model.scopedLifelineCount, count)
        let clearKey = ActionKey(
            title: UIText.clearFilters,
            action: .tap { model.send(.clearFieldGuideFilters) }
        )
        let clearWidth = clearKey.width(look, room: ground.room)
        if look.stacks || clearWidth + Space.tight + 100 > ground.room {
            VStack(alignment: .leading, spacing: Space.tight) {
                Words(summary, .note)
                clearKey.wide()
            }
        } else {
            ThumbRow {
                Words(summary, .note)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .room(ground.room - clearWidth - Space.tight)
            } thumb: {
                clearKey.fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var columns: Int {
        LayoutRules.columns(
            width: ground.room, scaleMilli: look.scaleMilli, cell: LayoutLimits.cardCell, limits: 1...3
        )
    }
}

/// Inline keyword search field for the Field Guide, with a clear button when text is entered.
private struct FieldGuideSearchBar: View {
    @Environment(\.look) private var look
    let query: String
    let onChange: (String) -> Void
    let onClear: @MainActor () -> Void

    var body: some View {
        let mark = look.grown(20, upTo: 36)
        Patch(
            corners: RectangleCornerRadii(Radius.key),
            padding: EdgeInsets(horizontal: Space.snug, vertical: 0)
        ) {
            WithGround { ground in
                let trailing: CGFloat = query.isEmpty ? 0 : ControlSize.utility + Space.tight
                let leading: CGFloat = look.stacks ? 0 : mark + Space.tight
                HStack(spacing: Space.tight) {
                    if !look.stacks {
                        GlyphIcon(.search, size: mark, .soft)
                    }
                    LineField(
                        label: UIText.searchPrograms,
                        hint: UIText.searchHint,
                        value: query,
                        onChange: onChange
                    )
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .room(ground.room - leading - trailing)
                    if !query.isEmpty {
                        Button(action: onClear) {
                            GlyphIcon(.close, size: mark)
                                .frame(minWidth: ControlSize.utility, minHeight: ControlSize.utility)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(UIText.clearSearch)
                    }
                }
            }
        }
    }
}

/// Plain-language meanings for all four live status badges.
private struct StatusLegend: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            ForEach(LiveStatus.allCases, id: \.self) { status in
                VStack(alignment: .leading, spacing: Space.hair) {
                    StatusPlate(status: status)
                    Words(status.meaning, .note)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Inline notice offering one-tap Undo for the most recently unsaved program.
struct RemovedProgramBanner: View {
    @Environment(\.look) private var look
    let model: AppModel

    var body: some View {
        if let removed = model.removedLifeline,
           let program = model.edition.lifelines.first(where: { $0.id == removed.id }) {
            Board {
                VStack(alignment: .leading, spacing: Space.snug) {
                    Words(UIText.removedProgram.filling(program.name), .strong)
                    KeyRow(
                        main: ActionKey(
                            title: UIText.undo,
                            glyph: .restart,
                            action: .tap {
                                withAnimation(look.settle) {
                                    model.send(.undoUnsaveLifeline)
                                }
                            }
                        )
                    )
                }
            }
        }
    }
}

/// One program. Three things can be read from across the room: how long it takes
/// to apply, whether it is open, and the catch.
struct ProgramCard: View {
    @Environment(\.look) private var look
    let model: AppModel
    let program: Lifeline

    private static let side: CGFloat = 14

    var body: some View {
        let isSaved = model.savedLifelineIDs.contains(program.id)
        Board(padding: EdgeInsets(0)) {
            VStack(alignment: .leading, spacing: 0) {
                ProgramHead(program: program)
                Words(program.tagline).inset(EdgeInsets(horizontal: Self.side, vertical: Space.snug))
                Patch(padding: sides(top: Space.snug, bottom: Self.side)) {
                    LabeledText(label: UIText.theCatch, text: program.theCatch, ink: .accent)
                }
                // In a row of cards, the keys of all of them are in one line.
                Spacer(minLength: 0)
                Fold(title: UIText.programDetails) { details }.inset(sides(top: Space.hair, bottom: 0))
                if isSaved {
                    ProgramStatusPicker(
                        programName: program.name,
                        selection: model.lifelineProgress[program.id] ?? .toCheck
                    ) { model.send(.setLifelineProgress(program.id, $0)) }
                    .inset(sides(top: Space.snug, bottom: Space.snug))
                    ProgramNoteField(
                        programName: program.name,
                        value: model.lifelineNotes[program.id] ?? ""
                    ) { model.send(.setLifelineNote(program.id, $0)) }
                    .inset(sides(top: 0, bottom: Space.snug))
                }
                ProgramKeys(program: program, isSaved: isSaved) {
                    if isSaved {
                        withAnimation(look.settle) {
                            model.send(.toggleSavedLifeline(program.id))
                        }
                        AccessibilityNotification.Announcement(UIText.removedProgram.filling(program.name)).post()
                    } else {
                        model.send(.toggleSavedLifeline(program.id))
                    }
                }
                .inset(sides(top: Space.hair, bottom: Self.side))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("program.\(program.id)")
    }

    private func sides(top: CGFloat, bottom: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top, leading: Self.side, bottom: bottom, trailing: Self.side)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            LabeledText(label: UIText.whatItIs, text: program.whatItActuallyIs)
            LabeledText(label: UIText.whoQualifies, text: program.whoReallyQualifies)
            Words(
                "\(program.statusNote)\n\(UIText.lastChecked.filling(longDay(program.lastCheckedAt)))",
                .note,
                .soft
            )
            KeyRow(
                main: ActionKey(
                    title: UIText.reportProgram,
                    label: "\(UIText.reportProgram), \(program.name)",
                    action: .open(program.reportMailto)
                )
            )
        }
    }
}

extension Lifeline {
    /// Plain text handed to the system share sheet.
    var shareText: String {
        "\(name)\n\(tagline)\n\(url)"
    }

    /// Prefilled mail draft for reporting a closed grant or broken link.
    var reportMailto: String {
        let subject = "\(UIText.reportProgram): \(name)"
        let body = """
        Program: \(name)
        ID: \(id)
        Link: \(url)
        Current status: \(liveStatus.label) (\(liveStatus.rawValue))
        Last checked: \(lastCheckedAt)
        """
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
        )
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        return "mailto:\(SiteConfig.editorialContact)?subject=\(encodedSubject)&body=\(encodedBody)"
    }
}

/// Local application progress on a saved program. Switches to a menu at large
/// text sizes or narrow cards so touch targets stay at least 48 points wide.
private struct ProgramStatusPicker: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let programName: String
    let selection: LifelineProgress
    let select: (LifelineProgress) -> Void

    private var cell: CGFloat {
        SwitchKeys<LifelineProgress>.cellWidth(room: ground.room, count: LifelineProgress.allCases.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Words(UIText.lifelineStatus, .label, .soft)
            if look.stacks || cell < ControlSize.utility {
                ChoiceMenu(
                    name: "\(UIText.lifelineStatus), \(programName)",
                    choices: LifelineProgress.allCases,
                    selection: selection,
                    title: \.label,
                    select: select
                )
            } else {
                SwitchKeys(
                    choices: LifelineProgress.allCases,
                    selection: selection,
                    title: \.label,
                    accessibilityLabel: { "\(UIText.lifelineStatus), \($0.label), \(programName)" },
                    select: select
                )
            }
        }
    }
}

/// Private single-line application note on a saved program.
private struct ProgramNoteField: View {
    let programName: String
    let value: String
    let onChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Words(UIText.lifelineNote, .label, .soft)
            Patch(
                corners: RectangleCornerRadii(Radius.key),
                padding: EdgeInsets(horizontal: Space.snug, vertical: 0)
            ) {
                LineField(
                    label: "\(UIText.lifelineNote), \(programName)",
                    hint: UIText.lifelineNoteHint,
                    value: value,
                    onChange: onChange
                )
            }
            Words(UIText.staysHere, .note, .soft)
        }
    }
}

/// Primary visit action, plus Save/Saved and Share below it.
private struct ProgramKeys: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let program: Lifeline
    let isSaved: Bool
    let toggleSave: @MainActor () -> Void

    var body: some View {
        let saveTitle = isSaved ? UIText.saved : UIText.save
        let visitKey = ActionKey(
            title: UIText.openSite,
            label: "\(UIText.openSite), \(program.name)",
            isMain: true,
            isWide: true,
            action: .open(program.url)
        )
        let saveKey = ActionKey(
            title: saveTitle,
            label: "\(saveTitle), \(program.name)",
            glyph: isSaved ? .bookmarkFilled : .bookmark,
            isOn: isSaved,
            action: .tap(toggleSave)
        )
        let shareKey = ActionKey(
            title: UIText.shareText,
            label: "\(UIText.shareText), \(program.name)",
            glyph: .share,
            action: .share(program.shareText)
        )
        let half = (ground.room - Space.tight) / 2
        VStack(spacing: Space.tight) {
            visitKey
            if !look.stacks,
               saveKey.width(look, room: half) <= half,
               shareKey.width(look, room: half) <= half {
                ThumbRow {
                    shareKey.wide().room(half)
                } thumb: {
                    saveKey.wide().room(half)
                }
            } else {
                saveKey.wide()
                shareKey.wide()
            }
        }
    }
}

/// Minutes on a dark plate, and beside it the name and the status. VoiceOver
/// says the name first.
private struct ProgramHead: View {
    @Environment(\.look) private var look
    let program: Lifeline

    var body: some View {
        Group {
            if look.stacks {
                VStack(alignment: .leading, spacing: 0) {
                    band
                    words
                }
            } else {
                HStack(spacing: 0) {
                    plate
                    words.transformEnvironment(\.ground) { $0.room -= ControlSize.numeralPlate }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Words(program.name, .card, isHeading: true).accessibilitySortPriority(3)
            StatusPlate(status: program.liveStatus).accessibilitySortPriority(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .inset(EdgeInsets(top: 14, leading: 14, bottom: Space.snug, trailing: 14))
    }

    private var plate: some View {
        VStack(spacing: 6) {
            number(76, room: ControlSize.numeralPlate - 2 * Space.tight)
            Words(UIText.minutesUnit, .status, .accent)
        }
        .padding(.vertical, Space.snug)
        .frame(width: ControlSize.numeralPlate)
        .frame(maxHeight: .infinity)
        .modifier(Spoken(minutes: program.applyMinutes))
    }

    /// With large text the plate runs along the top of the card.
    private var band: some View {
        HStack(alignment: .bottom, spacing: Space.snug) {
            number(look.grown(52, upTo: 110), room: 150)
            Words(UIText.minutesUnit, .status, .accent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.snug)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(Spoken(minutes: program.applyMinutes))
    }

    private func number(_ size: CGFloat, room: CGFloat) -> some View {
        FittedLine(text: "\(program.applyMinutes)", size: size, ink: .accent).room(room)
    }

    /// A dark plate that VoiceOver reads as one thing.
    private struct Spoken: ViewModifier {
        @Environment(\.ground) private var ground
        let minutes: Int

        func body(content: Content) -> some View {
            content
                .background(Color(rgb: ground.zone.block.fill))
                .standing(on: .block, inset: 0)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(UIText.minutesToApply.filling(minutes))
                .accessibilityAddTraits(.isStaticText)
                .accessibilityIdentifier("painted")
                .accessibilitySortPriority(2)
        }
    }
}

/// A status in words, with its own mark, on its own color.
struct StatusPlate: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let status: LiveStatus

    var body: some View {
        let paint = look.colors.status.plate(status)
        let mark = look.grown(17, upTo: 44)
        let sides: CGFloat = 9
        let gap: CGFloat = 7
        HStack(spacing: gap) {
            GlyphIcon(Glyph(status), size: mark)
            Words(status.label, .status).room(ground.room - 2 * sides - mark - gap)
        }
        .padding(EdgeInsets(horizontal: sides, vertical: 6))
        .background(Color(rgb: paint.fill), in: .rect(cornerRadius: Radius.plate, style: .continuous))
        .printed(paint.text)
    }
}
