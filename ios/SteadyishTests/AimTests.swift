import Foundation
import Testing

/// The UI tests scroll by dragging, and a page may glide on after the finger
/// lifts. In one run every such page flew past its target sixty times in a row.
@Suite("Scrolling in the UI tests")
struct AimTests {
    /// Pages of an iPhone, of the 320-point window and of an iPad.
    private static let pages = [700, 440, 1100].map { CGRect(x: 0, y: 63, width: 320, height: $0) }
    /// A key, a card, half a screen, and things taller than a page.
    private static let heights: [CGFloat] = [53, 190, 400, 690, 1500]

    /// - Parameter glide: Share of the longest possible glide.
    @Test("gets there whether the page glides or not", arguments: [0, 0.3, 0.75, 1])
    func arrives(glide: CGFloat) throws {
        for page in Self.pages {
            for height in Self.heights {
                for start in stride(from: -4000, through: 4000, by: 37) as StrideThrough<CGFloat> {
                    var frame = CGRect(x: 0, y: start, width: 300, height: height)
                    var drags = 0
                    while let aim = Aim(at: frame, in: page) {
                        let way: CGFloat = aim.distance < 0 ? -1 : 1
                        frame.origin.y -= aim.distance + way * glide * aim.speed / 2
                        drags += 1
                        try #require(drags < 20, "\(height) points from \(start) on \(page.height)")
                    }
                    #expect(frame.intersects(page))
                    if height <= page.height * 0.75 { #expect(page.contains(frame)) }
                }
            }
        }
    }

    @Test("one drag is enough for something nearby")
    func nearby() throws {
        for page in Self.pages {
            for height in Self.heights where height <= page.height * 0.75 {
                for glide in [0, 0.5, 1] as [CGFloat] {
                    let aim = try #require(
                        Aim(at: CGRect(x: 0, y: page.maxY - height + 100, width: 300, height: height), in: page)
                    )
                    let top = page.maxY - height + 100 - aim.distance - glide * aim.speed / 2
                    #expect(top >= page.minY && top + height <= page.maxY)
                }
            }
        }
    }

    @Test("leaves alone what is in sight already")
    func inSight() {
        let page = Self.pages[0]
        #expect(Aim(at: CGRect(x: 0, y: page.minY, width: 300, height: 53), in: page) == nil)
        #expect(Aim(at: CGRect(x: 0, y: page.maxY - 53, width: 300, height: 53), in: page) == nil)
        #expect(Aim(at: CGRect(x: 0, y: page.maxY - 52, width: 300, height: 53), in: page) != nil)
        // Of something large, the middle is enough.
        #expect(Aim(at: page.insetBy(dx: 0, dy: -500), in: page) == nil)
    }

    @Test("shows every part of a page once while it looks for something")
    func looksAround() {
        for page in Self.pages {
            let aim = Aim(across: page, isUp: false)
            #expect(aim.distance > 0 && aim.distance + aim.speed / 2 <= page.height)
            #expect(Aim(across: page, isUp: true).distance == -aim.distance)
        }
    }
}
