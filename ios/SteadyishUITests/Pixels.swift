import XCTest

/// What is really on the screen, for when Apple's audit has to guess.
@MainActor
struct Pixels {
    private let bytes: [UInt8]
    private let width: Int
    private let height: Int
    private let scale: CGFloat

    init(_ screenshot: XCUIScreenshot = XCUIScreen.main.screenshot()) throws {
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let (width, height) = (image.width, image.height)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(
                CGContext(
                    data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                    bytesPerRow: width * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                )
            )
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        self.bytes = bytes
        self.width = width
        self.height = height
        scale = screenshot.image.scale
    }

    func color(at point: CGPoint) -> UInt32 {
        color(Int(point.x * scale), Int(point.y * scale))
    }

    /// The strongest contrast between the most common color in `frame` and any
    /// other color that covers at least one pixel in 400 there.
    func contrast(in frame: CGRect) -> Double {
        var counts: [UInt32: Int] = [:]
        let (columns, rows) = cells(frame)
        for y in rows {
            for x in columns { counts[color(x, y) & 0xF8F8F8, default: 0] += 1 }
        }
        guard let ground = counts.max(by: { $0.value < $1.value })?.key else { return 0 }
        let enough = max(columns.count * rows.count / 400, 4)
        return counts.filter { $0.value >= enough }.map { Contrast.ratio(ground, $0.key) }.max() ?? 0
    }

    // MARK: Pieces

    private func cells(_ frame: CGRect) -> (Range<Int>, Range<Int>) {
        let area = CGRect(
            x: frame.minX * scale, y: frame.minY * scale,
            width: frame.width * scale, height: frame.height * scale
        ).integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !area.isNull else { return (0..<0, 0..<0) }
        return (Int(area.minX)..<Int(area.maxX), Int(area.minY)..<Int(area.maxY))
    }

    private func color(_ x: Int, _ y: Int) -> UInt32 {
        let i = (min(max(y, 0), height - 1) * width + min(max(x, 0), width - 1)) * 4
        return UInt32(bytes[i]) << 16 | UInt32(bytes[i + 1]) << 8 | UInt32(bytes[i + 2])
    }
}
