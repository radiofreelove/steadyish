import SwiftUI

/// The frame around each of the five sheets.
struct SheetContent: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let sheet: AppSheet
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if !theme.utilitiesInFlow {
                closeButton
                    .padding(.horizontal, theme.margin)
                    .padding(.vertical, Space.snug)
                theme.hairline.frame(height: 1)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Space.loose) {
                    if theme.utilitiesInFlow { closeButton }
                    content
                }
                .readingColumn()
            }
            .accessibilityIdentifier("sheet")
            .clipped()
        }
        .background(PadGrid())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .modifier(FormSized())
    }

    private var closeButton: some View {
        Button(UIText.close) { dismiss() }
            .buttonStyle(QuietButtonStyle())
            .keyboardShortcut(.cancelAction)
            .frame(maxWidth: .infinity, alignment: theme.thumbEdge)
    }

    @ViewBuilder private var content: some View {
        switch sheet {
        case .comfort: ComfortSheet(model: model)
        case .about: AboutSheet()
        case .crisis: CrisisSheet(helplines: model.edition.crisisHelplines)
        case .saved: SavedSheet(model: model)
        case .glossary: GlossarySheet(first: model.openReset?.evidenceMechanism)
        }
    }

    /// iPad sheets keep their usual size instead of filling the screen.
    private struct FormSized: ViewModifier {
        func body(content: Content) -> some View {
            if #available(iOS 18.0, *) {
                content.presentationSizing(.form)
            } else {
                content
            }
        }
    }
}

private struct SheetTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Comfort

private struct ComfortSheet: View {
    @Environment(\.theme) private var theme
    let model: AppModel

    private var comfort: ComfortSettings { model.state.comfort }

    var body: some View {
        SheetTitle(UIText.comfort)
        group(UIText.light) {
            choice(UIText.matchDevice, comfort.palette == nil, .setPalette(nil))
            ForEach(PaletteID.allCases, id: \.self) { palette in
                rule
                choice(palette.label, comfort.palette == palette, .setPalette(palette))
            }
        }
        group(UIText.textSize) {
            ForEach(Array(zip(WireLimits.comfortScales, sizes)), id: \.0) { scale, name in
                if scale != WireLimits.comfortScales.first { rule }
                choice(name, comfort.scaleMilli == scale, .setScale(scale))
            }
        }
        group(UIText.thumbSide) {
            choice(UIText.rightThumb, comfort.thumbSide == .right, .setThumbSide(.right))
            rule
            choice(UIText.leftThumb, comfort.thumbSide == .left, .setThumbSide(.left))
        }
        VStack(alignment: .leading, spacing: Space.snug) {
            SectionTitle(UIText.downloadedAudio)
            if model.clipBytes == 0 {
                Text(UIText.noAudio).foregroundStyle(theme.textSecondary)
            } else {
                Text(UIText.audioStorage.filling(megabytes))
                Button(UIText.clearAudio) { Task { await model.clearClips() } }
                    .buttonStyle(QuietButtonStyle())
            }
        }
        .task { await model.measureClips() }
    }

    private let sizes = [UIText.sizeStandard, UIText.sizeLarger, UIText.sizeLargest]

    private var megabytes: String {
        (Double(model.clipBytes) / 1_000_000).formatted(.number.precision(.fractionLength(1)))
    }

    private var rule: some View { theme.hairline.frame(height: 1) }

    private func group(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.snug) {
            SectionTitle(title)
            Card { rows() }
        }
    }

    private func choice(_ title: String, _ isChosen: Bool, _ event: AppEvent) -> some View {
        ChoiceRow(title: title, isChosen: isChosen) { model.send(event) }
    }
}

// MARK: - About

private struct AboutSheet: View {
    @Environment(\.theme) private var theme

    var body: some View {
        SheetTitle(UIText.about)
        Text(UIText.aboutWhy).textStyle(.lead)
        Text(UIText.aboutMaking)
        Text(UIText.aboutPrivacy)
        VStack(alignment: .leading, spacing: Space.tight) {
            link(UIText.howWeCheck, SiteConfig.methodology)
            link(UIText.visitSite, SiteConfig.website)
            link(UIText.readTheCode, SiteConfig.repository)
            link(UIText.writeUs, "mailto:\(SiteConfig.editorialContact)")
        }
        VStack(alignment: .leading, spacing: Space.snug) {
            Text(AppCopy.companionNod)
            link(UIText.visitChairside, SiteConfig.companion)
        }
        VStack(alignment: .leading, spacing: Space.hair) {
            Text(AppCopy.dedicationHeader).textStyle(.cardTitle).accessibilityAddTraits(.isHeader)
            Text(AppCopy.dedicationBody)
        }
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(AppCopy.disclaimer)
            Text(UIText.fontCredit)
            Text(UIText.version.filling(version))
        }
        .textStyle(.note)
        .foregroundStyle(theme.textSecondary)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private func link(_ title: String, _ address: String) -> some View {
        LinkButton(title: title, address: address, style: QuietButtonStyle())
    }
}

// MARK: - Crisis

/// Two phone numbers and 911. It reads from the guide on the device, so it
/// opens with no signal.
private struct CrisisSheet: View {
    @Environment(\.theme) private var theme
    let helplines: [CrisisHelpline]

    var body: some View {
        SheetTitle(AppCopy.crisisLinkLabel)
        Text(UIText.emergency).textStyle(.lead)
        ForEach(helplines, id: \.phoneOrSms) { line in
            Card {
                VStack(alignment: .leading, spacing: Space.snug) {
                    Text(line.name).textStyle(.cardTitle).accessibilityAddTraits(.isHeader)
                    Text(line.availability)
                    // Written out for an iPad, which cannot make the call.
                    Text(line.phoneOrSms).textStyle(.sectionTitle).textSelection(.enabled)
                    actions(line)
                }
                .padding(theme.cardPadding)
            }
        }
        Text(UIText.crisisOffline).foregroundStyle(theme.textSecondary)
    }

    @ViewBuilder private func actions(_ line: CrisisHelpline) -> some View {
        if line.phoneOrSms == WireLimits.crisisNumber {
            ActionRow {
                LinkButton(title: UIText.call988, address: "tel:988", style: MainButtonStyle())
            } other: {
                LinkButton(title: UIText.text988, address: "sms:988", style: QuietButtonStyle())
            }
        } else {
            ActionRow {
                LinkButton(title: line.actionLabel, address: "tel:\(line.phoneOrSms)", style: MainButtonStyle())
            } other: {}
        }
    }
}

// MARK: - Saved programs

private struct SavedSheet: View {
    let model: AppModel

    var body: some View {
        let programs = model.state.savedLifelines(in: model.edition)
        SheetTitle(UIText.savedTitle)
        if programs.isEmpty {
            Text(UIText.savedEmpty)
        } else {
            ForEach(programs) { ProgramCard(model: model, program: $0) }
        }
    }
}

// MARK: - Glossary

private struct GlossarySheet: View {
    @Environment(\.theme) private var theme
    /// The idea behind the open reset comes first.
    let first: EvidenceMechanism?

    var body: some View {
        SheetTitle(UIText.glossaryTitle)
        Text(UIText.glossaryLead).foregroundStyle(theme.textSecondary)
        ForEach(entries, id: \.mechanism) { entry in
            Card {
                VStack(alignment: .leading, spacing: Space.snug) {
                    Text(entry.mechanism.label).textStyle(.cardTitle).accessibilityAddTraits(.isHeader)
                    Text(entry.whatItIs)
                    LabeledText(label: UIText.whatStudiesShow, text: entry.whatStudiesShow)
                    LinkButton(
                        title: UIText.seeStudy,
                        address: entry.citationURL,
                        subject: entry.mechanism.label,
                        style: QuietButtonStyle()
                    )
                }
                .padding(theme.cardPadding)
            }
        }
    }

    private var entries: [MechanismEntry] {
        mechanismGlossary.filter { $0.mechanism == first } + mechanismGlossary.filter { $0.mechanism != first }
    }
}
