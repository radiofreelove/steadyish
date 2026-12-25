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
            reader.open(.shield)
            turn(to: UIText.partToday, reader)
        case .texts:
            reader.open(.shield)
            turn(to: UIText.partTexts, reader)
            reader.reveal(reader.text(UIText.textsTitle))
        case .stillUs:
            reader.open(.shield)
            turn(to: UIText.stillUsTitle, reader)
            reader.reveal(reader.text(UIText.stillUsLead))
        case .comfort:
            reader.scrollToTop()
            reader.openSheet(UIText.comfort)
        case .about:
            reader.scrollToTop()
            reader.openSheet(UIText.about)
        case .crisis:
            reader.openHelp()
        case .saved:
            reader.open(.lifelines)
            reader.openSheet(UIText.openSaved.filling(0))
        case .glossary:
            try Stop.reset.visit(reader)
            reader.openSheet(UIText.whyItMightHelp)
        }
    }

    /// Goes back to where the next stop can start.
    @MainActor
    func leave(_ reader: Reader) {
        switch self {
        case .lifelines, .program, .resets, .today, .texts, .stillUs: break
        case .reset: reader.push(UIText.allResets)
        case .comfort, .about, .crisis, .saved: reader.closeSheet()
        case .glossary:
            reader.closeSheet()
            reader.push(UIText.allResets)
        }
    }

    @MainActor
    private func fold(_ reader: Reader) throws -> XCUIElement {
        let first = try Self.guide().lifelines[0].id
        return reader.app.otherElements["program.\(first)"].buttons[UIText.programDetails].firstMatch
    }

    /// A wide page shows all three parts at once and has no switch.
    @MainActor
    private func turn(to part: String, _ reader: Reader) {
        let key = reader.button(part)
        if key.exists { reader.tap(key) }
    }
}
