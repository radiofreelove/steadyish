import XCTest

/// Uses the app the way a reader would. Most of these have no connection.
@MainActor
final class ReaderJourneyTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    func testHelpIsOneTapAwayWithNoSignal() throws {
        let reader = try Reader()
        XCTAssertTrue(reader.text(UIText.bundledGuide).waitForExistence(timeout: 10))
        for stop in [Stop.lifelines, .resets, .reset, .today, .comfort] {
            try stop.visit(reader)
            // It stays in reach however far somebody has scrolled.
            reader.scroll(Aim(across: reader.look().area, isUp: false))
            reader.openHelp()
            for words in ["988", "888-793-9355", UIText.emergency] {
                XCTAssertTrue(reader.sheet.staticTexts[words].exists, "\(words), from \(stop.rawValue)")
            }
            reader.closeSheet()
            // From inside another sheet, closing the card leads back to the page.
            if stop != .comfort { stop.leave(reader) }
        }
    }

    func testTheWeeklyDropHasAnEnd() throws {
        let headlines = SignedFeed.headlines
        let count = headlines.count
        let reader = try Reader(feed: .withDrop())
        for number in [count, 1] {
            let tab = reader.button(UIText.cardOf.filling(number, count))
            reader.tap(tab)
            XCTAssertTrue(tab.isSelected)
            reader.reveal(reader.text(headlines[number - 1]))
        }
        for _ in headlines { reader.tap(reader.button(UIText.markRead)) }
        reader.reveal(reader.text(AppCopy.weeklyDropEnd))
        reader.tap(reader.button(UIText.showDropAgain))
        reader.reveal(reader.text(headlines[0]))
    }

    func testASavedProgramIsStillThereAfterARestart() throws {
        let reader = try Reader()
        let program = try Stop.guide().lifelines[0]
        reader.tap(reader.button("\(UIText.save), \(program.name)"))
        reader.reveal(reader.button("\(UIText.saved), \(program.name)"))
        reader.comeBack()
        reader.openSheet(UIText.openSaved.filling(1))
        XCTAssertTrue(reader.sheet.staticTexts[program.name].waitForExistence(timeout: 10))
    }

    func testSavedSheetUnsaveAndUndo() throws {
        let reader = try Reader()
        let program = try Stop.guide().lifelines[0]
        reader.tap(reader.button("\(UIText.save), \(program.name)"))
        reader.openSheet(UIText.openSaved.filling(1))
        XCTAssertTrue(reader.sheet.staticTexts[program.name].waitForExistence(timeout: 10))
        reader.tap(reader.sheet.buttons["\(UIText.saved), \(program.name)"].firstMatch)
        let notice = "Removed \(program.name)."
        XCTAssertTrue(reader.sheet.staticTexts[notice].waitForExistence(timeout: 5))
        XCTAssertFalse(reader.sheet.staticTexts[program.name].exists)
        reader.tap(reader.sheet.buttons[UIText.undo].firstMatch)
        XCTAssertTrue(reader.sheet.staticTexts[program.name].waitForExistence(timeout: 5))
        XCTAssertFalse(reader.sheet.staticTexts[notice].exists)
    }

    func testChoiceBarScrollsToKidsCategory() throws {
        let reader = try Reader()
        let category = LifelineCategory.kidsAtHome
        XCTAssertFalse(reader.button(category.label).exists)
        reader.tap(reader.app.switches[AppCopy.kidsToggleLabel].firstMatch)
        let kidsCategory = reader.button(category.label)
        XCTAssertTrue(kidsCategory.waitForExistence(timeout: 5))
        let sight = reader.lookAtRest()
        let frame = try kidsCategory.snapshot().frame
        XCTAssertGreaterThanOrEqual(frame.minX, sight.area.minX - 1)
        XCTAssertLessThanOrEqual(frame.maxX, sight.area.maxX + 1)
        reader.tap(kidsCategory)
        XCTAssertTrue(kidsCategory.isSelected)
    }

    func testFiltersAndKidsPrograms() throws {
        let reader = try Reader()
        let guide = try Stop.guide()
        let kids = try XCTUnwrap(guide.lifelines.first { $0.kidsOnly })
        let category = LifelineCategory.kidsAtHome
        XCTAssertFalse(reader.button(category.label).exists)
        reader.tap(reader.app.switches[AppCopy.kidsToggleLabel].firstMatch)
        XCTAssertTrue(reader.button(category.label).waitForExistence(timeout: 5))
        let meals = try XCTUnwrap(guide.lifelines.first { $0.category == .houseAndMeals })
        reader.tap(reader.button(LifelineCategory.houseAndMeals.label))
        reader.reveal(reader.text(meals.name))
        XCTAssertFalse(reader.text(kids.name).exists)
    }

    func testThePacerRunsWithAndWithoutAThumb() throws {
        let reader = try Reader()
        let first = UIText.breathCount.filling(1, try Stop.guide().resets[0].hapticPattern.cycles)
        try Stop.reset.visit(reader)
        XCTAssertTrue(reader.says(UIText.holdToStart, reader.stone))
        // The keys below the stone. The breath goes on meanwhile, so there is no
        // time to wait until everything stands still.
        reader.reveal(reader.button(UIText.startHandsFree))
        for (key, answer) in [
            (UIText.startHandsFree, first), (UIText.pausePacer, UIText.paused), (UIText.resumePacer, first),
            (UIText.pausePacer, UIText.paused), (UIText.startOver, first), (UIText.pausePacer, UIText.paused),
        ] {
            reader.button(key).tap()
            XCTAssertTrue(reader.says(answer, reader.stone), "\(answer) after \(key)")
        }

        // Opened again, it starts from the beginning.
        Stop.reset.leave(reader)
        XCTAssertTrue(reader.text(UIText.resetsLead).waitForExistence(timeout: 5))
        try Stop.reset.visit(reader)
        XCTAssertTrue(reader.says(UIText.holdToStart, reader.stone))
        reader.reveal(reader.stone)
        let before = reader.stone.frame
        reader.stone.press(forDuration: 2.5)
        XCTAssertTrue(reader.says(UIText.paused, reader.stone))
        XCTAssertEqual(reader.stone.frame, before, "the page moved under the thumb")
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
        let errand = "Refill the anti-nausea script"
        reader.open(.shield)
        reader.type(errand, into: UIText.urgentFirst)
        let done = reader.app.switches[errand].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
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
        XCTAssertEqual(done.value as? String, "1")
    }

    func testShieldHandoffRowToggles() throws {
        let reader = try Reader()
        let handoff = "Pick up prescriptions"
        reader.open(.shield)
        reader.type(handoff, into: UIText.delegateHint)
        let done = reader.app.switches[handoff].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        XCTAssertEqual(done.value as? String, "0")
        reader.tap(done)
        XCTAssertEqual(done.value as? String, "1")
        reader.tap(done)
        XCTAssertEqual(done.value as? String, "0")
    }

    func testATextIsFilledInAndCopied() throws {
        let reader = try Reader()
        try Stop.texts.visit(reader)
        reader.type("Dana", into: UIText.theirName)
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
        let middle = reader.app.frame.midX
        XCTAssertGreaterThan(reader.key(UIText.about).frame.midX, middle)
        reader.choose(PaletteID.evening.label, UIText.sizeLargest, UIText.leftThumb)
        let wall = PaletteID.evening.colors.lifelines.field
        for isRestarted in [false, true] {
            if isRestarted { reader.comeBack() }
            XCTAssertGreaterThan(lead.frame.height, small * 1.3)
            XCTAssertLessThan(reader.key(UIText.about).frame.midX, middle)
            let page = reader.look().area
            let paint = try Pixels().color(at: CGPoint(x: page.minX + 4, y: page.midY))
            // The wall gets a little darker toward the floor.
            let distance = min(Pixels.contrast(paint, wall.fill), Pixels.contrast(paint, wall.low))
            XCTAssertLessThan(distance, 1.15)
        }
    }

    func testAboutHoldsTheDedicationAndTheCompanion() throws {
        let reader = try Reader()
        reader.openSheet(UIText.about)
        reader.reveal(reader.text(UIText.aboutCare))
        reader.reveal(reader.text(AppCopy.dedicationHeader))
        reader.reveal(reader.text(AppCopy.dedicationBody))
        reader.reveal(reader.text(AppCopy.companionNod))
    }
}

/// Three careful passes over every screen and sheet.
@MainActor
final class AccessibilityAuditTests: XCTestCase {
    /// One page of each color. All text in the app is set in one place, so four
    /// pages are enough to see it grow.
    private let grown: [Stop] = [.lifelines, .reset, .texts, .crisis]

    override func setUp() async throws { continueAfterFailure = true }

    func testStandardText() throws {
        let feed = try SignedFeed.withDrop()
        let reader = try Reader(feed: feed)
        let audit = Audit(reader: reader, test: self)
        var suspects: [Stop: [String: CGFloat]] = [:]
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check(stop.rawValue, for: .all)
            checkFrames(reader, stop)
            suspects[stop] = audit.takeSuspects()
            stop.leave(reader)
        }
        audit.finish()
        try checkGrowth(of: suspects, in: feed)
    }

    /// Names and traits do not depend on the text size, so they are not checked
    /// again.
    func testLargestText() throws {
        let reader = try Reader(text: .largest)
        let audit = Audit(reader: reader, test: self)
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check("\(stop.rawValue) at 3.1x", for: [.hitRegion, .elementDetection, .contrast, .textClipped])
            checkFrames(reader, stop)
            stop.leave(reader)
        }
        audit.finish()
    }

    /// Dark, still and with extra contrast.
    func testEveningWithoutMotion() throws {
        let reader = try Reader(isStill: true)
        reader.choose(PaletteID.eveningHighContrast.label)
        let audit = Audit(reader: reader, test: self)
        for stop in Stop.allCases {
            try stop.visit(reader)
            try audit.check("\(stop.rawValue) in the evening", for: .contrast)
            stop.leave(reader)
        }
        audit.finish()
    }

    /// Nothing runs off the side, no control is too small for a thumb, and no
    /// two controls overlap.
    private func checkFrames(_ reader: Reader, _ stop: Stop) {
        let sight = reader.look()
        let shown = sight.seen.filter { $0.element.isWorthNaming && $0.element.frame.isReal }
        XCTAssertTrue(shown.contains(where: \.isOnPage), "\(stop.rawValue): no page")
        XCTAssertGreaterThan(sight.area.minY, sight.screen.minY + 20, "\(stop.rawValue) reaches behind the clock")
        for seen in shown where !seen.isInRow {
            let (frame, room) = (seen.element.frame, seen.isOnPage ? sight.area : sight.window)
            let name = "\(stop.rawValue): \(seen.element.label)"
            XCTAssertGreaterThanOrEqual(frame.minX, room.minX - 0.5, name)
            XCTAssertLessThanOrEqual(frame.maxX, room.maxX + 0.5, name)
        }
        let controls = sight.controls
        for (index, control) in controls.enumerated() {
            let (label, frame) = (control.element.label, control.element.frame)
            // An iPad lists a field with the height of its words. There
            // `Reader.type` tries the room around them with a finger.
            let height = reader.isPad && control.element.isField ? .infinity : frame.height
            XCTAssertGreaterThanOrEqual(min(frame.width, height), 47.5, "\(stop.rawValue): \(label)")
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
    private func checkGrowth(of suspects: [Stop: [String: CGFloat]], in feed: SignedFeed) throws {
        let reader = try Reader(text: .largest, feed: feed)
        for stop in grown {
            guard var small = suspects[stop], !small.isEmpty else { continue }
            let count = small.count
            try stop.visit(reader)
            checkFrames(reader, stop)
            for _ in 0..<8 where !small.isEmpty && count - small.count < 6 {
                let sight = reader.lookAtRest()
                for seen in sight.seen where seen.isOnPage && seen.element.frame.isReal {
                    let element = seen.element
                    guard let least = small.removeValue(forKey: element.label) else { continue }
                    XCTAssertGreaterThan(element.frame.height, least, "\(stop.rawValue): \(element.label)")
                }
                reader.scroll(Aim(across: sight.area, isUp: false), in: sight)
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
        reader.lookAtRest()
        shoot("01-lifelines")
        try Stop.program.visit(reader)
        shoot("02-the-catch")
        reader.open(.resets)
        shoot("03-resets")

        reader.open(.shield)
        reader.type("Refill the anti-nausea script", into: UIText.urgentFirst)
        reader.type("Call about the claim number", into: UIText.urgentSecond)
        reader.type("Pick up the dry cleaning", into: UIText.delegateHint)
        reader.type("The laundry mountain", into: AppCopy.triageDropLabel)
        reader.tap(reader.app.switches["Refill the anti-nausea script"].firstMatch)
        reader.scrollToTop()
        reader.reveal(reader.field(AppCopy.triageDropLabel))
        shoot("04-two-things-today")
        try Stop.texts.visit(reader)
        reader.type("Dana", into: UIText.theirName)
        let script = try XCTUnwrap(Stop.guide().shieldScripts.first { $0.category == .shuttingDownUnsolicitedCures })
        reader.reveal(reader.button("\(UIText.copyText), \(script.title)"))
        shoot("05-a-text-to-copy")
        try Stop.stillUs.visit(reader)
        shoot("06-still-us")
        reader.openHelp()
        shoot("07-a-real-human")
        reader.closeSheet()

        reader.choose(PaletteID.evening.label)
        try Stop.reset.visit(reader)
        reader.reveal(reader.button(UIText.startHandsFree))
        reader.button(UIText.startHandsFree).tap()
        // Late in the first breath in, when the stone stands high.
        RunLoop.current.run(until: .now + 1.5)
        shoot("08-pocket-stone")
        // On a slow Mac all nine breaths can be over by now.
        let pause = reader.button(UIText.pausePacer)
        if pause.exists { pause.tap() }
        reader.tap(reader.button(UIText.transcript))
        shoot("09-every-word")
        Stop.reset.leave(reader)
        try Stop.comfort.visit(reader)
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

extension SignedFeed {
    static let headlines = [
        "Five minutes of slow sighing lifted mood more than meditation did.",
        "The second card of the week.",
        "The third card of the week.",
    ]

    /// Today's guide with three weekly cards. The shared vectors have one, so
    /// the others are copies of it.
    static func withDrop() throws -> SignedFeed {
        let card = try weeklyDrop()[0]
        return try SignedFeed(publishedAt: .now) { guide in
            guide["weekly_drop"] = headlines.enumerated().map { index, headline in
                card.merging(["id": "card-\(index)", "headline": headline]) { $1 }
            }
        }
    }
}
