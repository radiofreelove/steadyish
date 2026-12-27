import SwiftUI
import UIKit

/// One of the app's own small drawings. VoiceOver skips it, because the words
/// are beside it.
struct GlyphIcon: View {
    @Environment(\.ground) private var ground

    let glyph: Glyph
    let size: CGFloat
    let ink: Ink

    init(_ glyph: Glyph, size: CGFloat, _ ink: Ink = .text) {
        self.glyph = glyph
        self.size = size
        self.ink = ink
    }

    var body: some View {
        let outline = Outline(glyph: glyph)
        outline
            .stroke(style: StrokeStyle(lineWidth: Glyph.stroke * size / 24, lineCap: .round, lineJoin: .round))
            .background { if glyph.isFilled { outline } }
            .foregroundStyle(ground.color(ink))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    private struct Outline: Shape {
        let glyph: Glyph

        func path(in rect: CGRect) -> Path {
            var path = Path()
            for step in glyph.steps {
                switch step.letter {
                case "M": path.move(to: step.points[0])
                case "L": path.addLine(to: step.points[0])
                case "C": path.addCurve(to: step.points[2], control1: step.points[0], control2: step.points[1])
                default: path.closeSubpath()
                }
            }
            return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
        }
    }
}

// MARK: - Keys

/// The body of a key. It goes down under a thumb. A key that is on stays down
/// and changes its paint.
struct KeyStyle: ButtonStyle {
    let paint: KeyPaint
    var isOn = false
    /// Its paint while it is on, or the usual one for the surface below it.
    var sign: KeyPaint?
    var radius = Radius.key
    var padding = EdgeInsets(horizontal: Space.base, vertical: Space.tight)
    var minWidth: CGFloat?
    var minHeight = ControlSize.primaryControl
    var maxWidth: CGFloat?
    var maxHeight: CGFloat?

    func makeBody(configuration: Configuration) -> some View {
        KeyCap(style: self, isPressed: configuration.isPressed) { configuration.label }
    }
}

private struct KeyCap<Label: View>: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @Environment(\.isEnabled) private var isEnabled

    let style: KeyStyle
    let isPressed: Bool
    @ViewBuilder let label: Label

    var body: some View {
        let paint = style.isOn ? style.sign ?? ground.onKey : style.paint
        let isFlat = !isEnabled && !style.isOn
        let sink = isFlat ? 0 : (isPressed || style.isOn ? ControlSize.keyTravel : 0)
        label
            .padding(style.padding)
            .frame(
                minWidth: style.minWidth,
                maxWidth: style.maxWidth,
                minHeight: style.minHeight,
                maxHeight: style.maxHeight
            )
            .offset(y: sink)
            .padding(.bottom, ControlSize.keySide)
            .background {
                if isFlat {
                    let shape = RoundedRectangle(cornerRadius: style.radius, style: .continuous)
                    shape
                        .fill(Color(rgb: paint.fill))
                        .overlay { shape.strokeBorder(Color(rgb: ground.paint.edge), lineWidth: 1.5) }
                        .padding(.bottom, ControlSize.keySide)
                } else {
                    ThickBody(
                        fill: paint.fill,
                        lit: paint.lit,
                        thick: paint.thick,
                        radius: style.radius,
                        sink: sink,
                        isIn: style.isOn
                    )
                }
            }
            .contentShape(.rect)
            .printed(paint.text)
            .animation(look.answer, value: sink)
    }
}

/// A key with words on it.
struct ActionKey: View {
    enum Action {
        case tap(@MainActor () -> Void)
        /// Opens a web page, a phone call, a text or a mail draft.
        case open(String, onFailure: (@MainActor () -> Void)? = nil)
        case share(String, onComplete: (@MainActor () -> Void)? = nil)
    }

    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @Environment(\.openURL) private var openURL
    @State private var shareTrigger = 0

    let title: String
    /// What VoiceOver says, if that is more than `title`.
    var label: String?
    var glyph: Glyph?
    /// Whether it is the one thing people come for.
    var isMain = false
    /// Whether it is on, if it can be.
    var isOn: Bool?
    /// Whether it takes all the width it gets.
    var isWide = false
    /// Whether it is as high as the keys beside it.
    var isTall = false
    let action: Action

    private static let padding: CGFloat = 18

    var body: some View {
        key
            .buttonStyle(
                KeyStyle(
                    paint: isMain ? ground.mainKey : ground.zone.quiet,
                    isOn: isOn ?? false,
                    padding: EdgeInsets(horizontal: Self.padding, vertical: Space.tight),
                    maxWidth: isWide ? .infinity : nil,
                    maxHeight: isTall ? .infinity : nil
                )
            )
            .accessibilityLabel(label ?? title)
            .accessibilityAddTraits(isOn == true ? .isSelected : [])
    }

    @ViewBuilder private var key: some View {
        switch action {
        case .tap(let act):
            Button(action: act) { words }
        case .open(let address, let onFailure):
            Button {
                guard let url = URL(string: address) else {
                    onFailure?()
                    return
                }
                openURL(url) { accepted in
                    if !accepted {
                        Task { @MainActor in onFailure?() }
                    }
                }
            } label: { words }
                .accessibilityRemoveTraits(.isButton)
                .accessibilityAddTraits(.isLink)
        case .share(let text, let onComplete):
            Button {
                guard !ScriptFill.isBlank(text) else { return }
                shareTrigger += 1
            } label: { words }
                .background {
                    SharePresenter(text: text, trigger: shareTrigger, onComplete: onComplete)
                }
        }
    }

    private var words: some View {
        HStack(spacing: Space.tight) {
            if let glyph { GlyphIcon(glyph, size: Self.glyphSize(look)) }
            Words(title, .control, isCentered: true)
        }
        .room(ground.room - extra(look))
    }

    private static func glyphSize(_ look: Look) -> CGFloat { look.grown(22, upTo: 48) }

    /// Everything on the key but the words.
    private func extra(_ look: Look) -> CGFloat {
        2 * Self.padding + (glyph == nil ? 0 : Self.glyphSize(look) + Space.tight)
    }

    /// How wide it is with its words on one line.
    func width(_ look: Look, room: CGFloat) -> CGFloat {
        let extra = extra(look)
        return look.length(of: title, in: .control, room: room - extra).rounded(.up) + extra
    }

    func wide() -> ActionKey {
        var key = self
        key.isWide = true
        return key
    }
}

/// Presents the system share sheet from the key's own window so iPad popovers
/// anchor to the key and completion or dismissal always reports back.
private struct SharePresenter: UIViewRepresentable {
    let text: String
    let trigger: Int
    let onComplete: (@MainActor () -> Void)?

    final class Anchor: UIView {
        var lastTrigger = 0
        var isPresenting = false

        func present(text: String, onComplete: (@MainActor () -> Void)?) {
            guard !isPresenting, !ScriptFill.isBlank(text) else { return }
            var presenter = window?.rootViewController
            while let presented = presenter?.presentedViewController {
                presenter = presented
            }
            guard let presenter else {
                onComplete?()
                return
            }
            isPresenting = true
            let controller = UIActivityViewController(activityItems: [text], applicationActivities: nil)
            if let popover = controller.popoverPresentationController {
                popover.sourceView = self
                popover.sourceRect = bounds
            }
            controller.completionWithItemsHandler = { [weak self] _, _, _, _ in
                Task { @MainActor [weak self] in
                    self?.isPresenting = false
                    onComplete?()
                }
            }
            presenter.present(controller, animated: true)
        }
    }

    func makeUIView(context: Context) -> Anchor {
        let anchor = Anchor()
        anchor.isUserInteractionEnabled = false
        anchor.backgroundColor = .clear
        return anchor
    }

    func updateUIView(_ anchor: Anchor, context: Context) {
        guard trigger != anchor.lastTrigger else { return }
        anchor.lastTrigger = trigger
        anchor.present(text: text, onComplete: onComplete)
    }
}

/// One or two keys. The main one is where the thumb is and takes the rest of the
/// row. If the two do not fit side by side, each gets the full width.
///
/// Alone in its row, the one thing people come for takes all of it. Any other
/// key is as wide as its words.
struct KeyRow: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let main: ActionKey
    var other: ActionKey?

    var body: some View {
        if let other {
            if other.width(look, room: ground.room) + Space.tight + main.width(look, room: ground.room) <= ground.room {
                ThumbRow {
                    other.fixedSize(horizontal: true, vertical: false)
                } thumb: {
                    main.wide()
                }
            } else {
                VStack(spacing: Space.tight) {
                    main.wide()
                    other.wide()
                }
            }
        } else if look.stacks || main.isMain {
            main.wide()
        } else {
            main.frame(maxWidth: .infinity, alignment: look.thumbEdge)
        }
    }
}

/// Things in a row, with one of them where the thumb is.
struct ThumbRow<Rest: View, Thumb: View>: View {
    @Environment(\.look) private var look

    var alignment = VerticalAlignment.center
    var spacing = Space.tight
    @ViewBuilder let rest: Rest
    @ViewBuilder let thumb: Thumb

    var body: some View {
        HStack(alignment: alignment, spacing: spacing) {
            if !look.isRightHanded { thumb }
            rest
            if look.isRightHanded { thumb }
        }
    }
}

// MARK: - Choices

/// Picks one of a few things: keys in a row that scrolls, or a list to open once
/// the text is large.
struct ChoiceBar<Value: Hashable>: View {
    @Environment(\.look) private var look

    /// Said before the choice when it is a list to open.
    let name: String
    let choices: [Value]
    let selection: Value
    let title: (Value) -> String
    let select: (Value) -> Void

    var body: some View {
        if look.stacks {
            ChoiceMenu(name: name, choices: choices, selection: selection, title: title, select: select)
        } else {
            keys
        }
    }

    /// The row reaches the edges of the screen, so nobody mistakes it for a
    /// complete one.
    private var keys: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: Space.tight) {
                    ForEach(choices, id: \.self) { choice in
                        ActionKey(title: title(choice), isOn: choice == selection, action: .tap { select(choice) })
                            .id(choice)
                    }
                }
                .padding(.horizontal, Space.base)
            }
            .scrollIndicators(.hidden)
            .padding(.horizontal, -Space.base)
            .onChange(of: choices) { oldChoices, newChoices in
                if let added = newChoices.last(where: { !oldChoices.contains($0) }) {
                    withAnimation(look.settle) {
                        scroll.scrollTo(added, anchor: .trailing)
                    }
                }
            }
        }
    }
}

/// Picks one of a few things from a list that opens when tapped.
struct ChoiceMenu<Value: Hashable>: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    /// Said before the choice by VoiceOver.
    let name: String
    let choices: [Value]
    let selection: Value
    let title: (Value) -> String
    let select: (Value) -> Void

    var body: some View {
        Menu {
            ForEach(choices, id: \.self) { choice in
                Button { select(choice) } label: {
                    if choice == selection {
                        Label(title(choice), systemImage: "checkmark")
                    } else {
                        Text(title(choice))
                    }
                }
            }
        } label: {
            let mark = look.grown(22, upTo: 48)
            HStack(spacing: Space.tight) {
                GlyphIcon(.choose, size: mark)
                Words(title(selection), .control, isCentered: true)
            }
            .room(ground.room - 2 * Space.base - mark - Space.tight)
        }
        .menuStyle(.button)
        .buttonStyle(KeyStyle(paint: ground.zone.quiet, maxWidth: .infinity))
        .accessibilityLabel("\(name), \(title(selection))")
    }
}

/// Switches between the parts of a page: equal keys side by side. With large
/// text they get taller, and their letters narrower.
struct SwitchKeys<Value: Hashable>: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let choices: [Value]
    let selection: Value
    let title: (Value) -> String
    var glyph: ((Value) -> Glyph)?
    var accessibilityLabel: ((Value) -> String)?
    let select: (Value) -> Void

    static func cellWidth(room: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let gaps = Space.tight * CGFloat(count - 1)
        return (room - gaps) / CGFloat(count)
    }

    var body: some View {
        let cell = Self.cellWidth(room: ground.room, count: choices.count)
        HStack(spacing: Space.tight) {
            ForEach(choices, id: \.self) { choice in
                Button { select(choice) } label: {
                    VStack(spacing: Space.hair) {
                        if let glyph { GlyphIcon(glyph(choice), size: look.grown(22, upTo: 40)) }
                        Words(title(choice), .label, isCentered: true)
                    }
                    .room(cell - 2 * Space.hair)
                }
                .buttonStyle(
                    KeyStyle(
                        paint: ground.zone.quiet,
                        isOn: choice == selection,
                        padding: EdgeInsets(horizontal: Space.hair, vertical: Space.tight),
                        maxWidth: .infinity,
                        maxHeight: .infinity
                    )
                )
                .accessibilityLabel(accessibilityLabel?(choice) ?? title(choice))
                .accessibilityAddTraits(choice == selection ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// One of several settings, as wide as its room. The chosen one stays down.
struct ChoiceKey<Sample: View>: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground

    let title: String
    let isChosen: Bool
    let choose: @MainActor () -> Void
    /// Shows what it does. VoiceOver skips it.
    @ViewBuilder let sample: Sample

    var body: some View {
        let mark = look.grown(24, upTo: 44)
        let showsSample = Sample.self != EmptyView.self && !look.stacks
        Button(action: choose) {
            HStack(spacing: Space.snug) {
                if showsSample { sample.frame(width: 72).accessibilityHidden(true) }
                Words(title, .control)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .room(ground.room - 2 * Space.base - mark - Space.snug - (showsSample ? 72 + Space.snug : 0))
                GlyphIcon(.check, size: mark).opacity(isChosen ? 1 : 0)
            }
        }
        .buttonStyle(KeyStyle(paint: ground.zone.quiet, isOn: isChosen, maxWidth: .infinity))
        .accessibilityLabel(title)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A small key that stays down while something is on, and its label.
struct LatchRow: View {
    let label: String
    let isOn: Bool
    let toggle: @MainActor () -> Void

    var body: some View {
        Button(action: toggle) { Words(label, .strong) }
            .buttonStyle(Latch(isOn: isOn))
            .spokenAsSwitch(label, isOn: isOn, toggle: toggle)
    }

    private struct Latch: ButtonStyle {
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            Row(isOn: isOn, isPressed: configuration.isPressed, label: configuration.label)
        }

        private struct Row<Label: View>: View {
            @Environment(\.ground) private var ground
            let isOn: Bool
            let isPressed: Bool
            let label: Label
            private let width: CGFloat = 56

            var body: some View {
                let style = KeyStyle(
                    paint: ground.zone.quiet,
                    isOn: isOn,
                    padding: EdgeInsets(0),
                    minWidth: width,
                    minHeight: ControlSize.utility
                )
                HStack(spacing: Space.snug) {
                    KeyCap(style: style, isPressed: isPressed) {
                        GlyphIcon(.check, size: 28).opacity(isOn ? 1 : 0)
                    }
                    label
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .room(ground.room - width - Space.snug)
                }
                .contentShape(.rect)
            }
        }
    }
}

extension View {
    /// Tells VoiceOver that this key is a switch.
    func spokenAsSwitch(_ label: String, isOn: Bool, toggle: @escaping @MainActor () -> Void) -> some View {
        accessibilityRepresentation {
            Toggle(label, isOn: Binding(get: { isOn }, set: { _ in toggle() }))
        }
    }
}

// MARK: - Folds

/// A section that folds away.
struct Fold<Content: View>: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @State private var isOpen = false

    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        let mark = look.grown(20, upTo: 40)
        VStack(alignment: .leading, spacing: 0) {
            Button { withAnimation(look.settle) { isOpen.toggle() } } label: {
                HStack(spacing: Space.tight) {
                    Words(title, .control)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .room(ground.room - mark - Space.tight)
                    GlyphIcon(.down, size: mark).rotationEffect(.degrees(isOpen ? 180 : 0))
                }
                .frame(minHeight: ControlSize.primaryControl)
                .contentShape(.rect)
            }
            .buttonStyle(Header())
            .accessibilityLabel(title)
            .accessibilityValue(isOpen ? UIText.unfolded : UIText.folded)
            if isOpen {
                content
                    .padding(.top, Space.hair)
                    .padding(.bottom, Space.snug)
            }
        }
    }

    private struct Header: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.transformEnvironment(\.ground) {
                if configuration.isPressed { $0.print = $0.paint.accent }
            }
        }
    }
}

// MARK: - Typing

/// A line the reader types. It never shows more than the app keeps.
struct LineField: View {
    @Environment(\.look) private var look
    @Environment(\.ground) private var ground
    @FocusState private var isFocused: Bool
    @State private var draft = ""

    let label: String
    /// Shown inside while the field is empty, for a field that is part of
    /// something else. Without one, the field is a well of its own below its
    /// label.
    var hint: String?
    var isStruck = false
    let value: String
    let onChange: (String) -> Void

    var body: some View {
        if hint == nil {
            VStack(alignment: .leading, spacing: Space.hair) {
                Words(label, .strong).accessibilityHidden(true)
                Patch(
                    corners: RectangleCornerRadii(Radius.key),
                    padding: EdgeInsets(horizontal: Space.snug, vertical: 0)
                ) {
                    // The well around the field has its own colors.
                    WithGround { field(on: $0) }
                }
            }
        } else {
            field(on: ground)
        }
    }

    private func field(on ground: Ground) -> some View {
        let color = ground.color(.text)
        let sample = draft.isEmpty ? hint ?? "" : draft
        return ZStack(alignment: .leading) {
            if draft.isEmpty, let hint, !hint.isEmpty {
                Words(hint, .strong, .soft)
                    .padding(.vertical, Space.snug)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            TextField(
                label,
                text: $draft,
                // Without one, SwiftUI would repeat the label here in a color of its own.
                prompt: Text(""),
                axis: .vertical
            )
            .lettered(look.setting(of: sample, in: .strong, room: ground.room))
            .foregroundStyle(color)
            .strikethrough(isStruck, color: color)
            .tint(color)
            // A hint is gone once something is typed. The label stays.
            .accessibilityLabel(label)
            .focused($isFocused)
            .submitLabel(.done)
            .padding(.vertical, Space.snug)
            .frame(minHeight: ControlSize.primaryControl, maxHeight: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) {
            (isFocused ? color : Color(rgb: ground.paint.edge)).frame(height: isFocused ? 3 : 2)
        }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        .onAppear { draft = value }
        .onChange(of: value) { if draft != value { draft = value } }
        .onChange(of: draft) { keep(draft) }
    }

    /// A field that wraps treats Return as a new line. Here it means done.
    private func keep(_ typed: String) {
        if typed.last?.isNewline == true {
            draft = String(typed.dropLast())
            isFocused = false
            return
        }
        let line = ScriptFill.clip(typed)
        if line == typed { onChange(line) } else { draft = line }
    }
}

/// Hands the ground below a view to code that cannot read the environment.
struct WithGround<Content: View>: View {
    @Environment(\.ground) private var ground
    @ViewBuilder let content: (Ground) -> Content

    var body: some View { content(ground) }
}

extension RectangleCornerRadii {
    /// The same corner four times.
    init(_ all: CGFloat) {
        self.init(topLeading: all, bottomLeading: all, bottomTrailing: all, topTrailing: all)
    }
}
