import XCTest

/// Everything on the screen at one moment.
///
/// Asking an element for its frame takes a look at the whole app each time, so
/// this takes one look and keeps it.
@MainActor
struct Sight {
    let screen: CGRect
    /// The part of the screen that the app draws on.
    let window: CGRect
    /// The part of the page that nothing covers.
    ///
    /// The dock floats over the end of a page. At the side it covers nothing.
    let area: CGRect
    /// How far the page is scrolled.
    let offset: CGFloat
    /// Everything on the open sheet, or on the screen if none is open.
    let seen: [Seen]

    /// Nothing, for when the app did not answer.
    init() { (screen, window, area, offset, seen) = (.zero, .zero, .zero, 0, []) }

    init(_ app: any XCUIElementSnapshot) {
        let screen = app.frame
        let sheet = app.first { $0.isScroller(named: "sheet") }
        // All the pages are listed, and the hidden ones have nothing on them.
        let scroller = sheet ?? app.first { $0.isScroller(named: "page") && $0.scrolled != nil }
        let page = scroller?.frame.intersection(screen) ?? .zero
        let keyboard = app.first { $0.elementType == .keyboard }
        let dock = sheet == nil ? app.first { $0.identifier == "dock" } : nil
        let tops = [keyboard, dock].compactMap { $0?.frame }
            .filter { $0.isReal && $0.minX < page.midX && $0.maxX > page.midX }
            .map(\.minY)
        let bottom = min(page.maxY, tops.min() ?? page.maxY)
        let area = page.isReal
            ? CGRect(x: page.minX, y: page.minY, width: page.width, height: max(0, bottom - page.minY))
            : .zero
        self.screen = screen
        window = (sheet == nil ? app.first { $0.identifier == "screen" }?.frame : nil) ?? screen
        self.area = area
        offset = scroller.flatMap { scroller in scroller.scrolled.map { scroller.frame.minY - $0.frame.minY } } ?? 0
        seen = app.seen(from: Outlook(window: screen, page: area, hidden: sheet == nil ? nil : "screen"))
    }

    /// Everything on the page that is in sight, and where. The list changes
    /// whenever something moves.
    var places: [String] {
        seen.filter { $0.isOnPage && $0.element.isWorthNaming && !$0.visible.isEmpty }
            .map { "\($0.element.label) \($0.element.frame.integral)" }
    }

    /// Every key, switch, link and field.
    var controls: [Seen] { seen.filter { $0.element.isControl && !$0.isPart && $0.element.frame.isReal } }

    /// The element with this name that lies closest to `frame`.
    func find(_ label: String, near frame: CGRect) -> Seen? {
        func distance(_ other: CGRect) -> CGFloat {
            abs(other.midX - frame.midX) + abs(other.midY - frame.midY)
        }
        return seen.filter { $0.element.label == label && $0.element.frame.isReal }
            .min { distance($0.element.frame) < distance($1.element.frame) }
    }
}

/// One element, and what can be seen of it.
@MainActor
struct Seen {
    let element: any XCUIElementSnapshot
    /// The part of it that nothing covers, which can be empty.
    let visible: CGRect
    /// How many things that scroll it is in: the page, and a row on the page.
    let depth: Int
    /// Whether it is part of a title that is fitted to the width of the page.
    let isPainted: Bool
    /// Whether it is part of a control. iOS lists the words on a key as well, in
    /// a tab bar even as keys of their own.
    let isPart: Bool
    /// The key or the card it is printed on.
    let card: CGRect?

    /// Whether something covers a part of it, or it runs past the end of the page.
    var isCovered: Bool { visible != element.frame }
    /// Whether at least three quarters of it can be seen.
    var isMostlyInSight: Bool {
        let whole = element.frame
        return visible.width * visible.height >= whole.width * whole.height * 0.75
    }

    /// Whether it is a text that reaches past the edge of its key or its card. A
    /// painted sign always fits, and only the empty line around it can be taller.
    var runsOff: Bool {
        guard let card, element.isText, element.frame.isReal, !isPainted else { return false }
        return !card.holds(element.frame)
    }

    var isOnPage: Bool { depth > 0 }
    /// Whether it is in a row that scrolls sideways and may run past the edge.
    var isInRow: Bool { depth > 1 }
}

/// What can be seen from where an element is.
struct Outlook {
    /// The part of the screen that shows it.
    var window: CGRect
    /// The part of the screen that shows the page.
    let page: CGRect
    /// Identifier of a part to leave out, such as the screen behind a sheet.
    let hidden: String?
    var depth = 0
    var isPainted = false
    var isPart = false
    var card: CGRect?
}

extension XCUIElementSnapshot {
    var isText: Bool { elementType == .staticText }

    var isField: Bool { elementType == .textField || elementType == .textView }

    /// Something to tap. SwiftUI also lists a few nameless leftovers, and the
    /// audit reports every control without a name.
    var isControl: Bool {
        let kinds: [XCUIElement.ElementType] = [.button, .link, .switch, .textField, .textView, .popUpButton]
        return kinds.contains(elementType) && !label.isEmpty && !isPartOfIOS
    }

    var isWorthNaming: Bool { isText || isControl }

    /// A key, or one of the cards and trays that have a name.
    private var isCard: Bool {
        let isNamed = elementType == .other && !["", "screen", "painted"].contains(identifier)
        return (isControl || isNamed) && frame.isReal
    }

    /// What iOS adds to a sheet by itself.
    private var isPartOfIOS: Bool { label == "Sheet Grabber" || identifier == "PopoverDismissRegion" }

    func isScroller(named name: String) -> Bool { elementType == .scrollView && identifier == name }

    /// What a scroll view moves. Everything else in it is a scroll bar or refresh control.
    var scrolled: (any XCUIElementSnapshot)? {
        children.first {
            !$0.label.contains("scroll bar") && $0.first { $0.isWorthNaming && !$0.label.isEmpty } != nil
        }
    }

    /// The first element that fits, from the outside in.
    func first(where fits: (any XCUIElementSnapshot) -> Bool) -> (any XCUIElementSnapshot)? {
        if fits(self) { return self }
        for child in children {
            if let found = child.first(where: fits) { return found }
        }
        return nil
    }

    /// Every text inside this element.
    var texts: [any XCUIElementSnapshot] {
        children.flatMap { $0.isText ? [$0] : $0.texts }
    }

    /// This element and everything in it.
    func seen(from outlook: Outlook) -> [Seen] {
        if outlook.hidden != nil, identifier == outlook.hidden { return [] }
        let isPainted = outlook.isPainted || identifier == "painted"
        // An intersection can differ from the frame by a rounding error.
        let visible = outlook.window.contains(frame) ? frame : frame.intersection(outlook.window)
        let itself = Seen(
            element: self, visible: visible, depth: outlook.depth,
            isPainted: isPainted, isPart: outlook.isPart, card: outlook.card
        )
        var inside = outlook
        inside.isPainted = isPainted
        inside.isPart = outlook.isPart || isControl
        if isCard { inside.card = frame }
        if isScroller(named: "page") || isScroller(named: "sheet") {
            (inside.window, inside.depth) = (outlook.page, 1)
        } else if outlook.depth > 0, elementType == .scrollView {
            (inside.window, inside.depth) = (outlook.window.intersection(frame), outlook.depth + 1)
        }
        return [itself] + children.flatMap { $0.seen(from: inside) }
    }
}

extension CGRect {
    /// False for the frames of things that are listed and not there.
    var isReal: Bool { !isEmpty && !isNull && !isInfinite && minX.isFinite && minY.isFinite }

    /// Whether `other` lies in here, give or take half a point.
    func holds(_ other: CGRect) -> Bool {
        other.minX >= minX - 0.5 && other.maxX <= maxX + 0.5 && other.minY >= minY - 0.5 && other.maxY <= maxY + 0.5
    }
}
