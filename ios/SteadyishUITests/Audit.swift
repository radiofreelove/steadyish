import XCTest

/// Apple's accessibility audit, one kind of check at a time.
///
/// Three of its checks guess from a picture, and on iOS 26 they guess wrong
/// about custom fonts and capped headlines. Each of their complaints is
/// measured here, and only a measured problem fails the test.
@MainActor
final class Audit {
    private let reader: Reader
    private let test: XCTestCase
    /// Height of each text that, says the audit, does not follow the text size.
    private var suspects: [String: CGFloat] = [:]

    static let everything: [(XCUIAccessibilityAuditType, String)] = [
        (.sufficientElementDescription, "description"),
        (.trait, "trait"),
        (.hitRegion, "hit region"),
        (.elementDetection, "element detection"),
        (.contrast, "contrast"),
        (.textClipped, "clipped text"),
        (.dynamicType, "text size"),
    ]

    init(reader: Reader, test: XCTestCase) {
        self.reader = reader
        self.test = test
    }

    /// Hands over the suspects of one page and starts the next with none.
    func takeSuspects() -> [String: CGFloat] {
        defer { suspects = [:] }
        return suspects
    }

    /// Checks what is on the screen now.
    func check(_ page: String, skipping skipped: XCUIAccessibilityAuditType = []) throws {
        for (type, name) in Self.everything where !skipped.contains(type) {
            var issues: [XCUIAccessibilityAuditIssue] = []
            try run(type, on: "\(page), \(name)") { issues.append($0) }
            if issues.isEmpty { continue }
            let (pixels, area) = (try Pixels(), reader.visibleArea)
            let problems = issues.compactMap { judge($0, pixels, in: area) }
            if !problems.isEmpty {
                let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                picture.name = "\(page), \(name)"
                picture.lifetime = .keepAlways
                test.add(picture)
                XCTFail("\(page), \(name):\n" + problems.joined(separator: "\n"))
            }
        }
    }

    /// Runs one check. The audit gives up after 15 seconds with error -56, and
    /// on iOS 26 it can hang at one scroll position, so the page moves a little
    /// before each new try.
    private func run(
        _ type: XCUIAccessibilityAuditType, on what: String,
        _ note: @escaping (XCUIAccessibilityAuditIssue) -> Void
    ) throws {
        for attempt in 1...4 {
            do {
                try reader.app.performAccessibilityAudit(for: type) { issue in
                    note(issue)
                    return true
                }
                return
            } catch let error as NSError where error.code == -56 {
                print("audit timed out: \(what), try \(attempt)")
                reader.scroll(by: attempt.isMultiple(of: 2) ? -60 : 60)
            }
        }
        XCTFail("\(what): the audit never finished")
    }

    /// Says what is wrong, or nil if a measurement clears it.
    private func judge(
        _ issue: XCUIAccessibilityAuditIssue, _ pixels: Pixels, in area: CGRect
    ) -> String? {
        guard let element = issue.element else {
            // Nothing to look at: usually a line of the grid or the ring.
            return issue.auditType == .elementDetection ? nil : issue.compactDescription
        }
        let frame = element.frame
        let name = "\"\(element.label.prefix(60))\" at \(frame.integral)"
        let shown = frame.intersection(area.isEmpty ? frame : area)
        switch issue.auditType {
        case .contrast:
            // Half a line at the edge of the page says nothing.
            guard !shown.isNull, shown.height > 12 else { return nil }
            let ratio = pixels.contrast(in: shown)
            return ratio >= 4.5 ? nil : "\(name) has contrast \(ratio)"
        case .textClipped:
            guard !shown.isNull, shown == frame else { return nil }
            let words = element.elementType == .staticText ? frame : frame.insetBy(dx: 7, dy: 7)
            return pixels.isCut(at: words) ? "\(name) is cut off" : nil
        case .dynamicType:
            // The dock stays small and shows a large preview on a long press.
            if !element.identifier.hasPrefix("tab.") { suspects[element.label] = frame.height }
            return nil
        default:
            return "\(name): \(issue.compactDescription)"
        }
    }
}

// MARK: - Frames

/// One element, and whether it scrolls with the page.
struct Seen {
    let element: any XCUIElementSnapshot
    let isOnPage: Bool
}

extension XCUIElementSnapshot {
    /// This element and everything below it, without the insides of sideways
    /// scrollers, which may run past the edge.
    ///
    /// - Parameter hidden: Identifier of a part to leave out, such as the
    ///   screen behind a sheet.
    func seen(without hidden: String?, isOnPage: Bool = false) -> [Seen] {
        if identifier == hidden, hidden != nil { return [] }
        let itself = Seen(element: self, isOnPage: isOnPage)
        if isOnPage, elementType == .scrollView { return [itself] }
        let scrolls = isOnPage || ["page", "sheet"].contains(identifier)
        return [itself] + children.flatMap { $0.seen(without: hidden, isOnPage: scrolls) }
    }

    var isText: Bool { elementType == .staticText }

    /// Something to tap. SwiftUI also lists a few nameless leftovers, and the
    /// audit reports every control without a name.
    var isControl: Bool {
        let kinds: [XCUIElement.ElementType] = [.button, .link, .switch, .textField, .textView, .popUpButton]
        return kinds.contains(elementType) && !label.isEmpty
    }
}
