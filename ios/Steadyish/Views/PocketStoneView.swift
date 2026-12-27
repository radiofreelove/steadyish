import CoreImage
import SwiftUI
import UIKit

/// The stone a thumb rests on.
///
/// Steps rise out of it as a breath comes in and sink back as it goes out, so it
/// can be followed from the corner of an eye. It pulses with the breath too, so
/// it works in a dark room with the sound off.
struct PocketStoneView: View {
    @Environment(\.look) private var look
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsOn
    @GestureState private var isTouched = false
    let stone: PocketStoneEngine
    let size: CGFloat

    var body: some View {
        Gliding(value: isTouched ? 1 : 0) { press in
            Paced(stone: stone) { frame in
                Gliding(value: fullness(frame)) { fullness in
                    StonePicture(
                        paint: look.colors.stone,
                        thumbSide: look.thumbSide,
                        size: size,
                        press: press,
                        fullness: fullness
                    )
                }
                // While it runs, the clock moves it. When it stops, it sinks back.
                .animation(look.settle, value: stone.stage == .running)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(UIText.pacerLabel)
                .accessibilityValue(spoken(frame))
                .accessibilityHint(stone.hint)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { toggle() }
                .accessibilityIdentifier("pocket-stone")
                .onChange(of: frame.phase) { _, phase in
                    if phase == .inhale || phase == .exhale { announce(phase.word) }
                }
            }
        }
        .animation(look.answer, value: isTouched)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0).updating($isTouched) { _, isTouched, _ in isTouched = true }
        )
        .onChange(of: isTouched) {
            if isTouched { stone.press() } else { stone.lift() }
        }
        .onChange(of: stone.stage) { _, stage in
            switch stage {
            case .running: announce(stone.frame.phase.word)
            case .finished: AccessibilityNotification.Announcement(UIText.pacerDone).post()
            case .ready, .paused: break
            }
        }
    }

    /// With Reduce Motion nothing glides. The stone goes straight to where this
    /// part of the breath ends.
    private func fullness(_ frame: PacerFrame) -> CGFloat {
        guard stone.stage == .running else { return 0 }
        return CGFloat(look.isStill ? frame.stillMilli : frame.fullnessMilli)
    }

    // MARK: VoiceOver

    private func spoken(_ frame: PacerFrame) -> String {
        let word = stone.word(for: frame)
        guard stone.stage == .running else { return word }
        return "\(word), \(stone.count(in: frame))"
    }

    /// A double tap starts and pauses. Holding still works too.
    private func toggle() {
        switch stone.stage {
        case .running: stone.pause()
        case .finished: stone.startOver()
        case .ready, .paused: stone.startWithoutHolding()
        }
    }

    private func announce(_ word: String) {
        guard voiceOverIsOn, stone.stage == .running else { return }
        AccessibilityNotification.Announcement(word).post()
    }
}

extension PocketStoneEngine {
    /// What to do right now.
    func word(for frame: PacerFrame) -> String {
        switch stage {
        case .ready: UIText.holdToStart
        case .running: frame.phase.word
        case .paused: UIText.paused
        case .finished: UIText.pacerDone
        }
    }

    func count(in frame: PacerFrame) -> String {
        UIText.breathCount.filling(frame.breath, pattern.cycles)
    }

    /// How to start it on this device.
    var hint: String { canBeFelt ? AppCopy.pocketStoneHold : AppCopy.pocketStoneFallback }
}

extension HapticPhase {
    var word: String {
        switch self {
        case .inhale: UIText.breatheIn
        case .topUp: UIText.topUp
        case .exhale: UIText.breatheOut
        case .pause: UIText.rest
        }
    }
}

/// Redraws something along with a breath, and not at all while nothing runs.
///
/// Thirty pictures a second are plenty for something this slow, and they spare
/// the battery.
struct Paced<Content: View>: View {
    @Environment(\.look) private var look
    let stone: PocketStoneEngine
    @ViewBuilder let content: (PacerFrame) -> Content

    var body: some View {
        TimelineView(
            .animation(minimumInterval: look.isStill ? 0.2 : 1 / 30, paused: stone.stage != .running)
        ) { _ in
            content(stone.frame)
        }
    }
}

/// Moves a number to where it should be, and draws every step of the way.
private struct Gliding<Content: View>: View, Animatable {
    var value: CGFloat
    @ViewBuilder let content: (CGFloat) -> Content

    nonisolated var animatableData: CGFloat {
        get { value }
        set { value = newValue }
    }

    var body: some View { content(value) }
}

/// The stone at one moment.
private struct StonePicture: View {
    private struct ShadowKey: Equatable {
        let shadow: UInt32
        let thumbSide: ThumbSide
        let size: CGFloat
        let displayScale: CGFloat
    }

    @Environment(\.displayScale) private var displayScale
    @State private var cache = StoneCache()
    @State private var shadowRevision = 0
    let paint: StonePaint
    let thumbSide: ThumbSide
    let size: CGFloat
    /// How far a thumb pushes it down, from 0 to 1.
    let press: CGFloat
    /// How full the lungs are, from 0 to 1000.
    let fullness: CGFloat

    var body: some View {
        // Its shadow falls past the edge of the stone.
        let _ = shadowRevision
        let margin = size * 0.12
        let shadowKey = ShadowKey(
            shadow: paint.shadow,
            thumbSide: thumbSide,
            size: max(size, 0),
            displayScale: max(displayScale, 1)
        )
        let assets = cache.immediateAssets(
            paint: paint,
            thumbSide: thumbSide,
            size: size,
            displayScale: displayScale
        )
        Canvas { context, _ in
            context.translateBy(x: margin, y: margin)
            StonePen(
                assets: assets,
                press: press,
                fullnessMilli: Int(fullness.rounded())
            )
            .draw(in: context)
        }
        .padding(-margin)
        .frame(width: size, height: size)
        .task(id: shadowKey) {
            let updated = await cache.prepareShadows(
                paint: paint,
                thumbSide: thumbSide,
                size: size,
                displayScale: displayScale
            )
            if updated, !Task.isCancelled {
                shadowRevision &+= 1
            }
        }
    }
}

/// A pre-rendered blurred bitmap and its placement rectangle in stone coordinates.
struct CachedShadowBitmap: Sendable {
    let image: CGImage
    let rect: CGRect
    let scale: CGFloat
}

/// Precomputed outline and gradient endpoints for one step of the stone.
struct CachedStepGeometry: Sendable {
    let edge: Path
    let gradientStart: CGPoint
    let gradientEnd: CGPoint
}

/// Monochrome blurred shadow masks for one inner step.
struct CachedStepMasks: Sendable {
    let raised: CachedShadowBitmap
    let well: CachedShadowBitmap
}

/// Precomputed cold and warm base face colors for one step.
struct StepBaseColors: Equatable, Sendable {
    let cold: UInt32
    let warm: UInt32
}

/// Immutable snapshot of cached stone geometry, shadow bitmaps, and base colors.
struct StoneAssets: Sendable {
    let paint: StonePaint
    let thumbSide: ThumbSide
    let whole: CGFloat
    let displayScale: CGFloat
    let steps: [CachedStepGeometry]
    let outerShadow: CachedShadowBitmap?
    let masks: [CachedStepMasks?]
    let baseColors: [StepBaseColors]
}

/// Offloads CoreImage Gaussian blur passes and `CIContext` ownership off `@MainActor`.
private actor StoneBlurRenderer {
    static let shared = StoneBlurRenderer()

    private var ciContextStorage: CIContext?

    private var ciContext: CIContext {
        if let ciContextStorage { return ciContextStorage }
        let created = CIContext()
        ciContextStorage = created
        return created
    }

    func renderInnerMasks(
        steps: [CachedStepGeometry],
        size: CGFloat,
        displayScale: CGFloat
    ) throws -> [CachedStepMasks?] {
        try Self.renderInnerMasks(
            using: ciContext,
            steps: steps,
            size: size,
            displayScale: displayScale,
            checkCancellation: true
        )
    }

    func renderOuterShadow(
        outerEdge: Path,
        shadow: UInt32,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) throws -> CachedShadowBitmap? {
        try Self.renderOuterShadow(
            using: ciContext,
            outerEdge: outerEdge,
            shadow: shadow,
            thumbSide: thumbSide,
            size: size,
            displayScale: displayScale,
            checkCancellation: true
        )
    }

    nonisolated static func renderInnerMasks(
        using ciContext: CIContext,
        steps: [CachedStepGeometry],
        size: CGFloat,
        displayScale: CGFloat,
        checkCancellation: Bool
    ) throws -> [CachedStepMasks?] {
        guard size > 0 else {
            return Array<CachedStepMasks?>(repeating: nil, count: steps.count)
        }

        let unit = size / ControlSize.stone
        let raisedRadius = 3 * unit
        let raisedPad = ceil(3 * raisedRadius) + 2
        let wellRadius = 2.6 * unit
        // Pad well masks well beyond max offset (7 * unit) + blur support (3 * 2.6 * unit)
        // so clipped edges never expose hard seams.
        let wellPad = ceil(max(20 * unit, 7 * unit + 3 * wellRadius + 4))

        var built: [CachedStepMasks?] = []
        built.reserveCapacity(steps.count)

        for (index, step) in steps.enumerated() {
            if checkCancellation { try Task.checkCancellation() }
            guard index > 0 else {
                built.append(nil)
                continue
            }
            let bounds = step.edge.boundingRect
            let raisedRect = pixelAligned(bounds.insetBy(dx: -raisedPad, dy: -raisedPad), scale: displayScale)
            let wellRect = pixelAligned(bounds.insetBy(dx: -wellPad, dy: -wellPad), scale: displayScale)

            guard let raised = renderBlurredBitmap(
                using: ciContext,
                rect: raisedRect,
                scale: displayScale,
                blurRadius: raisedRadius,
                clampToExtent: false,
                draw: { cg in
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.addPath(step.edge.cgPath)
                    cg.fillPath()
                }
            ) else {
                built.append(nil)
                continue
            }

            if checkCancellation { try Task.checkCancellation() }

            guard let well = renderBlurredBitmap(
                using: ciContext,
                rect: wellRect,
                scale: displayScale,
                blurRadius: wellRadius,
                clampToExtent: true,
                draw: { cg in
                    cg.setFillColor(UIColor.white.cgColor)
                    cg.addRect(wellRect.insetBy(dx: -2, dy: -2))
                    cg.addPath(step.edge.cgPath)
                    cg.fillPath(using: .evenOdd)
                }
            ) else {
                built.append(nil)
                continue
            }

            built.append(CachedStepMasks(raised: raised, well: well))
        }

        if checkCancellation { try Task.checkCancellation() }
        return built
    }

    nonisolated static func renderOuterShadow(
        using ciContext: CIContext,
        outerEdge: Path,
        shadow: UInt32,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat,
        checkCancellation: Bool
    ) throws -> CachedShadowBitmap? {
        if checkCancellation { try Task.checkCancellation() }
        guard size > 0 else { return nil }

        let unit = size / ControlSize.stone
        let side: CGFloat = thumbSide == .right ? 1 : -1
        let blurRadius = 9 * unit
        let pad = ceil(3 * blurRadius) + 2
        let renderRect = pixelAligned(outerEdge.boundingRect.insetBy(dx: -pad, dy: -pad), scale: displayScale)
        let color = srgbColor(rgb: shadow, alpha: 0.55)

        let built = renderBlurredBitmap(
            using: ciContext,
            rect: renderRect,
            scale: displayScale,
            blurRadius: blurRadius,
            clampToExtent: false
        ) { cg in
            cg.setFillColor(color)
            cg.addPath(outerEdge.cgPath)
            cg.fillPath()
        }.map { bitmap in
            CachedShadowBitmap(
                image: bitmap.image,
                rect: bitmap.rect.offsetBy(dx: side * 5 * unit, dy: 17 * unit),
                scale: bitmap.scale
            )
        }

        if checkCancellation { try Task.checkCancellation() }
        return built
    }

    nonisolated static func pixelAligned(_ rect: CGRect, scale: CGFloat) -> CGRect {
        let minX = floor(rect.minX * scale) / scale
        let minY = floor(rect.minY * scale) / scale
        let maxX = ceil(rect.maxX * scale) / scale
        let maxY = ceil(rect.maxY * scale) / scale
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    nonisolated static func srgbColor(rgb: UInt32, alpha: CGFloat) -> CGColor {
        UIColor(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        ).cgColor
    }

    nonisolated static func renderBlurredBitmap(
        using ciContext: CIContext,
        rect: CGRect,
        scale: CGFloat,
        blurRadius: CGFloat,
        clampToExtent: Bool,
        draw: (CGContext) -> Void
    ) -> CachedShadowBitmap? {
        guard rect.width > 0, rect.height > 0, scale > 0 else { return nil }

        let renderScale = min(scale, 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = renderScale
        format.opaque = false
        format.preferredRange = .standard
        let renderer = UIGraphicsImageRenderer(size: rect.size, format: format)
        let rendered = renderer.image { context in
            let cg = context.cgContext
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            draw(cg)
        }
        guard let source = rendered.cgImage else { return nil }
        guard blurRadius > 0 else { return CachedShadowBitmap(image: source, rect: rect, scale: renderScale) }

        let input = CIImage(cgImage: source)
        guard let filter = CIFilter(name: "CIGaussianBlur") else {
            return CachedShadowBitmap(image: source, rect: rect, scale: renderScale)
        }
        filter.setValue(clampToExtent ? input.clampedToExtent() : input, forKey: kCIInputImageKey)
        filter.setValue(NSNumber(value: Double(blurRadius * renderScale)), forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage,
              let blurred = ciContext.createCGImage(output, from: input.extent) else {
            return CachedShadowBitmap(image: source, rect: rect, scale: renderScale)
        }
        return CachedShadowBitmap(image: blurred, rect: rect, scale: renderScale)
    }
}

/// Caches static stone step outlines, blurred shadow bitmaps, and per-step base
/// colors across frames so breathing and press animations avoid per-frame path
/// building and Gaussian blur passes.
@MainActor
final class StoneCache {
    private struct GeometryKey: Equatable {
        let thumbSide: ThumbSide
        let size: CGFloat
    }

    private struct MaskKey: Hashable, Sendable {
        let thumbSide: ThumbSide
        let size: CGFloat
        let displayScale: CGFloat
    }

    private struct OuterShadowKey: Hashable, Sendable {
        let shadow: UInt32
        let thumbSide: ThumbSide
        let size: CGFloat
        let displayScale: CGFloat
    }

    private struct InFlightEntry<Value: Sendable> {
        let id: UUID
        let task: Task<Value, Error>
        var waiters: Set<UUID>
    }

    private static var syncCIContextStorage: CIContext?
    private static var syncCIContext: CIContext {
        if let syncCIContextStorage { return syncCIContextStorage }
        let created = CIContext()
        syncCIContextStorage = created
        return created
    }

    private static let instanceLimit = 24
    private static let sharedLimit = 32

    private static var sharedGeometry: [(key: GeometryKey, value: [CachedStepGeometry])] = []
    private static var sharedMasks: [(key: MaskKey, value: [CachedStepMasks?])] = []
    private static var sharedOuterShadows: [(key: OuterShadowKey, value: CachedShadowBitmap?)] = []
    private static var sharedBaseColors: [(key: StonePaint, value: [StepBaseColors])] = []

    private static var inFlightMasks: [MaskKey: InFlightEntry<[CachedStepMasks?]>] = [:]
    private static var inFlightOuterShadows: [OuterShadowKey: InFlightEntry<CachedShadowBitmap?>] = [:]
    private static var memoryWarningObserver: (any NSObjectProtocol)?

    private var cachedSteps: [(key: GeometryKey, value: [CachedStepGeometry])] = []
    private var cachedMasks: [(key: MaskKey, value: [CachedStepMasks?])] = []
    private var cachedOuterShadows: [(key: OuterShadowKey, value: CachedShadowBitmap?)] = []
    private var cachedBaseColors: [(key: StonePaint, value: [StepBaseColors])] = []

    private(set) var geometryBuildCount = 0
    private(set) var innerMaskBuildCount = 0
    private(set) var outerShadowBuildCount = 0
    private(set) var baseColorsBuildCount = 0

    static var sharedMaskCacheCount: Int { sharedMasks.count }
    static var sharedOuterShadowCacheCount: Int { sharedOuterShadows.count }

    init() {
        Self.installMemoryWarningObserverIfNeeded()
    }

    static func clearSharedShadowCaches() {
        sharedMasks.removeAll()
        sharedOuterShadows.removeAll()
    }

    private static func installMemoryWarningObserverIfNeeded() {
        guard memoryWarningObserver == nil else { return }
        memoryWarningObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { @Sendable _ in
            MainActor.assumeIsolated {
                StoneCache.clearSharedShadowCaches()
            }
        }
    }

    /// Returns geometry and base colors immediately, using cached shadow bitmaps when available
    /// and `nil` placeholders on a cache miss so `@MainActor` layout never blocks on CoreImage blurs.
    func immediateAssets(
        paint: StonePaint,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) -> StoneAssets {
        let validSize = max(size, 0)
        let validScale = max(displayScale, 1)

        let steps = cachedGeometry(thumbSide: thumbSide, size: validSize)
        let baseColors = cachedBaseColors(for: paint)

        let maskKey = MaskKey(thumbSide: thumbSide, size: validSize, displayScale: validScale)
        let masks: [CachedStepMasks?]
        if let hit = Self.lookup(maskKey, in: cachedMasks) {
            masks = hit
        } else if let shared = Self.lookup(maskKey, in: Self.sharedMasks) {
            Self.store(shared, for: maskKey, in: &cachedMasks, limit: Self.instanceLimit)
            masks = shared
        } else {
            masks = Array<CachedStepMasks?>(repeating: nil, count: steps.count)
        }

        let outerKey = OuterShadowKey(
            shadow: paint.shadow,
            thumbSide: thumbSide,
            size: validSize,
            displayScale: validScale
        )
        let outerShadow: CachedShadowBitmap?
        if let hit = Self.lookup(outerKey, in: cachedOuterShadows) {
            outerShadow = hit
        } else if let shared = Self.lookup(outerKey, in: Self.sharedOuterShadows) {
            Self.store(shared, for: outerKey, in: &cachedOuterShadows, limit: Self.instanceLimit)
            outerShadow = shared
        } else {
            outerShadow = nil
        }

        return StoneAssets(
            paint: paint,
            thumbSide: thumbSide,
            whole: validSize,
            displayScale: validScale,
            steps: steps,
            outerShadow: outerShadow,
            masks: masks,
            baseColors: baseColors
        )
    }

    /// Renders any missing shadow bitmaps on the background blur actor, deduplicating in-flight work
    /// per key, and stores completed entries on `@MainActor`. Returns `true` when new shadows were loaded.
    @discardableResult
    func prepareShadows(
        paint: StonePaint,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) async -> Bool {
        guard !Task.isCancelled else { return false }

        let validSize = max(size, 0)
        let validScale = max(displayScale, 1)
        let steps = cachedGeometry(thumbSide: thumbSide, size: validSize)

        let maskKey = MaskKey(thumbSide: thumbSide, size: validSize, displayScale: validScale)
        let outerKey = OuterShadowKey(
            shadow: paint.shadow,
            thumbSide: thumbSide,
            size: validSize,
            displayScale: validScale
        )

        var didUpdate = false
        var needsMasks = false
        if Self.lookup(maskKey, in: cachedMasks) != nil {
            needsMasks = false
        } else if let shared = Self.lookup(maskKey, in: Self.sharedMasks) {
            Self.store(shared, for: maskKey, in: &cachedMasks, limit: Self.instanceLimit)
            didUpdate = true
        } else {
            needsMasks = true
        }

        var needsOuterShadow = false
        if Self.lookup(outerKey, in: cachedOuterShadows) != nil {
            needsOuterShadow = false
        } else if let shared = Self.lookup(outerKey, in: Self.sharedOuterShadows) {
            Self.store(shared, for: outerKey, in: &cachedOuterShadows, limit: Self.instanceLimit)
            didUpdate = true
        } else {
            needsOuterShadow = true
        }

        guard needsMasks || needsOuterShadow else { return didUpdate }

        if validSize <= 0 {
            if needsMasks {
                let empty = Array<CachedStepMasks?>(repeating: nil, count: steps.count)
                innerMaskBuildCount += 1
                Self.store(empty, for: maskKey, in: &Self.sharedMasks, limit: Self.sharedLimit)
                Self.store(empty, for: maskKey, in: &cachedMasks, limit: Self.instanceLimit)
                didUpdate = true
            }
            if needsOuterShadow {
                outerShadowBuildCount += 1
                Self.store(nil, for: outerKey, in: &Self.sharedOuterShadows, limit: Self.sharedLimit)
                Self.store(nil, for: outerKey, in: &cachedOuterShadows, limit: Self.instanceLimit)
                didUpdate = true
            }
            return didUpdate
        }

        do {
            if needsMasks {
                let builtMasks = try await Self.loadInnerMasks(
                    for: maskKey,
                    steps: steps,
                    size: validSize,
                    displayScale: validScale
                )
                try Task.checkCancellation()
                if Self.lookup(maskKey, in: cachedMasks) == nil {
                    innerMaskBuildCount += 1
                    Self.store(builtMasks, for: maskKey, in: &Self.sharedMasks, limit: Self.sharedLimit)
                    Self.store(builtMasks, for: maskKey, in: &cachedMasks, limit: Self.instanceLimit)
                    didUpdate = true
                }
            }

            if needsOuterShadow, let outerEdge = steps.first?.edge {
                let builtOuter = try await Self.loadOuterShadow(
                    for: outerKey,
                    outerEdge: outerEdge,
                    shadow: paint.shadow,
                    thumbSide: thumbSide,
                    size: validSize,
                    displayScale: validScale
                )
                try Task.checkCancellation()
                if Self.lookup(outerKey, in: cachedOuterShadows) == nil {
                    outerShadowBuildCount += 1
                    Self.store(builtOuter, for: outerKey, in: &Self.sharedOuterShadows, limit: Self.sharedLimit)
                    Self.store(builtOuter, for: outerKey, in: &cachedOuterShadows, limit: Self.instanceLimit)
                    didUpdate = true
                }
            }
        } catch is CancellationError {
            return false
        } catch {
            return didUpdate
        }

        return didUpdate
    }

    func assets(
        paint: StonePaint,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) -> StoneAssets {
        let validSize = max(size, 0)
        let validScale = max(displayScale, 1)

        let steps = cachedGeometry(thumbSide: thumbSide, size: validSize)
        let masks = cachedInnerMasks(steps: steps, thumbSide: thumbSide, size: validSize, displayScale: validScale)
        let outerShadow = cachedOuterShadow(
            steps: steps,
            shadow: paint.shadow,
            thumbSide: thumbSide,
            size: validSize,
            displayScale: validScale
        )
        let baseColors = cachedBaseColors(for: paint)

        return StoneAssets(
            paint: paint,
            thumbSide: thumbSide,
            whole: validSize,
            displayScale: validScale,
            steps: steps,
            outerShadow: outerShadow,
            masks: masks,
            baseColors: baseColors
        )
    }

    private static func loadInnerMasks(
        for key: MaskKey,
        steps: [CachedStepGeometry],
        size: CGFloat,
        displayScale: CGFloat
    ) async throws -> [CachedStepMasks?] {
        let waiterID = UUID()
        let entryID: UUID
        let task: Task<[CachedStepMasks?], Error>
        if var existing = inFlightMasks[key] {
            existing.waiters.insert(waiterID)
            inFlightMasks[key] = existing
            entryID = existing.id
            task = existing.task
        } else {
            entryID = UUID()
            task = Task {
                try await StoneBlurRenderer.shared.renderInnerMasks(
                    steps: steps,
                    size: size,
                    displayScale: displayScale
                )
            }
            inFlightMasks[key] = InFlightEntry(id: entryID, task: task, waiters: [waiterID])
        }

        return try await withTaskCancellationHandler {
            defer {
                releaseInFlightMask(key: key, entryID: entryID, waiterID: waiterID)
            }
            let built = try await task.value
            try Task.checkCancellation()
            return built
        } onCancel: {
            Task { @MainActor in
                StoneCache.releaseInFlightMask(key: key, entryID: entryID, waiterID: waiterID)
            }
        }
    }

    private static func releaseInFlightMask(key: MaskKey, entryID: UUID, waiterID: UUID) {
        guard var entry = inFlightMasks[key], entry.id == entryID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightMasks.removeValue(forKey: key)
            entry.task.cancel()
        } else {
            inFlightMasks[key] = entry
        }
    }

    private static func loadOuterShadow(
        for key: OuterShadowKey,
        outerEdge: Path,
        shadow: UInt32,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) async throws -> CachedShadowBitmap? {
        let waiterID = UUID()
        let entryID: UUID
        let task: Task<CachedShadowBitmap?, Error>
        if var existing = inFlightOuterShadows[key] {
            existing.waiters.insert(waiterID)
            inFlightOuterShadows[key] = existing
            entryID = existing.id
            task = existing.task
        } else {
            entryID = UUID()
            task = Task {
                try await StoneBlurRenderer.shared.renderOuterShadow(
                    outerEdge: outerEdge,
                    shadow: shadow,
                    thumbSide: thumbSide,
                    size: size,
                    displayScale: displayScale
                )
            }
            inFlightOuterShadows[key] = InFlightEntry(id: entryID, task: task, waiters: [waiterID])
        }

        return try await withTaskCancellationHandler {
            defer {
                releaseInFlightOuterShadow(key: key, entryID: entryID, waiterID: waiterID)
            }
            let built = try await task.value
            try Task.checkCancellation()
            return built
        } onCancel: {
            Task { @MainActor in
                StoneCache.releaseInFlightOuterShadow(key: key, entryID: entryID, waiterID: waiterID)
            }
        }
    }

    private static func releaseInFlightOuterShadow(key: OuterShadowKey, entryID: UUID, waiterID: UUID) {
        guard var entry = inFlightOuterShadows[key], entry.id == entryID else { return }
        entry.waiters.remove(waiterID)
        if entry.waiters.isEmpty {
            inFlightOuterShadows.removeValue(forKey: key)
            entry.task.cancel()
        } else {
            inFlightOuterShadows[key] = entry
        }
    }

    private static func lookup<Key: Equatable, Value>(
        _ key: Key,
        in entries: [(key: Key, value: Value)]
    ) -> Value? {
        entries.first { $0.key == key }?.value
    }

    private static func store<Key: Equatable, Value>(
        _ value: Value,
        for key: Key,
        in entries: inout [(key: Key, value: Value)],
        limit: Int
    ) {
        if let index = entries.firstIndex(where: { $0.key == key }) {
            entries.remove(at: index)
        } else if entries.count >= limit {
            entries.removeFirst()
        }
        entries.append((key: key, value: value))
    }

    private func cachedGeometry(thumbSide: ThumbSide, size: CGFloat) -> [CachedStepGeometry] {
        let key = GeometryKey(thumbSide: thumbSide, size: size)
        if let hit = Self.lookup(key, in: cachedSteps) { return hit }
        geometryBuildCount += 1
        if let shared = Self.lookup(key, in: Self.sharedGeometry) {
            Self.store(shared, for: key, in: &cachedSteps, limit: Self.instanceLimit)
            return shared
        }

        let side: CGFloat = thumbSide == .right ? 1 : -1
        let built = StoneShape.steps.indices.map { index -> CachedStepGeometry in
            let step = StoneShape.step(index, thumbSide: thumbSide)
            let edge = Path { path in
                path.addLines(step.outline(120).map { CGPoint(x: $0.x * size, y: $0.y * size) })
                path.closeSubpath()
            }
            let (x, y) = (step.centerX * size, step.centerY * size)
            let (across, down) = (side * step.radiusX * size, step.radiusY * size)
            return CachedStepGeometry(
                edge: edge,
                gradientStart: CGPoint(x: x - 0.72 * across, y: y - 0.95 * down),
                gradientEnd: CGPoint(x: x + 0.62 * across, y: y + 0.95 * down)
            )
        }
        Self.store(built, for: key, in: &Self.sharedGeometry, limit: Self.sharedLimit)
        Self.store(built, for: key, in: &cachedSteps, limit: Self.instanceLimit)
        return built
    }

    private func cachedInnerMasks(
        steps: [CachedStepGeometry],
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) -> [CachedStepMasks?] {
        let key = MaskKey(thumbSide: thumbSide, size: size, displayScale: displayScale)
        if let hit = Self.lookup(key, in: cachedMasks) { return hit }
        innerMaskBuildCount += 1
        if let shared = Self.lookup(key, in: Self.sharedMasks) {
            Self.store(shared, for: key, in: &cachedMasks, limit: Self.instanceLimit)
            return shared
        }

        let built = (try? StoneBlurRenderer.renderInnerMasks(
            using: Self.syncCIContext,
            steps: steps,
            size: size,
            displayScale: displayScale,
            checkCancellation: false
        )) ?? Array<CachedStepMasks?>(repeating: nil, count: steps.count)

        Self.store(built, for: key, in: &Self.sharedMasks, limit: Self.sharedLimit)
        Self.store(built, for: key, in: &cachedMasks, limit: Self.instanceLimit)
        return built
    }

    private func cachedOuterShadow(
        steps: [CachedStepGeometry],
        shadow: UInt32,
        thumbSide: ThumbSide,
        size: CGFloat,
        displayScale: CGFloat
    ) -> CachedShadowBitmap? {
        let key = OuterShadowKey(shadow: shadow, thumbSide: thumbSide, size: size, displayScale: displayScale)
        if let hit = Self.lookup(key, in: cachedOuterShadows) { return hit }
        outerShadowBuildCount += 1
        if let shared = Self.lookup(key, in: Self.sharedOuterShadows) {
            Self.store(shared, for: key, in: &cachedOuterShadows, limit: Self.instanceLimit)
            return shared
        }

        guard size > 0, let outerEdge = steps.first?.edge else {
            Self.store(nil, for: key, in: &Self.sharedOuterShadows, limit: Self.sharedLimit)
            Self.store(nil, for: key, in: &cachedOuterShadows, limit: Self.instanceLimit)
            return nil
        }

        let built = (try? StoneBlurRenderer.renderOuterShadow(
            using: Self.syncCIContext,
            outerEdge: outerEdge,
            shadow: shadow,
            thumbSide: thumbSide,
            size: size,
            displayScale: displayScale,
            checkCancellation: false
        )) ?? nil

        Self.store(built, for: key, in: &Self.sharedOuterShadows, limit: Self.sharedLimit)
        Self.store(built, for: key, in: &cachedOuterShadows, limit: Self.instanceLimit)
        return built
    }

    private func cachedBaseColors(for paint: StonePaint) -> [StepBaseColors] {
        if let hit = Self.lookup(paint, in: cachedBaseColors) { return hit }
        baseColorsBuildCount += 1
        if let shared = Self.lookup(paint, in: Self.sharedBaseColors) {
            Self.store(shared, for: paint, in: &cachedBaseColors, limit: Self.instanceLimit)
            return shared
        }

        let last = CGFloat(StoneShape.steps.count - 1)
        let built = StoneShape.steps.indices.map { index -> StepBaseColors in
            let depth = CGFloat(index) / last
            return StepBaseColors(
                cold: Color.mix(paint.coldRim, paint.coldCore, depth),
                warm: Color.mix(paint.warmRim, paint.warmCore, depth)
            )
        }
        Self.store(built, for: paint, in: &Self.sharedBaseColors, limit: Self.sharedLimit)
        Self.store(built, for: paint, in: &cachedBaseColors, limit: Self.instanceLimit)
        return built
    }
}

/// Draws the stone in eight steps. One light shines on it, from the upper corner
/// on the far side of the thumb.
struct StonePen {
    let assets: StoneAssets
    let press: CGFloat
    let fullnessMilli: Int

    private var paint: StonePaint { assets.paint }
    private var whole: CGFloat { assets.whole }
    private var unit: CGFloat { whole / ControlSize.stone }
    /// The way the shadows fall.
    private var side: CGFloat { assets.thumbSide == .right ? 1 : -1 }

    func draw(in canvas: GraphicsContext) {
        guard whole > 0, let outerEdge = assets.steps.first?.edge else { return }

        if let outerShadow = assets.outerShadow {
            canvas.draw(
                Image(decorative: outerShadow.image, scale: outerShadow.scale),
                in: outerShadow.rect
            )
        }
        canvas.fill(
            outerEdge.offsetBy(dx: 0, dy: 9 * unit * (1 - press * 0.75)),
            with: .color(Color(rgb: paint.coldWall))
        )
        var stone = canvas
        stone.translateBy(x: 0, y: 6 * unit * press)
        for index in assets.steps.indices {
            draw(
                assets.steps[index],
                at: index,
                inside: index > 0 ? assets.steps[index - 1].edge : nil,
                on: stone
            )
        }
    }

    private func draw(_ step: CachedStepGeometry, at index: Int, inside outer: Path?, on stone: GraphicsContext) {
        let edge = step.edge
        let base = assets.baseColors[index]
        let relief = StoneShape.relief(index, fullnessMilli: fullnessMilli)
        let (lift, warmth) = (relief.lift, relief.warmth)
        let face = Color.mix(base.cold, base.warm, warmth)
        let wall = Color.mix(paint.coldWall, paint.warmWall, warmth)
        let isRaised = lift > 0
        if let outer, isRaised {
            // Its shadow and its side fall on the step around it.
            let height = StoneShape.rise * whole * lift * (1 - press * 0.7)
            var ledge = stone
            ledge.clip(to: outer)
            if let mask = assets.masks[index]?.raised {
                var resolved = ledge.resolve(
                    Image(decorative: mask.image, scale: mask.scale).renderingMode(.template)
                )
                resolved.shading = .color(
                    Color(rgb: Color.mix(paint.shadow, paint.warmShade, warmth)).opacity(0.62 * lift)
                )
                ledge.draw(
                    resolved,
                    in: mask.rect.offsetBy(dx: side * 4.5 * unit * lift, dy: height + 6.5 * unit * lift)
                )
            }
            ledge.fill(
                edge.offsetBy(dx: 0, dy: height),
                with: lit(step, [
                    Color(rgb: Color.mix(wall, face, 0.35)),
                    Color(rgb: Color.mix(wall, face, 0.175)),
                    Color(rgb: wall),
                ])
            )
        }
        let faceColors = isRaised
            ? [
                Color(rgb: Color.mix(face, paint.light, 0.24)),
                Color(rgb: face),
                Color(rgb: Color.mix(face, wall, 0.26)),
            ]
            : [
                Color(rgb: Color.mix(face, paint.shadow, 0.2)),
                Color(rgb: face),
                Color(rgb: Color.mix(face, paint.light, 0.07)),
            ]
        stone.fill(edge, with: lit(step, faceColors))
        if outer != nil, !isRaised, lift < 0, let mask = assets.masks[index]?.well {
            // The step around it throws a shadow into the well.
            var well = stone
            well.clip(to: edge)
            var resolved = well.resolve(
                Image(decorative: mask.image, scale: mask.scale).renderingMode(.template)
            )
            resolved.shading = .color(Color(rgb: paint.shadow).opacity(0.8 * -lift))
            well.draw(
                resolved,
                in: mask.rect.offsetBy(dx: side * 3.2 * unit * -lift, dy: 7 * unit * -lift)
            )
        }
        // A step that stands out catches the light on its near edge, a sunk one
        // on its far edge.
        let glow = Color(rgb: Color.mix(face, paint.light, 0.85))
        let strength = 0.3 + 0.7 * abs(lift)
        let strokeColors = isRaised
            ? [glow.opacity(0.95 * strength), glow.opacity(0.18 * strength), glow.opacity(0)]
            : [glow.opacity(0), glow.opacity(0.1 * strength), glow.opacity(0.75 * strength)]
        stone.stroke(edge, with: lit(step, strokeColors), lineWidth: 1.5 * unit)
    }

    /// Runs three colors across a step, away from the light.
    private func lit(_ step: CachedStepGeometry, _ colors: [Color]) -> GraphicsContext.Shading {
        .linearGradient(
            Gradient(colors: colors),
            startPoint: step.gradientStart,
            endPoint: step.gradientEnd
        )
    }
}
