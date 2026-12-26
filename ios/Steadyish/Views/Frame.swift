import SwiftUI

/// A page that scrolls. It works out how wide its text may run.
struct ZonePage<Content: View>: View {
    @Environment(\.look) private var look

    let zone: ZonePaint
    var name = "page"
    /// Whether it holds still under a thumb that rests on it.
    var isLocked = false
    /// Pull-to-refresh action, when a page fetches from the network.
    var onRefresh: (@MainActor () async -> Void)? = nil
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
                    // The page ends behind the dock, and its last line above it.
                    .padding(.bottom, Space.section + LayoutLimits.dock / 2)
                    .frame(maxWidth: .infinity)
            }
            .maybeRefreshable(onRefresh)
            .scrollDisabled(isLocked)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityIdentifier(name)
            .environment(\.ground, Ground(zone: zone, room: room))
        }
    }
}

private extension View {
    @ViewBuilder
    func maybeRefreshable(_ onRefresh: (@MainActor () async -> Void)?) -> some View {
        if let onRefresh {
            refreshable { await onRefresh() }
        } else {
            self
        }
    }
}

/// The start of each tab: its name from wall to wall, and what it is for.
struct PageOpening: View {
    @Environment(\.ground) private var ground

    let title: String
    let lead: String
    /// The line that goes with this tab, unless it is at the top already.
    let smallPrint: SmallPrint?
    let height: CGFloat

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
                }
            }
        }
        .padding(.top, Space.base)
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
