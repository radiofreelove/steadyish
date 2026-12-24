import SwiftUI
import UIKit

/// Everything a view needs to know to draw itself.
@dynamicMemberLookup
struct Theme: Equatable, Sendable {
    var palette = PaletteID.daylight
    var scaleMilli = 1000
    var thumbSide = ThumbSide.right
    var isBold = false
    /// Reduce Motion: things change at once, and nothing drifts.
    var isStill = false

    /// A palette color by name, as in `theme.canvas`.
    subscript(dynamicMember color: KeyPath<PaletteColors, UInt32>) -> Color {
        Color(rgb: palette.colors[keyPath: color])
    }

    func status(_ status: LiveStatus) -> Color {
        switch status {
        case .open: self.statusOpen
        case .waitlistOrSeasonal: self.statusWaitlist
        case .paused: self.statusPaused
        case .verifyOnSite: self.statusVerify
        }
    }

    /// Large text stacks everything that normally sits side by side.
    var stacks: Bool { scaleMilli > TextScale.singleColumnAboveMilli }

    var utilitiesInFlow: Bool { LayoutRules.utilitiesInFlow(scaleMilli: scaleMilli) }

    /// Very large text gets the room that margins would take.
    var margin: CGFloat { utilitiesInFlow ? Space.snug : Space.page }

    var cardPadding: CGFloat { utilitiesInFlow ? Space.snug : Space.base }

    /// The side the one-handed controls sit on.
    var thumbEdge: Alignment { thumbSide == .right ? .trailing : .leading }

    /// Motion that answers a touch.
    var answer: Animation? { isStill ? nil : .easeOut(duration: Motion.answer) }

    /// Motion that shows where something went.
    var settle: Animation? { isStill ? nil : .easeInOut(duration: Motion.settle) }
}

extension EnvironmentValues {
    @Entry var theme = Theme()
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
}

// MARK: - Type

/// Every kind of text in the app.
enum TextStyle {
    case screenTitle, sectionTitle, cardTitle, lead, body, strong, control, dock, note, status

    var face: TypeFace {
        switch self {
        case .screenTitle, .sectionTitle, .cardTitle: TypeFaces.display
        case .status: TypeFaces.mono
        case .lead, .body, .strong, .control, .dock, .note: TypeFaces.body
        }
    }

    /// Headlines and dock labels stop growing at a size that still fits a
    /// 320-point screen. Everything else follows the reader all the way.
    func size(scaleMilli: Int) -> CGFloat {
        switch self {
        case .screenTitle: LayoutRules.headline(TypeSize.screenTitle, scaleMilli: scaleMilli)
        case .sectionTitle: LayoutRules.headline(TypeSize.sectionTitle, scaleMilli: scaleMilli)
        case .cardTitle: LayoutRules.headline(TypeSize.cardTitle, scaleMilli: scaleMilli)
        case .dock: LayoutRules.dockLabel(TypeSize.dock, scaleMilli: scaleMilli)
        case .lead: LayoutRules.body(TypeSize.lead, scaleMilli: scaleMilli)
        case .body, .strong: LayoutRules.body(TypeSize.body, scaleMilli: scaleMilli)
        case .control: LayoutRules.body(TypeSize.control, scaleMilli: scaleMilli)
        case .note: LayoutRules.body(TypeSize.note, scaleMilli: scaleMilli)
        case .status: LayoutRules.body(TypeSize.status, scaleMilli: scaleMilli)
        }
    }

    func font(_ theme: Theme, step: CGFloat = 1) -> UIFont {
        let isStrong = switch self {
        case .strong, .control, .dock: true
        default: theme.isBold
        }
        let weight = isStrong ? face.strongWeight : face.weight
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: face.postscriptName,
            .init(rawValue: kCTFontVariationAttribute as String): [Self.weightAxis: weight],
        ])
        return UIFont(descriptor: descriptor, size: size(scaleMilli: theme.scaleMilli) * step)
    }

    /// Width of the longest word at full size.
    func longestWord(in text: String, _ theme: Theme) -> CGFloat {
        let font = font(theme)
        let words = text.split(separator: " ")
        return words.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
    }

    /// The tag `wght` as a number.
    private static let weightAxis = 0x7767_6874
}

private struct StyledText: ViewModifier {
    @Environment(\.theme) private var theme
    let style: TextStyle
    var step: CGFloat = 1

    func body(content: Content) -> some View {
        let font = style.font(theme, step: step)
        content
            .font(Font(font as CTFont))
            .lineSpacing(max(0, font.pointSize * style.face.lineHeight - font.lineHeight))
            .tracking(font.pointSize * style.face.tracking)
    }
}

extension View {
    func textStyle(_ style: TextStyle) -> some View {
        modifier(StyledText(style: style))
    }
}

/// A title. With large text it gives up size before it breaks a word in two.
struct Headline: View {
    @Environment(\.theme) private var theme
    private let text: String
    private let style: TextStyle
    private let traits: AccessibilityTraits

    /// `isHeading` lets VoiceOver jump to it.
    init(_ text: String, _ style: TextStyle, isHeading: Bool = true) {
        self.text = text
        self.style = style
        traits = isHeading ? .isHeader : []
    }

    var body: some View {
        if theme.stacks {
            let longest = style.longestWord(in: text, theme)
            ViewThatFits(in: .horizontal) {
                ForEach(headlineSteps, id: \.self) { step in
                    words(step).frame(idealWidth: longest * step, maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            words(1)
        }
    }

    private func words(_ step: CGFloat) -> some View {
        Text(text).modifier(StyledText(style: style, step: step)).accessibilityAddTraits(traits)
    }
}

// MARK: - Applying the theme

/// Combines the reader's choices with the device's settings.
private struct Themed: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Follows the system text size. 17 points is the standard setting.
    @ScaledMetric(relativeTo: .body) private var bodyPoints: CGFloat = 17

    let comfort: ComfortSettings

    func body(content: Content) -> some View {
        content
            .textStyle(.body)
            .tint(theme.accent)
            .foregroundStyle(theme.textPrimary)
            .environment(\.theme, theme)
    }

    private var theme: Theme {
        Theme(
            palette: comfort.resolvedPalette(
                systemDark: colorScheme == .dark,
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

extension View {
    func themed(by comfort: ComfortSettings) -> some View {
        modifier(Themed(comfort: comfort))
    }

    /// Makes sheets, menus and the keyboard match the chosen palette.
    func windowAppearance(_ palette: PaletteID?) -> some View {
        background(
            WindowAppearance(style: palette.map { $0.isDark ? .dark : .light } ?? .unspecified)
                .accessibilityHidden(true)
        )
    }
}

private struct WindowAppearance: UIViewRepresentable {
    let style: UIUserInterfaceStyle

    final class Probe: UIView {
        var style = UIUserInterfaceStyle.unspecified {
            didSet { window?.overrideUserInterfaceStyle = style }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            window?.overrideUserInterfaceStyle = style
        }
    }

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.style = style
    }
}
