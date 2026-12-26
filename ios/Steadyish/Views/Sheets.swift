import SwiftUI

/// The frame around each of the five sheets.
struct SheetContent: View {
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    let sheet: AppSheet
    let model: AppModel

    var body: some View {
        let zone = look.colors.house
        GeometryReader { proxy in
            VStack(spacing: 0) {
                bar(width: proxy.size.width)
                ZonePage(zone: zone, name: "sheet") { height in
                    WithGround { ground in
                        PaintedTitle(
                            text: title,
                            size: LayoutRules.sheetTitle(
                                room: ground.room, height: height, scaleMilli: look.scaleMilli
                            )
                        )
                    }
                    content(height: height).padding(.top, Space.base)
                }
            }
        }
        .background { Wall(zone: zone) }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .modifier(FormSized())
    }

    /// Close is where the thumb is. Beside it is 988, unless this is its own
    /// card.
    private func bar(width: CGFloat) -> some View {
        let margin = LayoutRules.margin(width: width, scaleMilli: look.scaleMilli)
        return TopRow {
        } keys: {
            ThumbRow(spacing: LayoutLimits.dockGap) {
                if sheet != .crisis { HelpPill { model.sheet = .crisis } }
            } thumb: {
                TrayKey(glyph: .close, label: UIText.close, showsLabel: true) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(EdgeInsets(top: Space.snug, leading: margin, bottom: Space.tight, trailing: margin))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("bar")
    }

    private var title: String {
        switch sheet {
        case .comfort: UIText.comfort
        case .about: UIText.about
        case .crisis: AppCopy.crisisLinkLabel
        case .saved: UIText.savedTitle
        case .glossary: UIText.glossaryTitle
        }
    }

    @ViewBuilder private func content(height: CGFloat) -> some View {
        switch sheet {
        case .comfort: ComfortSheet(model: model)
        case .about: AboutSheet()
        case .crisis: CrisisSheet(helplines: model.edition.crisisHelplines, height: height)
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

// MARK: - Comfort

private struct ComfortSheet: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    let model: AppModel

    var body: some View {
        let comfort = model.state.comfort
        VStack(alignment: .leading, spacing: Space.section) {
            PageSection(title: UIText.light) {
                ChoiceKey(title: UIText.matchDevice, isChosen: comfort.palette == nil) {
                    model.send(.setPalette(nil))
                } sample: {
                    EmptyView()
                }
                ForEach(PaletteID.allCases, id: \.self) { palette in
                    ChoiceKey(title: palette.label, isChosen: comfort.palette == palette) {
                        model.send(.setPalette(palette))
                    } sample: {
                        Swatch(colors: palette.colors)
                    }
                }
            }
            PageSection(title: UIText.textSize) {
                SwitchKeys(
                    choices: WireLimits.comfortScales,
                    selection: comfort.scaleMilli,
                    title: { sizes[WireLimits.comfortScales.firstIndex(of: $0) ?? 0] },
                    select: { model.send(.setScale($0)) }
                )
            }
            PageSection(title: UIText.thumbSide) {
                SwitchKeys(
                    choices: [ThumbSide.left, .right],
                    selection: comfort.thumbSide,
                    title: { $0 == .left ? UIText.leftThumb : UIText.rightThumb },
                    select: { model.send(.setThumbSide($0)) }
                )
            }
            PageSection(title: UIText.downloadedAudio) { downloads }
        }
        .task { await model.measureClips() }
    }

    private let sizes = [UIText.sizeStandard, UIText.sizeLarger, UIText.sizeLargest]

    @ViewBuilder private var downloads: some View {
        storageSummary
        switch model.audioPreload {
        case .downloading(let completed, let total):
            downloadProgress(completed: completed, total: total)
        case .failed(let downloaded, let total):
            Words(UIText.audioDownloadPartial.filling(downloaded, total), .note, .soft)
            downloadAction
        case .idle:
            downloadAction
        }
        if model.clipBytes > 0 {
            KeyRow(main: ActionKey(title: UIText.clearAudio, action: .tap { Task { await model.clearClips() } }))
        }
    }

    @ViewBuilder private var storageSummary: some View {
        if model.clipBytes == 0 {
            Words(UIText.noAudio)
        } else if model.totalClipCount > 0 {
            Words(UIText.audioStorageClips.filling(megabytes, model.cachedClipCount, model.totalClipCount))
        } else {
            Words(UIText.audioStorage.filling(megabytes))
        }
    }

    @ViewBuilder private var downloadAction: some View {
        if model.totalClipCount > 0 {
            if model.cachedClipCount < model.totalClipCount {
                KeyRow(
                    main: ActionKey(
                        title: UIText.downloadAllAudio,
                        glyph: .download,
                        isMain: true,
                        action: .tap { model.downloadAllClips() }
                    )
                )
            } else {
                Words(UIText.allAudioReady.filling(model.totalClipCount), .note, .soft)
            }
        }
    }

    private func downloadProgress(completed: Int, total: Int) -> some View {
        let share = total > 0 ? min(max(Double(completed) / Double(total), 0), 1) : 0
        let percent = Int((share * 100).rounded())
        let layout = look.stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.tight))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.tight))
        return layout {
            Board(
                role: .block,
                radius: Radius.key,
                padding: EdgeInsets(horizontal: Space.snug, vertical: Space.tight)
            ) {
                VStack(alignment: .leading, spacing: Space.tight) {
                    HStack(spacing: Space.tight) {
                        Words(UIText.downloadingProgress.filling(completed, total), .stamp)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Words("\(percent)%", .stamp)
                    }
                    let bar = RoundedRectangle(cornerRadius: 3, style: .continuous)
                    bar
                        .fill(Color(rgb: ground.zone.block.edge))
                        .overlay(alignment: .leading) {
                            GeometryReader { proxy in
                                bar
                                    .fill(Color(rgb: ground.zone.block.accent))
                                    .frame(width: proxy.size.width * share)
                            }
                        }
                        .frame(height: 6)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .combine)
            ActionKey(
                title: UIText.cancel,
                isWide: look.stacks,
                action: .tap { model.cancelAudioDownload() }
            )
            .fixedSize(horizontal: !look.stacks, vertical: false)
        }
    }

    private var megabytes: String {
        (Double(model.clipBytes) / 1_000_000).formatted(.number.precision(.fractionLength(1)))
    }
}

/// The walls of the three parts of the app in one palette.
private struct Swatch: View {
    let colors: PaletteColors

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { Color(rgb: colors.zone(of: $0).field.fill) }
        }
        .frame(height: 28)
        .clipShape(.rect(cornerRadius: Radius.plate, style: .continuous))
    }
}

// MARK: - About

private struct AboutSheet: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            Words(UIText.aboutWhy, .lead)
            Words(UIText.aboutCare, .strong)
            Words(UIText.aboutMaking)
            Words(UIText.aboutPrivacy)
            LinkPad(links: [
                .init(title: UIText.howWeCheck, address: SiteConfig.methodology),
                .init(title: UIText.visitSite, address: SiteConfig.website),
                .init(title: UIText.readTheCode, address: SiteConfig.repository),
                .init(title: UIText.writeUs, address: "mailto:\(SiteConfig.editorialContact)"),
            ])
            Words(AppCopy.companionNod)
            KeyRow(main: ActionKey(title: UIText.visitChairside, action: .open(SiteConfig.companion)))
            Words(AppCopy.disclaimer, .note, .soft)
            Words("\(UIText.fontCredit)\n\(UIText.version.filling(version))", .note, .soft)
            // Small print, below everything else.
            VStack(alignment: .leading, spacing: 0) {
                Words(AppCopy.dedicationHeader, .note, .soft)
                Words(AppCopy.dedicationBody, .note, .soft)
            }
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}

/// Links in a block of keys, two in a row unless the text is large.
private struct LinkPad: View {
    struct Link: Identifiable {
        let title: String
        let address: String

        var id: String { address }
    }

    @Environment(\.look) private var look
    let links: [Link]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardGrid(items: links, columns: look.stacks ? 1 : 2, gap: Space.tight) { link in
                ActionKey(title: link.title, isWide: true, isTall: true, action: .open(link.address))
            }
        }
    }
}

// MARK: - 988

/// Built into the app, so it opens with no signal.
private struct CrisisSheet: View {
    let helplines: [CrisisHelpline]
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Space.loose) {
            // The number comes first. On the smallest screen with the largest
            // text, the key that calls it is still on the first page.
            cards(helplines.prefix(1))
            Words(UIText.emergency, .lead)
            cards(helplines.dropFirst())
            Words(UIText.crisisOffline, .note, .soft)
        }
    }

    private func cards(_ lines: ArraySlice<CrisisHelpline>) -> some View {
        ForEach(lines, id: \.phoneOrSms) { HelplineCard(line: $0, height: height) }
    }
}

/// A number to call, painted across its card. An iPad cannot make the call, so
/// the number has to be easy to copy by eye.
private struct HelplineCard: View {
    @Environment(\.look) private var look
    let line: CrisisHelpline
    let height: CGFloat

    var body: some View {
        Board(role: .block, radius: Radius.panel) {
            VStack(alignment: .leading, spacing: Space.base) {
                number
                if look.stacks {
                    keys
                    name
                } else {
                    name
                    keys
                }
            }
        }
    }

    private var number: some View {
        let isShort = line.phoneOrSms.count <= 4
        // On its side a phone is so low that a full-size number would push the
        // key below it off the screen.
        return FittedLine(text: line.phoneOrSms, size: min(isShort ? 104 : 52, height * 0.2), ink: .accent)
            .accessibilityIdentifier("painted")
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Words(line.name, .card, isHeading: true)
            Words(line.availability, .body, .soft)
        }
    }

    private var keys: some View {
        let isCrisisLine = line.phoneOrSms == WireLimits.crisisNumber
        return KeyRow(
            main: ActionKey(
                title: isCrisisLine ? UIText.call988 : line.actionLabel,
                glyph: .phone,
                isMain: true,
                action: .open("tel:\(line.phoneOrSms)")
            ),
            other: isCrisisLine
                ? ActionKey(title: UIText.text988, action: .open("sms:\(line.phoneOrSms)"))
                : nil
        )
    }
}

// MARK: - Saved

private struct SavedSheet: View {
    let model: AppModel

    var body: some View {
        let programs = model.state.savedLifelines(in: model.edition)
        VStack(alignment: .leading, spacing: Space.base) {
            if programs.isEmpty { Words(UIText.savedEmpty) }
            ForEach(programs) { ProgramCard(model: model, program: $0) }
        }
    }
}

// MARK: - Why this might help

/// The six ideas behind the resets. The idea of the open one comes first.
private struct GlossarySheet: View {
    let first: EvidenceMechanism?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.base) {
            Words(UIText.glossaryLead, .lead)
            ForEach(entries, id: \.mechanism) { entry in
                Board {
                    VStack(alignment: .leading, spacing: Space.snug) {
                        Words(entry.mechanism.label, .card, isHeading: true)
                        Words(entry.whatItIs)
                        LabeledText(label: UIText.whatStudiesShow, text: entry.whatStudiesShow, ink: .accent)
                        KeyRow(
                            main: ActionKey(
                                title: UIText.seeStudy,
                                label: "\(UIText.seeStudy), \(entry.mechanism.label)",
                                action: .open(entry.citationURL)
                            )
                        )
                    }
                }
            }
        }
    }

    private var entries: [MechanismEntry] {
        mechanismGlossary.filter { $0.mechanism == first } + mechanismGlossary.filter { $0.mechanism != first }
    }
}
