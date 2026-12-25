import SwiftUI

/// A page that scrolls. It works out how wide its text may run.
struct ZonePage<Content: View>: View {
    @Environment(\.look) private var look

    let zone: ZonePaint
    var name = "page"
    /// Whether it holds still under a thumb that rests on it.
    var isLocked = false
    /// Everything on it, for a page that shows this many points of its height.
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { proxy in
            let margin = LayoutRules.margin(width: proxy.size.width, scaleMilli: look.scaleMilli)
            let room = max(0, min(proxy.size.width - 2 * margin, LayoutLimits.contentMax))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content(proxy.size.height) }
                    .frame(width: room, alignment: .leading)
                    .padding(.top, Space.tight)
                    // The end of the page lies behind the corners of the handle.
                    .padding(.bottom, Space.section + Radius.dock)
                    .frame(maxWidth: .infinity)
            }
            .scrollDisabled(isLocked)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier(name)
            .environment(\.ground, Ground(zone: zone, room: room))
        }
    }
}

/// The row above a title: a stamp on one side, and Comfort and About where the
/// thumb is. Large text has no room for the stamp here.
struct PageHeader: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    /// When it was checked, how long it takes, or where it stays.
    let stamp: String
    let model: AppModel

    var body: some View {
        let keys = 2 * ControlSize.utility + Space.tight
        ThumbRow {
            if !look.stacks {
                Words(stamp, .stamp, .soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .room(ground.room - keys - Space.tight)
            }
        } thumb: {
            ThumbRow {
                IconKey(glyph: .comfort, label: UIText.comfort) { model.sheet = .comfort }
            } thumb: {
                IconKey(glyph: .about, label: UIText.about) { model.sheet = .about }
            }
        }
        .frame(maxWidth: .infinity, alignment: look.thumbEdge)
    }
}

/// The start of each tab: its name from wall to wall, and what it is for.
struct PageOpening: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let title: String
    let lead: String
    let stamp: String
    let height: CGFloat
    let model: AppModel

    var body: some View {
        PageHeader(stamp: stamp, model: model)
        PaintedTitle(text: title, size: LayoutRules.paintedTitle(width: ground.room, height: height))
            .padding(.top, Space.tight)
        Reading { Words(lead, .lead) }.padding(.top, Space.base)
        if look.stacks {
            Words(stamp, .stamp, .soft).padding(.top, Space.snug)
        }
    }
}

/// Keeps lines of text short on a wide page.
struct Reading<Content: View>: View {
    @Environment(\.ground) private var ground
    @ViewBuilder let content: Content

    var body: some View {
        let room = min(ground.room, LayoutLimits.reading)
        content
            .frame(maxWidth: room, alignment: .leading)
            .room(room)
    }
}

/// A heading and what belongs to it.
struct PageSection<Content: View>: View {
    let title: String
    var gap = Space.snug
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            Words(title, .section, isHeading: true)
            content
        }
    }
}

/// A few words in front of a paragraph that VoiceOver reads with it.
struct LabeledText: View {
    let label: String
    let text: String
    var ink = Ink.text

    var body: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Words(label, .label, ink)
            Words(text)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The handle

/// The handle: the three parts of the app, all the same size, and 988.
///
/// It lies along the bottom edge. In a wide or a short window it stands at the
/// side of the thumb. While a reset is open it carries what a reset needs.
struct Handle: View {
    @Environment(\.look) private var look

    let model: AppModel
    /// Whether it stands at the side.
    let isRail: Bool
    /// Width of the window without its safe edges.
    let width: CGFloat
    /// Space that iOS keeps free below it.
    let bottomInset: CGFloat

    private let drawing: CGFloat = 25

    /// Whether a reset has the page to itself.
    private var isOnStage: Bool { model.state.tab == .resets && model.openReset != nil }

    var body: some View {
        layout {
            if isRail {
                keys.frame(maxHeight: .infinity)
                help
            } else {
                if !look.isRightHanded { help }
                keys
                if look.isRightHanded { help }
            }
        }
        .padding(.horizontal, LayoutLimits.dockPad)
        .padding(.top, LayoutLimits.dockPad)
        .padding(.bottom, max(0, LayoutLimits.dockPad - bottomInset))
        .frame(width: isRail ? LayoutLimits.rail : nil)
        .background {
            UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
                .fill(Color(rgb: look.colors.dock.fill))
                .ignoresSafeArea()
        }
        .animation(look.settle, value: isOnStage)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("handle")
    }

    private var layout: AnyLayout {
        isRail
            ? AnyLayout(VStackLayout(spacing: LayoutLimits.dockGap))
            : AnyLayout(HStackLayout(spacing: LayoutLimits.dockGap))
    }

    /// Round where it meets the page.
    private var corners: RectangleCornerRadii {
        let round = Radius.dock
        if !isRail { return RectangleCornerRadii(topLeading: round, topTrailing: round) }
        return look.isRightHanded
            ? RectangleCornerRadii(topLeading: round, bottomLeading: round)
            : RectangleCornerRadii(bottomTrailing: round, topTrailing: round)
    }

    private var help: some View {
        HelpKey(height: ControlSize.dockKey) { model.sheet = .crisis }
    }

    private var keys: some View {
        layout {
            if isOnStage {
                allResets
                pacer
            } else {
                tab(.lifelines, .lifelines, key: "1")
                tab(.resets, .resets, key: "2")
                tab(.shield, .shield, key: "3")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isOnStage ? [] : .isTabBar)
    }

    // MARK: Keys

    private func tab(_ tab: AppTab, _ glyph: Glyph, key: KeyEquivalent) -> some View {
        let isOpen = tab == model.state.tab
        return Button { withAnimation(look.answer) { model.send(.selectTab(tab)) } } label: {
            VStack(spacing: 3) {
                GlyphIcon(glyph, size: drawing)
                Words(tab.title, .dock)
            }
        }
        .buttonStyle(style(isOn: isOpen, sign: look.colors.zone(of: tab).sign))
        .environment(\.ground, ground(keys: 3))
        .keyboardShortcut(key, modifiers: .command)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isOpen ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(tab.title) }
        .accessibilityIdentifier("tab.\(tab.rawValue)")
    }

    private var allResets: some View {
        stageKey(UIText.allResets, .back) { model.closeReset() }
            .keyboardShortcut("[", modifiers: .command)
    }

    @ViewBuilder private var pacer: some View {
        let stone = model.stone
        switch stone.stage {
        case .ready:
            stageKey(UIText.startPacer, .play) { stone.startWithoutHolding() }
                .accessibilityLabel(UIText.startHandsFree)
        case .running:
            stageKey(UIText.pausePacer, .pause) { stone.pause() }
        case .paused:
            stageKey(UIText.resumePacer, .play) { stone.startWithoutHolding() }
        case .finished:
            stageKey(UIText.startOver, .restart) { stone.startOver() }
        }
    }

    private func stageKey(_ title: String, _ glyph: Glyph, act: @escaping @MainActor () -> Void) -> some View {
        let layout = isRail
            ? AnyLayout(VStackLayout(spacing: 3))
            : AnyLayout(HStackLayout(spacing: Space.tight))
        return Button(action: act) {
            layout {
                GlyphIcon(glyph, size: drawing)
                Words(title, .dock, isCentered: isRail)
            }
        }
        .buttonStyle(style())
        .environment(\.ground, ground(keys: 2, beside: isRail ? 0 : drawing + Space.tight))
        .accessibilityLabel(title)
        .accessibilityShowsLargeContentViewer { Text(title) }
    }

    private let padding: CGFloat = 5

    private func style(isOn: Bool = false, sign: KeyPaint? = nil) -> KeyStyle {
        KeyStyle(
            paint: look.colors.dockKey,
            isOn: isOn,
            sign: sign,
            padding: EdgeInsets(horizontal: padding, vertical: 0),
            minHeight: ControlSize.dockKey,
            maxWidth: .infinity
        )
    }

    /// Text on the handle has a room of its own, because the handle is no page.
    private func ground(keys: CGFloat, beside: CGFloat = 0) -> Ground {
        let face = isRail
            ? LayoutLimits.rail - 2 * LayoutLimits.dockPad
            : (width - 2 * LayoutLimits.dockPad - LayoutLimits.helpKey - keys * LayoutLimits.dockGap) / keys
        return Ground(zone: look.colors.house, room: max(0, face - 2 * padding - beside))
    }
}

/// Opens the card with 988, from anywhere.
struct HelpKey: View {
    @Environment(\.look) private var look

    let height: CGFloat
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) { FittedLine(text: UIText.crisisShort, size: 25) }
            .buttonStyle(
                KeyStyle(
                    paint: look.colors.help,
                    padding: EdgeInsets(0),
                    minWidth: LayoutLimits.helpKey,
                    minHeight: height
                )
            )
            .environment(\.ground, Ground(zone: look.colors.house, room: LayoutLimits.helpKey - Space.snug))
            .accessibilityLabel("\(UIText.crisisShort). \(AppCopy.crisisLinkLabel)")
            .accessibilityShowsLargeContentViewer { Text(UIText.crisisShort) }
    }
}
