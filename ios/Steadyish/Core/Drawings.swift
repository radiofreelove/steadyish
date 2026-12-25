import Foundation

/// One step of a drawing: a letter from its path data and the points after it.
struct GlyphStep: Equatable, Sendable {
    let letter: Character
    let points: [CGPoint]
}

extension Glyph {
    /// The path data, taken apart.
    var steps: [GlyphStep] {
        var steps: [GlyphStep] = []
        var rest = path[...]
        while let letter = rest.popFirst() {
            let numbers = rest.prefix { !$0.isLetter }
            rest = rest.dropFirst(numbers.count)
            let values = numbers.split(separator: " ").compactMap { Double($0) }
            let points = stride(from: 0, to: values.count - 1, by: 2).map {
                CGPoint(x: values[$0], y: values[$0 + 1])
            }
            steps.append(GlyphStep(letter: letter, points: points))
        }
        return steps
    }
}

extension StoneStep {
    /// The same step for the other hand.
    var mirrored: StoneStep {
        StoneStep(
            centerX: 1 - centerX, centerY: centerY, radiusX: radiusX, radiusY: radiusY,
            exponent: exponent, turn: -turn
        )
    }

    /// `count` points around the edge, clockwise from the right, in shares of
    /// the stone's size.
    func outline(_ count: Int) -> [CGPoint] {
        func bent(_ value: CGFloat, _ radius: CGFloat) -> CGFloat {
            (value < 0 ? -1 : 1) * pow(abs(value), 2 / exponent) * radius
        }
        let (c, s) = (cos(turn), sin(turn))
        return (0..<count).map { index in
            let angle = CGFloat(index) / CGFloat(count) * 2 * .pi
            let (x, y) = (bent(cos(angle), radiusX), bent(sin(angle), radiusY))
            return CGPoint(x: centerX + x * c - y * s, y: centerY + x * s + y * c)
        }
    }

    /// Whether a point lies inside.
    func contains(_ point: CGPoint) -> Bool {
        let (dx, dy) = (point.x - centerX, point.y - centerY)
        let (c, s) = (cos(turn), sin(turn))
        let across = abs((dx * c + dy * s) / radiusX)
        let down = abs((dy * c - dx * s) / radiusY)
        return pow(across, exponent) + pow(down, exponent) < 1
    }
}

/// How far a step of the stone stands out and how warm it is.
struct StoneRelief: Equatable, Sendable {
    /// From -1, sunk below the step around it, to 1, standing on it.
    let lift: CGFloat
    /// From 0, cold, to 1, warm.
    let warmth: CGFloat
}

extension StoneShape {
    /// A step, counted from the outside. The stone leans toward the thumb.
    static func step(_ index: Int, thumbSide: ThumbSide) -> StoneStep {
        thumbSide == .right ? steps[index] : steps[index].mirrored
    }

    /// How a step stands when the lungs are this full.
    ///
    /// Empty lungs are a well. As a breath comes in, the steps rise one by one
    /// from the middle. The middle stays warm even at the bottom.
    static func relief(_ index: Int, fullnessMilli: Int) -> StoneRelief {
        guard index > 0 else { return StoneRelief(lift: 1, warmth: 0) }
        let last = steps.count - 1
        let reach = CGFloat(fullnessMilli) / 1000 * CGFloat(last) - CGFloat(last - index)
        return StoneRelief(
            lift: 2 * min(max(reach, 0), 1) - 1,
            warmth: index == last ? 1 : min(max(reach + 0.5, 0), 1)
        )
    }
}
