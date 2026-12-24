import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';
import 'first_that_fits.dart';
import 'glyphs.dart';
import 'look.dart';
import 'paper.dart';

/// Something to tap, with what a screen reader says about it.
final class Tap extends StatefulWidget {
  /// Creates a tap target.
  const Tap({
    required this.label,
    required this.onTap,
    required this.child,
    this.value,
    this.isSelected,
    this.isLink = false,
    super.key,
  });

  /// What it is called.
  final String label;

  /// What it does, or null while it is off.
  final VoidCallback? onTap;

  /// How it looks.
  final Widget child;

  /// Its state in words.
  final String? value;

  /// Whether it is the chosen one, if it can be.
  final bool? isSelected;

  /// Whether it leaves the app.
  final bool isLink;

  @override
  State<Tap> createState() => _TapState();
}

final class _TapState extends State<Tap> {
  var _isPressed = false;

  void _press({required bool isPressed}) =>
      setState(() => _isPressed = isPressed);

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    excludeSemantics: true,
    button: !widget.isLink,
    link: widget.isLink,
    enabled: widget.onTap != null,
    label: widget.label,
    value: widget.value,
    selected: widget.isSelected,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: widget.onTap,
      onTapDown: (_) => _press(isPressed: true),
      onTapUp: (_) => _press(isPressed: false),
      onTapCancel: () => _press(isPressed: false),
      child: AnimatedOpacity(
        opacity: _isPressed && widget.onTap != null ? 0.75 : 1,
        duration: Look.of(context).isStill ? Motion.reduced : Motion.answer,
        child: widget.child,
      ),
    ),
  );
}

/// A button with words on it.
final class ActionButton extends StatelessWidget {
  /// Every action but the main one.
  const ActionButton(
    this.title, {
    required this.onTap,
    this.label,
    this.glyph,
    this.isSelected,
    this.isLink = false,
    super.key,
  }) : isMain = false;

  /// The one main action of a card.
  const ActionButton.main(
    this.title, {
    required this.onTap,
    this.label,
    this.isLink = false,
    super.key,
  }) : isMain = true,
       glyph = null,
       isSelected = null;

  /// Words on it.
  final String title;

  /// What it does.
  final VoidCallback onTap;

  /// What a screen reader says, if that is more than [title].
  final String? label;

  /// Drawing before the words.
  final Glyph? glyph;

  /// Whether it is on, if it can be.
  final bool? isSelected;

  /// Whether it leaves the app.
  final bool isLink;

  /// Whether it is the main action.
  final bool isMain;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    final color = isMain ? colors.ctaText : colors.textPrimary;
    return Tap(
      label: label ?? title,
      onTap: onTap,
      isSelected: isSelected,
      isLink: isLink,
      child: Container(
        width: look.stacks ? double.infinity : null,
        constraints: const BoxConstraints(minHeight: Sizes.primaryControl),
        padding: EdgeInsets.symmetric(
          horizontal: look.margin,
          vertical: Space.snug,
        ),
        decoration: BoxDecoration(
          color: isMain ? colors.ctaFill : colors.card,
          border: Border.all(
            color: isMain ? colors.ctaFill : colors.controlBorder,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: Space.tight,
          children: [
            if (glyph case final glyph?)
              GlyphIcon(
                glyph,
                size: TextKind.control.size(look.scaleMilli) * 1.15,
                color: color,
              ),
            Flexible(
              child: Words(
                // A phone number may go on in the next line after each dash.
                title.replaceAll('-', '-\u200B'),
                kind: TextKind.control,
                color: color,
                isCentered: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Puts the main action where the thumb is, or stacks both when they need the
/// width.
final class ActionRow extends StatelessWidget {
  /// Creates a row.
  const ActionRow({required this.main, this.other, super.key});

  /// The action people came for.
  final Widget? main;

  /// The other one.
  final Widget? other;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final isRight = look.isRightHanded;
    final sideBySide = isRight ? [?other, ?main] : [?main, ?other];
    return Align(
      alignment: isRight ? Alignment.centerRight : Alignment.centerLeft,
      child: FirstThatFits(
        row: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: Space.tight,
          children: [
            // With large text the two of them share the whole width.
            for (final action in sideBySide)
              look.stacks ? Expanded(child: action) : action,
          ],
        ),
        column: Column(
          crossAxisAlignment: isRight
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          spacing: Space.tight,
          children: [?main, ?other],
        ),
      ),
    );
  }
}

/// Picks one of a few things: chips in a row, or a menu once the text is large.
final class ChoiceBar<T> extends StatefulWidget {
  /// Creates a bar.
  const ChoiceBar({
    required this.name,
    required this.choices,
    required this.selection,
    required this.title,
    required this.onSelect,
    super.key,
  });

  /// Said before the choice when it is a menu.
  final String name;

  /// What there is.
  final List<T> choices;

  /// The chosen one.
  final T selection;

  /// Words for a choice.
  final String Function(T) title;

  /// Called with the new choice.
  final ValueChanged<T> onSelect;

  @override
  State<ChoiceBar<T>> createState() => _ChoiceBarState<T>();
}

final class _ChoiceBarState<T> extends State<ChoiceBar<T>> {
  var _isOpen = false;

  @override
  Widget build(BuildContext context) {
    if (!Look.of(context).stacks) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(spacing: Space.tight, children: _chips()),
      );
    }
    final current = widget.title(widget.selection);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.tight,
      children: [
        ActionButton(
          current,
          label: '${widget.name}, $current',
          glyph: Glyph.chevronUpDown,
          onTap: () => setState(() => _isOpen = !_isOpen),
        ),
        if (_isOpen) ..._chips(),
      ],
    );
  }

  List<Widget> _chips() => [
    for (final choice in widget.choices)
      _Chip(
        title: widget.title(choice),
        isSelected: choice == widget.selection,
        onTap: () {
          setState(() => _isOpen = false);
          widget.onSelect(choice);
        },
      ),
  ];
}

final class _Chip extends StatelessWidget {
  const _Chip({
    required this.title,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    return Tap(
      label: title,
      isSelected: isSelected,
      onTap: onTap,
      child: Container(
        width: look.stacks ? double.infinity : null,
        constraints: const BoxConstraints(minHeight: Sizes.utility),
        padding: const EdgeInsets.symmetric(
          horizontal: Space.base,
          vertical: Space.tight,
        ),
        decoration: BoxDecoration(
          color: isSelected ? colors.ctaFill : colors.card,
          border: Border.all(
            color: isSelected ? colors.ctaFill : colors.controlBorder,
            width: 1.5,
          ),
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Words(
            title,
            kind: TextKind.control,
            color: isSelected ? colors.ctaText : colors.textPrimary,
          ),
        ),
      ),
    );
  }
}

/// A square box with a check mark, and its label if [showsLabel].
final class CheckBox extends StatelessWidget {
  /// Creates a box.
  const CheckBox({
    required this.label,
    required this.isOn,
    required this.onChange,
    this.showsLabel = true,
    super.key,
  });

  /// What it stands for.
  final String label;

  /// Whether it is checked.
  final bool isOn;

  /// Called on a tap, or null while it is off.
  final VoidCallback? onChange;

  /// Whether the label is visible.
  final bool showsLabel;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final box = Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isOn ? colors.ctaFill : colors.card,
        border: Border.all(
          color: onChange != null ? colors.controlBorder : colors.hairline,
          width: 2,
        ),
        borderRadius: BorderRadius.circular(6),
      ),
      child: isOn
          ? GlyphIcon(Glyph.check, size: 20, color: colors.ctaText)
          : null,
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      toggled: isOn,
      enabled: onChange != null,
      label: label,
      onTap: onChange,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: onChange,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: Sizes.primaryControl,
            minHeight: Sizes.primaryControl,
          ),
          child: showsLabel
              ? Row(
                  spacing: Space.snug,
                  children: [
                    box,
                    Expanded(child: Words(label)),
                  ],
                )
              : Align(
                  alignment: Alignment.centerLeft,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: box,
                ),
        ),
      ),
    );
  }
}

/// One of several settings, with a check mark on the chosen one.
final class ChoiceRow extends StatelessWidget {
  /// Creates a row.
  const ChoiceRow({
    required this.title,
    required this.isChosen,
    required this.onTap,
    super.key,
  });

  /// Its name.
  final String title;

  /// Whether it is the chosen one.
  final bool isChosen;

  /// Chooses it.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    label: title,
    isSelected: isChosen,
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: Sizes.primaryControl),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.base,
        vertical: Space.snug,
      ),
      child: Row(
        spacing: Space.snug,
        children: [
          Expanded(child: Words(title)),
          if (isChosen)
            GlyphIcon(
              Glyph.check,
              size: 22,
              color: Look.of(context).colors.accent,
            ),
        ],
      ),
    ),
  );
}

/// A section that folds away.
final class Fold extends StatefulWidget {
  /// Creates a folded section.
  const Fold({required this.title, required this.child, super.key});

  /// Words on the header.
  final String title;

  /// What it hides.
  final Widget child;

  @override
  State<Fold> createState() => _FoldState();
}

final class _FoldState extends State<Fold> {
  var _isOpen = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.tight,
    children: [
      Tap(
        label: widget.title,
        value: (_isOpen ? UiText.unfolded : UiText.folded).text,
        onTap: () => setState(() => _isOpen = !_isOpen),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.primaryControl),
          child: Row(
            spacing: Space.tight,
            children: [
              Flexible(child: Words(widget.title, kind: TextKind.control)),
              RotatedBox(
                quarterTurns: _isOpen ? 2 : 0,
                child: GlyphIcon(
                  Glyph.chevronDown,
                  size: 20,
                  color: Look.of(context).colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
      if (_isOpen) widget.child,
    ],
  );
}

/// A line the reader types. It never shows more than the app keeps.
final class LineField extends StatefulWidget {
  /// Creates a field.
  const LineField({
    required this.label,
    required this.value,
    required this.onChange,
    this.hint,
    super.key,
  });

  /// What it is for.
  final String label;

  /// Shown inside while it is empty. Without one, the label sits above.
  final String? hint;

  /// What the app keeps.
  final String value;

  /// Called with every change.
  final ValueChanged<String> onChange;

  @override
  State<LineField> createState() => _LineFieldState();
}

final class _LineFieldState extends State<LineField> {
  late final _text = TextEditingController(text: widget.value);
  late final _focus = FocusNode()..addListener(() => setState(() {}));

  @override
  void didUpdateWidget(LineField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _text.text) _text.text = widget.value;
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// A field that wraps treats Return as a new line. Here it means done.
  void _keep(String typed) {
    if (typed.endsWith('\n')) {
      _text.text = typed.substring(0, typed.length - 1);
      _focus.unfocus();
      return;
    }
    final line = TriageItem.clip(typed);
    if (line != typed) _text.text = line;
    widget.onChange(line);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.hair,
      children: [
        if (widget.hint == null)
          ExcludeSemantics(child: Words(widget.label, kind: TextKind.strong)),
        Semantics(
          container: true,
          label: widget.label,
          child: GestureDetector(
            excludeFromSemantics: true,
            onTap: _focus.requestFocus,
            child: Container(
              constraints: const BoxConstraints(
                minHeight: Sizes.primaryControl,
              ),
              padding: const EdgeInsets.all(Space.snug),
              decoration: BoxDecoration(
                color: colors.inset,
                border: Border.all(
                  color: _focus.hasFocus ? colors.accent : colors.controlBorder,
                  width: _focus.hasFocus ? 2.5 : 1.5,
                ),
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: Stack(
                children: [
                  if (_text.text.isEmpty)
                    if (widget.hint case final hint?)
                      ExcludeSemantics(
                        child: Words(hint, color: colors.textSecondary),
                      ),
                  EditableText(
                    controller: _text,
                    focusNode: _focus,
                    style: look.text(TextKind.body),
                    cursorColor: colors.accent,
                    backgroundCursorColor: colors.inset,
                    maxLines: null,
                    onChanged: _keep,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Cards or rows with a hairline between them.
List<Widget> ruled(Iterable<Widget> rows) => [
  for (final (index, row) in rows.indexed) ...[
    if (index > 0) const Hairline(),
    row,
  ],
];
