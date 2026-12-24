import SwiftUI

/// The faint squares of a computation pad, behind everything.
struct PadGrid: View {
    @Environment(\.theme) private var theme

    var body: some View {
        theme.canvas
            .overlay { GridLines().stroke(theme.gridLine, lineWidth: 1) }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }

    private struct GridLines: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                for x in stride(from: rect.minX, through: rect.maxX, by: ControlSize.gridStep) {
                    path.move(to: CGPoint(x: x, y: rect.minY))
                    path.addLine(to: CGPoint(x: x, y: rect.maxY))
                }
                for y in stride(from: rect.minY, through: rect.maxY, by: ControlSize.gridStep) {
                    path.move(to: CGPoint(x: rect.minX, y: y))
                    path.addLine(to: CGPoint(x: rect.maxX, y: y))
                }
            }
        }
    }
}

/// A sheet from the pad: square where it was torn off, rounded at the bottom.
struct Card<Content: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let content: Content

    private let shape = UnevenRoundedRectangle(
        topLeadingRadius: Radius.sheetTop,
        bottomLeadingRadius: Radius.sheetBottom,
        bottomTrailingRadius: Radius.sheetBottom,
        topTrailingRadius: Radius.sheetTop
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(theme.card, in: shape)
            .overlay(shape.strokeBorder(theme.hairline))
    }
}

/// The two cells along the top of a card, like the title block of a drawing.
struct TitleBlock<Leading: View, Trailing: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                cell(leading)
                Spacer(minLength: 0)
                theme.hairline.frame(width: 1)
                cell(trailing)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                cell(leading)
                theme.hairline.frame(height: 1)
                cell(trailing)
            }
        }
        .textStyle(.status)
        .foregroundStyle(theme.textSecondary)
        .overlay(alignment: .bottom) { theme.hairline.frame(height: 1) }
    }

    private func cell(_ content: some View) -> some View {
        content.padding(.horizontal, Space.base).padding(.vertical, Space.snug)
    }
}

/// What the last check saw. Color never says it alone.
struct StatusLabel: View {
    @Environment(\.theme) private var theme
    let status: LiveStatus

    var body: some View {
        HStack(spacing: Space.tight) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(status.label)
        }
        .foregroundStyle(theme.status(status))
    }

    private var symbol: String {
        switch status {
        case .open: "checkmark"
        case .waitlistOrSeasonal: "clock"
        case .paused: "pause.fill"
        case .verifyOnSite: "magnifyingglass"
        }
    }
}

/// A remark with a colored rule beside it, for the catch and for the skeptic.
struct MarginNote: View {
    let label: String
    let text: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Text(label).textStyle(.strong).foregroundStyle(color)
            Text(text)
        }
        .padding(.leading, Space.base)
        .overlay(alignment: .leading) { color.frame(width: 4) }
        .accessibilityElement(children: .combine)
    }
}

/// A label over its answer.
struct LabeledText: View {
    @Environment(\.theme) private var theme
    let label: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            Text(label).textStyle(.strong).foregroundStyle(theme.textSecondary)
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SectionTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).textStyle(.sectionTitle).accessibilityAddTraits(.isHeader)
    }
}
