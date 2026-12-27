import CoreGraphics
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Steadyish

@MainActor
@Suite("Shield chip cache and card parse optimization")
struct ShieldChipCacheTests {
    /// Reference uncached renderer matching the baseline `MessageText.chip(_:)` implementation.
    private static func referenceChip(
        word: String,
        look: Look,
        block: SurfacePaint,
        room: CGFloat,
        displayScale: CGFloat
    ) -> CachedChip {
        let sides: CGFloat = 7
        let font = look.setting(of: word, in: .status, room: room - 2 * sides).font
        let letters = NSAttributedString(
            string: word,
            attributes: [.font: font, .foregroundColor: UIColor(Color(rgb: block.accent))]
        )
        let plate = CGRect(
            x: 0,
            y: 0,
            width: letters.size().width.rounded(.up) + 2 * sides,
            height: font.lineHeight.rounded(.up) + 2
        )
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = max(displayScale, 1)
        let picture = UIGraphicsImageRenderer(size: plate.size, format: format).image { _ in
            UIColor(Color(rgb: block.fill)).setFill()
            UIBezierPath(roundedRect: plate, cornerRadius: Radius.plate).fill()
            letters.draw(at: CGPoint(x: sides, y: 1))
        }
        return CachedChip(image: picture, baselineOffset: font.descender - 1)
    }

    /// Extracts canonical 8-bit RGBA pixels for exact bitmap comparison.
    private static func rgbaBytes(of image: UIImage) -> [UInt8]? {
        guard let cgImage = image.cgImage else { return nil }
        let width = cgImage.width
        let height = cgImage.height
        let bytesPerRow = width * 4
        var buffer = [UInt8](repeating: 0, count: height * bytesPerRow)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let drawn = buffer.withUnsafeMutableBytes { rawBuffer -> Bool in
            guard let baseAddress = rawBuffer.baseAddress,
                  let context = CGContext(
                      data: baseAddress,
                      width: width,
                      height: height,
                      bitsPerComponent: 8,
                      bytesPerRow: bytesPerRow,
                      space: colorSpace,
                      bitmapInfo: bitmapInfo
                  )
            else {
                return false
            }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? buffer : nil
    }

    private static func expectPixelIdentical(_ actual: CachedChip, _ expected: CachedChip) throws {
        #expect(actual.baselineOffset == expected.baselineOffset)
        #expect(actual.image.size == expected.image.size)
        #expect(actual.image.scale == expected.image.scale)
        let actualCG = try #require(actual.image.cgImage)
        let expectedCG = try #require(expected.image.cgImage)
        #expect(actualCG.width == expectedCG.width)
        #expect(actualCG.height == expectedCG.height)
        let actualBytes = try #require(rgbaBytes(of: actual.image))
        let expectedBytes = try #require(rgbaBytes(of: expected.image))
        #expect(actualBytes == expectedBytes)
    }

    @Test("Repeated chip lookups for [Name], [Partner], and [Day] reuse cached bitmaps across 100 simulated keystrokes")
    func chipCacheReuseAcrossKeystrokes() {
        let cache = ChipCache()
        let look = Look()
        let block = look.colors.shield.block
        let placeholders = ScriptToken.allCases.map(\.placeholder)

        // Initial render of all three static placeholder labels.
        var initialImages: [String: UIImage] = [:]
        for word in placeholders {
            let cached = cache.chip(for: word, look: look, block: block, room: 320, displayScale: 3)
            initialImages[word] = cached.image
        }
        #expect(cache.buildCount == placeholders.count)

        // 100 simulated keystrokes re-querying all three labels must cause zero rebuilds.
        for _ in 0..<100 {
            for word in placeholders {
                let cached = cache.chip(for: word, look: look, block: block, room: 320, displayScale: 3)
                #expect(cached.image === initialImages[word])
            }
        }
        #expect(cache.buildCount == placeholders.count)
    }

    @Test("Changing palette RGB, scaleMilli, isBold, room, or displayScale misses cache and matches reference pixel-for-pixel")
    func chipCacheInvalidationAndPixelParity() throws {
        let cache = ChipCache()
        let word = ScriptToken.partner.placeholder

        let baseLook = Look(palette: .daylight, scaleMilli: 1000, isBold: false)
        let baseBlock = baseLook.colors.shield.block
        let baseChip = cache.chip(for: word, look: baseLook, block: baseBlock, room: 320, displayScale: 2)
        #expect(cache.buildCount == 1)
        try Self.expectPixelIdentical(
            baseChip,
            Self.referenceChip(word: word, look: baseLook, block: baseBlock, room: 320, displayScale: 2)
        )

        // Palette RGB changes (all remaining palettes).
        var expectedBuilds = 1
        for palette in PaletteID.allCases where palette != .daylight {
            let look = Look(palette: palette, scaleMilli: 1000, isBold: false)
            let block = look.colors.shield.block
            let chip = cache.chip(for: word, look: look, block: block, room: 320, displayScale: 2)
            expectedBuilds += 1
            #expect(cache.buildCount == expectedBuilds)
            try Self.expectPixelIdentical(
                chip,
                Self.referenceChip(word: word, look: look, block: block, room: 320, displayScale: 2)
            )
        }

        // Dynamic Type scaleMilli change.
        let largeLook = Look(palette: .daylight, scaleMilli: 1500, isBold: false)
        let largeChip = cache.chip(for: word, look: largeLook, block: baseBlock, room: 320, displayScale: 2)
        expectedBuilds += 1
        #expect(cache.buildCount == expectedBuilds)
        try Self.expectPixelIdentical(
            largeChip,
            Self.referenceChip(word: word, look: largeLook, block: baseBlock, room: 320, displayScale: 2)
        )

        // Bold Text change.
        let boldLook = Look(palette: .daylight, scaleMilli: 1000, isBold: true)
        let boldChip = cache.chip(for: word, look: boldLook, block: baseBlock, room: 320, displayScale: 2)
        expectedBuilds += 1
        #expect(cache.buildCount == expectedBuilds)
        try Self.expectPixelIdentical(
            boldChip,
            Self.referenceChip(word: word, look: boldLook, block: baseBlock, room: 320, displayScale: 2)
        )

        // Narrow available room that forces `.status` text to shrink.
        let narrowChip = cache.chip(for: word, look: baseLook, block: baseBlock, room: 60, displayScale: 2)
        expectedBuilds += 1
        #expect(cache.buildCount == expectedBuilds)
        try Self.expectPixelIdentical(
            narrowChip,
            Self.referenceChip(word: word, look: baseLook, block: baseBlock, room: 60, displayScale: 2)
        )

        // Display scale change.
        let retina3xChip = cache.chip(for: word, look: baseLook, block: baseBlock, room: 320, displayScale: 3)
        expectedBuilds += 1
        #expect(cache.buildCount == expectedBuilds)
        try Self.expectPixelIdentical(
            retina3xChip,
            Self.referenceChip(word: word, look: baseLook, block: baseBlock, room: 320, displayScale: 3)
        )
    }

    @Test("ChipCache bounds entry count to its configured limit")
    func chipCacheBoundedCapacity() {
        let limit = 4
        let cache = ChipCache(limit: limit)
        let block = PaletteColors.daylight.shield.block

        for step in 0..<10 {
            let look = Look(palette: .daylight, scaleMilli: 1000 + step * 50)
            _ = cache.chip(for: ScriptToken.name.placeholder, look: look, block: block, room: 320, displayScale: 2)
            #expect(cache.count <= limit)
        }
        #expect(cache.count == limit)
    }

    @Test("MessageCard remaining-token resolution matches ScriptFill.remainingTokens across all fill and edit states")
    func remainingTokensResolutionParity() throws {
        let scripts = try bundledEdition().shieldScripts
        #expect(scripts.count == 12)

        let valueSets: [[ScriptToken: String]] = [
            [:],
            [.name: "Alex"],
            [.partner: "Sam"],
            [.day: "Thursday"],
            [.name: "Alex", .partner: "Sam", .day: "Thursday"],
            [.name: "[Partner]"],
            [.name: "[Day]", .partner: "[Name]"],
            [.day: "next [Partner] or [Day]"],
        ]

        for script in scripts {
            for values in valueSets {
                let filled = FilledScript(body: script.body, values: values)
                // Stored `text` must equal joined pieces.
                #expect(filled.text == filled.pieces.map(\.text).joined())

                // Non-editing mode.
                let actual = MessageCard.remainingTokens(filled: filled, isEditing: false, draft: "")
                let expected = ScriptFill.remainingTokens(in: filled.text)
                #expect(actual == expected)

                // Inline-editing mode with modified draft.
                let editedDraft = filled.text + " See you [Day]."
                let actualEditing = MessageCard.remainingTokens(filled: filled, isEditing: true, draft: editedDraft)
                let expectedEditing = ScriptFill.remainingTokens(in: editedDraft)
                #expect(actualEditing == expectedEditing)

                // Inline-editing mode with all placeholders removed.
                let clearedDraft = "Thanks for checking in."
                #expect(MessageCard.remainingTokens(filled: filled, isEditing: true, draft: clearedDraft).isEmpty)
            }
        }
    }

    @Test("Cached chip lookups and single-pass card evaluation outperform uncached baseline with zero post-warmup chip rebuilds")
    func performanceBenchmark() throws {
        let scripts = try bundledEdition().shieldScripts
        #expect(scripts.count == 12)

        let clock = ContinuousClock()
        let cache = ChipCache()
        let look = Look()
        let block = look.colors.shield.block
        let room: CGFloat = 320
        let displayScale: CGFloat = 3
        let values: [ScriptToken: String] = [:]
        let keystrokes = 25

        // Warm up chip cache once across the 12 scripts (only 3 distinct placeholder tokens exist).
        for script in scripts {
            let filled = FilledScript(body: script.body, values: values)
            for piece in filled.pieces where piece.token != nil && !piece.filled {
                _ = cache.chip(for: piece.text, look: look, block: block, room: room, displayScale: displayScale)
            }
        }
        let warmupBuilds = cache.buildCount
        #expect(warmupBuilds == ScriptToken.allCases.count)

        // Baseline: uncached chip rasterization + 4 script parses per card (48 parses per keystroke).
        let uncachedDuration = clock.measure {
            for _ in 0..<keystrokes {
                for script in scripts {
                    let filled = FilledScript(body: script.body, values: values)
                    _ = ScriptFill.remainingTokens(in: filled.text)
                    _ = ScriptFill.remainingTokens(in: filled.text)
                    _ = ScriptFill.remainingTokens(in: filled.text)
                    for piece in filled.pieces where piece.token != nil && !piece.filled {
                        _ = Self.referenceChip(
                            word: piece.text,
                            look: look,
                            block: block,
                            room: room,
                            displayScale: displayScale
                        )
                    }
                }
            }
        }

        // Optimized: cached chip lookup + single-pass card evaluation (12 parses per keystroke).
        let cachedDuration = clock.measure {
            for _ in 0..<keystrokes {
                for script in scripts {
                    let filled = FilledScript(body: script.body, values: values)
                    _ = MessageCard.remainingTokens(filled: filled, isEditing: false, draft: "")
                    for piece in filled.pieces where piece.token != nil && !piece.filled {
                        _ = cache.chip(for: piece.text, look: look, block: block, room: room, displayScale: displayScale)
                    }
                }
            }
        }

        #expect(cache.buildCount == warmupBuilds)
        #expect(cachedDuration < uncachedDuration)
    }
}
