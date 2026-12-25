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
                case .active: Task { await model.resume() }
                case .background: model.leaveScreen()
                default: break
                }
            }
            // Two fingers, tapped twice, is how VoiceOver pauses anything.
            .accessibilityAction(.magicTap) { model.player.toggle() }
    }
}

/// Three pages on their painted walls, and one handle.
private struct MainScreen: View {
    @Environment(\.look) private var look
    @State private var keyboardIsUp = false
    let model: AppModel
    @Binding var deviceIsDark: Bool?

    var body: some View {
        GeometryReader { proxy in
            let edges = proxy.safeAreaInsets
            let isRail = LayoutRules.usesRail(
                width: proxy.size.width + edges.leading + edges.trailing,
                height: proxy.size.height + edges.top + edges.bottom
            )
            // The page goes on behind the round corners of the handle.
            let layout = isRail
                ? AnyLayout(HStackLayout(spacing: 0))
                : AnyLayout(VStackLayout(spacing: keyboardIsUp ? 0 : -Radius.dock))
            let handle = Handle(
                model: model, isRail: isRail, width: proxy.size.width, bottomInset: edges.bottom
            )
            layout {
                if isRail, !look.isRightHanded, !keyboardIsUp { handle }
                VStack(spacing: 0) {
                    // A page that touched the edge would reach up behind the
                    // clock.
                    Color.clear.frame(height: max(1, windowControls(proxy)))
                    pages.clipped()
                }
                if !isRail || look.isRightHanded, !keyboardIsUp { handle }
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

    /// All three pages stay alive, so each one keeps its place.
    private var pages: some View {
        ZStack {
            LifelinesView(model: model).shown(model.state.tab == .lifelines)
            ResetsView(isShown: model.state.tab == .resets, model: model)
            ShieldView(model: model).shown(model.state.tab == .shield)
        }
    }

    /// Height of the window buttons that iPadOS 26 puts in the top corner.
    private func windowControls(_ proxy: GeometryProxy) -> CGFloat {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return 0 }
        return proxy.containerCornerInsets.topLeading.height
    }
}
