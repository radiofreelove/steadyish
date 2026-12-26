import SwiftUI
import UIKit

/// How one text is set once it fits its room.
struct Setting: Equatable, Sendable {
    let face: TypeFace
    let weight: CGFloat
    let letterWidth: CGFloat
    let size: CGFloat
    let lineHeight: CGFloat

    @MainActor var font: UIFont {
        Ruler.font(face, weight: weight, letterWidth: letterWidth, size: size)
    }

    func resized(to size: CGFloat) -> Setting {
        Setting(face: face, weight: weight, letterWidth: letterWidth, size: size, lineHeight: lineHeight)
    }
}

/// Makes fonts and measures text before it is laid out. Both are remembered,
/// because a page asks for the same few again and again.
@MainActor
enum Ruler {
    private struct Cut: Hashable {
        let name: String
        let weight: CGFloat
        let letterWidth: CGFloat
        let size: CGFloat
    }

    private struct Line: Hashable {
        let text: String
        let cut: Cut
    }

    private static var fonts: [Cut: UIFont] = [:]
    private static var lengths: [Line: CGFloat] = [:]
    /// The size at which lines are measured.
    private static let sample: CGFloat = 100
    /// `wght` and `wdth`, the way Core Text names the axes of a font.
    private static let weightAxis = 0x7767_6874
    private static let widthAxis = 0x7764_7468

    static func font(_ face: TypeFace, weight: CGFloat, letterWidth: CGFloat, size: CGFloat) -> UIFont {
        let cut = Cut(name: face.postscriptName, weight: weight, letterWidth: letterWidth, size: size)
        if let font = fonts[cut] { return font }
        var axes = [weightAxis: weight]
        if face.letterWidths.lowerBound < face.letterWidths.upperBound { axes[widthAxis] = letterWidth }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: face.postscriptName,
            .init(rawValue: kCTFontVariationAttribute as String): axes,
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        fonts[cut] = font
        return font
    }

    /// Length of `text` on one line.
    static func length(
        of text: String, _ face: TypeFace, weight: CGFloat, letterWidth: CGFloat, size: CGFloat
    ) -> CGFloat {
        let cut = Cut(name: face.postscriptName, weight: weight, letterWidth: letterWidth, size: sample)
        let line = Line(text: text, cut: cut)
        if let length = lengths[line] { return length * size }
        let font = font(face, weight: weight, letterWidth: letterWidth, size: sample)
        let length = (text as NSString).size(withAttributes: [.font: font]).width / sample
        lengths[line] = length
        return length * size
    }
}

extension Look {
    /// Sets `text` so that its longest word fits in `room`. Letters get narrower
    /// first, and only then smaller.
    @MainActor
    func setting(of text: String, in style: TypeStyle, room: CGFloat) -> Setting {
        let face = style.face
        let size = LayoutRules.textSize(style.size, scaleMilli: scaleMilli, stopsAt: style.stopsAt)
        let weight = isBold ? min(style.weight + 200, face.weights.upperBound) : style.weight
        let normal = switch face {
        case TypeFaces.body:
            LayoutRules.readingWidth(room: room, size: size)
        case TypeFaces.display:
            LayoutRules.headingWidth(normal: style.letterWidth, room: room, size: size, scaleMilli: scaleMilli)
        default:
            style.letterWidth
        }
        var fit = LetterFit(letterWidth: normal, share: 1)
        let words = LayoutRules.pieces(text)
        let letters = words.map(\.count).max() ?? 0
        // Nearly everything fits. Then there is nothing to measure.
        if CGFloat(letters) * size * 0.95 > room {
            let narrowest = face.letterWidths.lowerBound
            func longest(_ letterWidth: CGFloat) -> CGFloat {
                words.reduce(0) {
                    max($0, Ruler.length(of: $1, face, weight: weight, letterWidth: letterWidth, size: size))
                }
            }
            fit = LayoutRules.fitWord(
                room: room - 0.5,
                normal: longest(normal),
                narrowest: longest(narrowest),
                letterWidths: narrowest...normal
            )
        }
        return Setting(
            face: face,
            weight: weight,
            letterWidth: fit.letterWidth,
            size: size * fit.share,
            lineHeight: style.lineHeight
        )
    }

    /// Length of `text` on one line, set the way it would be in `room`.
    @MainActor
    func length(of text: String, in style: TypeStyle, room: CGFloat) -> CGFloat {
        let setting = setting(of: text, in: style, room: room)
        return Ruler.length(
            of: text,
            setting.face,
            weight: setting.weight,
            letterWidth: setting.letterWidth,
            size: setting.size
        )
    }
}

extension View {
    /// Sets the text in this view.
    func lettered(_ setting: Setting) -> some View {
        let font = setting.font
        return self
            .font(Font(font as CTFont))
            .lineSpacing(max(0, setting.size * setting.lineHeight - font.lineHeight))
    }
}

/// Text in one of the app's styles.
struct Words: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let text: String
    let style: TypeStyle
    let ink: Ink
    let isHeading: Bool
    let isCentered: Bool
    let lineLimit: Int?

    init(
        _ text: String,
        _ style: TypeStyle = .body,
        _ ink: Ink = .text,
        isHeading: Bool = false,
        isCentered: Bool = false,
        lineLimit: Int? = nil
    ) {
        self.text = text
        self.style = style
        self.ink = ink
        self.isHeading = isHeading
        self.isCentered = isCentered
        self.lineLimit = lineLimit
    }

    var body: some View {
        let base = Text(text)
            .lettered(look.setting(of: text, in: style, room: ground.room))
            .foregroundStyle(ground.color(ink))
            .multilineTextAlignment(isCentered ? .center : .leading)
            .accessibilityAddTraits(isHeading ? .isHeader : [])
        if let lineLimit {
            base
                .lineLimit(lineLimit)
                .truncationMode(.tail)
        } else {
            base.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One line that is as wide as its room. Short words get wide letters, long ones
/// get narrow letters.
struct FittedLine: View {
    @Environment(\.ground) private var ground

    let text: String
    /// Height of the letters, unless even the narrowest ones are too wide.
    let size: CGFloat
    /// Height of the line as a share of `size`.
    var lineHeight: CGFloat = 0.8
    var ink = Ink.text

    var body: some View {
        let font = font
        Text(text)
            .font(Font(font as CTFont))
            .foregroundStyle(ground.color(ink))
            .lineLimit(1)
            .fixedSize()
            // SwiftUI cannot make a line lower than the font wants it.
            .padding(.vertical, (font.pointSize * lineHeight - font.lineHeight) / 2)
    }

    private var font: UIFont {
        let face = TypeFaces.display
        let weight = face.weights.upperBound
        let fit = LayoutRules.fitLine(room: ground.room - 0.5, letterWidths: face.letterWidths) {
            Ruler.length(of: text, face, weight: weight, letterWidth: $0, size: size)
        }
        return Ruler.font(face, weight: weight, letterWidth: fit.letterWidth, size: size * fit.share)
    }
}

/// The name of a page, painted from wall to wall. A long one takes a few lines,
/// and each of them fills the wall.
struct PaintedTitle: View {
    private static let name = "painted"

    @Environment(\.ground) private var ground

    let text: String
    let size: CGFloat

    var body: some View {
        let lines = lines
        let lineHeight: CGFloat = lines.count == 1 ? 0.8 : 0.94
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.self) { line in
                FittedLine(text: line, size: size, lineHeight: lineHeight)
                    // Xcode's tests list the lines too, so each one says that it
                    // is fitted to the page.
                    .accessibilityIdentifier(Self.name)
            }
        }
        // A line this low ends at the top of a capital. Letters like l and d are
        // taller.
        .padding(.top, size * (1.015 - lineHeight) / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits([.isHeader, .isStaticText])
        .accessibilityIdentifier(Self.name)
    }

    private var lines: [String] {
        func length(_ word: String) -> CGFloat {
            let face = TypeFaces.display
            return Ruler.length(of: word, face, weight: face.weights.upperBound, letterWidth: 100, size: size)
        }
        var words = text.split(separator: " ").map(String.init)[...]
        return LayoutRules.titleLines(words: words.map(length), gap: length(" "), room: ground.room).map { count in
            defer { words = words.dropFirst(count) }
            return words.prefix(count).joined(separator: " ")
        }
    }
}
