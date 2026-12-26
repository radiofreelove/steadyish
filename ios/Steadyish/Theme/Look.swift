import SwiftUI
import UIKit

/// Everything that the reader or the device decides.
struct Look: Equatable, Sendable {
    var palette = PaletteID.daylight
    /// Text size in thousandths.
    var scaleMilli = 1000
    var thumbSide = ThumbSide.right
    var isBold = false
    /// Reduce Motion: things change at once, and nothing drifts.
    var isStill = false

    var colors: PaletteColors { palette.colors }

    /// Large text stacks what normally sits side by side, and nothing leans.
    var stacks: Bool { scaleMilli > TextScale.singleColumnAboveMilli }

    var isRightHanded: Bool { thumbSide == .right }

    /// The side of the thumb.
    var thumbEdge: Alignment { isRightHanded ? .trailing : .leading }

    /// A size that grows with the text, up to `most`.
    func grown(_ points: CGFloat, upTo most: CGFloat) -> CGFloat {
        min(points * CGFloat(scaleMilli) / 1000, most)
    }

    /// Motion that answers a touch.
    var answer: Animation? { isStill ? nil : .easeOut(duration: Motion.answer) }

    /// Motion that shows where something went.
    var settle: Animation? { isStill ? nil : .easeOut(duration: Motion.settle) }
}

/// The surfaces that every part of the app has.
enum SurfaceRole: Sendable {
    /// The painted wall.
    case field
    /// A light board.
    case slab
    /// A flat patch.
    case well
    /// A dark board.
    case block
}

/// The three strengths of text on any surface.
enum Ink: Sendable { case text, soft, accent }

/// What a view stands on.
///
/// Text takes its colors from here, so it can only have one that is readable on
/// its surface. It also reads how much `room` there is, because a word that is
/// too long is fitted before it is laid out.
struct Ground: Equatable, Sendable {
    var zone: ZonePaint
    var role = SurfaceRole.field
    /// Width for text, in points.
    var room: CGFloat = 320
    /// Color of the letters on a key or a plate, which are no surfaces.
    var print: UInt32?

    var paint: SurfacePaint { zone.surface(role) }

    /// Paint of the main key. On a dark block it has the color of a sign,
    /// because the usual one can be as dark as the block.
    var mainKey: KeyPaint { role == .block ? zone.sign : zone.key }

    /// Paint of a key that is on. It is a sign, except on the painted wall,
    /// which can have the same color as the sign.
    var onKey: KeyPaint { role == .field ? zone.key : zone.sign }

    func color(_ ink: Ink) -> Color {
        if let print { return Color(rgb: print) }
        return switch ink {
        case .text: Color(rgb: paint.text)
        case .soft: Color(rgb: paint.soft)
        case .accent: Color(rgb: paint.accent)
        }
    }
}

extension EnvironmentValues {
    @Entry var look = Look()
    @Entry var ground = Ground(zone: PaletteColors.daylight.house)
}

extension ZonePaint {
    func surface(_ role: SurfaceRole) -> SurfacePaint {
        switch role {
        case .field: field
        case .slab: slab
        case .well: well
        case .block: block
        }
    }
}

extension PaletteColors {
    /// The paint of a tab.
    func zone(of tab: AppTab) -> ZonePaint {
        switch tab {
        case .lifelines: lifelines
        case .resets: resets
        case .shield: shield
        }
    }
}

extension StatusPaint {
    func plate(_ status: LiveStatus) -> PlatePaint {
        switch status {
        case .open: open
        case .waitlistOrSeasonal: waitlistOrSeasonal
        case .paused: paused
        case .verifyOnSite: verifyOnSite
        }
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(
            .sRGB,
            red: Double(rgb >> 16 & 0xFF) / 255,
            green: Double(rgb >> 8 & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }

    /// `share` of the way from `a` to `b`.
    static func mix(_ a: UInt32, _ b: UInt32, _ share: CGFloat) -> UInt32 {
        let clamped = min(max(share, 0), 1)
        let r0 = CGFloat((a >> 16) & 0xFF)
        let g0 = CGFloat((a >> 8) & 0xFF)
        let b0 = CGFloat(a & 0xFF)
        let r1 = CGFloat((b >> 16) & 0xFF)
        let g1 = CGFloat((b >> 8) & 0xFF)
        let b1 = CGFloat(b & 0xFF)
        let red = UInt32((r0 + (r1 - r0) * clamped).rounded())
        let green = UInt32((g0 + (g1 - g0) * clamped).rounded())
        let blue = UInt32((b0 + (b1 - b0) * clamped).rounded())
        return (red << 16) | (green << 8) | blue
    }
}

extension View {
    /// Changes how much room there is, and nothing else.
    func room(_ points: CGFloat) -> some View {
        transformEnvironment(\.ground) { $0.room = points }
    }

    /// Prints everything in this view in one color, as on a key or a plate.
    func printed(_ color: UInt32) -> some View {
        transformEnvironment(\.ground) { $0.print = color }
    }

    /// Hides a view from eyes, fingers and VoiceOver, and keeps its state.
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .hiddenFromVoiceOver(!isShown)
    }

    /// Hides a view from VoiceOver, or leaves it alone.
    ///
    /// Before iOS 18 there is no way to leave it alone: a `false` also brings
    /// back what is hidden inside this view.
    @ViewBuilder
    func hiddenFromVoiceOver(_ isHidden: Bool) -> some View {
        if #available(iOS 18.0, *) {
            accessibilityHidden(true, isEnabled: isHidden)
        } else {
            accessibilityHidden(isHidden)
        }
    }

    /// Draws this view the way the reader and the device want it.
    ///
    /// - Parameter deviceIsDark: What the device is set to, or nil while nobody
    ///   has asked it.
    func drawn(for comfort: ComfortSettings, deviceIsDark: Bool?) -> some View {
        modifier(Drawn(comfort: comfort, deviceIsDark: deviceIsDark))
    }

    /// Gives everything that iOS draws the tone of the wall behind it: the
    /// clock, the keyboard and menus.
    func windowTone(isDark: Bool, deviceIsDark: Binding<Bool?>) -> some View {
        background(WindowTone(isDark: isDark, deviceIsDark: deviceIsDark).accessibilityHidden(true))
    }
}

/// Combines the reader's choices with the device's settings.
private struct Drawn: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Follows the system text size. 17 points is the standard setting.
    @ScaledMetric(relativeTo: .body) private var bodyPoints: CGFloat = 17

    let comfort: ComfortSettings
    let deviceIsDark: Bool?

    func body(content: Content) -> some View {
        content.environment(\.look, look)
    }

    private var look: Look {
        Look(
            palette: comfort.resolvedPalette(
                systemDark: deviceIsDark ?? (colorScheme == .dark),
                systemHighContrast: contrast == .increased
            ),
            scaleMilli: LayoutRules.textScaleMilli(
                dynamicTypeMilli: Int((bodyPoints / 17 * 1000).rounded()),
                comfortMilli: comfort.scaleMilli
            ),
            thumbSide: comfort.thumbSide,
            isBold: legibilityWeight == .bold,
            isStill: reduceMotion || TestSwitches.isStill
        )
    }
}

/// Sets the tone of the window. The window can then no longer say whether the
/// device itself is light or dark, so this asks the scene around it.
private struct WindowTone: UIViewRepresentable {
    let isDark: Bool
    @Binding var deviceIsDark: Bool?

    final class Probe: UIView {
        var isDark = false {
            didSet { setTone() }
        }
        var tell: (@MainActor (Bool) -> Void)?
        private var isWatching = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            setTone()
            guard let scene = window?.windowScene, !isWatching else { return }
            isWatching = true
            report(scene)
            scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                [weak self] (scene: UIWindowScene, _: UITraitCollection) in
                self?.report(scene)
            }
        }

        private func setTone() {
            window?.overrideUserInterfaceStyle = isDark ? .dark : .light
        }

        /// A view must not change while it is being drawn, so this waits.
        private func report(_ scene: UIWindowScene) {
            let isDark = scene.traitCollection.userInterfaceStyle == .dark
            Task { tell?(isDark) }
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.tell = { deviceIsDark = $0 }
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.isDark = isDark
    }
}
