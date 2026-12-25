import Foundation

/// How a finger has to move so that something comes into sight.
///
/// XCTest promises to hold the finger still at the end of a drag, and still a
/// page glides on now and then. One that is let go at v points a second glides
/// up to v/2 points further. So an aim knows how far the page may go at most, and
/// the finger is only as fast as that allows.
struct Aim {
    /// Points to drag. Up is positive, because then the page goes down.
    let distance: CGFloat
    /// Points a second.
    let speed: CGFloat

    /// Brings all of `frame` into `page`. Of something that takes up most of a
    /// page, the middle is enough.
    ///
    /// - Returns: Nil if it is in sight already.
    init?(at frame: CGRect, in page: CGRect) {
        let isTall = frame.height > page.height * 0.75
        let middle = frame.insetBy(dx: 0, dy: (frame.height - page.height / 2) / 2)
        let goal = isTall ? middle : frame
        let isAbove = goal.minY < page.minY
        if !isAbove && goal.maxY <= page.maxY { return nil }
        self.init(
            away: isAbove ? goal.minY - page.minY - Self.rim : goal.maxY - page.maxY + Self.rim,
            room: page.height - goal.height - 2 * Self.rim,
            in: page
        )
    }

    /// Goes on by most of `page`, so every part of it is in sight once.
    init(across page: CGRect, isUp: Bool) {
        self.init(away: (isUp ? -1 : 1) * page.height * Self.longest, room: page.height * 0.25, in: page)
    }

    /// Goes to the top, where the page stops by itself.
    init(toTopOf page: CGRect) {
        self.init(away: -page.height, room: .infinity, in: page)
    }

    /// Moves a little.
    init(by distance: CGFloat) { (self.distance, speed) = (distance, 120) }

    private init(away: CGFloat, room: CGFloat, in page: CGRect) {
        let length = min(abs(away), page.height * Self.longest)
        distance = away < 0 ? -length : length
        // Whatever is left to go after this drag is room as well.
        speed = min(2400, 2 * (abs(away) - length + room))
    }

    /// Points between the edge of the page and what was brought there.
    private static let rim: CGFloat = 8
    /// The longest drag, as a share of the page.
    private static let longest: CGFloat = 0.7
}
