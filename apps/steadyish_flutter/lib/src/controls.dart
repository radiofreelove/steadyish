import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'surfaces.dart';

/// Draws a [Glyph]. Screen readers skip it, because the words are beside it.
final class GlyphIcon extends StatelessWidget {
  /// Creates an icon.
  const GlyphIcon(this.glyph, {required this.size, this.color, super.key});

  /// Which drawing.
  final Glyph glyph;

  /// Width and height.
  final double size;

  /// Color, or that of the text around it.
  final Color? color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _GlyphPen(glyph, color ?? Ground.of(context).paint.text),
    ),
  );
}

final class _GlyphPen extends CustomPainter {
  const _GlyphPen(this.glyph, this.color);

  final Glyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (final GlyphStep(:command, points: at) in glyph.steps) {
      switch (command) {
        case 'M':
          path.moveTo(at[0].$1, at[0].$2);
        case 'L':
          path.lineTo(at[0].$1, at[0].$2);
        case 'C':
          path.cubicTo(
            at[0].$1,
            at[0].$2,
            at[1].$1,
            at[1].$2,
            at[2].$1,
            at[2].$2,
          );
        default:
          path.close();
      }
    }
    canvas.scale(size.width / 24);
    if (glyph.isFilled) canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = Glyph.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_GlyphPen oldDelegate) =>
      oldDelegate.glyph != glyph || oldDelegate.color != color;
}

/// Something to tap, with what a screen reader says about it.
final class Tap extends StatefulWidget {
  /// Creates a tap target.
  const Tap({
    required this.label,
    required this.onTap,
    required this.builder,
    this.value,
    this.isSelected,
    this.isLink = false,
    this.isToggled,
    this.focusRadius = Radii.key,
    super.key,
  }) : assert(
         !isLink || isToggled == null,
         'A Tap cannot be both a link and a toggle.',
       );

  /// What it is called.
  final String label;

  /// What it does, or null while it is off.
  final VoidCallback? onTap;

  /// How it looks, and how it looks under a thumb.
  final Widget Function(BuildContext context, bool isPressed) builder;

  /// Its state in words.
  final String? value;

  /// Whether it is the chosen one, if it can be.
  final bool? isSelected;

  /// Whether it leaves the app.
  final bool isLink;

  /// Whether it is switched on, if it can be.
  final bool? isToggled;

  /// Corners of the focus ring.
  final double focusRadius;

  @override
  State<Tap> createState() => _TapState();
}

final class _TapState extends State<Tap> {
  static const _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  var _isPressed = false;
  var _showFocusHighlight = false;

  void _press(bool isPressed) => setState(() => _isPressed = isPressed);

  void _setFocusHighlight(bool show) {
    if (_showFocusHighlight != show) {
      setState(() => _showFocusHighlight = show);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isToggle = widget.isToggled != null;
    final isEnabled = widget.onTap != null;
    final focusColors =
        (Look.maybeOf(context)?.colors ??
                steadyishPalettes[PaletteId.daylight]!)
            .focus;
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: isToggle ? null : !widget.isLink,
      link: isToggle ? null : widget.isLink,
      toggled: widget.isToggled,
      enabled: isEnabled,
      label: widget.label,
      value: widget.value,
      selected: widget.isSelected,
      onTap: widget.onTap,
      child: FocusableActionDetector(
        enabled: isEnabled,
        shortcuts: _shortcuts,
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap?.call();
              return null;
            },
          ),
        },
        onShowFocusHighlight: _setFocusHighlight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.onTap,
          onTapDown: (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          child: CustomPaint(
            foregroundPainter: _showFocusHighlight && isEnabled
                ? _FocusRingPen(colors: focusColors, radius: widget.focusRadius)
                : null,
            child: widget.builder(context, _isPressed && isEnabled),
          ),
        ),
      ),
    );
  }
}

/// Draws a two-color keyboard focus outline: a 2 px halo around the control
/// with a 3 px ring outside it.
final class _FocusRingPen extends CustomPainter {
  const _FocusRingPen({required this.colors, required this.radius});

  static const _haloWidth = 2.0;
  static const _ringWidth = 3.0;

  final FocusColors colors;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final base = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas
      ..drawRRect(
        base.inflate(_haloWidth / 2),
        Paint()
          ..color = colors.halo
          ..style = PaintingStyle.stroke
          ..strokeWidth = _haloWidth,
      )
      ..drawRRect(
        base.inflate(_haloWidth + _ringWidth / 2),
        Paint()
          ..color = colors.ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = _ringWidth,
      );
  }

  @override
  bool shouldRepaint(_FocusRingPen oldDelegate) =>
      oldDelegate.colors != colors || oldDelegate.radius != radius;
}

/// The body of a key. It goes down under a thumb. A key that is on stays down
/// and changes its paint.
final class KeyCap extends StatelessWidget {
  /// Creates a key.
  const KeyCap({
    required this.colors,
    required this.builder,
    this.isPressed = false,
    this.isOn = false,
    this.sign,
    this.radius = Radii.key,
    this.minWidth = 0,
    this.minHeight = Sizes.primaryControl,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.base,
      vertical: Space.tight,
    ),
    super.key,
  });

  /// Its paint.
  final KeyColors colors;

  /// What is on it, in the color it is given.
  final Widget Function(BuildContext context, Color color) builder;

  /// Whether a thumb is on it.
  final bool isPressed;

  /// Whether it stays down.
  final bool isOn;

  /// Its paint while it is on, or the usual one for the surface below it.
  final KeyColors? sign;

  /// Corners.
  final double radius;

  /// Smallest width of the face.
  final double minWidth;

  /// Smallest height of the face. The side comes on top.
  final double minHeight;

  /// Space around the content.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final paint = isOn ? sign ?? Ground.of(context).onKey : colors;
    final face = Container(
      constraints: BoxConstraints(minWidth: minWidth, minHeight: minHeight),
      padding: padding,
      child: Center(
        widthFactor: 1,
        heightFactor: 1,
        child: Builder(builder: (context) => builder(context, paint.text)),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isPressed || isOn ? Sizes.keyTravel : 0),
      duration: Look.of(context).answer,
      builder: (context, sink, child) => CustomPaint(
        painter: BodyPen(
          fill: paint.fill,
          lit: paint.lit,
          thick: paint.thick,
          radius: radius,
          sink: sink,
          isIn: isOn,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: Sizes.keySide),
          child: Transform.translate(offset: Offset(0, sink), child: child),
        ),
      ),
      child: face,
    );
  }
}

/// A key with words on it.
final class ActionKey extends StatelessWidget {
  /// Creates a key.
  const ActionKey(
    this.title, {
    required this.onTap,
    this.label,
    this.glyph,
    this.isMain = false,
    this.isOn,
    this.isLink = false,
    super.key,
  });

  /// Words on it.
  final String title;

  /// What it does.
  final VoidCallback onTap;

  /// What a screen reader says, if that is more than [title].
  final String? label;

  /// Drawing before the words.
  final Glyph? glyph;

  /// Whether it is the one thing people come for.
  final bool isMain;

  /// Whether it is on, if it can be.
  final bool? isOn;

  /// Whether it leaves the app.
  final bool isLink;

  static const _padding = 18.0;

  double _glyphSize(Look look) => glyph == null ? 0 : look.grown(22, 48);

  /// Everything on the key but the words.
  double _extra(Look look) =>
      2 * _padding + (glyph == null ? 0 : _glyphSize(look) + Space.tight);

  /// How wide it is with its words on one line.
  double width(BuildContext context) {
    final look = Look.of(context);
    final room = Ground.of(context).room - _extra(look);
    final painter = TextPainter(
      text: TextSpan(
        text: title,
        style: fitted(title, style: TypeStyles.control, room: room, look: look),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble() + _extra(look);
  }

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    return Tap(
      label: label ?? title,
      onTap: onTap,
      isSelected: isOn,
      isLink: isLink,
      builder: (context, isPressed) => KeyCap(
        colors: isMain ? ground.mainKey : ground.zone.quiet,
        isPressed: isPressed,
        isOn: isOn ?? false,
        padding: const EdgeInsets.symmetric(
          horizontal: _padding,
          vertical: Space.tight,
        ),
        builder: (context, color) => Room(
          ground.room - _extra(look),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Space.tight,
            children: [
              if (glyph case final glyph?)
                GlyphIcon(glyph, size: _glyphSize(look), color: color),
              Flexible(
                child: Words(
                  title,
                  style: TypeStyles.control,
                  color: color,
                  isCentered: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One or two keys. The main one is where the thumb is and takes the rest of
/// the row. If the two do not fit side by side, each gets the full width.
///
/// Alone in its row, the one thing people come for takes all of it. Any other
/// key is as wide as its words.
final class KeyRow extends StatelessWidget {
  /// Creates a row.
  const KeyRow({required this.main, this.other, super.key});

  /// The key people came for.
  final ActionKey main;

  /// The other one.
  final ActionKey? other;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final room = Ground.of(context).room;
    final other = this.other;
    if (other == null) {
      return look.stacks || main.isMain
          ? SizedBox(width: double.infinity, child: main)
          : Align(alignment: look.thumbEdge, heightFactor: 1, child: main);
    }
    final width = other.width(context);
    if (width + Space.tight + main.width(context) <= room) {
      return Row(
        spacing: Space.tight,
        children: look.towardThumb([
          SizedBox(width: width, child: other),
          Expanded(child: main),
        ]),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.tight,
      children: [main, other],
    );
  }
}

/// Picks one of a few things: keys in a row that scrolls, or a list to open
/// once the text is large.
final class ChoiceBar<T> extends StatefulWidget {
  /// Creates a bar.
  const ChoiceBar({
    required this.name,
    required this.choices,
    required this.selection,
    required this.title,
    required this.onSelect,
    this.label,
    super.key,
  });

  /// Said before the choice when it is a list to open.
  final String name;

  /// What there is.
  final List<T> choices;

  /// The chosen one.
  final T selection;

  /// Words for a choice.
  final String Function(T) title;

  /// What a screen reader says for a choice, if that is more than [title].
  final String Function(T)? label;

  /// Called with the new choice.
  final ValueChanged<T> onSelect;

  @override
  State<ChoiceBar<T>> createState() => _ChoiceBarState<T>();
}

final class _ChoiceBarState<T> extends State<ChoiceBar<T>> {
  var _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final keys = [
      for (final choice in widget.choices)
        ActionKey(
          widget.title(choice),
          label: widget.label?.call(choice),
          isOn: choice == widget.selection,
          onTap: () {
            setState(() => _isOpen = false);
            widget.onSelect(choice);
          },
        ),
    ];
    if (!Look.of(context).stacks) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(spacing: Space.tight, children: keys),
      );
    }
    final current = widget.title(widget.selection);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.tight,
      children: [
        ActionKey(
          current,
          label: '${widget.name}, $current',
          glyph: Glyph.choose,
          onTap: () => setState(() => _isOpen = !_isOpen),
        ),
        if (_isOpen) ...keys,
      ],
    );
  }
}

/// Switches between the parts of a page: equal keys side by side. With large
/// text they get taller, and their letters narrower.
final class SwitchKeys<T> extends StatelessWidget {
  /// Creates a switch.
  const SwitchKeys({
    required this.choices,
    required this.selection,
    required this.title,
    required this.onSelect,
    this.label,
    this.glyph,
    super.key,
  });

  /// The parts.
  final List<T> choices;

  /// The open one.
  final T selection;

  /// Words for a part.
  final String Function(T) title;

  /// What a screen reader says for a part, if that is more than [title].
  final String Function(T)? label;

  /// Drawing for a part.
  final Glyph Function(T)? glyph;

  /// Opens a part.
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final cell =
        (ground.room - Space.tight * (choices.length - 1)) / choices.length;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.tight,
        children: [
          for (final choice in choices)
            Expanded(
              child: Tap(
                label: label?.call(choice) ?? title(choice),
                isSelected: choice == selection,
                onTap: () => onSelect(choice),
                builder: (context, isPressed) => KeyCap(
                  colors: ground.zone.quiet,
                  isPressed: isPressed,
                  isOn: choice == selection,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.hair,
                    vertical: Space.tight,
                  ),
                  builder: (context, color) => Room(
                    cell - 2 * Space.hair,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: Space.hair,
                      children: [
                        if (glyph case final glyph?)
                          GlyphIcon(
                            glyph(choice),
                            size: look.grown(22, 40),
                            color: color,
                          ),
                        Words(
                          title(choice),
                          style: TypeStyles.label,
                          color: color,
                          isCentered: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small key that stays down while something is on, and its label.
final class LatchRow extends StatelessWidget {
  /// Creates a row.
  const LatchRow({
    required this.label,
    required this.isOn,
    required this.onChange,
    super.key,
  });

  /// What it stands for.
  final String label;

  /// Whether it is on.
  final bool isOn;

  /// Called on a tap.
  final VoidCallback onChange;

  static const _width = 56.0;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    return Tap(
      label: label,
      isToggled: isOn,
      onTap: onChange,
      builder: (context, isPressed) => Row(
        spacing: Space.snug,
        children: [
          KeyCap(
            colors: ground.zone.quiet,
            isPressed: isPressed,
            isOn: isOn,
            minWidth: _width,
            minHeight: Sizes.utility,
            padding: EdgeInsets.zero,
            builder: (context, color) => isOn
                ? GlyphIcon(Glyph.check, size: 28, color: color)
                : const SizedBox.square(dimension: 28),
          ),
          Expanded(
            child: Room(
              ground.room - _width - Space.snug,
              child: Words(label, style: TypeStyles.strong),
            ),
          ),
        ],
      ),
    );
  }
}

/// One of several settings, as wide as its room. The chosen one stays down.
final class ChoiceKey extends StatelessWidget {
  /// Creates a key.
  const ChoiceKey({
    required this.title,
    required this.isChosen,
    required this.onTap,
    this.sample,
    super.key,
  });

  /// Its name.
  final String title;

  /// Whether it is the chosen one.
  final bool isChosen;

  /// Chooses it.
  final VoidCallback onTap;

  /// Shows what it does. Screen readers skip it.
  final Widget? sample;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final mark = look.grown(24, 44);
    final sampleWidth = sample == null || look.stacks ? 0.0 : 72 + Space.snug;
    return Tap(
      label: title,
      isSelected: isChosen,
      onTap: onTap,
      builder: (context, isPressed) => KeyCap(
        colors: ground.zone.quiet,
        isPressed: isPressed,
        isOn: isChosen,
        builder: (context, color) => Row(
          spacing: Space.snug,
          children: [
            if (sampleWidth > 0) SizedBox(width: 72, child: sample),
            Expanded(
              child: Room(
                ground.room - 2 * Space.base - mark - Space.snug - sampleWidth,
                child: Words(title, style: TypeStyles.control, color: color),
              ),
            ),
            SizedBox.square(
              dimension: mark,
              child: isChosen
                  ? GlyphIcon(Glyph.check, size: mark, color: color)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final mark = Look.of(context).grown(20, 40);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tap(
          label: widget.title,
          value: (_isOpen ? UiText.unfolded : UiText.folded).text,
          onTap: () => setState(() => _isOpen = !_isOpen),
          builder: (context, isPressed) => ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Sizes.primaryControl),
            child: Row(
              spacing: Space.tight,
              children: [
                Expanded(
                  child: Room(
                    ground.room - mark - Space.tight,
                    child: Words(
                      widget.title,
                      style: TypeStyles.control,
                      ink: isPressed ? Ink.accent : Ink.text,
                    ),
                  ),
                ),
                RotatedBox(
                  quarterTurns: _isOpen ? 2 : 0,
                  child: GlyphIcon(Glyph.down, size: mark),
                ),
              ],
            ),
          ),
        ),
        if (_isOpen)
          Padding(
            padding: const EdgeInsets.only(top: Space.hair, bottom: Space.snug),
            child: widget.child,
          ),
      ],
    );
  }
}

/// A line the reader types. It never shows more than the app keeps.
final class LineField extends StatefulWidget {
  /// Creates a field.
  const LineField({
    required this.label,
    required this.value,
    required this.onChange,
    this.hint,
    this.color,
    this.isStruck = false,
    super.key,
  });

  /// What it is for.
  final String label;

  /// Shown inside while it is empty, for a field that is part of something
  /// else. Without one, the field is a well of its own below its label.
  final String? hint;

  /// What the app keeps.
  final String value;

  /// Called with every change.
  final ValueChanged<String> onChange;

  /// Its color on a sign.
  final Color? color;

  /// Whether the line is crossed out.
  final bool isStruck;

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
    final hint = widget.hint;
    if (hint != null) return _field(context, hint);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.hair,
      children: [
        ExcludeSemantics(child: Words(widget.label, style: TypeStyles.strong)),
        Patch(
          borderRadius: BorderRadius.circular(Radii.key),
          padding: const EdgeInsets.symmetric(horizontal: Space.snug),
          child: Builder(builder: (context) => _field(context, null)),
        ),
      ],
    );
  }

  Widget _field(BuildContext context, String? hint) {
    final ground = Ground.of(context);
    final color = widget.color ?? ground.paint.text;
    TextStyle style(String text) => fitted(
      text,
      style: TypeStyles.strong,
      room: ground.room,
      look: Look.of(context),
      color: color,
    );
    return Semantics(
      container: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _focus.requestFocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: Sizes.primaryControl),
          padding: const EdgeInsets.symmetric(vertical: Space.snug),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: _focus.hasFocus ? color : ground.paint.edge,
                width: _focus.hasFocus ? 3 : 2,
              ),
            ),
          ),
          child: Stack(
            children: [
              if (_text.text.isEmpty && hint != null)
                ExcludeSemantics(
                  child: Words(
                    hint,
                    style: TypeStyles.strong,
                    ink: Ink.soft,
                    color: widget.color,
                  ),
                ),
              EditableText(
                controller: _text,
                focusNode: _focus,
                style: style(_text.text).copyWith(
                  decoration: widget.isStruck
                      ? TextDecoration.lineThrough
                      : null,
                  decorationColor: color,
                  decorationThickness: 2,
                ),
                cursorColor: color,
                backgroundCursorColor: ground.paint.edge,
                maxLines: null,
                onChanged: _keep,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
