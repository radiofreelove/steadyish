import XCTest

/// Everything on the screen at one moment.
///
/// Asking an element for its frame takes a look at the whole app each time, so
/// this takes one look and keeps it.
@MainActor
struct Sight {
    let screen: CGRect
    /// The part of the page that nothing covers.
    ///
    /// A page goes on behind the round corners of a handle below it. A handle at
    /// the side covers nothing.
    let area: CGRect
    /// Everything on the open sheet, or on the screen if none is open.
    let seen: [Seen]

    /// Nothing, for when the app did not answer.
    init() { (screen, area, seen) = (.zero, .zero, []) }

    init(_ app: any XCUIElementSnapshot) {
        screen = app.frame
        let sheet = app.first { $0.isScroller(named: "sheet") }
        let page = (sheet ?? app.first { $0.isScroller(named: "page") })?.frame.intersection(app.frame) ?? .zero
        let keyboard = app.first { $0.elementType == .keyboard }
        let handle = sheet == nil ? app.first { $0.identifier == "handle" } : nil
        let tops = [keyboard, handle].compactMap { $0?.frame }
            .filter { $0.isReal && $0.minX < page.midX && $0.maxX > page.midX }
            .map(\.minY)
        let bottom = min(page.maxY, tops.min() ?? page.maxY)
        area = page.isReal
            ? CGRect(x: page.minX, y: page.minY, width: page.width, height: max(0, bottom - page.minY))
            : .zero
        seen = app.seen(in: app.frame, page: area, without: sheet == nil ? nil : "screen")
    }

    /// The words and keys in sight and where they are. The list changes whenever
    /// the page moves.
    var places: [String] {
        seen.filter { $0.isOnPage && $0.element.isWorthNaming && !$0.visible.isEmpty }
            .map { "\($0.element.label) \($0.element.frame.integral)" }
    }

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

    var isOnPage: Bool { depth > 0 }
    /// Whether it is in a row that scrolls sideways and may run past the edge.
    var isInRow: Bool { depth > 1 }
}

extension XCUIElementSnapshot {
    var isText: Bool { elementType == .staticText }

    /// Something to tap. SwiftUI also lists a few nameless leftovers, and the
    /// audit reports every control without a name.
    var isControl: Bool {
        let kinds: [XCUIElement.ElementType] = [.button, .link, .switch, .textField, .textView, .popUpButton]
        return kinds.contains(elementType) && !label.isEmpty && !isPartOfIOS
    }

    var isWorthNaming: Bool { isText || isControl }

    /// What iOS adds to a sheet by itself.
    private var isPartOfIOS: Bool { label == "Sheet Grabber" || identifier == "PopoverDismissRegion" }

    func isScroller(named name: String) -> Bool { elementType == .scrollView && identifier == name }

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
    ///
    /// - Parameters:
    ///   - window: The part of the screen that shows this element.
    ///   - page: The part of the screen that shows the page.
    ///   - hidden: Identifier of a part to leave out, such as the screen behind a
    ///     sheet.
    func seen(in window: CGRect, page: CGRect, without hidden: String?, depth: Int = 0) -> [Seen] {
        if hidden != nil, identifier == hidden { return [] }
        let itself = Seen(element: self, visible: frame.intersection(window), depth: depth)
        var (window, inside) = (window, depth)
        if isScroller(named: "page") || isScroller(named: "sheet") {
            (window, inside) = (page, 1)
        } else if depth > 0, elementType == .scrollView {
            (window, inside) = (window.intersection(frame), depth + 1)
        }
        return [itself] + children.flatMap { $0.seen(in: window, page: page, without: hidden, depth: inside) }
    }
}

extension CGRect {
    /// False for the frames of things that are listed and not there.
    var isReal: Bool { !isEmpty && !isNull && !isInfinite && minX.isFinite && minY.isFinite }
}
