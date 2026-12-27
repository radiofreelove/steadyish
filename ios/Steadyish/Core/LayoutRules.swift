import Foundation

/// How one piece of text is set so that its longest word fits.
struct LetterFit: Equatable, Sendable {
    /// Value for the font's width axis, in percent.
    let letterWidth: CGFloat
    /// Size as a share of the full size.
    let share: CGFloat
}

/// Layout decisions shared with the Flutter twin. The numbers are generated,
/// and `design_wcag_vectors.json` checks the arithmetic.
enum LayoutRules {
    // MARK: Text

    /// System text size times the Comfort setting, kept in range.
    static func textScaleMilli(dynamicTypeMilli: Int, comfortMilli: Int) -> Int {
        min(max(dynamicTypeMilli * comfortMilli / 1000, TextScale.minMilli), TextScale.maxMilli)
    }

    /// Size of a text style at a text scale.
    static func textSize(_ base: CGFloat, scaleMilli: Int, stopsAt: CGFloat?) -> CGFloat {
        let size = base * CGFloat(scaleMilli) / 1000
        return stopsAt.map { min(size, $0) } ?? size
    }

    /// Everything in `text` that has to stay on one line. A line may end after a
    /// hyphen in a word, but not at one in a phone number or at a non-breaking
    /// space.
    static func pieces(_ text: String) -> [String] {
        var pieces = [""]
        var last: Character?
        for letter in text {
            let isFree = letter == " " || letter == "\n"
            if isFree || last == "-" && !("0"..."9").contains(letter) { pieces.append("") }
            if !isFree { pieces[pieces.count - 1].append(letter) }
            last = letter
        }
        return pieces.filter { !$0.isEmpty }
    }

    /// Finds how to set text whose longest word is `normal` long at the widest
    /// of `letterWidths` and `narrowest` at the narrowest.
    ///
    /// Letters get narrower first. Only when they cannot, the whole text gets
    /// smaller. So a word never has to break in two.
    static func fitWord(
        room: CGFloat, normal: CGFloat, narrowest: CGFloat, letterWidths: ClosedRange<CGFloat>
    ) -> LetterFit {
        if normal <= room { return LetterFit(letterWidth: letterWidths.upperBound, share: 1) }
        if narrowest <= room, normal > narrowest {
            let part = (room - narrowest) / (normal - narrowest)
            let width = letterWidths.lowerBound + (letterWidths.upperBound - letterWidths.lowerBound) * part
            return LetterFit(letterWidth: width.rounded(.down), share: 1)
        }
        return LetterFit(letterWidth: letterWidths.lowerBound, share: room / narrowest)
    }

    /// Finds the letter width at which one line is as wide as its room.
    /// `measure` gives the length of the line at a letter width.
    static func fitLine(
        room: CGFloat, letterWidths: ClosedRange<CGFloat>, measure: (CGFloat) -> CGFloat
    ) -> LetterFit {
        let shortest = measure(letterWidths.lowerBound)
        if shortest > room {
            return LetterFit(letterWidth: letterWidths.lowerBound, share: room / shortest)
        }
        var (fits, limit) = (letterWidths.lowerBound, letterWidths.upperBound)
        while fits < limit {
            let middle = ((fits + limit + 1) / 2).rounded(.down)
            if measure(middle) <= room { fits = middle } else { limit = middle - 1 }
        }
        return LetterFit(letterWidth: fits, share: 1)
    }

    /// Letter width of reading text. Short lines get narrow letters, so a
    /// column of large text still holds a few words in every line.
    static func readingWidth(room: CGFloat, size: CGFloat) -> CGFloat {
        let widths = TypeFaces.body.letterWidths
        return min(max(30 + 5 * room / size, widths.lowerBound), widths.upperBound).rounded(.down)
    }

    /// Letter width of a heading. With large text it is as narrow as 70 percent
    /// of `normal`, so that a heading does not fill a whole phone.
    static func headingWidth(normal: CGFloat, room: CGFloat, size: CGFloat, scaleMilli: Int) -> CGFloat {
        guard scaleMilli > TextScale.singleColumnAboveMilli else { return normal }
        return (normal * min(max(room / size / 10, 0.7), 1)).rounded(.down)
    }

    // MARK: Painted titles

    /// Size of the painted title of a page. It is fitted to the page and stays
    /// larger than any text, so it does not follow the text scale.
    static func paintedTitle(width: CGFloat, height: CGFloat) -> CGFloat {
        min(width * 0.24, height * 0.19, LayoutLimits.paintedTitleMax)
    }

    /// Size of the painted title of a sheet, which can run over a few lines.
    static func sheetTitle(room: CGFloat, height: CGFloat, scaleMilli: Int) -> CGFloat {
        title(min(room * 0.15, height * 0.16), scaleMilli: scaleMilli, cap: LayoutLimits.headlineCap)
    }

    /// Size of the painted title of an open reset. The stone is the largest
    /// thing on that page, so its name is a third smaller than that of a sheet.
    static func stageTitle(room: CGFloat, height: CGFloat, scaleMilli: Int) -> CGFloat {
        title(min(room * 0.1, height * 0.16), scaleMilli: scaleMilli, cap: LayoutLimits.stageTitleCap)
    }

    /// A title grows with the text up to `cap`. One that is larger already
    /// stays as it is.
    private static func title(_ size: CGFloat, scaleMilli: Int, cap: CGFloat) -> CGFloat {
        min(size * CGFloat(scaleMilli) / 1000, max(size, cap))
    }

    /// How many words of a painted title go in each of its lines.
    ///
    /// `words` are their lengths at the normal letter width, and `gap` is the
    /// space between two of them. It takes the fewest lines that narrower
    /// letters can still fill, and then the most even ones.
    static func titleLines(words: [CGFloat], gap: CGFloat, room: CGFloat) -> [Int] {
        for count in 1..<max(words.count, 1) {
            let (longest, lines) = evenLines(words[...], gap: gap, count: count)
            if longest <= room * LayoutLimits.titleSqueeze { return lines }
        }
        return Array(repeating: 1, count: words.count)
    }

    /// The split into `count` lines whose longest line is shortest.
    private static func evenLines(
        _ words: ArraySlice<CGFloat>, gap: CGFloat, count: Int
    ) -> (longest: CGFloat, lines: [Int]) {
        func length(_ first: Int) -> CGFloat {
            words.prefix(first).reduce(0, +) + gap * CGFloat(first - 1)
        }
        if count == 1 { return (length(words.count), [words.count]) }
        var best: (longest: CGFloat, lines: [Int]) = (.infinity, [])
        for first in 1...(words.count - count + 1) {
            let rest = evenLines(words.dropFirst(first), gap: gap, count: count - 1)
            let longest = max(length(first), rest.longest)
            if longest < best.longest { best = (longest, [first] + rest.lines) }
        }
        return best
    }

    // MARK: Pages

    /// Whether side-by-side content should stack.
    static func singleColumn(width: CGFloat, scaleMilli: Int) -> Bool {
        scaleMilli > TextScale.singleColumnAboveMilli || width < LayoutLimits.singleColumnBelow
    }

    /// Whether the dock stands at the side instead of the bottom.
    static func usesRail(width: CGFloat, height: CGFloat) -> Bool {
        width >= LayoutLimits.railFrom
            || (height < LayoutLimits.railBelowHeight && width >= LayoutLimits.railNeeds)
    }

    /// Space at both sides of a page.
    static func margin(width: CGFloat, scaleMilli: Int) -> CGFloat {
        if width >= LayoutLimits.railFrom { return LayoutLimits.wideMargin }
        return scaleMilli > TextScale.tightMarginAboveMilli
            ? LayoutLimits.tightMargin : LayoutLimits.normalMargin
    }

    /// Width of each of the three equal tabs in the dock along the bottom. The
    /// dock is as wide as the cards above it.
    static func dockTabWidth(width: CGFloat, scaleMilli: Int) -> CGFloat {
        let sides = margin(width: width, scaleMilli: scaleMilli) + LayoutLimits.dockPad
        return (width - 2 * sides - 2 * LayoutLimits.dockGap) / 3
    }

    /// Space below the dock. It floats as far from the bottom edge as from the
    /// sides, and never over the home indicator.
    static func dockBottom(inset: CGFloat, margin: CGFloat) -> CGFloat {
        max(inset, margin)
    }

    /// Whether the small print of a page fits in the `room` beside the keys at
    /// the top. If not, it goes below the first sentence.
    static func stampIsOnTop(room: CGFloat, scaleMilli: Int) -> Bool {
        let needs = scaleMilli <= TextScale.threeStampLinesUpToMilli
            ? LayoutLimits.stampNeeds : LayoutLimits.stampNeedsInTwoLines
        return scaleMilli <= TextScale.singleColumnAboveMilli
            && room * 1000 >= needs * CGFloat(scaleMilli)
    }

    /// How many cards share a row, when each needs `cell` at the standard text
    /// size.
    static func columns(width: CGFloat, scaleMilli: Int, cell: CGFloat, limits: ClosedRange<Int>) -> Int {
        if singleColumn(width: width, scaleMilli: scaleMilli) { return 1 }
        let gap = LayoutLimits.gridGap
        let fitting = (width.rounded(.down) + gap) * 1000 / ((cell + gap) * CGFloat(scaleMilli))
        return min(max(Int(fitting), limits.lowerBound), limits.upperBound)
    }

    // MARK: The stone

    /// Whether an open reset puts its stone beside the words instead of above
    /// them. `height` is what the page shows without scrolling.
    static func stoneIsBeside(room: CGFloat, height: CGFloat, scaleMilli: Int) -> Bool {
        scaleMilli <= TextScale.singleColumnAboveMilli
            && (room >= LayoutLimits.stoneBesideFrom
                || (height < LayoutLimits.railBelowHeight && room >= LayoutLimits.railNeeds))
    }

    /// Size of the word that says what to do right now.
    static func phaseWord(scaleMilli: Int) -> CGFloat {
        textSize(LayoutLimits.phaseWord, scaleMilli: scaleMilli, stopsAt: LayoutLimits.phaseWordCap)
    }

    /// Whether the sentence below the name of an open reset stays above the
    /// stone. On a short page, and with large text, it goes below the control.
    static func subtitleIsAbove(height: CGFloat, scaleMilli: Int) -> Bool {
        height >= LayoutLimits.subtitleAboveFrom && scaleMilli <= TextScale.singleColumnAboveMilli
    }

    /// Size of the Pocket Stone.
    ///
    /// The name above it, the word below it, the pacer control and the primary
    /// spoken control stay on the first screen, so nobody has to look for them.
    /// With large text there is no room for that, and the stone takes half of
    /// the page.
    static func stone(room: CGFloat, height: CGFloat, scaleMilli: Int, isBeside: Bool) -> CGFloat {
        let high = if isBeside {
            height * 0.76
        } else if scaleMilli > TextScale.singleColumnAboveMilli {
            height * 0.5
        } else {
            height - aroundStone(room: room, height: height, scaleMilli: scaleMilli)
        }
        let largest = room >= LayoutLimits.railNeeds ? LayoutLimits.stoneWide : LayoutLimits.stoneNormal
        return max(min(isBeside ? room * 0.46 : room, high, largest), LayoutLimits.stoneSmallest)
    }

    private static func aroundStone(room: CGFloat, height: CGFloat, scaleMilli: Int) -> CGFloat {
        let name = stageTitle(room: room, height: height, scaleMilli: scaleMilli)
        let sentence = subtitleIsAbove(height: height, scaleMilli: scaleMilli)
            ? LayoutLimits.subtitle * CGFloat(scaleMilli) / 1000 : 0
        let lines = 2 * name + phaseWord(scaleMilli: scaleMilli)
        return LayoutLimits.aroundStone + lines * LayoutLimits.paintedLine + sentence
    }
}
