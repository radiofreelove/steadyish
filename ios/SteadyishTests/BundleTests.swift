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

    @Test("built-in crisis helplines carry verified web links")
    func crisisHelplineLinks() {
        let helplines = Edition.bundled.crisisHelplines
        #expect(helplines.count >= 3)
        let crisis = helplines.first { $0.phoneOrSms == WireLimits.crisisNumber }
        #expect(crisis?.chatUrl == "https://988lifeline.org/chat/")
        #expect(crisis?.reassurance != nil)
        #expect(helplines.contains { $0.phoneOrSms != WireLimits.crisisNumber && $0.supportsSms == true })
        for line in helplines {
            let url = URL(string: line.url)
            #expect(url?.scheme == "https", "\(line.name)")
            #expect(url?.host() != nil, "\(line.name)")
            if let chatUrl = line.chatUrl {
                let chat = URL(string: chatUrl)
                #expect(chat?.scheme == "https", "\(line.name)")
                #expect(chat?.host() != nil, "\(line.name)")
            }
            #expect(UIText.callHelplineFailed.filling(line.phoneOrSms).contains(line.phoneOrSms))
            #expect(UIText.textHelplineFailed.filling(line.phoneOrSms).contains(line.phoneOrSms))
            #expect(UIText.textHelplineChatFailed.filling(line.phoneOrSms).contains(line.phoneOrSms))
        }
    }

    @Test("the three fonts load, and their letters change with the weight and the width")
    func fonts() {
        for face in TypeFaces.all {
            #expect(UIFont(name: face.postscriptName, size: 17)?.familyName == face.family)
        }
        for face in [TypeFaces.display, TypeFaces.body] {
            let (weights, widths) = (face.weights, face.letterWidths)
            func length(_ weight: CGFloat, _ letterWidth: CGFloat) -> CGFloat {
                Ruler.length(of: "Steadyish", face, weight: weight, letterWidth: letterWidth, size: 17)
            }
            #expect(length(weights.upperBound, widths.upperBound) > length(weights.lowerBound, widths.upperBound) + 1)
            #expect(length(weights.lowerBound, widths.upperBound) > length(weights.lowerBound, widths.lowerBound) + 9)
        }
    }

    @Test("the words in the dock and at the top fit on every screen, at every text size")
    func bars() {
        for scale in stride(from: TextScale.minMilli, through: TextScale.maxMilli, by: 50) {
            let tab = min(LayoutRules.dockTabWidth(width: 320, scaleMilli: scale), LayoutLimits.rail - 2 * LayoutLimits.dockPad)
            for title in AppTab.allCases.map(\.title) {
                expectOneSize(title, .dock, room: tab - 2 * Space.tight, scaleMilli: scale)
            }
            let margin = LayoutRules.margin(width: 320, scaleMilli: scale)
            let beside = 320 - 2 * margin - LayoutLimits.cluster - Space.tight
            expectOneSize(UIText.allResets, .bar, room: beside - BackKey.mark, scaleMilli: scale)
        }
    }

    @Test("no word of a heading breaks or shrinks, even on the narrowest screen with the largest text")
    func headings() {
        let guide = Edition.bundled
        let page = 320 - 2 * LayoutRules.margin(width: 320, scaleMilli: TextScale.maxMilli)
        let cards = guide.lifelines.map(\.name) + guide.shieldScripts.map(\.title) + guide.crisisHelplines.map(\.name)
        for title in cards { expectOneSize(title, .card, room: page - 2 * Space.base) }
        for reset in guide.resets { expectOneSize(reset.title, .moment, room: page - 2 * Space.base) }
        for prompt in guide.stillUsPrompts { expectOneSize(prompt.title, .section, room: page - 36) }
    }

    @Test("each font travels with its license", arguments: ["Anybody", "RadioCanada", "MartianMono"])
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

    /// Narrower letters have to be enough to keep every word in one piece.
    private func expectOneSize(
        _ text: String, _ style: TypeStyle, room: CGFloat, scaleMilli: Int = TextScale.maxMilli
    ) {
        let setting = Look(scaleMilli: scaleMilli).setting(of: text, in: style, room: room)
        #expect(setting.size == LayoutRules.textSize(style.size, scaleMilli: scaleMilli, stopsAt: style.stopsAt), "\(text)")
        for word in LayoutRules.pieces(text) {
            let length = Ruler.length(
                of: word,
                setting.face,
                weight: setting.weight,
                letterWidth: setting.letterWidth,
                size: setting.size
            )
            #expect(length <= room, "\(word)")
        }
    }
}
