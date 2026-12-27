import XCTest

/// Apple's accessibility audit, one kind of check at a time.
///
/// Three of its checks guess from a picture, and on iOS 26 they guess wrong
/// about letters that an app sizes itself. Each of their complaints is measured
/// here, and only a measured problem fails the test.
@MainActor
final class Audit {
    private let reader: Reader
    private let test: XCTestCase
    private let start = Date.now
    /// What happened when, for the report.
    private var diary: [String] = []
    /// Each text that, says the audit, does not follow the text size, and how
    /// high it has to be at the largest one.
    private var suspects: [String: CGFloat] = [:]

    private static let checks: [(XCUIAccessibilityAuditType, String)] = [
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

    /// Takes a picture of what is on the screen now, and checks it.
    func check(_ page: String, for types: XCUIAccessibilityAuditType) throws {
        keepPicture(page)
        for (type, name) in Self.checks where types.contains(type) {
            var issues: [XCUIAccessibilityAuditIssue] = []
            try run(type, on: "\(page), \(name)") { issues.append($0) }
            note("\(page), \(name): \(issues.count)")
            if issues.isEmpty { continue }
            let (pixels, sight) = (try Pixels(), reader.look())
            let problems = issues.compactMap { judge($0, pixels, sight) }
            if !problems.isEmpty {
                keepPicture("\(page), \(name)")
                XCTFail("\(page), \(name):\n" + problems.joined(separator: "\n"))
            }
        }
    }

    /// Adds the diary to the report.
    func finish() {
        let text = XCTAttachment(string: diary.joined(separator: "\n"))
        text.name = "diary"
        text.lifetime = .keepAlways
        test.add(text)
    }

    /// Runs one check. The audit gives up after 15 seconds with error -56, and
    /// on iOS 26 it can hang at one scroll position, so the page moves a little
    /// before each new try.
    private func run(
        _ type: XCUIAccessibilityAuditType, on what: String,
        _ keep: @escaping (XCUIAccessibilityAuditIssue) -> Void
    ) throws {
        for attempt in 1...4 {
            do {
                try reader.app.performAccessibilityAudit(for: type) { issue in
                    keep(issue)
                    return true
                }
                return
            } catch let error as NSError where error.code == -56 {
                note("\(what): timed out, try \(attempt)")
                let step: CGFloat = reader.look().offset > 140 && attempt == 3 ? -200 : 70
                reader.scroll(Aim(by: step))
            }
        }
        XCTFail("\(what): the audit never finished")
    }

    /// Says what is wrong, or nil if a measurement clears it.
    private func judge(_ issue: XCUIAccessibilityAuditIssue, _ pixels: Pixels, _ sight: Sight) -> String? {
        guard let element = issue.element else {
            // Usually a drawing. There is nothing to measure.
            note("  no element: \(issue.compactDescription)")
            return nil
        }
        let seen = sight.find(element.label, near: element.frame)
        let frame = seen?.element.frame ?? element.frame
        let (shown, isCovered) = (seen?.visible ?? frame, seen?.isCovered ?? false)
        let name = "\"\(element.label.prefix(60))\" at \(frame.integral)"
        note("  \(name): \(issue.compactDescription)")
        switch issue.auditType {
        case .contrast:
            // The stone is a picture, and the tests of the design measure its
            // colors. Of a row that has slid under the keys at the top or the
            // dock, only the feet of a few letters may be left.
            guard element.identifier != "pocket-stone", shown.height > 12, shown.width > 12,
                  seen?.isMostlyInSight ?? true else { return nil }
            let ratio = pixels.contrast(in: shown)
            // All that is in sight may be the empty rim of a key.
            let isBlank = isCovered && ratio < 1.5
            return ratio >= 4.5 || isBlank ? nil : "\(name) has contrast \(ratio)"
        case .textClipped:
            // Tall letters can touch the edge of their own line, and SwiftUI does
            // not cut them there. The edge of a key or a card does.
            return seen?.runsOff == true ? "\(name) is cut off" : nil
        case .dynamicType:
            if let seen { suspect(seen) }
            return nil
        default:
            return "\(name): \(issue.compactDescription)"
        }
    }

    /// Remembers how high the words of an element have to get.
    ///
    /// The keys on the dock and at the top grow a little and show a large
    /// preview on a long press. A title that is painted from wall to wall is as
    /// large as it can be.
    private func suspect(_ seen: Seen) {
        guard seen.isOnPage, !seen.isPainted else { return }
        let element = seen.element
        let inside = element.texts
        // A key without words has a drawing on it.
        let words = inside.isEmpty && element.elementType != .button ? [element] : inside
        for word in words {
            // iOS can list words with the height of their whole key. That has
            // room to spare, so it gets higher only when they outgrow it.
            let isWholeKey = element.isControl && word.frame.height >= element.frame.height
            suspects[word.label] = word.frame.height * (isWholeKey ? 1 : 1.35)
        }
    }

    private func note(_ line: String) {
        diary.append("\(Int(Date.now.timeIntervalSince(start))) s  \(line)")
    }

    private func keepPicture(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        test.add(picture)
    }
}
