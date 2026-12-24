import SwiftUI

/// The three tabs, drawn as a spirit level. The bubble sits on the open one.
struct Dock: View {
    @Environment(\.theme) private var theme
    @Namespace private var vial
    let selection: AppTab
    let select: (AppTab) -> Void

    var body: some View {
        HStack(spacing: 0) {
            tab(.lifelines, key: "1")
            mark
            tab(.resets, key: "2")
            mark
            tab(.shield, key: "3")
        }
        .padding(6)
        .background(theme.dock, in: .rect(cornerRadius: Radius.dock))
        .overlay(RoundedRectangle(cornerRadius: Radius.dock).strokeBorder(theme.controlBorder, lineWidth: 1.5))
        .frame(maxWidth: LayoutLimits.dockMaxWidth)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func tab(_ tab: AppTab, key: KeyEquivalent) -> some View {
        let isSelected = tab == selection
        return Button { select(tab) } label: {
            Text(tab.title)
                .textStyle(.dock)
                .lineLimit(1)
                .foregroundStyle(isSelected ? theme.vialMark : theme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: ControlSize.dockTab)
                .background { if isSelected { bubble } }
                .contentShape(.rect(cornerRadius: Radius.dock - 6))
        }
        .buttonStyle(.plain)
        .keyboardShortcut(key, modifiers: .command)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Text(tab.title) }
        .accessibilityIdentifier("tab.\(tab.rawValue)")
    }

    /// A line on the glass, in the gap between two tabs. VoiceOver passes over
    /// a plain color, and hiding it would leave a nameless button in its place.
    private var mark: some View {
        theme.controlBorder
            .frame(width: 1.5, height: ControlSize.dockTab / 2)
            .frame(width: ControlSize.minGap)
    }

    private var bubble: some View {
        RoundedRectangle(cornerRadius: Radius.dock - 6)
            .fill(theme.vial)
            .strokeBorder(theme.vialEdge, lineWidth: 1.5)
            .overlay(alignment: .top) {
                Capsule().fill(theme.bubble.opacity(0.55)).frame(height: 5)
                    .padding(.horizontal, Space.loose).padding(.top, 7)
            }
            .matchedGeometryEffect(id: "bubble", in: vial)
    }
}

/// 988, Comfort and About.
///
/// A row on top of the page. With very large text it becomes part of the page,
/// where each button gets the full width.
struct UtilityBar: View {
    @Environment(\.theme) private var theme
    let open: (AppSheet) -> Void

    var body: some View {
        if theme.utilitiesInFlow {
            VStack(spacing: Space.tight) {
                crisis
                comfort
                about
            }
        } else {
            // The free space sits next to 988, so 320 points still hold all three.
            HStack(spacing: Space.tight) {
                if theme.thumbSide == .right {
                    about
                    comfort
                    crisis.frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    crisis.frame(maxWidth: .infinity, alignment: .leading)
                    comfort
                    about
                }
            }
        }
    }

    private var comfort: some View {
        button(UIText.comfort, .comfort, text: theme.textPrimary, fill: theme.card)
    }

    private var about: some View {
        button(UIText.about, .about, text: theme.textPrimary, fill: theme.card)
    }

    private var crisis: some View {
        button(
            UIText.crisisShort,
            .crisis,
            text: theme.crisisText,
            fill: theme.crisisFill
        )
        .accessibilityLabel("\(UIText.crisisShort). \(AppCopy.crisisLinkLabel)")
    }

    /// A label that stops growing shows a large preview on a long press.
    @ViewBuilder
    private func button(_ title: String, _ sheet: AppSheet, text: Color, fill: Color) -> some View {
        let button = Button { open(sheet) } label: {
            Text(title)
                .textStyle(theme.utilitiesInFlow ? .control : .dock)
                .multilineTextAlignment(.center)
                .foregroundStyle(text)
                .padding(.horizontal, theme.utilitiesInFlow ? Space.base : Space.snug)
                .padding(.vertical, Space.tight)
                .frame(
                    maxWidth: theme.utilitiesInFlow ? .infinity : nil,
                    minHeight: ControlSize.utility
                )
                .background(fill, in: .rect(cornerRadius: Radius.control))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.control)
                        .strokeBorder(fill == theme.card ? theme.controlBorder : fill, lineWidth: 1.5)
                )
                .contentShape(.rect(cornerRadius: Radius.control))
        }
        .buttonStyle(.plain)
        if theme.utilitiesInFlow {
            button
        } else {
            button.accessibilityShowsLargeContentViewer { Text(title) }
        }
    }
}
