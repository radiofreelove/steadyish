import XCTest

/// Uses the app the way a reader would. The first run has no connection.
@MainActor
final class ReaderJourneyTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testHelpIsOneTapAwayWithNoSignal() throws {
        let reader = try Reader()
        XCTAssertTrue(reader.text(UIText.bundledGuide).waitForExistence(timeout: 10))
        for tab in AppTab.allCases {
            reader.open(tab)
            reader.openSheet(Stop.crisisButton)
            XCTAssertTrue(reader.text(UIText.emergency).exists)
            XCTAssertTrue(reader.text("988").exists)
            XCTAssertTrue(reader.text("888-793-9355").exists)
            reader.closeSheet()
        }
    }

    func testTheWeeklyDropHasAnEnd() throws {
        let cards = try SignedFeed.weeklyDrop()
        let feed = try SignedFeed(publishedAt: .now) { $0["weekly_drop"] = cards }
        let reader = try Reader(feed: feed)
        XCTAssertTrue(reader.text(UIText.weeklyDrop).waitForExistence(timeout: 20))
        for _ in cards { reader.tap(reader.button(UIText.markRead)) }
        reader.reveal(reader.text(AppCopy.weeklyDropEnd))
        reader.tap(reader.button(UIText.showDropAgain))
        let headline = try XCTUnwrap(cards.first?["headline"] as? String)
        reader.reveal(reader.text(headline))
    }

    func testASavedProgramIsStillThereAfterARestart() throws {
        let reader = try Reader()
        let program = try Stop.guide().lifelines[0]
        reader.tap(reader.button("\(UIText.save), \(program.name)"))
        reader.reveal(reader.button("\(UIText.saved), \(program.name)"))
        reader.comeBack()
        reader.tap(reader.button(UIText.openSaved.filling(1)))
        XCTAssertTrue(reader.app.scrollViews["sheet"].staticTexts[program.name].waitForExistence(timeout: 10))
    }

    func testFiltersAndKidsPrograms() throws {
        let reader = try Reader()
        let guide = try Stop.guide()
        let kids = try XCTUnwrap(guide.lifelines.first { $0.kidsOnly })
        let category = LifelineCategory.kidsAtHome
        XCTAssertFalse(reader.button(category.label).exists)
        reader.tap(reader.app.switches[AppCopy.kidsToggleLabel].firstMatch)
        XCTAssertTrue(reader.button(category.label).waitForExistence(timeout: 5))
        let money = try XCTUnwrap(guide.lifelines.first { $0.category == .houseAndMeals })
        reader.tap(reader.button(LifelineCategory.houseAndMeals.label))
        reader.reveal(reader.text(money.name))
        XCTAssertFalse(reader.text(kids.name).exists)
    }

    func testThePacerRunsWithAndWithoutAThumb() throws {
        let reader = try Reader()
        try Stop.reset.visit(reader)
        reader.reveal(reader.stone)
        XCTAssertTrue(reader.says(UIText.holdToStart, reader.stone))
        reader.tap(reader.button(UIText.startHandsFree))
        XCTAssertTrue(reader.says(UIText.breathCount.filling(1, 9), reader.stone))
        reader.tap(reader.button(UIText.pausePacer))
        XCTAssertTrue(reader.says(UIText.paused, reader.stone))
        reader.tap(reader.button(UIText.startOver))
        XCTAssertTrue(reader.says(UIText.holdToStart, reader.stone))

        reader.reveal(reader.stone)
        // Its width follows the words below it, so only the height counts.
        let before = reader.stone.frame
        reader.stone.press(forDuration: 2.5)
        XCTAssertTrue(reader.says(UIText.paused, reader.stone))
        XCTAssertEqual(reader.stone.frame.minY, before.minY, "the page moved under the thumb")
        XCTAssertEqual(reader.stone.frame.height, before.height, "the words changed the layout")

        reader.tap(reader.button(UIText.allResets))
        XCTAssertTrue(reader.text(UIText.resetsLead).waitForExistence(timeout: 5))
    }

    func testEveryWordCanBeRead() throws {
        let reader = try Reader()
        try Stop.reset.visit(reader)
        reader.reveal(reader.text(UIText.noRecording))
        reader.reveal(reader.button(UIText.readAloud))
        let fold = reader.button(UIText.transcript)
        XCTAssertEqual(fold.value as? String, UIText.folded)
        reader.tap(fold)
        XCTAssertEqual(fold.value as? String, UIText.unfolded)
        for words in try Stop.guide().resets[0].paragraphs { reader.reveal(reader.text(words)) }
    }

    func testTodaysCardAndItsUndo() throws {
        let reader = try Reader()
        reader.open(.shield)
        reader.type("Refill the anti-nausea script", into: UIText.urgentFirst)
        reader.field(UIText.urgentFirst).typeText("\n")
        let done = reader.app.switches["Refill the anti-nausea script"].firstMatch
        XCTAssertEqual(done.value as? String, "0")
        reader.tap(done)
        XCTAssertEqual(done.value as? String, "1")
        reader.tap(reader.button(UIText.resetTomorrow))
        XCTAssertTrue(reader.text(UIText.cardCleared).waitForExistence(timeout: 5))
        XCTAssertFalse(done.exists)
        reader.tap(reader.button(UIText.undo))
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        reader.comeBack()
        reader.open(.shield)
        XCTAssertTrue(done.waitForExistence(timeout: 5))
    }

    func testATextIsFilledInAndCopied() throws {
        let reader = try Reader()
        try Stop.texts.visit(reader)
        reader.type("Dana", into: UIText.theirName)
        reader.field(UIText.theirName).typeText("\n")
        let script = try XCTUnwrap(Stop.guide().shieldScripts.first { $0.body.contains("[Name]") })
        let filled = FilledScript(body: script.body, values: [.name: "Dana"]).text
        reader.reveal(reader.text(filled))
        reader.tap(reader.button("\(UIText.copyText), \(script.title)"))
        reader.reveal(reader.text(AppCopy.scriptCopied))
        XCTAssertTrue(reader.button("\(UIText.shareText), \(script.title)").exists)
    }

    func testAnotherQuestionForTheTwoOfYou() throws {
        let reader = try Reader()
        try Stop.stillUs.visit(reader)
        let titles = try Stop.guide().stillUsPrompts.map(\.title)
        func shown() -> String? { titles.first { reader.text($0).exists } }
        let first = shown()
        XCTAssertNotNil(first)
        reader.tap(reader.button(UIText.anotherPrompt))
        XCTAssertNotNil(shown())
        XCTAssertNotEqual(shown(), first)
    }

    func testComfortSettingsTakeEffectAndStay() throws {
        let reader = try Reader()
        let lead = reader.text(UIText.lifelinesLead)
        let small = lead.frame.height
        XCTAssertGreaterThan(reader.button(Stop.crisisButton).frame.midX, reader.button(UIText.about).frame.midX)
        reader.choose(PaletteID.evening.label, UIText.sizeLargest, UIText.leftThumb)
        for isRestarted in [false, true] {
            if isRestarted { reader.comeBack() }
            XCTAssertGreaterThan(lead.frame.height, small * 1.3)
            XCTAssertLessThan(reader.button(Stop.crisisButton).frame.midX, reader.button(UIText.about).frame.midX)
            let page = reader.visibleArea
            let canvas = try Pixels().color(at: CGPoint(x: page.minX + 5, y: page.midY + 5))
            XCTAssertLessThan(Pixels.contrast(canvas, PaletteID.evening.colors.canvas), 1.15)
        }
    }

    func testAboutHoldsTheDedicationAndTheCompanion() throws {
        let reader = try Reader()
        reader.openSheet(UIText.about)
        reader.reveal(reader.text(UIText.aboutCare))
        reader.reveal(reader.text(AppCopy.companionNod))
        reader.reveal(reader.text(AppCopy.dedicationHeader))
        reader.reveal(reader.text(AppCopy.dedicationBody))
    }
}

/// Three careful passes over every screen and sheet.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = true }

    func testStandardText() throws {
        let reader = try Reader()
        let audit = Audit(reader: reader, test: self)
        var suspects: [Stop: [String: CGFloat]] = [:]
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check(stop.rawValue)
            try checkFrames(reader, stop)
            suspects[stop] = audit.takeSuspects()
            stop.leave(reader)
        }
        try checkGrowth(of: suspects.filter { !$1.isEmpty })
    }

    func testLargestText() throws {
        let reader = try Reader(text: .largest)
        let audit = Audit(reader: reader, test: self)
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check("\(stop.rawValue) at 3.1x", skipping: .dynamicType)
            try checkFrames(reader, stop)
            stop.leave(reader)
        }
    }

    /// Dark, still and with extra contrast.
    func testEveningWithoutMotion() throws {
        let reader = try Reader(isStill: true)
        reader.choose(PaletteID.eveningHighContrast.label)
        let audit = Audit(reader: reader, test: self)
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check("\(stop.rawValue) in the evening", skipping: [.dynamicType, .textClipped])
            stop.leave(reader)
        }
    }

    /// Nothing runs off the side, no control is too small for a thumb, and no
    /// two controls overlap.
    private func checkFrames(_ reader: Reader, _ stop: Stop) throws {
        let (page, screen) = (reader.visibleArea, reader.app.frame)
        let shown = try reader.everything().filter {
            !$0.element.frame.isEmpty && $0.element.label != "Sheet Grabber"
        }
        XCTAssertTrue(shown.contains(where: \.isOnPage), "\(stop.rawValue): no page")
        XCTAssertGreaterThan(reader.page.frame.minY, screen.minY + 20, "\(stop.rawValue) reaches behind the clock")
        for seen in shown where seen.element.isText || seen.element.isControl {
            let (element, area) = (seen.element, seen.isOnPage ? page : screen)
            XCTAssertGreaterThanOrEqual(element.frame.minX, area.minX - 0.5, "\(stop.rawValue): \(element.label)")
            XCTAssertLessThanOrEqual(element.frame.maxX, area.maxX + 0.5, "\(stop.rawValue): \(element.label)")
        }
        // A row that scrolls out of sight ends at the edge of the page.
        let controls = shown.filter(\.element.isControl).map { seen in
            let frame = seen.element.frame
            return (element: seen.element, visible: frame.intersection(seen.isOnPage ? page : screen))
        }
        for (index, control) in controls.enumerated() {
            let (label, frame) = (control.element.label, control.element.frame)
            XCTAssertGreaterThanOrEqual(frame.height, 47.5, "\(stop.rawValue): \(label)")
            XCTAssertGreaterThanOrEqual(frame.width, 47.5, "\(stop.rawValue): \(label)")
            for other in controls[(index + 1)...] {
                let shared = control.visible.intersection(other.visible)
                XCTAssertTrue(
                    shared.isNull || shared.width < 1 || shared.height < 1,
                    "\(stop.rawValue): \(label) overlaps \(other.element.label)"
                )
            }
        }
    }

    /// Apple's text size check cannot see through a font that the app sizes
    /// itself, so this looks at the result. Large text pushes most suspects off
    /// the first screen. Chips never turn up, because they become a menu.
    private func checkGrowth(of suspects: [Stop: [String: CGFloat]]) throws {
        guard !suspects.isEmpty else { return }
        let reader = try Reader(text: .largest)
        for stop in Stop.allCases {
            guard var small = suspects[stop] else { continue }
            let count = small.count
            try stop.visit(reader)
            for _ in 0..<8 where !small.isEmpty {
                for element in try reader.everything().map(\.element) where !element.frame.isEmpty {
                    if element.identifier.hasPrefix("tab.") { continue }
                    guard let before = small.removeValue(forKey: element.label) else { continue }
                    XCTAssertGreaterThan(element.frame.height, before * 1.35, "\(stop.rawValue): \(element.label)")
                }
                reader.scroll(by: reader.visibleArea.height * 0.7)
            }
            XCTAssertLessThan(small.count, count, "\(stop.rawValue): found none of \(small.keys)")
            stop.leave(reader)
        }
    }
}

/// The ten pictures for the App Store, made from the guide in the app.
@MainActor
final class StoreScreenshotTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testTenScreenshots() throws {
        let reader = try Reader()
        reader.waitForRest(reader.text(UIText.lifelinesLead))
        shoot("01-lifelines")
        try Stop.program.visit(reader)
        shoot("02-the-catch")
        Stop.program.leave(reader)
        reader.open(.resets)
        shoot("03-resets")

        reader.open(.shield)
        reader.type("Refill the anti-nausea script", into: UIText.urgentFirst)
        reader.type("Call about the claim number", into: UIText.urgentSecond)
        reader.type("Pick up the dry cleaning", into: UIText.delegateHint)
        reader.type("The laundry mountain", into: UIText.leaveHint)
        reader.field(AppCopy.triageDropLabel).typeText("\n")
        reader.tap(reader.app.switches["Refill the anti-nausea script"].firstMatch)
        reader.scrollToTop()
        shoot("04-two-things-today")
        try Stop.texts.visit(reader)
        reader.type("Dana", into: UIText.theirName)
        reader.field(UIText.theirName).typeText("\n")
        let script = try XCTUnwrap(Stop.guide().shieldScripts.first { $0.category == .shuttingDownUnsolicitedCures })
        reader.reveal(reader.button("\(UIText.copyText), \(script.title)"))
        shoot("05-a-text-to-copy")
        try Stop.stillUs.visit(reader)
        shoot("06-still-us")
        try Stop.crisis.visit(reader)
        shoot("07-a-real-human")
        Stop.crisis.leave(reader)

        reader.choose(PaletteID.evening.label)
        try Stop.reset.visit(reader)
        reader.reveal(reader.stone)
        reader.tap(reader.button(UIText.startHandsFree))
        RunLoop.current.run(until: .now + 1.5)
        shoot("08-pocket-stone")
        reader.tap(reader.button(UIText.pausePacer))
        reader.tap(reader.button(UIText.transcript))
        shoot("09-every-word")
        reader.openSheet(UIText.comfort)
        shoot("10-comfort")
    }

    private func shoot(_ name: String) {
        RunLoop.current.run(until: .now + 0.6)
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }
}
