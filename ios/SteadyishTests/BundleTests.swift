import Foundation
import Testing
import UIKit

@testable import Steadyish

/// Looks at the finished app, not at its parts.
@MainActor
@Suite("Inside the app")
struct BundleTests {
    @Test("the guide is there, so the first launch needs no connection")
    func guide() {
        #expect(Edition.bundled.version == WireLimits.version)
        #expect(Edition.bundled.crisisHelplines.contains { $0.phoneOrSms == WireLimits.crisisNumber })
    }

    @Test("the three fonts load, and their weight can change")
    func fonts() {
        for face in [TypeFaces.display, TypeFaces.body, TypeFaces.mono] {
            #expect(UIFont(name: face.postscriptName, size: 17)?.familyName == face.family)
        }
        #expect(width("Steadyish", .strong) > width("Steadyish", .body))
    }

    @Test("dock labels fit their tabs on every screen, at every text size")
    func dock() {
        for scale in stride(from: TextScale.minMilli, through: TextScale.maxMilli, by: 50) {
            let widest = AppTab.allCases.map { width($0.title, .dock, scaleMilli: scale) }.max() ?? 0
            #expect(widest <= LayoutRules.dockTabWidth(width: 320) - ControlSize.minGap)
        }
    }

    @Test("no word of a headline breaks, even on the narrowest screen with the largest text")
    func headlines() throws {
        let guide = Edition.bundled
        let theme = Theme(scaleMilli: TextScale.maxMilli)
        let smallest = try #require(headlineSteps.last)
        let cards = guide.lifelines.map(\.name) + guide.resets.map(\.title) + guide.shieldScripts.map(\.title)
            + guide.stillUsPrompts.map(\.title) + guide.crisisHelplines.map(\.name)
        for title in cards {
            let widest = TextStyle.cardTitle.longestWord(in: title, theme) * smallest
            #expect(widest <= 320 - 2 * (theme.margin + theme.cardPadding), "\(title)")
        }
    }

    @Test("each font travels with its license", arguments: [
        "Besley", "AtkinsonHyperlegibleNext", "AtkinsonHyperlegibleMono",
    ])
    func licenses(font: String) throws {
        let file = try #require(
            Bundle.main.url(forResource: "OFL", withExtension: "txt", subdirectory: "Licenses/\(font)")
        )
        #expect(try String(contentsOf: file, encoding: .utf8).contains("SIL OPEN FONT LICENSE"))
    }

    @Test("it asks for background audio and for nothing else")
    func permissions() throws {
        let info = try #require(Bundle.main.infoDictionary)
        #expect(info["UIBackgroundModes"] as? [String] == ["audio"])
        #expect(info["ITSAppUsesNonExemptEncryption"] as? Bool == false)
        #expect(info.keys.filter { $0.hasSuffix("UsageDescription") }.isEmpty)
    }

    @Test("the privacy manifest says no tracking and no collected data")
    func privacyManifest() throws {
        let file = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(
            PropertyListSerialization.propertyList(from: Data(contentsOf: file), format: nil) as? [String: Any]
        )
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        #expect((manifest["NSPrivacyCollectedDataTypes"] as? [Any])?.isEmpty == true)
        let used = manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]]
        #expect(used?.count == 1)
        #expect(used?.first?["NSPrivacyAccessedAPITypeReasons"] as? [String] == ["CA92.1"])
    }

    private func width(_ words: String, _ style: TextStyle, scaleMilli: Int = 1000) -> CGFloat {
        let font = style.font(Theme(scaleMilli: scaleMilli))
        return (words as NSString).size(withAttributes: [.font: font]).width
    }
}
