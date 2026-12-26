import Foundation
import Testing

@testable import Steadyish

/// Holds the Swift side of the design to the answers the Dart side gave: the
/// colors, how text and pages are measured, the small drawings and the stone.
@Suite("Dart and Swift draw the same things")
struct DesignParityTests {
    // MARK: Colors

    @Test("contrast of every color pair", arguments: try VectorFile.design.cases("contrast"))
    func contrast(_ vector: VectorCase) throws {
        let colors = try vector["palette"].named(PaletteID.self).colors
        let foreground = try color(vector["foreground"].text, in: colors)
        let background = try color(vector["background"].text, in: colors)
        #expect(try hex(foreground) == vector["foreground_color"].text)
        #expect(try hex(background) == vector["background_color"].text)
        let ratio = contrastRatio(foreground, background)
        #expect(try Int(ratio * 100) == vector["ratio_centi"].whole)
        #expect(try ratio >= vector["minimum"].number)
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

    // MARK: Text

    @Test("text scale", arguments: try VectorFile.design.cases("text_scale"))
    func textScale(_ vector: VectorCase) throws {
        let scale = try LayoutRules.textScaleMilli(
            dynamicTypeMilli: vector["dynamic_type_milli"].whole,
            comfortMilli: vector["comfort_milli"].whole
        )
        #expect(try scale == vector["scale_milli"].whole)
    }

    @Test("text sizes", arguments: try VectorFile.design.cases("type"))
    func textSize(_ vector: VectorCase) throws {
        let size = try LayoutRules.textSize(
            vector["base_pt"].points,
            scaleMilli: vector["scale_milli"].whole,
            stopsAt: vector["stops_at_pt"].isNull ? nil : vector["stops_at_pt"].points
        )
        #expect(try centi(size) == vector["size_centi_pt"].whole)
    }

    @Test("a long word gets narrow letters before small ones", arguments: try VectorFile.design.cases("word_fit"))
    func wordFit(_ vector: VectorCase) throws {
        let fit = try LayoutRules.fitWord(
            room: vector["room_pt"].points,
            normal: vector["normal_pt"].points,
            narrowest: vector["narrowest_pt"].points,
            letterWidths: vector["narrowest_width"].points...vector["normal_width"].points
        )
        #expect(try fit.letterWidth == vector["letter_width"].points)
        #expect(try Int((fit.share * 1000).rounded()) == vector["share_milli"].whole)
    }

    @Test("a painted line is as wide as its room", arguments: try VectorFile.design.cases("line_fit"))
    func lineFit(_ vector: VectorCase) throws {
        let atHundred = try vector["length_at_100_pt"].points
        let fit = try LayoutRules.fitLine(room: vector["room_pt"].points, letterWidths: 50...150) {
            atHundred * $0 / 100
        }
        #expect(try fit.letterWidth == vector["letter_width"].points)
        #expect(try Int((fit.share * 1000).rounded()) == vector["share_milli"].whole)
    }

    @Test("letter width of reading text", arguments: try VectorFile.design.cases("reading_width"))
    func readingWidth(_ vector: VectorCase) throws {
        let width = try LayoutRules.readingWidth(room: vector["room_pt"].points, size: vector["size_pt"].points)
        #expect(try width == vector["letter_width"].points)
    }

    @Test("letter width of headings", arguments: try VectorFile.design.cases("heading_width"))
    func headingWidth(_ vector: VectorCase) throws {
        let width = try LayoutRules.headingWidth(
            normal: vector["normal_width"].points,
            room: vector["room_pt"].points,
            size: vector["size_pt"].points,
            scaleMilli: vector["scale_milli"].whole
        )
        #expect(try width == vector["letter_width"].points)
    }

    @Test("where a line may end", arguments: try VectorFile.design.cases("pieces"))
    func pieces(_ vector: VectorCase) throws {
        let pieces = try LayoutRules.pieces(vector["text"].text)
        #expect(try pieces == vector["pieces"].list.map { try $0.text })
    }

    @Test("lines of a painted title", arguments: try VectorFile.design.cases("title_lines"))
    func titleLines(_ vector: VectorCase) throws {
        let lines = try LayoutRules.titleLines(
            words: vector["words_pt"].list.map { try $0.points },
            gap: vector["gap_pt"].points,
            room: vector["room_pt"].points
        )
        #expect(try lines == vector["words_in_line"].list.map { try $0.whole })
    }

    @Test("size of a sheet's title", arguments: try VectorFile.design.cases("sheet_title"))
    func sheetTitle(_ vector: VectorCase) throws {
        let size = try LayoutRules.sheetTitle(
            room: vector["room_pt"].points,
            height: vector["height_pt"].points,
            scaleMilli: vector["scale_milli"].whole
        )
        #expect(try centi(size) == vector["size_centi_pt"].whole)
    }

    @Test("size of an open reset's title", arguments: try VectorFile.design.cases("stage_title"))
    func stageTitle(_ vector: VectorCase) throws {
        let size = try LayoutRules.stageTitle(
            room: vector["room_pt"].points,
            height: vector["height_pt"].points,
            scaleMilli: vector["scale_milli"].whole
        )
        #expect(try centi(size) == vector["size_centi_pt"].whole)
    }

    // MARK: Pages

    @Test("where the dock floats, and how wide its tabs are", arguments: try VectorFile.design.cases("window"))
    func window(_ vector: VectorCase) throws {
        let (width, height) = try (vector["width_pt"].points, vector["height_pt"].points)
        #expect(try LayoutRules.usesRail(width: width, height: height) == vector["rail"].flag)
        let title = LayoutRules.paintedTitle(width: width, height: height)
        #expect(try centi(title) == vector["painted_title_centi_pt"].whole)
        for scale in [1000, 3100] {
            let tab = LayoutRules.dockTabWidth(width: width, scaleMilli: scale)
            #expect(try centi(tab) == vector["dock_tab_at_\(scale)_centi_pt"].whole)
        }
    }

    @Test("space below the dock", arguments: try VectorFile.design.cases("dock_bottom"))
    func dockBottom(_ vector: VectorCase) throws {
        let space = try LayoutRules.dockBottom(inset: vector["inset_pt"].points, margin: vector["margin_pt"].points)
        #expect(try space == vector["bottom_pt"].points)
    }

    @Test("small print goes to the top only where it fits", arguments: try VectorFile.design.cases("stamp"))
    func stamp(_ vector: VectorCase) throws {
        let isOnTop = try LayoutRules.stampIsOnTop(
            room: vector["room_pt"].points, scaleMilli: vector["scale_milli"].whole
        )
        #expect(try isOnTop == vector["on_top"].flag)
    }

    @Test("page margins", arguments: try VectorFile.design.cases("margin"))
    func margin(_ vector: VectorCase) throws {
        let margin = try LayoutRules.margin(
            width: vector["width_pt"].points, scaleMilli: vector["scale_milli"].whole
        )
        #expect(try margin == vector["margin_pt"].points)
    }

    @Test("columns", arguments: try VectorFile.design.cases("columns"))
    func columns(_ vector: VectorCase) throws {
        let (width, scale) = try (vector["width_pt"].points, vector["scale_milli"].whole)
        #expect(
            try LayoutRules.singleColumn(width: width, scaleMilli: scale) == vector["single_column"].flag
        )
        let resets = LayoutRules.columns(
            width: width, scaleMilli: scale, cell: LayoutLimits.resetCell, limits: 2...4
        )
        let cards = LayoutRules.columns(
            width: width, scaleMilli: scale, cell: LayoutLimits.cardCell, limits: 1...3
        )
        #expect(try resets == vector["resets"].whole)
        #expect(try cards == vector["cards"].whole)
    }

    // MARK: Drawings

    @Test("small drawings", arguments: try VectorFile.design.cases("glyphs"))
    func glyph(_ vector: VectorCase) throws {
        let steps = try vector["name"].named(Glyph.self).steps
        #expect(try String(steps.map(\.letter)) == vector["steps"].text)
        let end = try vector["ends_at"].list.map { try CGFloat($0.number) }
        #expect(steps.last { !$0.points.isEmpty }?.points.last == CGPoint(x: end[0], y: end[1]))
    }

    @Test("every drawing is used and has its own name")
    func glyphNames() throws {
        let names = try VectorFile.design.cases("glyphs").map { try $0["name"].text }
        #expect(names == Glyph.allCases.map(\.rawValue))
    }

    @Test("size of the stone", arguments: try VectorFile.design.cases("stone_size"))
    func stoneSize(_ vector: VectorCase) throws {
        let (room, height) = try (vector["room_pt"].points, vector["height_pt"].points)
        let scale = try vector["scale_milli"].whole
        let isBeside = LayoutRules.stoneIsBeside(room: room, height: height, scaleMilli: scale)
        #expect(try isBeside == vector["beside"].flag)
        #expect(try LayoutRules.subtitleIsAbove(height: height, scaleMilli: scale) == vector["subtitle_above"].flag)
        let stone = LayoutRules.stone(room: room, height: height, scaleMilli: scale, isBeside: isBeside)
        #expect(try centi(stone) == vector["stone_centi_pt"].whole)
    }

    @Test("portrait stone leaves room for the spoken strip while respecting smallest and accessibility limits")
    func portraitStoneSizing() {
        let standard = LayoutRules.stone(room: 361, height: 695, scaleMilli: 1000, isBeside: false)
        #expect(standard >= LayoutLimits.stoneSmallest)
        #expect(standard < LayoutLimits.stoneNormal)

        let compact = LayoutRules.stone(room: 288, height: 484, scaleMilli: 1000, isBeside: false)
        #expect(compact == LayoutLimits.stoneSmallest)

        let accessible = LayoutRules.stone(
            room: 361, height: 695, scaleMilli: TextScale.singleColumnAboveMilli + 1, isBeside: false
        )
        #expect(accessible == LayoutLimits.stoneNormal)
    }

    @Test("how the steps of the stone rise and warm up", arguments: try VectorFile.design.cases("stone_relief"))
    func stoneRelief(_ vector: VectorCase) throws {
        let relief = try StoneShape.relief(
            vector["step"].whole, fullnessMilli: vector["fullness_milli"].whole
        )
        #expect(try Int((relief.lift * 1000).rounded()) == vector["lift_milli"].whole)
        #expect(try Int((relief.warmth * 1000).rounded()) == vector["warmth_milli"].whole)
    }

    @Test("outline of the stone", arguments: try VectorFile.design.cases("stone_outline"))
    func stoneOutline(_ vector: VectorCase) throws {
        let step = try StoneShape.step(vector["step"].whole, thumbSide: vector["thumb_side"].named())
        let points = step.outline(8).map { [Int(($0.x * 10_000).rounded()), Int(($0.y * 10_000).rounded())] }
        #expect(try points == vector["points"].list.map { try $0.list.map { try $0.whole } })
    }

    @Test("a thumb on the stone is inside it, and one beside it is not")
    func stoneContains() {
        let whole = StoneShape.step(0, thumbSide: .right)
        #expect(whole.contains(CGPoint(x: 0.5, y: 0.5)))
        #expect(!whole.contains(CGPoint(x: 0.02, y: 0.02)))
        for step in StoneShape.steps {
            #expect(step.outline(24).allSatisfy { !step.contains($0.away(from: step, by: 1.01)) })
            #expect(step.outline(24).allSatisfy { step.contains($0.away(from: step, by: 0.99)) })
        }
    }
}

// MARK: - Helpers

/// Finds a color by the name Dart gives it, such as `house.field.text`.
private func color(_ path: String, in colors: PaletteColors) throws -> UInt32 {
    var value: Any = colors
    for name in path.split(separator: ".") {
        guard let next = Mirror(reflecting: value).children.first(where: { $0.label == String(name) }) else {
            throw VectorError("no color \(path)")
        }
        value = next.value
    }
    guard let color = value as? UInt32 else { throw VectorError("\(path) is no color") }
    return color
}

private func hex(_ color: UInt32) -> String {
    String(format: "#%06X", color)
}

private func centi(_ value: CGFloat) -> Int {
    Int((value * 100).rounded())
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

private extension CGPoint {
    /// The same direction from the center of `step`, a little nearer or farther.
    func away(from step: StoneStep, by share: CGFloat) -> CGPoint {
        CGPoint(
            x: step.centerX + (x - step.centerX) * share,
            y: step.centerY + (y - step.centerY) * share
        )
    }
}

private extension JSONValue {
    var number: Double {
        get throws {
            switch self {
            case .int(let value): Double(value)
            case .double(let value): value
            default: throw VectorError("not a number: \(self)")
            }
        }
    }

    var points: CGFloat {
        get throws { try CGFloat(number) }
    }
}
