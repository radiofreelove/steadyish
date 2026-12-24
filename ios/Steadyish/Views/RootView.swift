import SwiftUI
import UIKit

/// Connects the screen to the device: theme, sheets, coming and going.
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Bindable var model: AppModel

    var body: some View {
        MainScreen(model: model)
            .sheet(item: $model.sheet) { sheet in
                SheetContent(sheet: sheet, model: model)
                    .themed(by: model.state.comfort)
                    .frame(width: TestSwitches.window?.width)
            }
            .themed(by: model.state.comfort)
            .windowAppearance(model.state.comfort.palette)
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

/// Three equal tabs, and three small buttons that are never far away.
private struct MainScreen: View {
    @Environment(\.theme) private var theme
    @State private var keyboardIsUp = false
    let model: AppModel

    var body: some View {
        GeometryReader { proxy in
            let oneBar = LayoutRules.oneBar(width: proxy.size.width)
            VStack(spacing: 0) {
                if showsUtilities, !oneBar {
                    UtilityBar(open: open)
                        .padding(.leading, max(Space.page, windowControls(proxy).width))
                        .padding(.trailing, Space.page)
                        .padding(.vertical, Space.tight)
                    theme.hairline.frame(height: 1)
                } else {
                    Color.clear.frame(height: windowControls(proxy).height)
                }
                // Without the clip, large text would slide under the clock.
                pages.clipped()
                if !keyboardIsUp {
                    theme.hairline.frame(height: 1)
                    bottomBar(oneBar: oneBar)
                        .padding(.horizontal, LayoutLimits.dockMargin)
                        .padding(.vertical, Space.tight)
                }
            }
        }
        .background(PadGrid())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen")
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsUp = false
        }
    }

    private var showsUtilities: Bool { !theme.utilitiesInFlow && !keyboardIsUp }

    private func open(_ sheet: AppSheet) { model.sheet = sheet }

    /// All three tabs stay alive, so each one keeps its place.
    private var pages: some View {
        ZStack {
            page(.lifelines) { LifelinesView(model: model) }
            page(.resets) { ResetsView(model: model) }
            page(.shield) { ShieldView(model: model) }
        }
    }

    private func page(_ tab: AppTab, @ViewBuilder content: () -> some View) -> some View {
        content().shown(model.state.tab == tab)
    }

    private func bottomBar(oneBar: Bool) -> some View {
        HStack(spacing: Space.base) {
            if oneBar, theme.thumbSide == .right { utilities }
            Dock(selection: model.state.tab, select: select)
            if oneBar, theme.thumbSide == .left { utilities }
        }
        .frame(maxWidth: .infinity, alignment: theme.thumbEdge)
    }

    @ViewBuilder private var utilities: some View {
        if showsUtilities {
            UtilityBar(open: open)
        }
    }

    /// A second tap on Resets goes back to its list.
    private func select(_ tab: AppTab) {
        if tab == .resets, model.state.tab == .resets { model.closeReset() }
        withAnimation(theme.answer) { model.send(.selectTab(tab)) }
    }

    /// Room for the window buttons that iPadOS 26 puts in the top corner.
    private func windowControls(_ proxy: GeometryProxy) -> CGSize {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return .zero }
        return proxy.containerCornerInsets.topLeading
    }
}

extension View {
    /// Hides a view from eyes, fingers and VoiceOver, and keeps its state.
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}

/// One scrolling page with its title.
struct Page<Content: View>: View {
    @Environment(\.theme) private var theme
    let title: String
    let lead: String
    let model: AppModel
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.loose) {
                if theme.utilitiesInFlow {
                    UtilityBar { model.sheet = $0 }
                }
                PageTitle(title: title, lead: lead)
                content
            }
            .readingColumn()
        }
        .scrollDismissesKeyboard(.interactively)
        .accessibilityIdentifier("page")
    }
}

struct PageTitle: View {
    @Environment(\.theme) private var theme
    let title: String
    let lead: String

    var body: some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Text(title).textStyle(.screenTitle).accessibilityAddTraits(.isHeader)
            Text(lead).foregroundStyle(theme.textSecondary)
        }
    }
}

/// The one column everything is read in.
private struct ReadingColumn: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: LayoutLimits.readingWidth, alignment: .leading)
            .padding(.horizontal, theme.margin)
            .padding(.top, Space.page)
            .padding(.bottom, Space.section)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    func readingColumn() -> some View { modifier(ReadingColumn()) }
}
