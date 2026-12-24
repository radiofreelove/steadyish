import XCTest

/// Every screen and sheet, in the order a reader might meet them.
enum Stop: String, CaseIterable {
    case lifelines = "Lifelines"
    case program = "a program, unfolded"
    case resets = "Resets"
    case reset = "one reset"
    case today = "Shield, today"
    case texts = "Shield, texts"
    case stillUs = "Shield, still us"
    case comfort = "Comfort"
    case about = "About"
    case crisis = "988"
    case saved = "saved programs"
    case glossary = "the glossary"

    static let crisisButton = "\(UIText.crisisShort). \(AppCopy.crisisLinkLabel)"

    /// The guide inside the app.
    static func guide() throws -> Edition {
        let json = try SignedFeed.object(in: "ios/Steadyish/Resources/seed_edition.json")
        return try JSONDecoder().decode(Edition.self, from: JSONSerialization.data(withJSONObject: json))
    }

    @MainActor
    func visit(_ reader: Reader) throws {
        switch self {
        case .lifelines:
            reader.open(.lifelines)
        case .program:
            reader.open(.lifelines)
            reader.tap(try fold(reader))
        case .resets:
            reader.open(.resets)
        case .reset:
            reader.open(.resets)
            reader.tap(reader.app.buttons["reset.\(try Self.guide().resets[0].id)"].firstMatch)
            XCTAssertTrue(reader.stone.waitForExistence(timeout: 5))
        case .today:
            part(UIText.partToday, reader)
        case .texts:
            part(UIText.partTexts, reader)
        case .stillUs:
            part(UIText.stillUsTitle, reader)
        case .comfort:
            reader.openSheet(UIText.comfort)
        case .about:
            reader.openSheet(UIText.about)
        case .crisis:
            reader.openSheet(Self.crisisButton)
        case .saved:
            reader.open(.lifelines)
            reader.openSheet(UIText.openSaved.filling(0))
        case .glossary:
            try Stop.reset.visit(reader)
            reader.openSheet(UIText.whyItMightHelp)
        }
    }

    @MainActor
    func leave(_ reader: Reader) {
        switch self {
        case .lifelines, .resets, .today, .texts, .stillUs: break
        case .program:
            // A card far above the screen does not exist until it is near.
            reader.scrollToTop()
            if let fold = try? fold(reader) { reader.tap(fold) }
        case .reset: reader.tap(reader.button(UIText.allResets))
        case .comfort, .about, .crisis, .saved: reader.closeSheet()
        case .glossary:
            reader.closeSheet()
            reader.tap(reader.button(UIText.allResets))
        }
    }

    @MainActor
    private func fold(_ reader: Reader) throws -> XCUIElement {
        let first = try Self.guide().lifelines[0].id
        return reader.app.otherElements["program.\(first)"].buttons[UIText.programDetails].firstMatch
    }

    /// Chips, or a menu once the text is large.
    @MainActor
    private func part(_ title: String, _ reader: Reader) {
        reader.open(.shield)
        if reader.button(title).exists {
            reader.tap(reader.button(title))
        } else {
            let menu = NSPredicate(format: "label BEGINSWITH %@", "\(AppCopy.tabShield), ")
            reader.tap(reader.app.descendants(matching: .any).matching(menu).firstMatch)
            XCTAssertTrue(reader.button(title).waitForExistence(timeout: 5))
            reader.button(title).tap()
        }
    }
}
