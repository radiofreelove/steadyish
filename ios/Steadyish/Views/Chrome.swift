import SwiftUI

/// The dark tray under everything that floats over a page.
///
/// What lies on a page has an edge that a thumb can find. What floats is flat,
/// so nobody takes it for a part of the page.
struct Tray<Content: View>: View {
    @Environment(\.look) private var look

    let radius: CGFloat
    /// Space around what is on it. Its corners and theirs have the same center.
    let padding: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        let paint = look.colors.dock
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        content
            .padding(padding)
            .background {
                shape
                    .fill(Color(rgb: paint.fill))
                    .shadow(color: .black.opacity(look.palette.isHighContrast ? 0 : 0.38), radius: 7, y: 5)
                    .overlay { shape.strokeBorder(Color(rgb: paint.lit), lineWidth: 1) }
            }
            // A tray is no page, so what is on it has a room of its own.
            .environment(\.ground, Ground(zone: look.colors.house))
    }
}

/// Something flat to press. It gives way a little under a thumb.
struct FlatStyle: ButtonStyle {
    /// Color of its words and its drawing.
    let text: UInt32
    /// The same under a thumb.
    var pressedText: UInt32?
    /// Its paint, if it has some of its own.
    var fill: UInt32?
    /// The same under a thumb.
    var pressedFill: UInt32?

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        let paint = isPressed ? pressedFill ?? fill : fill
        configuration.label
            .printed(isPressed ? pressedText ?? text : text)
            .background {
                if let paint {
                    RoundedRectangle(cornerRadius: Radius.dockTab, style: .circular).fill(Color(rgb: paint))
                }
            }
            .contentShape(.rect)
            .modifier(GivesWay(isPressed: isPressed))
    }

    private struct GivesWay: ViewModifier {
        @Environment(\.look) private var look
        let isPressed: Bool

        func body(content: Content) -> some View {
            content
                .scaleEffect(isPressed ? 0.95 : 1)
                .animation(look.answer, value: isPressed)
        }
    }
}

// MARK: - The row at the top

/// The row at the top of a page. It stays there while the page scrolls, so 988
/// is never further away than one tap.
struct TopRow<Lead: View, Keys: View>: View {
    @Environment(\.look) private var look

    /// Opposite the keys: small print, or the way back.
    @ViewBuilder let lead: Lead
    /// What is on the tray at the side of the thumb.
    @ViewBuilder let keys: Keys

    var body: some View {
        let far: Alignment = look.isRightHanded ? .leading : .trailing
        ThumbRow {
            ZStack(alignment: far) { lead }.frame(maxWidth: .infinity, alignment: far)
        } thumb: {
            Tray(radius: LayoutLimits.header / 2, padding: LayoutLimits.clusterPad) { keys }.fixedSize()
        }
        .frame(minHeight: LayoutLimits.header)
    }
}

/// 988, Comfort and About.
struct PageKeys: View {
    let model: AppModel

    var body: some View {
        ThumbRow(spacing: LayoutLimits.dockGap) {
            HelpPill { model.sheet = .crisis }
        } thumb: {
            ThumbRow(spacing: LayoutLimits.dockGap) {
                TrayKey(glyph: .comfort, label: UIText.comfort) { model.sheet = .comfort }
            } thumb: {
                TrayKey(glyph: .about, label: UIText.about) { model.sheet = .about }
            }
        }
    }
}

/// Opens the card with 988, from anywhere. It is the one key on the tray that is
/// always lit.
struct HelpPill: View {
    @Environment(\.look) private var look
    let action: @MainActor () -> Void

    var body: some View {
        let paint = look.colors.help
        Button(action: action) {
            FittedLine(text: UIText.crisisShort, size: 23)
                .room(ControlSize.helpPill - 20)
                .frame(width: ControlSize.helpPill, height: ControlSize.utility)
        }
        .buttonStyle(FlatStyle(text: paint.text, fill: paint.fill))
        .accessibilityLabel("\(UIText.crisisShort). \(AppCopy.crisisLinkLabel)")
        .accessibilityShowsLargeContentViewer { Text(UIText.crisisShort) }
    }
}

/// A drawing on a tray, with a word beside it where there is room for one.
struct TrayKey: View {
    @Environment(\.look) private var look
    let glyph: Glyph
    let label: String
    /// Whether the label is on the key too.
    var showsLabel = false
    let action: @MainActor () -> Void

    var body: some View {
        let paint = look.colors.dock
        Button(action: action) {
            HStack(spacing: Space.tight) {
                GlyphIcon(glyph, size: 24)
                if showsLabel { Words(label, .bar).room(120) }
            }
            .padding(.horizontal, showsLabel ? 14 : 0)
            .frame(minWidth: ControlSize.utility, minHeight: ControlSize.utility)
        }
        .buttonStyle(FlatStyle(text: paint.text, pressedText: paint.accent))
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer { Text(label) }
    }
}

/// The way back to all resets, on the painted wall.
struct BackKey: View {
    /// Width of the drawing and of the space after it.
    static let mark: CGFloat = 28

    @Environment(\.ground) private var ground
    let title: String
    let action: @MainActor () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                GlyphIcon(.back, size: Self.mark - 6)
                Words(title, .bar).room(ground.room - Self.mark)
            }
            .frame(minHeight: ControlSize.utility)
        }
        .buttonStyle(FlatStyle(text: ground.paint.text, pressedText: ground.paint.accent))
        .keyboardShortcut("[", modifiers: .command)
        .accessibilityLabel(title)
        .accessibilityShowsLargeContentViewer { Text(title) }
    }
}

// MARK: - The dock

/// The three parts of the app, all the same size.
///
/// The dock floats over the end of the page. In a wide or a short window it
/// floats at the side of the thumb. Only the open tab is lit, in the paint of
/// its room.
struct Dock: View {
    @Environment(\.look) private var look

    let model: AppModel
    /// Whether it stands at the side.
    let isRail: Bool
    /// Width of the whole window.
    let width: CGFloat

    var body: some View {
        let gap = LayoutLimits.dockGap
        let tab = tab
        let open = model.state.tab
        let place = CGFloat(AppTab.allCases.firstIndex(of: open) ?? 0)
        let layout = isRail
            ? AnyLayout(VStackLayout(spacing: gap))
            : AnyLayout(HStackLayout(spacing: gap))
        Tray(radius: Radius.dock, padding: LayoutLimits.dockPad) {
            layout {
                ForEach(AppTab.allCases, id: \.self) { DockTab(tab: $0, size: tab, model: model) }
            }
            .background(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: Radius.dockTab, style: .circular)
                    .fill(Color(rgb: look.colors.zone(of: open).sign.fill))
                    .frame(width: tab.width, height: tab.height)
                    .offset(
                        x: isRail ? 0 : place * (tab.width + gap),
                        y: isRail ? place * (tab.height + gap) : 0
                    )
                    .animation(look.settle, value: open)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
        .accessibilityIdentifier("dock")
    }

    /// Size of each tab.
    private var tab: CGSize {
        isRail
            ? CGSize(width: LayoutLimits.rail - 2 * LayoutLimits.dockPad, height: LayoutLimits.railTab)
            : CGSize(
                width: LayoutRules.dockTabWidth(width: width, scaleMilli: look.scaleMilli),
                height: ControlSize.dockTab
            )
    }
}

private struct DockTab: View {
    @Environment(\.look) private var look
    let tab: AppTab
    let size: CGSize
    let model: AppModel

    private var isOpen: Bool { tab == model.state.tab }

    var body: some View {
        let (dock, sign) = (look.colors.dock, look.colors.zone(of: tab).sign)
        Button(action: open) {
            VStack(spacing: 2) {
                GlyphIcon(tab.glyph, size: 24)
                Words(tab.title, .dock).room(size.width - 2 * Space.tight)
            }
            .frame(width: size.width, height: size.height)
        }
        .buttonStyle(
            FlatStyle(text: isOpen ? sign.text : dock.soft, pressedText: isOpen ? sign.text : dock.text)
        )
        .keyboardShortcut(tab.shortcut, modifiers: .command)
        // On a tab bar iOS would list the drawing and the word as buttons too.
        .accessibilityRepresentation {
            Button(tab.title, action: open)
                .accessibilityAddTraits(isOpen ? .isSelected : [])
                .accessibilityIdentifier("tab.\(tab.rawValue)")
        }
        .accessibilityShowsLargeContentViewer { Text(tab.title) }
    }

    private func open() {
        withAnimation(look.answer) { model.send(.selectTab(tab)) }
    }
}

private extension AppTab {
    var glyph: Glyph {
        switch self {
        case .lifelines: .lifelines
        case .resets: .resets
        case .shield: .shield
        }
    }

    /// With the Command key.
    var shortcut: KeyEquivalent {
        switch self {
        case .lifelines: "1"
        case .resets: "2"
        case .shield: "3"
        }
    }
}
