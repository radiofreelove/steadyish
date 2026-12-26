import SwiftUI
import UIKit

/// Connects the screen to the device: light, sheets, coming and going.
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// Whether the device is set to dark, as soon as the window knows.
    @State private var deviceIsDark: Bool?
    @Bindable var model: AppModel

    var body: some View {
        MainScreen(model: model, deviceIsDark: $deviceIsDark)
            .sheet(item: $model.sheet) { sheet in
                SheetContent(sheet: sheet, model: model)
                    .drawn(for: model.state.comfort, deviceIsDark: deviceIsDark)
                    .frame(width: TestSwitches.window?.width)
            }
            .drawn(for: model.state.comfort, deviceIsDark: deviceIsDark)
            .frame(width: TestSwitches.window?.width, height: TestSwitches.window?.height)
            .onChange(of: scenePhase, initial: true) {
                switch scenePhase {
                case .active:
                    Task { await model.resume() }
                case .inactive:
                    Task { await model.flushPersonal() }
                case .background:
                    model.leaveScreen()
                    Task { await model.flushPersonal() }
                @unknown default:
                    break
                }
            }
            // Two fingers, tapped twice, is how VoiceOver pauses anything.
            .accessibilityAction(.magicTap) { model.player.toggle() }
    }
}

/// Three pages on their painted walls. Two things float over them: the dock, and
/// the row at the top with 988, Comfort and About.
private struct MainScreen: View {
    @Environment(\.look) private var look
    @State private var keyboardIsUp = false
    let model: AppModel
    @Binding var deviceIsDark: Bool?

    var body: some View {
        GeometryReader { proxy in
            let plan = plan(proxy)
            VStack(spacing: 0) {
                top(plan)
                ZStack {
                    pages(smallPrint: plan.printIsOnTop ? nil : smallPrint)
                        .clipShape(PageEdges(below: plan.pageBottom == 0 ? proxy.safeAreaInsets.bottom : 0))
                        .padding(.bottom, plan.pageBottom)
                        .padding(thumb, plan.besidePage)
                    dock(plan)
                }
            }
        }
        .background { Wall(zone: wall) }
        .windowTone(
            isDark: (model.sheet == nil ? wall : look.colors.house).isDark,
            deviceIsDark: $deviceIsDark
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen")
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsUp = false
        }
    }

    private var wall: ZonePaint { look.colors.zone(of: model.state.tab) }
    private var thumb: Edge.Set { look.isRightHanded ? .trailing : .leading }
    private var smallPrint: SmallPrint { model.smallPrint(of: model.state.tab) }

    /// While a reset is open, it has the screen to itself.
    private var isOnStage: Bool { model.state.tab == .resets && model.openReset != nil }
    private var showsDock: Bool { !isOnStage && !keyboardIsUp }

    // MARK: Where things go

    /// Measured from the safe edges of the screen.
    private struct Plan {
        /// Width of the whole window.
        let window: CGFloat
        let isRail: Bool
        /// Space between the thumb's side and whatever floats there.
        let edge: CGFloat
        /// The start of the page's text, on the other side.
        let start: CGFloat
        /// Space above the row at the top.
        let top: CGFloat
        /// Room beside the keys at the top.
        let lead: CGFloat
        let printIsOnTop: Bool
        /// What the dock at the side takes from the page.
        let besidePage: CGFloat
        let dockBottom: CGFloat
        /// What the dock along the bottom takes from the page.
        let pageBottom: CGFloat
    }

    private func plan(_ proxy: GeometryProxy) -> Plan {
        let edges = proxy.safeAreaInsets
        let window = CGSize(
            width: proxy.size.width + edges.leading + edges.trailing,
            height: proxy.size.height + edges.top + edges.bottom
        )
        let isRail = LayoutRules.usesRail(width: window.width, height: window.height)
        let margin = LayoutRules.margin(width: window.width, scaleMilli: look.scaleMilli)
        let edge = max(0, margin - (look.isRightHanded ? edges.trailing : edges.leading))
        // The page keeps its width while somebody types, so its lines stay as
        // they are.
        let besidePage = isRail && !isOnStage ? edge + LayoutLimits.rail : 0
        let page = proxy.size.width - besidePage
        let start = max(
            LayoutRules.margin(width: page, scaleMilli: look.scaleMilli),
            (page - LayoutLimits.contentMax) / 2
        )
        let lead = proxy.size.width - start - edge - LayoutLimits.cluster - Space.tight
        let dockBottom = LayoutRules.dockBottom(inset: edges.bottom, margin: margin) - edges.bottom
        return Plan(
            window: window.width,
            isRail: isRail,
            edge: edge,
            start: start,
            top: Space.hair + windowControls(proxy),
            lead: lead,
            // Something that went wrong is worth more than a corner.
            printIsOnTop: !smallPrint.isNews
                && LayoutRules.stampIsOnTop(room: lead, scaleMilli: look.scaleMilli),
            besidePage: besidePage,
            dockBottom: dockBottom,
            // A page ends where the dock over it is widest, so nothing looks out
            // below.
            pageBottom: isRail || !showsDock ? 0 : dockBottom + LayoutLimits.dock / 2
        )
    }

    /// Height of the window buttons that iPadOS 26 puts in the top corner.
    private func windowControls(_ proxy: GeometryProxy) -> CGFloat {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return 0 }
        return proxy.containerCornerInsets.topLeading.height
    }

    // MARK: Parts

    private func top(_ plan: Plan) -> some View {
        TopRow {
            if isOnStage {
                BackKey(title: UIText.allResets) { model.closeReset() }.transition(.opacity)
            } else if plan.printIsOnTop {
                Words(smallPrint.words, .stamp, .soft).transition(.opacity)
            }
        } keys: {
            PageKeys(model: model)
        }
        .animation(look.settle, value: isOnStage)
        .environment(\.ground, Ground(zone: wall, room: plan.lead))
        .padding(EdgeInsets(
            top: plan.top,
            leading: look.isRightHanded ? plan.start : plan.edge,
            bottom: Space.hair,
            trailing: look.isRightHanded ? plan.edge : plan.start
        ))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("top")
    }

    /// All three pages stay alive, so each one keeps its place.
    private func pages(smallPrint: SmallPrint?) -> some View {
        ZStack {
            LifelinesView(model: model, smallPrint: smallPrint).shown(model.state.tab == .lifelines)
            ResetsView(isShown: model.state.tab == .resets, model: model, smallPrint: smallPrint)
            ShieldView(model: model, smallPrint: smallPrint).shown(model.state.tab == .shield)
        }
    }

    private func dock(_ plan: Plan) -> some View {
        ZStack {
            if showsDock {
                Dock(model: model, isRail: plan.isRail, width: plan.window).transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: plan.isRail ? look.thumbEdge : .bottom)
        .padding(.bottom, plan.dockBottom)
        .padding(thumb, plan.isRail ? plan.edge : 0)
        .animation(look.settle, value: showsDock)
    }
}

/// Cuts a page off at its edges. A page without a dock below it runs on behind
/// the home indicator.
private struct PageEdges: Shape {
    let below: CGFloat

    func path(in page: CGRect) -> Path {
        Path(CGRect(x: page.minX, y: page.minY, width: page.width, height: page.height + below))
    }
}
