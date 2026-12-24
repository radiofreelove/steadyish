import SwiftUI

/// Tab 1: this week's cards and the field guide.
struct LifelinesView: View {
    @Environment(\.theme) private var theme
    let model: AppModel

    var body: some View {
        Page(title: AppCopy.tabLifelines, lead: UIText.lifelinesLead, model: model) {
            Text(model.guideLine).textStyle(.note).foregroundStyle(theme.textSecondary)
            if model.state.retiredNotice > 0 { retiredNotice }
            WeeklyDrop(model: model)
            guide
        }
    }

    private var retiredNotice: some View {
        let count = model.state.retiredNotice
        return Card {
            VStack(alignment: .leading, spacing: Space.snug) {
                Text(count == 1 ? UIText.retiredOne : UIText.retiredMany.filling(count))
                Button(UIText.gotIt) { model.send(.dismissRetiredNotice) }
                    .buttonStyle(QuietButtonStyle())
            }
            .padding(theme.cardPadding)
        }
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            SectionTitle(UIText.fieldGuide)
            ChoiceBar(
                name: UIText.category,
                choices: [nil] + model.state.categories.map(Optional.some),
                selection: model.state.category,
                title: { $0?.label ?? UIText.allCategories },
                select: { model.send(.selectCategory($0)) }
            )
            Toggle(AppCopy.kidsToggleLabel, isOn: Binding(
                get: { model.state.personal.includeKids },
                set: { model.send(.setIncludeKids($0)) }
            ))
            .toggleStyle(BoxToggleStyle())
            Button(UIText.openSaved.filling(model.state.personal.savedLifelines.count)) {
                model.sheet = .saved
            }
            .buttonStyle(QuietButtonStyle())
            LazyVStack(spacing: Space.base) {
                ForEach(model.state.lifelines(in: model.edition)) { program in
                    ProgramCard(model: model, program: program)
                }
            }
        }
    }
}

/// One program: what it is, who it turns away, and the catch.
struct ProgramCard: View {
    @Environment(\.theme) private var theme
    @State private var isUnfolded = false
    let model: AppModel
    let program: Lifeline

    private var isSaved: Bool { model.state.personal.savedLifelines.contains(program.id) }

    var body: some View {
        Card {
            TitleBlock {
                StatusLabel(status: program.liveStatus)
            } trailing: {
                Text(UIText.minutesToApply.filling(program.applyMinutes))
            }
            VStack(alignment: .leading, spacing: Space.snug) {
                Text(program.name).textStyle(.cardTitle).accessibilityAddTraits(.isHeader)
                Text(program.tagline)
                MarginNote(label: UIText.theCatch, text: program.theCatch, color: theme.accent)
                DisclosureGroup(UIText.programDetails, isExpanded: $isUnfolded) { details }
                    .disclosureGroupStyle(FoldStyle())
                    .accessibilityElement(children: .contain)
                ActionRow {
                    LinkButton(
                        title: UIText.openSite,
                        address: program.url,
                        subject: program.name,
                        style: MainButtonStyle()
                    )
                } other: {
                    saveButton
                }
            }
            .padding(theme.cardPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("program.\(program.id)")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            LabeledText(label: UIText.whatItIs, text: program.whatItActuallyIs)
            LabeledText(label: UIText.whoQualifies, text: program.whoReallyQualifies)
            VStack(alignment: .leading, spacing: Space.hair) {
                Text(program.statusNote)
                Text(UIText.lastChecked.filling(longDay(program.lastCheckedAt)))
            }
            .textStyle(.note)
            .foregroundStyle(theme.textSecondary)
        }
        .padding(.bottom, Space.tight)
    }

    private var saveButton: some View {
        Button { model.send(.toggleSavedLifeline(program.id)) } label: {
            HStack(spacing: Space.tight) {
                Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                Text(isSaved ? UIText.saved : UIText.save)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel("\(isSaved ? UIText.saved : UIText.save), \(program.name)")
        .accessibilityAddTraits(isSaved ? .isSelected : [])
    }
}

/// At most four cards a week, and then an end.
private struct WeeklyDrop: View {
    @Environment(\.theme) private var theme
    @State private var showsRead = false
    let model: AppModel

    var body: some View {
        if !model.edition.weeklyDrop.isEmpty {
            VStack(alignment: .leading, spacing: Space.base) {
                SectionTitle(UIText.weeklyDrop)
                ForEach(cards) { DropCard(model: model, item: $0) }
                if model.state.isCaughtUp(with: model.edition) {
                    Text(AppCopy.weeklyDropEnd).textStyle(.lead)
                    if !showsRead {
                        Button(UIText.showDropAgain) { showsRead = true }.buttonStyle(QuietButtonStyle())
                    }
                }
                Text(AppCopy.verificationFooter).textStyle(.note).foregroundStyle(theme.textSecondary)
            }
        }
    }

    private var cards: [WeeklyDropItem] {
        model.edition.weeklyDrop.filter { showsRead || !model.state.personal.readDrops.contains($0.id) }
    }
}

private struct DropCard: View {
    @Environment(\.theme) private var theme
    let model: AppModel
    let item: WeeklyDropItem

    var body: some View {
        Card {
            TitleBlock {
                Text(item.badge)
            } trailing: {
                Text(item.kind.label)
            }
            VStack(alignment: .leading, spacing: Space.snug) {
                Text(item.headline).textStyle(.cardTitle).accessibilityAddTraits(.isHeader)
                Text(item.whyThisHelpsAt40)
                ForEach(item.keyTakeaways, id: \.label) { LabeledText(label: $0.label, text: $0.text) }
                MarginNote(label: UIText.skepticNote, text: item.skepticNote, color: theme.accentSecondary)
                Text("\(item.primarySource.publisher), \(longDay(item.primarySource.publishedOn))")
                    .textStyle(.note)
                    .foregroundStyle(theme.textSecondary)
                ActionRow {
                    if !model.state.personal.readDrops.contains(item.id) {
                        Button(UIText.markRead) {
                            withAnimation(theme.settle) { model.send(.toggleDropRead(item.id)) }
                        }
                        .buttonStyle(MainButtonStyle())
                    }
                } other: {
                    LinkButton(
                        title: UIText.readSource,
                        address: item.primarySource.url,
                        subject: item.headline,
                        style: QuietButtonStyle()
                    )
                }
            }
            .padding(theme.cardPadding)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("drop.\(item.id)")
    }
}
