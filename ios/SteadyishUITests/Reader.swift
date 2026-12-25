import UIKit
import XCTest

/// Somebody using the app.
@MainActor
struct Reader {
    enum TextSize: String {
        case standard = "UICTContentSizeCategoryL"
        /// The largest setting iOS has, about 3.1 times the standard size.
        case largest = "UICTContentSizeCategoryAccessibilityXXXL"
    }

    let app: XCUIApplication

    /// Set on the 320-point run, where the app draws itself in a small window.
    static let window = ProcessInfo.processInfo.environment["STEADYISH_TEST_WINDOW"]

    private let isPad = UIDevice.current.userInterfaceIdiom == .pad

    /// Opens the app with empty files.
    ///
    /// - Parameter feed: A signed guide to serve in place of the website.
    ///   Without one the app starts offline.
    init(text: TextSize = .standard, isStill: Bool = false, feed: SignedFeed? = nil) throws {
        app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", text.rawValue]
        var environment = ["STEADYISH_TEST_FRESH": "1"]
        environment["STEADYISH_TEST_WINDOW"] = Self.window
        if isStill { environment["STEADYISH_TEST_STILL"] = "1" }
        let file = FileManager.default.temporaryDirectory.appending(path: "guide.json")
        try? FileManager.default.removeItem(at: file)
        try feed?.envelope.write(to: file)
        environment["STEADYISH_TEST_FEED"] = file.path
        environment["STEADYISH_TEST_KEY"] = (feed?.publicKey ?? Data(count: 32)).base64EncodedString()
        app.launchEnvironment = environment
        app.launch()
        XCTAssertTrue(tab(.lifelines).waitForExistence(timeout: 60))
        if feed != nil { XCTAssertTrue(self.text(UIText.weeklyDrop).waitForExistence(timeout: 20)) }
    }

    /// Closes the app and opens it again with everything it kept.
    func comeBack() {
        app.terminate()
        app.launchEnvironment["STEADYISH_TEST_FRESH"] = nil
        app.launch()
        XCTAssertTrue(tab(.lifelines).waitForExistence(timeout: 60))
    }

    // MARK: Finding things

    func tab(_ tab: AppTab) -> XCUIElement { app.buttons["tab.\(tab.rawValue)"] }

    func button(_ title: String) -> XCUIElement { app.buttons[title].firstMatch }

    /// A plain lookup by name refuses anything longer than 128 characters.
    func text(_ words: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label == %@", words)).firstMatch
    }

    /// A text field. One that can wrap counts as a text view.
    func field(_ label: String) -> XCUIElement {
        let wrapping = app.textViews[label].firstMatch
        return wrapping.exists ? wrapping : app.textFields[label].firstMatch
    }

    /// Waits until the value of `element` contains `words`.
    func says(_ words: String, _ element: XCUIElement) -> Bool {
        let isSaid = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", words), object: element
        )
        return XCTWaiter().wait(for: [isSaid], timeout: 6) == .completed
    }

    var stone: XCUIElement { app.buttons["pocket-stone"].firstMatch }

    var sheet: XCUIElement { app.scrollViews["sheet"].firstMatch }

    /// The keys that never scroll: on the handle, or along the top of a sheet.
    private var bar: XCUIElement { app.otherElements[sheet.exists ? "bar" : "handle"].firstMatch }

    /// The key with 988 that is in reach now.
    var help: XCUIElement { bar.buttons[Stop.crisisButton].firstMatch }

    /// Takes one look at everything.
    func look() -> Sight {
        do {
            return Sight(try app.snapshot())
        } catch {
            XCTFail("cannot look at the app: \(error)")
            return Sight()
        }
    }

    // MARK: Doing things

    func open(_ tab: AppTab) {
        // An open reset has the handle to itself.
        if !self.tab(tab).exists { push(UIText.allResets) }
        XCTAssertTrue(self.tab(tab).waitForExistence(timeout: 10))
        self.tab(tab).tap()
        XCTAssertTrue(self.tab(tab).isSelected)
        scrollToTop()
    }

    /// Taps a key that never scrolls.
    func push(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let key = bar.buttons[title].firstMatch
        XCTAssertTrue(key.waitForExistence(timeout: 10), "no key \(title)", file: file, line: line)
        key.tap()
    }

    /// Scrolls to `element`, waits until the page is still, and taps.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        reveal(element, file: file, line: line)
        element.tap()
    }

    /// Opens a sheet from a key on the page.
    func openSheet(_ button: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(self.button(button), file: file, line: line)
        XCTAssertTrue(sheet.waitForExistence(timeout: 10), "no sheet after \(button)", file: file, line: line)
    }

    func openHelp(file: StaticString = #filePath, line: UInt = #line) {
        help.tap()
        XCTAssertTrue(text(UIText.crisisOffline).waitForExistence(timeout: 10), "no 988", file: file, line: line)
    }

    func closeSheet(file: StaticString = #filePath, line: UInt = #line) {
        push(UIText.close, file: file, line: line)
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "the sheet stayed", file: file, line: line)
    }

    /// Picks a palette, a text size or a thumb side.
    func choose(_ settings: String...) {
        scrollToTop()
        openSheet(UIText.comfort)
        for setting in settings {
            tap(button(setting))
            XCTAssertTrue(button(setting).isSelected, setting)
        }
        closeSheet()
    }

    /// Types a line and leaves the field.
    func type(_ words: String, into label: String) {
        tap(field(label))
        field(label).typeText(words)
        field(label).typeText("\n")
    }

    // MARK: Scrolling

    /// Scrolls until all of `element` is on the page, or its middle if it is
    /// taller than the page.
    func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // Something far away has no place yet, or does not exist. Then the page
        // goes down to its end, and if that was wrong, up again.
        _ = element.waitForExistence(timeout: 1)
        var direction: CGFloat = 1
        var ends = 0
        for _ in 0..<60 where ends < 3 {
            let sight = look()
            let area = tappable(sight)
            var away = direction * area.height
            if let frame = placeAtRest(element) {
                let isTall = frame.height > area.height - 16
                let isInside = isTall
                    ? area.minY...area.maxY ~= frame.midY
                    : frame.minY >= area.minY && frame.maxY <= area.maxY
                if isInside { return }
                away = isTall ? frame.midY - area.midY : nearest(frame, area)
            }
            scroll(by: min(max(away, -area.height * 0.7), area.height * 0.7), in: sight)
            if look().places == sight.places {
                ends += 1
                direction = -direction
            }
        }
        keepEvidence()
        XCTFail("could not scroll to \(element)\n\(onScreen())", file: file, line: line)
    }

    /// Moves the page up by `distance` points.
    ///
    /// The finger stays in the left margin, because in the middle it could start
    /// the Pocket Stone. It also stays away from the edges of the screen. The
    /// bottom one belongs to the swipe that leaves the app, and on an iPad a
    /// finger at the top moves the window and makes it smaller.
    func scroll(by distance: CGFloat, in sight: Sight? = nil) {
        let sight = sight ?? look()
        let (area, screen) = (sight.area, sight.screen)
        let top = max(area.minY + 12, screen.minY + (isPad ? 120 : 0))
        let bottom = min(area.maxY - 12, screen.maxY - (isPad ? 80 : 44))
        guard bottom - top > 40 else { return XCTFail("no room for a finger\n\(onScreen())") }
        // The first 10 points only tell iOS that this is a drag.
        let length = min(abs(distance) + 10, bottom - top)
        let x = area.minX + (isPad ? 18 : 7)
        let start = CGPoint(x: x, y: distance > 0 ? bottom : top)
        let end = CGPoint(x: x, y: distance > 0 ? bottom - length : top + length)
        point(start, screen)
            .press(forDuration: 0.02, thenDragTo: point(end, screen), withVelocity: 1200, thenHoldForDuration: 0.12)
    }

    func scrollToTop() {
        for _ in 0..<30 {
            let sight = look()
            // The keys in the first row are the first thing on every page.
            let about = sight.seen.first { $0.isOnPage && $0.element.isControl && $0.element.label == UIText.about }
            if let frame = about?.element.frame, sight.area.contains(frame) { return }
            scroll(by: -sight.area.height, in: sight)
        }
        XCTFail("never got to the top\n\(onScreen())")
    }

    /// Where `element` is once it stands still, or nil if it has no place.
    ///
    /// Two looks a moment apart. In a small iPad window the live frame and the
    /// frame in a snapshot never agree, so two snapshots are compared.
    @discardableResult
    func placeAtRest(_ element: XCUIElement) -> CGRect? {
        var last = place(of: element)
        for _ in 0..<15 {
            RunLoop.current.run(until: .now + 0.2)
            let now = place(of: element)
            if now == last { return now }
            last = now
        }
        return last
    }

    // MARK: Pieces

    /// What scrolled far away is still listed, at 0 or at infinity.
    private func place(of element: XCUIElement) -> CGRect? {
        guard element.exists, let frame = try? element.snapshot().frame, frame.isReal else { return nil }
        return frame
    }

    /// The visible part of the page without the lowest 40 points of the screen,
    /// where a tap can turn into the swipe that leaves the app.
    private func tappable(_ sight: Sight) -> CGRect {
        let area = sight.area
        let bottom = min(area.maxY, sight.screen.maxY - 40)
        return CGRect(x: area.minX, y: area.minY, width: area.width, height: max(0, bottom - area.minY))
    }

    /// The shortest way to bring `frame` into `area`, and 8 points more.
    private func nearest(_ frame: CGRect, _ area: CGRect) -> CGFloat {
        frame.minY < area.minY ? frame.minY - area.minY - 8 : frame.maxY - area.maxY + 8
    }

    private func point(_ point: CGPoint, _ screen: CGRect) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - screen.minX, dy: point.y - screen.minY))
    }

    /// A picture and the list of all elements, for the report.
    private func keepEvidence() {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        let elements = XCTAttachment(string: app.debugDescription)
        (picture.name, elements.name) = ("stuck", "stuck elements")
        XCTContext.runActivity(named: "Got stuck") { activity in
            for attachment in [picture, elements] {
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
        }
    }

    /// Every text and control in sight, for the message of a failed test.
    private func onScreen() -> String {
        let sight = look()
        let lines = sight.seen.filter { $0.element.isWorthNaming && !$0.visible.isEmpty }.map { seen in
            let (element, kind) = (seen.element, seen.element.isText ? "text" : "control")
            return "\(kind) \"\(element.label.prefix(40))\" \(element.frame.integral)"
        }
        return "screen \(sight.screen), page in sight \(sight.area)\n" + lines.prefix(60).joined(separator: "\n")
    }
}
