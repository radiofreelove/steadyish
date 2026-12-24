import Foundation

/// Layout decisions shared with the Flutter twin. The numbers are generated,
/// and `design_wcag_vectors.json` checks the arithmetic.
enum LayoutRules {
    static func textScaleMilli(dynamicTypeMilli: Int, comfortMilli: Int) -> Int {
        min(max(dynamicTypeMilli * comfortMilli / 1000, TextScale.minMilli), TextScale.maxMilli)
    }

    static func singleColumn(width: CGFloat, scaleMilli: Int) -> Bool {
        scaleMilli > TextScale.singleColumnAboveMilli || width < LayoutLimits.singleColumnBelow
    }

    static func headline(_ base: CGFloat, scaleMilli: Int) -> CGFloat {
        min(body(base, scaleMilli: scaleMilli), LayoutLimits.headlineCap)
    }

    static func dockLabel(_ base: CGFloat, scaleMilli: Int) -> CGFloat {
        min(body(base, scaleMilli: scaleMilli), LayoutLimits.dockLabelCap)
    }

    static func body(_ base: CGFloat, scaleMilli: Int) -> CGFloat {
        base * CGFloat(scaleMilli) / 1000
    }

    static func utilitiesInFlow(scaleMilli: Int) -> Bool {
        scaleMilli > TextScale.utilitiesInFlowAboveMilli
    }

    static func oneBar(width: CGFloat) -> Bool {
        width >= LayoutLimits.oneBarFrom
    }

    static func dockWidth(width: CGFloat) -> CGFloat {
        min(width - 2 * LayoutLimits.dockMargin, LayoutLimits.dockMaxWidth)
    }

    static func dockTabWidth(width: CGFloat) -> CGFloat {
        dockWidth(width: width) / 3
    }
}
