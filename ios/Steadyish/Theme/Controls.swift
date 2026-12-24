import SwiftUI

/// The one main action of a card.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        ButtonFace(
            label: configuration.label,
            text: isEnabled ? theme.ctaText : theme.textSecondary,
            fill: isEnabled ? theme.ctaFill : theme.inset,
            border: isEnabled ? .clear : theme.controlBorder,
            isPressed: configuration.isPressed
        )
    }
}

/// Every other action.
struct QuietButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        ButtonFace(
            label: configuration.label,
            text: theme.textPrimary,
            fill: theme.card,
            border: theme.controlBorder,
            isPressed: configuration.isPressed
        )
    }
}

private struct ButtonFace<Label: View>: View {
    @Environment(\.theme) private var theme
    let label: Label
    let text: Color
    let fill: Color
    let border: Color
    let isPressed: Bool

    private let shape = RoundedRectangle(cornerRadius: Radius.control, style: .continuous)

    var body: some View {
        label
            .textStyle(.control)
            .multilineTextAlignment(.center)
            .foregroundStyle(text)
            .padding(.horizontal, theme.margin)
            .padding(.vertical, Space.snug)
            .frame(maxWidth: theme.stacks ? .infinity : nil, minHeight: ControlSize.primaryControl)
            .background(fill, in: shape)
            .overlay(shape.strokeBorder(border, lineWidth: 1.5))
            .opacity(isPressed ? 0.75 : 1)
            .animation(theme.answer, value: isPressed)
            .contentShape(shape)
    }
}

/// One choice in a row of choices.
struct ChipStyle: ButtonStyle {
    @Environment(\.theme) private var theme
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.control)
            .foregroundStyle(isSelected ? theme.ctaText : theme.textPrimary)
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.tight)
            .frame(maxWidth: theme.stacks ? .infinity : nil, minHeight: ControlSize.utility)
            .background(isSelected ? theme.ctaFill : theme.card, in: .rect(cornerRadius: Radius.pill))
            .overlay(
                RoundedRectangle(cornerRadius: Radius.pill)
                    .strokeBorder(isSelected ? theme.ctaFill : theme.controlBorder, lineWidth: 1.5)
            )
            .contentShape(.rect(cornerRadius: Radius.pill))
    }
}

/// Picks one of a few things: chips in a row, or a menu once the text is
/// large.
struct ChoiceBar<Value: Hashable>: View {
    @Environment(\.theme) private var theme
    /// Said before the choice when it is a menu.
    let name: String
    let choices: [Value]
    let selection: Value
    let title: (Value) -> String
    let select: (Value) -> Void

    var body: some View {
        if theme.stacks { menu } else { chips }
    }

    private var chips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.tight) {
                ForEach(choices, id: \.self) { choice in
                    Button(title(choice)) { select(choice) }
                        .buttonStyle(ChipStyle(isSelected: choice == selection))
                        .accessibilityAddTraits(choice == selection ? .isSelected : [])
                }
            }
            .padding(.horizontal, theme.margin)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -theme.margin)
    }

    private var menu: some View {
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
            HStack(spacing: Space.tight) {
                Text(title(selection))
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityLabel("\(name), \(title(selection))")
    }
}

/// Puts the main action where the thumb is, or stacks both when they need the
/// width.
struct ActionRow<Main: View, Other: View>: View {
    @Environment(\.theme) private var theme
    @ViewBuilder let main: Main
    @ViewBuilder let other: Other

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.tight) {
                if theme.thumbSide == .right { other }
                main
                if theme.thumbSide == .left { other }
            }
            VStack(alignment: theme.thumbSide == .right ? .trailing : .leading, spacing: Space.tight) {
                main
                other
            }
        }
        .frame(maxWidth: .infinity, alignment: theme.thumbEdge)
    }
}

/// Opens a web page, a phone call, a text or a mail draft.
struct LinkButton<Style: ButtonStyle>: View {
    @Environment(\.openURL) private var openURL
    let title: String
    let address: String
    /// Said after the title, so a list of equal buttons makes sense by ear.
    var subject = ""
    let style: Style

    var body: some View {
        // A phone number may go on in the next line after each dash.
        Button(title.replacingOccurrences(of: "-", with: "-\u{200B}")) {
            if let url = URL(string: address) { openURL(url) }
        }
        .buttonStyle(style)
        .accessibilityLabel(subject.isEmpty ? title : "\(title), \(subject)")
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(.isLink)
    }
}

/// A square box with a check mark.
struct BoxToggleStyle: ToggleStyle {
    @Environment(\.theme) private var theme
    @Environment(\.isEnabled) private var isEnabled
    var showsLabel = true

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: Space.snug) {
                box(isOn: configuration.isOn)
                if showsLabel {
                    configuration.label.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            .frame(minWidth: ControlSize.primaryControl, minHeight: ControlSize.primaryControl)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }

    private func box(isOn: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return shape
            .fill(isOn ? theme.ctaFill : theme.card)
            .strokeBorder(isEnabled || isOn ? theme.controlBorder : theme.hairline, lineWidth: 2)
            .overlay {
                if isOn {
                    Image(systemName: "checkmark").font(.system(size: 15, weight: .bold))
                        .foregroundStyle(theme.ctaText)
                }
            }
            .frame(width: 28, height: 28)
    }
}

/// One of several settings, with a check mark on the chosen one.
struct ChoiceRow: View {
    @Environment(\.theme) private var theme
    let title: String
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: Space.snug) {
                Text(title).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "checkmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(theme.accent)
                    .opacity(isChosen ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Space.base)
            .padding(.vertical, Space.snug)
            .frame(minHeight: ControlSize.primaryControl)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A whole row that can be tapped.
struct RowButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .multilineTextAlignment(.leading)
            .padding(theme.cardPadding)
            .frame(maxWidth: .infinity, minHeight: ControlSize.primaryControl, alignment: .leading)
            .background(configuration.isPressed ? theme.inset : .clear)
            .contentShape(.rect)
    }
}

/// Rows with a hairline between them.
struct RuledRows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    @Environment(\.theme) private var theme
    let items: Data
    @ViewBuilder let row: (Data.Element) -> Row

    var body: some View {
        ForEach(items) { item in
            if item.id != items.first?.id { theme.hairline.frame(height: 1) }
            row(item)
        }
    }
}

/// A section that folds away.
///
/// The header is a plain button with a spoken state, which UI tests and
/// VoiceOver both find on every iOS version.
struct FoldStyle: DisclosureGroupStyle {
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: Space.tight) {
            Button {
                withAnimation(theme.settle) { configuration.isExpanded.toggle() }
            } label: {
                HStack(spacing: Space.tight) {
                    configuration.label.textStyle(.control).multilineTextAlignment(.leading)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 14, weight: .bold))
                        .rotationEffect(.degrees(configuration.isExpanded ? 180 : 0))
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(theme.textPrimary)
                .frame(minHeight: ControlSize.primaryControl)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded ? UIText.unfolded : UIText.folded)
            if configuration.isExpanded { configuration.content }
        }
    }
}

/// A line the reader types. It never shows more than the app keeps.
struct LineField: View {
    @Environment(\.theme) private var theme
    @FocusState private var isFocused: Bool
    @State private var draft = ""
    let label: String
    /// Shown inside while the field is empty. Without one, the label sits
    /// above the field.
    var hint: String?
    let value: String
    let onChange: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.hair) {
            if hint == nil {
                Text(label).textStyle(.strong).accessibilityHidden(true)
            }
            field
        }
    }

    private var field: some View {
        TextField(
            label,
            text: $draft,
            prompt: hint.map { Text($0).foregroundStyle(theme.textSecondary) },
            axis: .vertical
        )
        // A hint is gone once something is typed. The label stays.
        .accessibilityLabel(label)
        .focused($isFocused)
        .submitLabel(.done)
        .padding(.horizontal, Space.snug)
        .padding(.vertical, Space.snug)
        .frame(minHeight: ControlSize.primaryControl)
        .background(theme.inset, in: .rect(cornerRadius: Radius.control))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.control)
                .strokeBorder(isFocused ? theme.accent : theme.controlBorder, lineWidth: isFocused ? 2.5 : 1.5)
        )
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
