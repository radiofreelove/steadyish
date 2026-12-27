import SwiftUI
import UIKit
import UniformTypeIdentifiers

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
    let model: AppModel

    var body: some View {
        let comfort = model.comfort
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
        if model.clipBytes == 0 {
            Words(UIText.noAudio)
        } else {
            Words(UIText.audioStorage.filling(megabytes))
            KeyRow(main: ActionKey(title: UIText.clearAudio, action: .tap { Task { await model.clearClips() } }))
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
    @State private var showMailFallback = false
    @State private var addressCopied = false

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
                .init(
                    title: UIText.writeUs,
                    address: "mailto:\(SiteConfig.editorialContact)",
                    onFailure: mailFailed
                ),
            ])
            if showMailFallback {
                Board(radius: Radius.panel) {
                    VStack(alignment: .leading, spacing: Space.snug) {
                        Words(UIText.mailFailed, .note)
                        Words(SiteConfig.editorialContact, .strong)
                            .textSelection(.enabled)
                        KeyRow(
                            main: ActionKey(
                                title: addressCopied ? UIText.copied : UIText.copyAddress,
                                glyph: addressCopied ? .check : nil,
                                isOn: addressCopied ? true : nil,
                                action: .tap(copyAddress)
                            )
                        )
                    }
                }
            }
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

    private func mailFailed() {
        copyLocally(SiteConfig.editorialContact)
        showMailFallback = true
        addressCopied = false
        AccessibilityNotification.Announcement(UIText.mailFailed).post()
    }

    private func copyAddress() {
        copyLocally(SiteConfig.editorialContact)
        addressCopied = true
        AccessibilityNotification.Announcement(UIText.addressCopied).post()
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
        var onFailure: (@MainActor () -> Void)?

        var id: String { address }
    }

    @Environment(\.look) private var look
    let links: [Link]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardGrid(items: links, columns: look.stacks ? 1 : 2, gap: Space.tight) { link in
                ActionKey(
                    title: link.title,
                    isWide: true,
                    isTall: true,
                    action: .open(link.address, onFailure: link.onFailure)
                )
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
            EmergencyCard()
            cards(helplines.dropFirst())
            Words(UIText.crisisOffline, .note, .soft)
        }
    }

    private func cards(_ lines: ArraySlice<CrisisHelpline>) -> some View {
        ForEach(lines, id: \.phoneOrSms) { HelplineCard(line: $0, height: height) }
    }
}

/// Emergency 911 warning paired with a working call key and an inline fallback.
private struct EmergencyCard: View {
    @State private var callFailed = false

    var body: some View {
        Board(radius: Radius.panel) {
            VStack(alignment: .leading, spacing: Space.base) {
                Words(UIText.emergency, .lead)
                ActionKey(
                    title: UIText.call911,
                    glyph: .phone,
                    isWide: true,
                    action: .open("tel:911", onFailure: failed)
                )
                if callFailed {
                    Patch(
                        role: .well,
                        corners: RectangleCornerRadii(Radius.key),
                        padding: EdgeInsets(horizontal: Space.snug, vertical: Space.tight)
                    ) {
                        Words(UIText.call911Failed, .note)
                    }
                }
            }
        }
    }

    private func failed() {
        callFailed = true
        AccessibilityNotification.Announcement(UIText.call911Failed).post()
    }
}

/// A number to call, painted across its card. An iPad cannot make the call, so
/// the number can be selected and copied, and the helpline website sits below.
private struct HelplineCard: View {
    @Environment(\.look) private var look
    @State private var fallbackNote: String?

    let line: CrisisHelpline
    let height: CGFloat

    var body: some View {
        Board(role: .block, radius: Radius.panel) {
            VStack(alignment: .leading, spacing: Space.base) {
                number
                if look.stacks {
                    keys
                    fallback
                    name
                } else {
                    name
                    keys
                    fallback
                }
            }
        }
    }

    private var number: some View {
        let isShort = line.phoneOrSms.count <= 4
        // On its side a phone is so low that a full-size number would push the
        // key below it off the screen.
        return FittedLine(text: line.phoneOrSms, size: min(isShort ? 104 : 52, height * 0.2), ink: .accent)
            .textSelection(.enabled)
            .accessibilityIdentifier("painted")
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Words(line.name, .card, isHeading: true)
            Words(line.availability, .body, .soft)
            if let reassurance = line.reassurance {
                Words(reassurance, .body)
            }
        }
    }

    private var keys: some View {
        let isCrisisLine = line.phoneOrSms == WireLimits.crisisNumber
        let supportsSms = line.supportsSms ?? isCrisisLine
        let isTextOnly = supportsSms
            && !isCrisisLine
            && line.actionLabel.localizedCaseInsensitiveContains("text")
            && !line.actionLabel.localizedCaseInsensitiveContains("call")
        let callFailureMessage = isCrisisLine
            ? UIText.call988Failed
            : UIText.callHelplineFailed.filling(line.phoneOrSms)
        let textFailureMessage: String = if isCrisisLine {
            UIText.text988Failed
        } else if line.chatUrl != nil {
            UIText.textHelplineChatFailed.filling(line.phoneOrSms)
        } else {
            UIText.textHelplineFailed.filling(line.phoneOrSms)
        }
        let chatLabel: String? = isCrisisLine ? nil : "\(UIText.chatOnline), \(line.name)"
        return VStack(alignment: .leading, spacing: Space.tight) {
            if isTextOnly {
                KeyRow(
                    main: ActionKey(
                        title: line.actionLabel,
                        isMain: true,
                        action: .open(smsURL(for: line), onFailure: { showFallback(textFailureMessage) })
                    ),
                    other: line.chatUrl.map { chatUrl in
                        ActionKey(
                            title: UIText.chatOnline,
                            label: chatLabel,
                            action: .open(chatUrl)
                        )
                    }
                )
                if line.chatUrl == nil || line.chatUrl != line.url {
                    ActionKey(
                        title: UIText.openWebsite,
                        label: "\(UIText.openWebsite), \(line.name)",
                        isWide: true,
                        action: .open(line.url)
                    )
                }
            } else {
                KeyRow(
                    main: ActionKey(
                        title: isCrisisLine ? UIText.call988 : line.actionLabel,
                        glyph: .phone,
                        isMain: true,
                        action: .open("tel:\(line.phoneOrSms)", onFailure: { showFallback(callFailureMessage) })
                    ),
                    other: supportsSms
                        ? ActionKey(
                            title: isCrisisLine ? UIText.text988 : UIText.textHelpline.filling(line.phoneOrSms),
                            action: .open(smsURL(for: line), onFailure: { showFallback(textFailureMessage) })
                        )
                        : nil
                )
                if let chatUrl = line.chatUrl {
                    ActionKey(
                        title: UIText.chatOnline,
                        label: chatLabel,
                        isWide: true,
                        action: .open(chatUrl)
                    )
                }
                if isCrisisLine || line.chatUrl != line.url {
                    ActionKey(
                        title: isCrisisLine ? UIText.open988Site : UIText.openWebsite,
                        label: isCrisisLine ? nil : "\(UIText.openWebsite), \(line.name)",
                        isWide: true,
                        action: .open(line.url)
                    )
                }
            }
        }
    }

    private func smsURL(for line: CrisisHelpline) -> String {
        guard let body = line.smsBody,
              let encoded = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)
        else {
            return "sms:\(line.phoneOrSms)"
        }
        return "sms:\(line.phoneOrSms)&body=\(encoded)"
    }

    @ViewBuilder private var fallback: some View {
        if let fallbackNote {
            WithGround { ground in
                Words(fallbackNote, .note)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .inset(EdgeInsets(horizontal: Space.snug, vertical: Space.tight))
                    .background(
                        Color(rgb: ground.paint.thick),
                        in: RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
                            .strokeBorder(Color(rgb: ground.paint.edge).opacity(0.45), lineWidth: 1)
                    }
            }
        }
    }

    private func showFallback(_ message: String) {
        copyLocally(line.phoneOrSms)
        fallbackNote = message
        AccessibilityNotification.Announcement(message).post()
    }
}

/// Keeps copied contact details off the shared clipboard of the reader's other devices.
private func copyLocally(_ text: String) {
    UIPasteboard.general.setItems(
        [[UTType.utf8PlainText.identifier: text]],
        options: [.localOnly: true]
    )
}

// MARK: - Saved

private struct SavedSheet: View {
    @Environment(\.look) private var look
    @State private var removed: Lifeline?
    let model: AppModel

    var body: some View {
        let programs = model.savedLifelineItems
        VStack(alignment: .leading, spacing: Space.base) {
            if let removed {
                Board {
                    VStack(alignment: .leading, spacing: Space.snug) {
                        Words(removedNotice(removed), .strong)
                        KeyRow(
                            main: ActionKey(
                                title: UIText.undo,
                                glyph: .restart,
                                action: .tap { undo(removed) }
                            )
                        )
                    }
                }
            }
            if programs.isEmpty { Words(UIText.savedEmpty) }
            ForEach(programs) { program in
                ProgramCard(model: model, program: program) { remove(program) }
            }
        }
        .onDisappear { removed = nil }
    }

    private func removedNotice(_ program: Lifeline) -> String {
        UIText.removedProgram.filling(program.name)
    }

    private func remove(_ program: Lifeline) {
        let notice = removedNotice(program)
        withAnimation(look.settle) {
            model.send(.toggleSavedLifeline(program.id))
            removed = program
        }
        AccessibilityNotification.Announcement(notice).post()
    }

    private func undo(_ program: Lifeline) {
        withAnimation(look.settle) {
            if !model.savedLifelineIDs.contains(program.id) {
                model.send(.toggleSavedLifeline(program.id))
            }
            removed = nil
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
