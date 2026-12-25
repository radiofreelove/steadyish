import SwiftUI

/// A thick piece with a side that a thumb can find and an edge that catches the
/// light.
///
/// Pushed down, it covers most of its side. Pushed in for good, its upper edge
/// lies in shadow instead of light.
struct ThickBody: View {
    let fill: UInt32
    let lit: UInt32
    let thick: UInt32
    let radius: CGFloat
    /// How far it is pushed down.
    var sink: CGFloat = 0
    /// Whether it stays down.
    var isIn = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            shape
                .fill(Color(rgb: thick))
                .padding(.top, ControlSize.keySide)
            shape
                .fill(Color(rgb: isIn ? Color.mix(fill, 0, 0.2) : lit))
                .overlay { shape.fill(Color(rgb: fill)).offset(y: isIn ? 3 : 1.5) }
                .clipShape(shape)
                .padding(.bottom, ControlSize.keySide)
                .offset(y: sink)
        }
    }
}

/// A thick board that things are written on: a light slab or a dark block.
struct Board<Content: View>: View {
    @Environment(\.ground) private var ground

    var role = SurfaceRole.slab
    var radius = Radius.slab
    var padding = EdgeInsets(Space.base)
    /// Diagonal stripes, like the floor where nobody may park.
    var isHatched = false
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let paint = ground.zone.surface(role)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(padding)
            .background {
                if isHatched { Hatch(stripe: ground.zone.well.fill, gap: paint.fill) }
            }
            .clipShape(shape)
            .padding(.bottom, ControlSize.keySide)
            .background { ThickBody(fill: paint.fill, lit: paint.lit, thick: paint.thick, radius: radius) }
            .standing(on: role, inset: padding.leading + padding.trailing)
    }
}

/// A flat patch of another surface.
struct Patch<Content: View>: View {
    @Environment(\.ground) private var ground

    var role = SurfaceRole.well
    var corners = RectangleCornerRadii()
    var padding = EdgeInsets(Space.base)
    @ViewBuilder let content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background(
                Color(rgb: ground.zone.surface(role).fill),
                in: UnevenRoundedRectangle(cornerRadii: corners, style: .continuous)
            )
            .standing(on: role, inset: padding.leading + padding.trailing)
    }
}

/// The painted wall behind a page, a little darker toward the floor.
struct Wall: View {
    let zone: ZonePaint

    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color(rgb: zone.field.fill), location: 0),
                .init(color: Color(rgb: zone.field.low), location: 0.92),
            ],
            startPoint: UnitPoint(x: 0.365, y: 0),
            endPoint: UnitPoint(x: 0.635, y: 1)
        )
        .ignoresSafeArea()
    }
}

private struct Hatch: View {
    let stripe: UInt32
    let gap: UInt32

    var body: some View {
        Canvas { context, size in
            let width: CGFloat = 13
            var stripes = Path()
            // Stripes run at 45 degrees, so their distance along the edge is
            // longer.
            for x in stride(from: -size.height, to: size.width + size.height, by: width * 2 * 2.squareRoot()) {
                stripes.move(to: CGPoint(x: x - width, y: size.height + width))
                stripes.addLine(to: CGPoint(x: x + size.height + width, y: -width))
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(rgb: gap)))
            context.stroke(stripes, with: .color(Color(rgb: stripe)), lineWidth: width)
        }
        .accessibilityHidden(true)
    }
}

/// Cards in rows of equal height.
struct CardGrid<Item: Identifiable, Card: View>: View {
    @Environment(\.ground) private var ground

    let items: [Item]
    let columns: Int
    /// Space between rows. The side of a card is part of the card.
    var gap = Space.snug
    @ViewBuilder let card: (Item) -> Card

    var body: some View {
        ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { first in
            HStack(alignment: .top, spacing: LayoutLimits.gridGap) {
                ForEach(items[first..<min(first + columns, items.count)]) { item in
                    card(item).frame(width: cell)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, first == 0 ? 0 : gap)
        }
        .room(cell)
    }

    private var cell: CGFloat {
        (ground.room - LayoutLimits.gridGap * CGFloat(columns - 1)) / CGFloat(columns)
    }
}

/// Small things side by side. What does not fit goes on in the next line.
struct Flow: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spots = spots(for: subviews, room: proposal.width ?? .infinity)
        return CGSize(width: spots.map(\.maxX).max() ?? 0, height: spots.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, spot) in zip(subviews, spots(for: subviews, room: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + spot.minX, y: bounds.minY + spot.minY),
                proposal: ProposedViewSize(spot.size)
            )
        }
    }

    private func spots(for subviews: Subviews, room: CGFloat) -> [CGRect] {
        var corner = CGPoint.zero
        var line: CGFloat = 0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            if corner.x > 0, corner.x + size.width > room {
                corner = CGPoint(x: 0, y: corner.y + line + spacing)
                line = 0
            }
            defer {
                corner.x += size.width + spacing
                line = max(line, size.height)
            }
            return CGRect(origin: corner, size: size)
        }
    }
}

extension View {
    /// Puts this view on a surface that has `inset` less room for text.
    func standing(on role: SurfaceRole, inset: CGFloat) -> some View {
        transformEnvironment(\.ground) {
            $0.role = role
            $0.room -= inset
            $0.print = nil
        }
    }

    /// Space around a view, which leaves its text less room.
    func inset(_ insets: EdgeInsets) -> some View {
        padding(insets).transformEnvironment(\.ground) { $0.room -= insets.leading + insets.trailing }
    }

    /// Turns one thing on a page a few degrees, unless the text is large.
    func leaning(_ degrees: Double) -> some View {
        modifier(Lean(degrees: degrees))
    }
}

private struct Lean: ViewModifier {
    @Environment(\.look) private var look
    let degrees: Double

    func body(content: Content) -> some View {
        content.rotationEffect(.degrees(look.stacks ? 0 : degrees))
    }
}

extension EdgeInsets {
    /// The same space on every side.
    init(_ all: CGFloat) {
        self.init(top: all, leading: all, bottom: all, trailing: all)
    }

    init(horizontal: CGFloat, vertical: CGFloat) {
        self.init(top: vertical, leading: horizontal, bottom: vertical, trailing: horizontal)
    }
}
