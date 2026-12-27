import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Steadyish

@MainActor
@Suite("Stone render cache and color math", .serialized)
struct StoneRenderCacheTests {
    /// Reference implementation of the previous array-allocating `Color.mix`.
    private static func referenceMix(_ a: UInt32, _ b: UInt32, _ share: CGFloat) -> UInt32 {
        [16, 8, 0].reduce(0) { mixed, shift in
            let (from, to) = (CGFloat(a >> shift & 0xFF), CGFloat(b >> shift & 0xFF))
            return mixed | UInt32((from + (to - from) * min(max(share, 0), 1)).rounded()) << shift
        }
    }

    @Test("Color.mix is bit-identical to the previous implementation across boundary and midpoint inputs")
    func colorMixBitIdentical() {
        let boundaryColors: [UInt32] = [
            0x000000, 0xFFFFFF, 0xFF0000, 0x00FF00, 0x0000FF,
            0x123456, 0xFEDCBA, 0x7F8081, 0x010203, 0xFDFEFF,
        ]
        let shares: [CGFloat] = [
            -2, -0.5, -0.001, 0, 0.001, 0.07, 0.175, 0.2, 0.24, 0.25, 0.26,
            0.35, 0.5, 0.62, 0.75, 0.85, 0.999, 1, 1.001, 2,
        ]

        for a in boundaryColors {
            for b in boundaryColors {
                for share in shares {
                    #expect(Color.mix(a, b, share) == Self.referenceMix(a, b, share))
                }
            }
        }

        // Verify all palette stone colors across dense interpolation steps.
        for palette in PaletteID.allCases {
            let paint = palette.colors.stone
            let swatches = [
                paint.coldRim, paint.coldCore, paint.coldWall,
                paint.warmRim, paint.warmCore, paint.warmWall,
                paint.warmShade, paint.shadow, paint.light,
            ]
            for index in swatches.indices {
                let next = swatches[(index + 1) % swatches.count]
                for milli in stride(from: 0, through: 1000, by: 25) {
                    let share = CGFloat(milli) / 1000
                    #expect(Color.mix(swatches[index], next, share) == Self.referenceMix(swatches[index], next, share))
                }
            }
        }
    }

    @Test("StoneCache reuses geometry, shadow masks, outer shadow, and base colors across frames and invalidates on key changes")
    func cacheReuseAndInvalidation() {
        let cache = StoneCache()
        let daylight = PaletteColors.daylight.stone
        let evening = PaletteColors.evening.stone

        // Cold build for initial configuration.
        let initial = cache.assets(paint: daylight, thumbSide: .right, size: 318, displayScale: 3)
        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 1)
        #expect(cache.baseColorsBuildCount == 1)
        #expect(initial.steps.count == StoneShape.steps.count)
        #expect(initial.baseColors.count == StoneShape.steps.count)
        #expect(initial.outerShadow != nil)
        #expect(initial.masks.count == StoneShape.steps.count)
        #expect(initial.masks[0] == nil)
        for index in 1..<StoneShape.steps.count {
            #expect(initial.masks[index] != nil)
        }

        // Repeated frames at constant parameters must reuse all cached tiers.
        for _ in 0..<60 {
            _ = cache.assets(paint: daylight, thumbSide: .right, size: 318, displayScale: 3)
        }
        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 1)
        #expect(cache.baseColorsBuildCount == 1)

        // Palette change rebuilds base colors and outer shadow (different shadow color),
        // while reusing step geometry and monochrome inner masks.
        _ = cache.assets(paint: evening, thumbSide: .right, size: 318, displayScale: 3)
        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 2)
        #expect(cache.baseColorsBuildCount == 2)

        // Handedness change rebuilds geometry, inner masks, and outer shadow,
        // while reusing base colors.
        _ = cache.assets(paint: evening, thumbSide: .left, size: 318, displayScale: 3)
        #expect(cache.geometryBuildCount == 2)
        #expect(cache.innerMaskBuildCount == 2)
        #expect(cache.outerShadowBuildCount == 3)
        #expect(cache.baseColorsBuildCount == 2)

        // Size change rebuilds geometry, inner masks, and outer shadow,
        // while reusing base colors.
        _ = cache.assets(paint: evening, thumbSide: .left, size: 400, displayScale: 3)
        #expect(cache.geometryBuildCount == 3)
        #expect(cache.innerMaskBuildCount == 3)
        #expect(cache.outerShadowBuildCount == 4)
        #expect(cache.baseColorsBuildCount == 2)

        // Display scale change rebuilds inner masks and outer shadow,
        // while reusing geometry and base colors.
        _ = cache.assets(paint: evening, thumbSide: .left, size: 400, displayScale: 2)
        #expect(cache.geometryBuildCount == 3)
        #expect(cache.innerMaskBuildCount == 4)
        #expect(cache.outerShadowBuildCount == 5)
        #expect(cache.baseColorsBuildCount == 2)
    }

    @Test("Precomputed base colors match per-step cold and warm Color.mix values for every palette")
    func precomputedBaseColorsMatch() {
        let cache = StoneCache()
        let last = CGFloat(StoneShape.steps.count - 1)
        for palette in PaletteID.allCases {
            let paint = palette.colors.stone
            let assets = cache.assets(paint: paint, thumbSide: .right, size: 318, displayScale: 2)
            for index in StoneShape.steps.indices {
                let depth = CGFloat(index) / last
                #expect(assets.baseColors[index].cold == Color.mix(paint.coldRim, paint.coldCore, depth))
                #expect(assets.baseColors[index].warm == Color.mix(paint.warmRim, paint.warmCore, depth))
            }
        }
    }

    @Test("Recessed well masks are padded beyond maximum shadow offset plus blur radius")
    func wellMaskPaddingAvoidsSeams() throws {
        let cache = StoneCache()
        let size: CGFloat = 318
        let unit = size / ControlSize.stone
        let minPadding = 7 * unit + 3 * (2.6 * unit)
        let assets = cache.assets(paint: PaletteColors.daylight.stone, thumbSide: .right, size: size, displayScale: 3)

        for index in 1..<StoneShape.steps.count {
            let edgeBounds = assets.steps[index].edge.boundingRect
            let wellRect = try #require(assets.masks[index]?.well.rect)
            #expect(edgeBounds.minX - wellRect.minX >= minPadding)
            #expect(edgeBounds.minY - wellRect.minY >= minPadding)
            #expect(wellRect.maxX - edgeBounds.maxX >= minPadding)
            #expect(wellRect.maxY - edgeBounds.maxY >= minPadding)
        }
    }

    @Test("StonePen renders full breathing and press range using cached assets with zero rebuilds")
    func stonePenDrawsWithCachedAssets() {
        let cache = StoneCache()
        let paint = PaletteColors.daylight.stone
        let size: CGFloat = 318
        let margin = size * 0.12
        let canvasSize = size + margin * 2

        for fullness in [0, 250, 500, 750, 1000] {
            for press in [CGFloat(0), CGFloat(0.5), CGFloat(1)] {
                let assets = cache.assets(paint: paint, thumbSide: .right, size: size, displayScale: 2)
                let view = Canvas { context, _ in
                    context.translateBy(x: margin, y: margin)
                    StonePen(assets: assets, press: press, fullnessMilli: fullness).draw(in: context)
                }
                .frame(width: canvasSize, height: canvasSize)

                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                #expect(renderer.cgImage != nil)
            }
        }

        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 1)
        #expect(cache.baseColorsBuildCount == 1)
    }

    @Test("Cached asset lookup avoids per-frame outline work and Color.mix avoids array overhead")
    func performanceSanityCheck() {
        let clock = ContinuousClock()
        let cache = StoneCache()
        let paint = PaletteColors.daylight.stone

        // Warm up cache once.
        _ = cache.assets(paint: paint, thumbSide: .right, size: 318, displayScale: 3)

        let uncachedDuration = clock.measure {
            for _ in 0..<120 {
                for index in StoneShape.steps.indices {
                    let step = StoneShape.step(index, thumbSide: .right)
                    _ = step.outline(120)
                }
            }
        }

        let cachedDuration = clock.measure {
            for _ in 0..<120 {
                _ = cache.assets(paint: paint, thumbSide: .right, size: 318, displayScale: 3)
            }
        }

        #expect(cache.geometryBuildCount == 1)
        #expect(cachedDuration < uncachedDuration)
    }

    @Test("Immediate cold-miss lookup avoids all blur builds and returns nil shadow placeholders")
    func immediateColdMissAvoidsBlurBuilds() throws {
        StoneCache.clearSharedShadowCaches()
        let clock = ContinuousClock()
        let paint = PaletteColors.daylight.stone
        let immediateCache = StoneCache()

        var immediateAssets: StoneAssets?
        let coldImmediateDuration = clock.measure {
            immediateAssets = immediateCache.immediateAssets(
                paint: paint,
                thumbSide: .right,
                size: 331,
                displayScale: 3
            )
        }

        let assets = try #require(immediateAssets)
        #expect(immediateCache.geometryBuildCount == 1)
        #expect(immediateCache.baseColorsBuildCount == 1)
        #expect(immediateCache.innerMaskBuildCount == 0)
        #expect(immediateCache.outerShadowBuildCount == 0)
        #expect(assets.steps.count == StoneShape.steps.count)
        #expect(assets.baseColors.count == StoneShape.steps.count)
        #expect(assets.outerShadow == nil)
        #expect(assets.masks.count == StoneShape.steps.count)
        #expect(assets.masks.allSatisfy { $0 == nil })

        // StonePen must render cleanly with nil shadow placeholders while shadows load.
        let margin = assets.whole * 0.12
        let canvasSize = assets.whole + margin * 2
        let view = Canvas { context, _ in
            context.translateBy(x: margin, y: margin)
            StonePen(assets: assets, press: 0.25, fullnessMilli: 500).draw(in: context)
        }
        .frame(width: canvasSize, height: canvasSize)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        #expect(renderer.cgImage != nil)

        // Compare against a cold synchronous 15-blur build on a fresh size.
        StoneCache.clearSharedShadowCaches()
        let syncCache = StoneCache()
        let coldSyncDuration = clock.measure {
            _ = syncCache.assets(paint: paint, thumbSide: .right, size: 349, displayScale: 3)
        }
        #expect(syncCache.innerMaskBuildCount == 1)
        #expect(syncCache.outerShadowBuildCount == 1)
        #expect(coldImmediateDuration < coldSyncDuration)
    }

    @Test("Async shadow preparation produces bitmaps matching synchronous dimensions, scales, and rects")
    func asyncShadowsMatchSynchronousBitmaps() async throws {
        StoneCache.clearSharedShadowCaches()
        let paint = PaletteColors.daylight.stone
        let size: CGFloat = 367
        let scale: CGFloat = 3

        let asyncCache = StoneCache()
        let updated = await asyncCache.prepareShadows(
            paint: paint,
            thumbSide: .right,
            size: size,
            displayScale: scale
        )
        #expect(updated)
        #expect(asyncCache.innerMaskBuildCount == 1)
        #expect(asyncCache.outerShadowBuildCount == 1)

        // Second preparation for the same key hits cache without rebuilding.
        let secondUpdate = await asyncCache.prepareShadows(
            paint: paint,
            thumbSide: .right,
            size: size,
            displayScale: scale
        )
        #expect(!secondUpdate)
        #expect(asyncCache.innerMaskBuildCount == 1)
        #expect(asyncCache.outerShadowBuildCount == 1)

        let asyncAssets = asyncCache.immediateAssets(
            paint: paint,
            thumbSide: .right,
            size: size,
            displayScale: scale
        )

        // Build synchronously from a cold shared cache and verify exact geometry/bitmap parity.
        StoneCache.clearSharedShadowCaches()
        let syncCache = StoneCache()
        let syncAssets = syncCache.assets(
            paint: paint,
            thumbSide: .right,
            size: size,
            displayScale: scale
        )

        let asyncOuter = try #require(asyncAssets.outerShadow)
        let syncOuter = try #require(syncAssets.outerShadow)
        #expect(asyncOuter.rect == syncOuter.rect)
        #expect(asyncOuter.scale == syncOuter.scale)
        #expect(asyncOuter.image.width == syncOuter.image.width)
        #expect(asyncOuter.image.height == syncOuter.image.height)

        #expect(asyncAssets.masks[0] == nil)
        for index in 1..<StoneShape.steps.count {
            let asyncMask = try #require(asyncAssets.masks[index])
            let syncMask = try #require(syncAssets.masks[index])
            #expect(asyncMask.raised.rect == syncMask.raised.rect)
            #expect(asyncMask.raised.scale == syncMask.raised.scale)
            #expect(asyncMask.raised.image.width == syncMask.raised.image.width)
            #expect(asyncMask.raised.image.height == syncMask.raised.image.height)
            #expect(asyncMask.well.rect == syncMask.well.rect)
            #expect(asyncMask.well.scale == syncMask.well.scale)
            #expect(asyncMask.well.image.width == syncMask.well.image.width)
            #expect(asyncMask.well.image.height == syncMask.well.image.height)
        }
    }

    @Test("Cancelling superseded shadow preparation prevents stale entries from populating the cache")
    func asyncShadowPreparationCancelsOnKeyChange() async {
        StoneCache.clearSharedShadowCaches()
        let paint = PaletteColors.daylight.stone
        let cache = StoneCache()

        let staleTask = Task {
            await cache.prepareShadows(paint: paint, thumbSide: .right, size: 383, displayScale: 3)
        }
        staleTask.cancel()

        let activeTask = Task {
            await cache.prepareShadows(paint: paint, thumbSide: .right, size: 397, displayScale: 3)
        }

        let staleUpdated = await staleTask.value
        let activeUpdated = await activeTask.value

        #expect(!staleUpdated)
        #expect(activeUpdated)

        let activeAssets = cache.immediateAssets(paint: paint, thumbSide: .right, size: 397, displayScale: 3)
        #expect(activeAssets.outerShadow != nil)
        for index in 1..<StoneShape.steps.count {
            #expect(activeAssets.masks[index] != nil)
        }

        let staleAssets = cache.immediateAssets(paint: paint, thumbSide: .right, size: 383, displayScale: 3)
        #expect(staleAssets.outerShadow == nil)
        #expect(staleAssets.masks.allSatisfy { $0 == nil })
    }

    @Test("Memory warnings evict static shared shadow caches and allow regeneration")
    func memoryWarningEvictsSharedShadowCaches() async {
        StoneCache.clearSharedShadowCaches()
        let paint = PaletteColors.daylight.stone
        let cache = StoneCache()

        let populated = await cache.prepareShadows(paint: paint, thumbSide: .right, size: 409, displayScale: 3)
        #expect(populated)
        #expect(StoneCache.sharedMaskCacheCount > 0)
        #expect(StoneCache.sharedOuterShadowCacheCount > 0)

        NotificationCenter.default.post(name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        await withCheckedContinuation { continuation in
            OperationQueue.main.addOperation {
                continuation.resume()
            }
        }

        #expect(StoneCache.sharedMaskCacheCount == 0)
        #expect(StoneCache.sharedOuterShadowCacheCount == 0)

        let freshCache = StoneCache()
        let afterEviction = freshCache.immediateAssets(paint: paint, thumbSide: .right, size: 409, displayScale: 3)
        #expect(afterEviction.outerShadow == nil)
        #expect(afterEviction.masks.allSatisfy { $0 == nil })

        let regenerated = await freshCache.prepareShadows(paint: paint, thumbSide: .right, size: 409, displayScale: 3)
        #expect(regenerated)
        #expect(StoneCache.sharedMaskCacheCount == 1)
        #expect(StoneCache.sharedOuterShadowCacheCount == 1)
    }

    @Test("StoneCache caches zero-size empty masks and nil outer shadows without rebuilding")
    func zeroSizeAndNilOuterShadowAreCached() {
        let cache = StoneCache()
        let paint = PaletteColors.daylight.stone

        let zero = cache.assets(paint: paint, thumbSide: .right, size: 0, displayScale: 3)
        #expect(zero.whole == 0)
        #expect(zero.steps.count == StoneShape.steps.count)
        #expect(zero.masks.count == StoneShape.steps.count)
        #expect(zero.masks.allSatisfy { $0 == nil })
        #expect(zero.outerShadow == nil)
        #expect(zero.baseColors.count == StoneShape.steps.count)
        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 1)
        #expect(cache.baseColorsBuildCount == 1)

        // Repeated zero and negative (clamped to zero) lookups must hit the local cache,
        // including the cached nil outer shadow.
        for size in [CGFloat(0), CGFloat(0), CGFloat(-12)] {
            let hit = cache.assets(paint: paint, thumbSide: .right, size: size, displayScale: 3)
            #expect(hit.whole == 0)
            #expect(hit.masks.allSatisfy { $0 == nil })
            #expect(hit.outerShadow == nil)
        }
        #expect(cache.geometryBuildCount == 1)
        #expect(cache.innerMaskBuildCount == 1)
        #expect(cache.outerShadowBuildCount == 1)
        #expect(cache.baseColorsBuildCount == 1)
    }

    @Test("StoneCache promotes shared entries across instances for both bitmaps and cached nil outer shadows")
    func sharedCachePromotionAcrossInstances() throws {
        StoneCache.clearSharedShadowCaches()
        let firstCache = StoneCache()
        let secondCache = StoneCache()
        let paint = PaletteColors.daylight.stone

        // Populate shared tiers from the first instance.
        let first = firstCache.assets(paint: paint, thumbSide: .right, size: 276, displayScale: 2)
        #expect(firstCache.geometryBuildCount == 1)
        #expect(firstCache.innerMaskBuildCount == 1)
        #expect(firstCache.outerShadowBuildCount == 1)
        #expect(firstCache.baseColorsBuildCount == 1)

        // Second instance increments counters on local miss, then promotes the shared entries.
        let second = secondCache.assets(paint: paint, thumbSide: .right, size: 276, displayScale: 2)
        #expect(secondCache.geometryBuildCount == 1)
        #expect(secondCache.innerMaskBuildCount == 1)
        #expect(secondCache.outerShadowBuildCount == 1)
        #expect(secondCache.baseColorsBuildCount == 1)

        let firstOuter = try #require(first.outerShadow)
        let secondOuter = try #require(second.outerShadow)
        #expect(firstOuter.image === secondOuter.image)
        #expect(firstOuter.rect == secondOuter.rect)
        #expect(firstOuter.scale == secondOuter.scale)
        #expect(first.baseColors == second.baseColors)
        for index in 1..<StoneShape.steps.count {
            let firstMask = try #require(first.masks[index])
            let secondMask = try #require(second.masks[index])
            #expect(firstMask.raised.image === secondMask.raised.image)
            #expect(firstMask.well.image === secondMask.well.image)
        }

        // Subsequent calls on the second instance must hit its local cache.
        _ = secondCache.assets(paint: paint, thumbSide: .right, size: 276, displayScale: 2)
        #expect(secondCache.geometryBuildCount == 1)
        #expect(secondCache.innerMaskBuildCount == 1)
        #expect(secondCache.outerShadowBuildCount == 1)
        #expect(secondCache.baseColorsBuildCount == 1)

        // Shared promotion also preserves cached nil outer shadows and empty masks for zero size.
        let firstZero = firstCache.assets(paint: paint, thumbSide: .left, size: 0, displayScale: 2)
        #expect(firstZero.outerShadow == nil)
        #expect(firstZero.masks.allSatisfy { $0 == nil })

        let secondZero = secondCache.assets(paint: paint, thumbSide: .left, size: 0, displayScale: 2)
        #expect(secondZero.outerShadow == nil)
        #expect(secondZero.masks.allSatisfy { $0 == nil })
        #expect(secondCache.geometryBuildCount == 2)
        #expect(secondCache.innerMaskBuildCount == 2)
        #expect(secondCache.outerShadowBuildCount == 2)
        #expect(secondCache.baseColorsBuildCount == 1)

        _ = secondCache.assets(paint: paint, thumbSide: .left, size: 0, displayScale: 2)
        #expect(secondCache.geometryBuildCount == 2)
        #expect(secondCache.innerMaskBuildCount == 2)
        #expect(secondCache.outerShadowBuildCount == 2)
        #expect(secondCache.baseColorsBuildCount == 1)
    }
}
