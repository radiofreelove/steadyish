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

    func text(_ words: String) -> XCUIElement { app.staticTexts[words].firstMatch }

    /// A text field. One that can wrap counts as a text view.
    func field(_ label: String) -> XCUIElement {
        let kinds = [XCUIElement.ElementType.textField, .textView].map { NSNumber(value: $0.rawValue) }
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND elementType IN %@", label, kinds))
            .firstMatch
    }

    /// Waits until the value of `element` contains `words`.
    func says(_ words: String, _ element: XCUIElement) -> Bool {
        let isSaid = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", words), object: element
        )
        return XCTWaiter().wait(for: [isSaid], timeout: 6) == .completed
    }

    var stone: XCUIElement { app.buttons["pocket-stone"].firstMatch }

    /// The page being read: a sheet if one is open, else the open tab.
    var page: XCUIElement {
        let sheet = app.scrollViews["sheet"].firstMatch
        return sheet.exists ? sheet : app.scrollViews["page"].firstMatch
    }

    /// The part of the page between the bars.
    var visibleArea: CGRect {
        let (page, screen) = (page, app.otherElements["screen"].firstMatch)
        let isSheet = page.identifier == "sheet"
        return page.frame.intersection(!isSheet && screen.exists ? screen.frame : app.frame)
    }

    /// Everything a screen reader finds right now.
    func everything() throws -> [any XCUIElementSnapshot] {
        try app.snapshot().flattened()
    }

    // MARK: Doing things

    func open(_ tab: AppTab) {
        self.tab(tab).tap()
        XCTAssertTrue(self.tab(tab).isSelected)
        scrollToTop()
    }

    /// Scrolls to `element`, waits until the page is still, and taps.
    func tap(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        reveal(element, file: file, line: line)
        element.tap()
    }

    /// Opens a sheet from the buttons that are always there.
    func openSheet(_ button: String) {
        tap(self.button(button))
        XCTAssertTrue(app.scrollViews["sheet"].firstMatch.waitForExistence(timeout: 10))
    }

    func closeSheet() {
        tap(button(UIText.close))
        XCTAssertTrue(app.scrollViews["sheet"].firstMatch.waitForNonExistence(timeout: 10))
    }

    /// Picks a palette, a text size or a thumb side.
    func choose(_ settings: String...) {
        openSheet(UIText.comfort)
        for setting in settings {
            tap(button(setting))
            XCTAssertTrue(button(setting).isSelected)
        }
        closeSheet()
    }

    func type(_ words: String, into label: String) {
        tap(field(label))
        field(label).typeText(words)
    }

    /// Scrolls until all of `element` is on the page, or its top half if it is
    /// taller than the page. Elements far down may not exist until they are near.
    func reveal(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<40 {
            guard element.waitForExistence(timeout: 0.5) else {
                scroll(by: visibleArea.height * 0.7)
                continue
            }
            waitForRest(element)
            let (area, frame) = (visibleArea, element.frame)
            // Buttons in the bars are always in reach.
            if !page.frame.intersects(frame), !area.isEmpty, isInBar(element) { return }
            if area.contains(CGPoint(x: area.midX, y: frame.midY)),
               frame.minY >= area.minY || frame.height > area.height,
               frame.maxY <= area.maxY || frame.height > area.height { return }
            let away = frame.height > area.height ? frame.midY - area.midY : nearest(frame, area)
            scroll(by: min(max(away, -area.height * 0.7), area.height * 0.7))
        }
        XCTFail("could not scroll to \(element)", file: file, line: line)
    }

    /// Moves the page up by `distance` points. The finger starts in the left
    /// margin, because a touch in the middle could start the Pocket Stone.
    func scroll(by distance: CGFloat) {
        let area = visibleArea
        let start = CGPoint(x: area.minX + 8, y: distance > 0 ? area.maxY - 12 : area.minY + 12)
        let end = CGPoint(x: start.x, y: start.y - distance)
        point(start).press(forDuration: 0.02, thenDragTo: point(end), withVelocity: 1200, thenHoldForDuration: 0.12)
    }

    func scrollToTop() {
        for _ in 0..<12 where page.exists {
            let before = topmost
            scroll(by: -visibleArea.height * 0.8)
            if topmost == before { return }
        }
    }

    /// Two snapshots a moment apart. In a small iPad window the live frame and
    /// the frame in a snapshot never agree, so two snapshots are compared.
    func waitForRest(_ element: XCUIElement) {
        for _ in 0..<15 {
            guard let before = try? element.snapshot().frame else { return }
            RunLoop.current.run(until: .now + 0.2)
            if let after = try? element.snapshot().frame, after == before { return }
        }
    }

    // MARK: Pieces

    private func isInBar(_ element: XCUIElement) -> Bool {
        app.otherElements["screen"].firstMatch.frame.contains(element.frame)
    }

    /// The first words on the page, which move whenever the page does.
    private var topmost: CGRect {
        (try? page.staticTexts.firstMatch.snapshot().frame) ?? .null
    }

    /// The shortest way to bring `frame` into `area`, and 8 points more.
    private func nearest(_ frame: CGRect, _ area: CGRect) -> CGFloat {
        frame.minY < area.minY ? frame.minY - area.minY - 8 : frame.maxY - area.maxY + 8
    }

    private func point(_ point: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: point.x - app.frame.minX, dy: point.y - app.frame.minY))
    }
}
