import Foundation
import Testing

@testable import Steadyish

/// Holds the Swift core to the answers the Dart core gave.
///
/// `steadyish_engine codegen` writes the vectors, and the Dart suite reads
/// the same files. If one side changes its mind, one of the two suites fails.
@Suite("Dart and Swift agree")
struct SteadyishCoreParityTests {
    // MARK: Signatures and digests

    @Test("signatures", arguments: try VectorFile.ed25519.cases("cases"))
    func signature(_ vector: VectorCase) throws {
        let valid = try Signature.isValid(
            vector["signature"].bytes,
            for: vector["message"].bytes,
            key: vector["public_key"].bytes
        )
        #expect(try valid == vector["valid"].flag)
    }

    @Test("clip digests", arguments: try VectorFile.audio.cases("digests"))
    func digest(_ vector: VectorCase) throws {
        let matches = try Digest.matches(vector["bytes"].bytes, vector["sha256"].text)
        #expect(try matches == vector["matches"].flag)
    }

    @Test("clip addresses", arguments: try VectorFile.audio.cases("clip_urls"))
    func clipAddress(_ vector: VectorCase) throws {
        let address = try AudioAsset.address(
            clipID: vector["clip_id"].text,
            sha256: vector["sha256"].text
        )
        #expect(try address == vector["url"].text)
    }

    // MARK: Editions

    @Test("a good edition passes and keeps every value")
    func validEdition() throws {
        let file = try VectorFile.validEdition.load()
        let verifier = try EditionVerifier(vector: file)
        let bytes = Data(try file["envelope_text"].text.utf8)
        let now = try file["now"].date

        let verified = try verifier.verify(bytes, after: nil, now: now)

        #expect(try JSONValue(encoding: verified.edition) == file["payload"].withoutNulls)
        #expect(try verified.watermark.payloadSHA256 == file["payload_sha256"].text)
        // The same edition again is fine. It is not older than itself.
        #expect(throws: Never.self) {
            try verifier.verify(bytes, after: verified.watermark, now: now)
        }
    }

    @Test("fields added later change nothing", arguments: try VectorFile.validEdition.cases("later_fields"))
    func laterField(_ vector: VectorCase) throws {
        let good = try VectorFile.validEdition.load()["payload"]
        let path = try vector["path"].list
        let later = try good.setting(path[...], to: vector["value"], isNew: true)
        #expect(later != good)
        #expect(try later.decoded(as: Edition.self) == good.decoded(as: Edition.self))
    }

    @Test("an envelope may gain a field")
    func laterEnvelopeField() throws {
        let file = try VectorFile.validEdition.load()
        let verifier = try EditionVerifier(vector: file)
        let text = try file["envelope_text"].text
        let later = "{\"a_later_field\":true," + text.dropFirst()
        let now = try file["now"].date
        let verified = try verifier.verify(Data(later.utf8), after: nil, now: now)
        #expect(try verified.watermark.payloadSHA256 == file["payload_sha256"].text)
    }

    @Test("bad envelopes", arguments: try VectorFile.invalidEditions.cases("envelopes"))
    func invalidEnvelope(_ vector: VectorCase) throws {
        let file = try VectorFile.invalidEditions.load()
        let verifier = try EditionVerifier(vector: file)
        let last: Watermark? = vector["watermark"].isNull ? nil : Watermark(
            publishedAt: try vector["watermark"]["last_published_at"].date,
            payloadSHA256: try vector["watermark"]["last_payload_sha256"].text
        )
        let expected: EditionFailure = try vector["expect"].named()
        let bytes = Data(try vector["text"].text.utf8)
        let now = try file["now"].date
        #expect(throws: expected) { try verifier.verify(bytes, after: last, now: now) }
    }

    @Test("damaged payloads", arguments: try VectorFile.invalidEditions.cases("payload_patches"))
    func damagedPayload(_ vector: VectorCase) throws {
        let good = try VectorFile.validEdition.load()["payload"]
        #expect(throws: Never.self) { try good.decoded(as: Edition.self) }
        let removes = (try? vector["remove"].flag) ?? false
        let path = try vector["path"].list
        let damaged = try good.setting(path[...], to: removes ? nil : vector["value"])
        #expect(throws: (any Error).self) { try damaged.decoded(as: Edition.self) }
    }

    // MARK: Haptics

    @Test("haptic scores and the pacer clock", arguments: try VectorFile.haptics.cases("valid"))
    func hapticPattern(_ vector: VectorCase) throws {
        let pattern: HapticPattern = try vector["pattern"].decoded()
        let score = HapticScore(pattern: pattern)
        #expect(pattern.problems.isEmpty)
        #expect(try pattern.totalMs == vector["total_ms"].whole)

        let swells = try vector["swells"].list.map { swell in
            HapticSwell(
                startMs: try swell["start_ms"].whole,
                durationMs: try swell["duration_ms"].whole,
                intensityMilli: try swell["intensity_milli"].whole,
                points: try swell["points"].list.map { point in
                    let pair = try point.list.map { try $0.whole }
                    return HapticSwell.Point(ms: pair[0], levelMilli: pair[1])
                }
            )
        }
        let taps = try vector["taps"].list.map { tap in
            let parts = try tap.list.map { try $0.whole }
            return HapticTap(atMs: parts[0], intensityMilli: parts[1], sharpnessMilli: parts[2])
        }
        #expect(score.swells == swells)
        #expect(score.taps == taps)

        for frame in try vector["frames"].list {
            let actual = try PacerFrame(pattern: pattern, elapsedMs: frame["ms"].whole)
            #expect(try actual.phase == frame["phase"].named())
            #expect(try actual.breath == frame["breath"].whole)
            #expect(try actual.phaseProgressMilli == frame["phase_progress_milli"].whole)
            #expect(try actual.turnMilli == frame["turn_milli"].whole)
            #expect(try actual.finished == frame["finished"].flag)
        }
    }

    @Test("refused haptic patterns", arguments: try VectorFile.haptics.cases("invalid"))
    func refusedHapticPattern(_ vector: VectorCase) throws {
        let json = vector["pattern"]
        let pattern = HapticPattern(
            cycles: try json["cycles"].whole,
            inhaleMs: try json["inhale_ms"].whole,
            topUpInhaleMs: try json["top_up_inhale_ms"].whole,
            exhaleMs: try json["exhale_ms"].whole,
            pauseMs: try json["pause_ms"].whole,
            intensityMilli: try json["intensity_milli"].whole
        )
        #expect(try pattern.problems == vector["fields"].list.map { try $0.text })
        #expect(throws: (any Error).self) { try json.decoded(as: HapticPattern.self) }
    }

    // MARK: Boundary texts

    @Test("filled texts", arguments: try VectorFile.scripts.cases("fills"))
    func filledScript(_ vector: VectorCase) throws {
        var values: [ScriptToken: String] = [:]
        for token in ScriptToken.allCases where !vector["values"][token.rawValue].isNull {
            values[token] = try vector["values"][token.rawValue].text
        }
        let script = try FilledScript(body: vector["body"].text, values: values)
        #expect(try script.text == vector["text"].text)
        #expect(try script.missing.map(\.rawValue) == vector["missing"].list.map { try $0.text })
    }

    @Test("cleaned names", arguments: try VectorFile.scripts.cases("cleaned"))
    func cleanedValue(_ vector: VectorCase) throws {
        #expect(try ScriptFill.clean(vector["value"].text) == vector["cleaned"].text)
    }

    // MARK: Design

    @Test("contrast of every color pair", arguments: try VectorFile.design.cases("contrast"))
    func contrast(_ vector: VectorCase) throws {
        let colors = try vector["palette"].named(PaletteID.self).colors
        let foreground = try colors[vector["foreground_role"].named()]
        let background = try colors[vector["background_role"].named()]
        #expect(try hex(foreground) == vector["foreground"].text)
        #expect(try hex(background) == vector["background"].text)
        let ratio = contrastRatio(foreground, background)
        #expect(try Int(ratio * 100) == vector["ratio_centi"].whole)
        #expect(try ratio >= vector["minimum"].number)
    }

    @Test("text scale", arguments: try VectorFile.design.cases("text_scale"))
    func textScale(_ vector: VectorCase) throws {
        let scale = try LayoutRules.textScaleMilli(
            dynamicTypeMilli: vector["dynamic_type_milli"].whole,
            comfortMilli: vector["comfort_milli"].whole
        )
        #expect(try scale == vector["scale_milli"].whole)
    }

    @Test("layout", arguments: try VectorFile.design.cases("layout"))
    func layout(_ vector: VectorCase) throws {
        let width = try CGFloat(vector["width_pt"].whole)
        let scale = try vector["scale_milli"].whole
        let single = LayoutRules.singleColumn(width: width, scaleMilli: scale)
        let inFlow = LayoutRules.utilitiesInFlow(scaleMilli: scale)
        #expect(try single == vector["single_column"].flag)
        #expect(try inFlow == vector["utilities_in_flow"].flag)
        #expect(try LayoutRules.oneBar(width: width) == vector["one_bar"].flag)
        for (value, key) in [
            (LayoutRules.headline(34, scaleMilli: scale), "headline_centi_pt"),
            (LayoutRules.dockLabel(16, scaleMilli: scale), "dock_label_centi_pt"),
            (LayoutRules.dockTabWidth(width: width), "dock_tab_centi_pt"),
        ] {
            #expect(try Int((value * 100).rounded()) == vector[key].whole, "\(key)")
        }
    }

    @Test("palette choice", arguments: try VectorFile.design.cases("palette_choice"))
    func paletteChoice(_ vector: VectorCase) throws {
        var comfort = ComfortSettings()
        comfort.palette = vector["choice"].isNull ? nil : try vector["choice"].named()
        let palette = try comfort.resolvedPalette(
            systemDark: vector["system_dark"].flag,
            systemHighContrast: vector["system_high_contrast"].flag
        )
        #expect(try palette == vector["palette"].named())
    }

    // MARK: App state

    @Test("every event", arguments: try VectorFile.state.cases("cases"))
    func stateMachine(_ vector: VectorCase) throws {
        #expect(try AppState(events: vector["events"]).json == vector["state"])
    }

    @Test("restoring saved state", arguments: try VectorFile.state.cases("restores"))
    func restoredState(_ vector: VectorCase) throws {
        let personal: PersonalState = try vector["stored"].decoded()
        #expect(try JSONValue(encoding: personal) == vector["personal"])
    }

    @Test("what each state shows", arguments: try VectorFile.state.cases("views"))
    func stateViews(_ vector: VectorCase) throws {
        let state = try AppState(events: vector["events"])
        let edition = try bundledEdition()
        #expect(try state.categories.map(\.rawValue) == vector["categories"].texts)
        #expect(try state.lifelines(in: edition).map(\.id) == vector["lifelines"].texts)
        #expect(try state.savedLifelines(in: edition).map(\.id) == vector["saved"].texts)
        #expect(try state.resets(in: edition).map(\.id) == vector["resets"].texts)
        #expect(try state.isCaughtUp(with: edition) == vector["caught_up"].flag)
    }
}

// MARK: - Helpers

/// The seed edition, read from the repository.
func bundledEdition() throws -> Edition {
    let file = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Steadyish/Resources/seed_edition.json")
    return try JSONDecoder().decode(Edition.self, from: Data(contentsOf: file))
}

private func hex(_ color: UInt32) -> String {
    String(format: "#%06X", color)
}

/// WCAG 2.2 contrast ratio.
private func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    func luminance(_ color: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let value = Double((color >> shift) & 0xFF) / 255
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }
    let (first, second) = (luminance(a), luminance(b))
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)
}

private extension JSONValue {
    var date: Date {
        get throws {
            guard let date = try WireRules.date(fromInstant: text) else {
                throw VectorError("not a time: \(self)")
            }
            return date
        }
    }

    var number: Double {
        get throws {
            switch self {
            case .int(let value): Double(value)
            case .double(let value): value
            default: throw VectorError("not a number: \(self)")
            }
        }
    }

    var texts: [String] {
        get throws { try list.map { try $0.text } }
    }
}

private extension EditionVerifier {
    init(vector: JSONValue) throws {
        guard case .object(let keys) = vector["trusted_keys"] else {
            throw VectorError("no trusted keys")
        }
        self.init(trustedKeys: try keys.mapValues { try $0.bytes })
    }
}

private extension AppState {
    init(events: JSONValue) throws {
        self.init()
        for event in try events.list { apply(try AppEvent(event)) }
    }

    var json: JSONValue {
        get throws {
            .object([
                "tab": .string(tab.rawValue),
                "category": category.map { .string($0.rawValue) } ?? .null,
                "personal": try JSONValue(encoding: personal),
                "comfort": try JSONValue(encoding: comfort),
                "cleared_triage": try clearedTriage.map { try JSONValue(encoding: $0) } ?? .null,
                "retired_notice": .int(retiredNotice),
            ])
        }
    }
}

private extension AppEvent {
    init(_ json: JSONValue) throws {
        func optional<Name: RawRepresentable>(_ key: String) throws -> Name?
        where Name.RawValue == String {
            json[key].isNull ? nil : try json[key].named()
        }
        self = switch try json["type"].text {
        case "select_tab": .selectTab(try json["tab"].named())
        case "select_category": .selectCategory(try optional("category"))
        case "set_include_kids": .setIncludeKids(try json["include"].flag)
        case "toggle_saved_lifeline": .toggleSavedLifeline(try json["id"].text)
        case "toggle_favorite_reset": .toggleFavoriteReset(try json["id"].text)
        case "toggle_drop_read": .toggleDropRead(try json["id"].text)
        case "edit_urgent":
            .editUrgent(slot: try json["slot"].whole, text: try json["text"].text)
        case "toggle_urgent": .toggleUrgent(slot: try json["slot"].whole)
        case "edit_delegate": .editDelegate(try json["text"].text)
        case "toggle_delegate": .toggleDelegate
        case "edit_leave_undone": .editLeaveUndone(try json["text"].text)
        case "reset_for_tomorrow": .resetForTomorrow
        case "undo_reset": .undoReset
        case "set_fill_value": .setFillValue(try json["token"].named(), try json["text"].text)
        case "set_palette": .setPalette(try optional("palette"))
        case "set_scale": .setScale(try json["scale_milli"].whole)
        case "set_thumb_side": .setThumbSide(try json["side"].named())
        case "apply_edition":
            .applyEdition(dropIDs: try json["drop_ids"].texts, retiredIDs: try json["retired_ids"].texts)
        case "dismiss_retired_notice": .dismissRetiredNotice
        default: throw VectorError("unknown event: \(json)")
        }
    }
}
