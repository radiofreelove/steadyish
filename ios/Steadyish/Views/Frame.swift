import SwiftUI

/// A page that scrolls. It works out how wide its text may run.
struct ZonePage<Content: View>: View {
    @Environment(\.look) private var look

    let zone: ZonePaint
    var name = "page"
    /// Whether it holds still under a thumb that rests on it.
    var isLocked = false
    /// Pulls down to ask for fresh content, when a page supports it.
    var onRefresh: (@MainActor @Sendable () async -> Void)?
    /// Everything on it, for a page that shows this many points of its height.
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { proxy in
            let margin = LayoutRules.margin(width: proxy.size.width, scaleMilli: look.scaleMilli)
            let room = max(0, min(proxy.size.width - 2 * margin, LayoutLimits.contentMax))
            scroll(height: proxy.size.height, room: room)
                .scrollDisabled(isLocked)
                .scrollDismissesKeyboard(.interactively)
                .accessibilityIdentifier(name)
                .environment(\.ground, Ground(zone: zone, room: room))
        }
    }

    @ViewBuilder private func scroll(height: CGFloat, room: CGFloat) -> some View {
        let view = ScrollView {
            VStack(alignment: .leading, spacing: 0) { content(height) }
                .frame(width: room, alignment: .leading)
                .padding(.top, Space.tight)
                // The page ends behind the dock, and its last line above it.
                .padding(.bottom, Space.section + LayoutLimits.dock / 2)
                .frame(maxWidth: .infinity)
        }
        if let onRefresh {
            view.refreshable { await onRefresh() }
        } else {
            view
        }
    }
}

/// The start of each tab: its name from wall to wall, and what it is for.
struct PageOpening: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let title: String
    let lead: String
    /// The line that goes with this tab, unless it is at the top already.
    let smallPrint: SmallPrint?
    let height: CGFloat
    var isBusy = false
    var onRecovery: (@MainActor (SmallPrint.Recovery) -> Void)?

    var body: some View {
        PaintedTitle(text: title, size: LayoutRules.paintedTitle(width: ground.room, height: height))
        Reading {
            VStack(alignment: .leading, spacing: Space.snug) {
                Words(lead, .lead)
                if let smallPrint {
                    Words(
                        smallPrint.words,
                        smallPrint.isNews ? .note : .stamp,
                        smallPrint.isNews ? .text : .soft
                    )
                    if smallPrint.isNews, let recovery = smallPrint.recovery, let onRecovery {
                        recoveryKey(recovery, act: onRecovery)
                    }
                }
            }
        }
        .padding(.top, Space.base)
    }

    @ViewBuilder private func recoveryKey(
        _ recovery: SmallPrint.Recovery,
        act: @escaping @MainActor (SmallPrint.Recovery) -> Void
    ) -> some View {
        switch recovery {
        case .retryGuide:
            ActionKey(
                title: isBusy ? UIText.checking : UIText.tryAgain,
                glyph: .restart,
                isWide: look.stacks,
                action: .tap { act(.retryGuide) }
            )
            .disabled(isBusy)
        case .openComfort:
            ActionKey(
                title: UIText.openComfort,
                glyph: .comfort,
                isWide: look.stacks,
                action: .tap { act(.openComfort) }
            )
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
