import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'controls.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
import 'look.dart';
import 'surfaces.dart';
import 'twin_model.dart';

/// The parts of the shield. A wide page shows them all at once.
enum _Part {
  today(UiText.partToday, Glyph.today),
  texts(UiText.partTexts, Glyph.texts),
  stillUs(UiText.stillUsTitle, Glyph.stillUs);

  const _Part(this.title, this.glyph);

  final UiText title;
  final Glyph glyph;
}

/// Tab 3: today's short list, texts to copy, and five minutes off-topic.
final class ShieldTab extends StatefulWidget {
  /// Creates the tab.
  const ShieldTab(this.model, {super.key});

  /// State of the app.
  final TwinModel model;

  @override
  State<ShieldTab> createState() => _ShieldTabState();
}

final class _ShieldTabState extends State<ShieldTab> {
  final _texts = GlobalKey();
  var _part = _Part.today;

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return ZonePage(
      name: 'shield',
      zone: Look.of(context).colors.shield,
      children: (context, _) {
        final room = Ground.of(context).room;
        final isWide = room >= 700 && !Look.of(context).stacks;
        return [
          PageOpening(title: AppCopy.tabShield, lead: UiText.shieldLead.text),
          const SizedBox(height: Space.loose),
          if (isWide)
            ..._all(context, room)
          else ...[
            SwitchKeys(
              choices: _Part.values,
              selection: _part,
              title: (part) => part.title.text,
              glyph: (part) => part.glyph,
              onSelect: (part) => setState(() => _part = part),
            ),
            const SizedBox(height: Space.loose),
            switch (_part) {
              _Part.today => _Today(
                model: model,
                onFindText: () => setState(() => _part = _Part.texts),
              ),
              _Part.texts => _Texts(model),
              _Part.stillUs => _StillUs(model),
            },
          ],
        ];
      },
    );
  }

  List<Widget> _all(BuildContext context, double room) {
    const between = Space.section;
    final (slate, pile) = ((room - between) * 0.56, (room - between) * 0.44);
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: between,
        children: [
          SizedBox(
            width: slate,
            child: Room(
              slate,
              child: _Today(
                model: widget.model,
                onFindText: () => Scrollable.ensureVisible(
                  _texts.currentContext!,
                  duration: Look.of(context).answer,
                ),
              ),
            ),
          ),
          SizedBox(
            width: pile,
            child: Room(pile, child: _StillUs(widget.model)),
          ),
        ],
      ),
      const SizedBox(height: Space.section),
      _Texts(key: _texts, widget.model),
    ];
  }
}

// -------------------------------------------------------------------- today

/// A slate with room for two things, one to hand off, and beside it a slot for
/// what can stay undone. There is no third thing.
final class _Today extends StatelessWidget {
  const _Today({required this.model, required this.onFindText});

  final TwinModel model;
  final VoidCallback onFindText;

  @override
  Widget build(BuildContext context) {
    final card = model.state.personal.triage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Board(
          role: SurfaceRole.block,
          radius: Radii.panel,
          padding: const EdgeInsets.all(Space.snug),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(6, 6, 6, 2),
                child: Words(
                  AppCopy.triageTitle,
                  style: TypeStyles.section,
                  isHeading: true,
                ),
              ),
              for (final (slot, hint) in [
                UiText.urgentFirst,
                UiText.urgentSecond,
              ].indexed)
                _Bay(
                  item: card.urgent[slot],
                  number: slot + 1,
                  label: hint.text,
                  onEdit: (text) => model.send(EditUrgent(slot, text)),
                  onToggle: () => model.send(ToggleUrgent(slot)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                child: Words(
                  UiText.delegateLabel.text,
                  style: TypeStyles.label,
                  ink: Ink.accent,
                ),
              ),
              _Bay(
                item: card.delegate,
                label: UiText.delegateHint.text,
                onEdit: (text) => model.send(EditDelegate(text)),
                onToggle: () => model.send(const ToggleDelegate()),
              ),
              KeyRow(
                main: ActionKey(
                  UiText.findText.text,
                  glyph: Glyph.texts,
                  onTap: onFindText,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.loose),
        _LeaveSlot(model),
        const SizedBox(height: Space.loose),
        _AfterToday(model),
      ],
    );
  }
}

/// One line of the slate. Done, the whole bay lights up and the line is
/// crossed out.
final class _Bay extends StatelessWidget {
  const _Bay({
    required this.item,
    required this.label,
    required this.onEdit,
    required this.onToggle,
    this.number,
  });

  final TriageItem item;
  final int? number;
  final String label;
  final ValueChanged<String> onEdit;
  final VoidCallback onToggle;

  static const _padding = 8.0;
  static const _box = 60.0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final sign = ground.zone.sign;
    final isStacked = look.stacks;
    final box = _BayKey(
      number: number,
      label: item.isBlank ? label : item.text,
      isDone: item.done,
      onTap: item.isBlank ? null : onToggle,
    );
    final field = Room(
      ground.room - 2 * _padding - (isStacked ? 0 : _box + Space.snug),
      child: LineField(
        label: label,
        hint: label,
        value: item.text,
        onChange: onEdit,
        color: item.done ? sign.text : null,
        isStruck: item.done,
      ),
    );
    return AnimatedContainer(
      duration: look.answer,
      padding: const EdgeInsets.all(_padding),
      decoration: BoxDecoration(
        color: item.done ? sign.fill : ground.zone.block.thick,
        borderRadius: BorderRadius.circular(Radii.key),
      ),
      child: isStacked
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Space.tight,
              children: [
                Align(alignment: Alignment.centerLeft, child: box),
                field,
              ],
            )
          : Row(
              spacing: Space.snug,
              children: [
                box,
                Expanded(child: field),
              ],
            ),
    );
  }
}

/// The key at the start of a bay, with its number until it is done.
final class _BayKey extends StatelessWidget {
  const _BayKey({
    required this.number,
    required this.label,
    required this.isDone,
    required this.onTap,
  });

  final int? number;
  final String label;
  final bool isDone;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final zone = Ground.of(context).zone;
    final number = this.number;
    return Tap(
      label: label,
      isToggled: isDone,
      onTap: onTap,
      builder: (context, isPressed) => KeyCap(
        colors: zone.quiet,
        isPressed: isPressed,
        isOn: isDone,
        // On a lit bay the key is as dark as the letters.
        sign: KeyColors(
          fill: zone.sign.text,
          text: zone.sign.fill,
          lit: zone.sign.text,
          thick: zone.sign.text,
        ),
        minWidth: _Bay._box,
        minHeight: 56,
        padding: EdgeInsets.zero,
        builder: (context, color) => isDone
            ? GlyphIcon(Glyph.check, size: 34, color: color)
            : number == null
            ? const SizedBox.square(dimension: 34)
            : Room(34, child: FittedLine('$number', size: 32, color: color)),
      ),
    );
  }
}

/// What needs to be done today can wait here without being forgotten. The slot
/// is striped like a floor where nobody may park.
final class _LeaveSlot extends StatelessWidget {
  const _LeaveSlot(this.model);

  final TwinModel model;

  static const _padding = 16.0;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final slab = ground.zone.slab;
    final inset = Look.of(context).stacks ? 0.0 : 8.0;
    final room = ground.room - 2 * inset;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: inset),
      child: Lean(
        -2.2,
        child: CustomPaint(
          painter: BodyPen(
            fill: slab.fill,
            lit: slab.lit,
            thick: slab.thick,
            radius: Radii.key,
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: Sizes.keySide),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.key),
              child: CustomPaint(
                painter: HatchPen(
                  stripe: ground.zone.well.fill,
                  gap: slab.fill,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    _padding,
                    14,
                    _padding,
                    14,
                  ),
                  child: Ground(
                    zone: ground.zone,
                    role: SurfaceRole.slab,
                    room: room - 2 * _padding,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Words(
                          AppCopy.triageDropLabel,
                          style: TypeStyles.label,
                          ink: Ink.accent,
                        ),
                        LineField(
                          label: AppCopy.triageDropLabel,
                          hint: UiText.leaveHint.text,
                          value: model.state.personal.triage.leaveUndone,
                          onChange: (text) => model.send(EditLeaveUndone(text)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A clean slate for tomorrow, and yesterday's if that was a mistake.
final class _AfterToday extends StatelessWidget {
  const _AfterToday(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: Space.snug,
    children: [
      if (model.state.clearedTriage != null) ...[
        Words(UiText.cardCleared.text, style: TypeStyles.strong),
        KeyRow(
          main: ActionKey(
            UiText.undo.text,
            glyph: Glyph.restart,
            onTap: () => model.send(const UndoReset()),
          ),
        ),
      ] else if (!model.state.personal.triage.isBlank)
        KeyRow(
          main: ActionKey(
            UiText.resetTomorrow.text,
            onTap: () => model.send(const ResetForTomorrow()),
          ),
        ),
    ],
  );
}

// -------------------------------------------------------------------- texts

final class _Texts extends StatefulWidget {
  const _Texts(this.model, {super.key});

  final TwinModel model;

  @override
  State<_Texts> createState() => _TextsState();
}

final class _TextsState extends State<_Texts> {
  String? _copiedId;

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    final values = model.state.personal.fillValues;
    final scripts = model.edition.shieldScripts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.section,
      children: [
        Section(
          title: UiText.textsTitle.text,
          children: [
            Board(
              child: _Blanks(
                values: values,
                onChange: (token, text) {
                  setState(() => _copiedId = null);
                  model.send(SetFillValue(token, text));
                },
              ),
            ),
          ],
        ),
        for (final category in ScriptCategory.values)
          if (scripts.any((s) => s.category == category))
            Section(
              title: category.label,
              children: [
                CardGrid(
                  gap: Space.base,
                  columns: LayoutRules.columns(
                    widthPt: Ground.of(context).room.floor(),
                    scaleMilli: Look.of(context).scaleMilli,
                    cellPt: LayoutRules.cardCellPt,
                    atLeast: 1,
                    atMost: 3,
                  ),
                  children: [
                    for (final script in scripts)
                      if (script.category == category)
                        MessageCard(
                          key: ValueKey('script.${script.id}'),
                          script: script,
                          filled: ScriptFill.fill(script.body, values),
                          isCopied: script.id == _copiedId,
                          onCopy: (text) {
                            model.copied.add(text);
                            setState(() => _copiedId = script.id);
                          },
                        ),
                  ],
                ),
              ],
            ),
      ],
    );
  }
}

/// The three things that go into the texts.
final class _Blanks extends StatelessWidget {
  const _Blanks({required this.values, required this.onChange});

  final Map<ScriptToken, String> values;
  final void Function(ScriptToken token, String text) onChange;

  @override
  Widget build(BuildContext context) {
    final ground = Ground.of(context);
    final isRow = ground.room >= 600 && !Look.of(context).stacks;
    final cell = (ground.room - 2 * Space.base) / 3;
    final fields = [
      for (final token in ScriptToken.values)
        LineField(
          label: switch (token) {
            ScriptToken.name => UiText.theirName,
            ScriptToken.partner => UiText.partnerName,
            ScriptToken.day => UiText.whichDay,
          }.text,
          value: values[token] ?? '',
          onChange: (text) => onChange(token, text),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.base,
      children: [
        if (isRow)
          Room(
            cell,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.base,
              children: [
                for (final field in fields) SizedBox(width: cell, child: field),
              ],
            ),
          )
        else
          ...fields,
        Words(UiText.staysHere.text, style: TypeStyles.note, ink: Ink.soft),
      ],
    );
  }
}

/// A text that is ready to send, in the bubble it will arrive in.
final class MessageCard extends StatelessWidget {
  /// Creates a card.
  const MessageCard({
    required this.script,
    required this.filled,
    required this.isCopied,
    required this.onCopy,
    super.key,
  });

  /// The text and when to use it.
  final ShieldScript script;

  /// Its words with the reader's names in them.
  final FilledScript filled;

  /// Whether it is the one on the clipboard.
  final bool isCopied;

  /// Copies the words it is given.
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) => Board(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      spacing: Space.snug,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.tight,
          children: [
            Words(script.title, style: TypeStyles.card, isHeading: true),
            Words(script.promptHint, style: TypeStyles.note, ink: Ink.soft),
            const SizedBox(height: 2),
            Patch(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(5),
              ),
              child: MessageText(filled),
            ),
            if (filled.missing.isNotEmpty)
              Words(
                UiText.stillBlank.fill([
                  _listed([for (final t in filled.missing) t.placeholder]),
                ]),
                style: TypeStyles.note,
                ink: Ink.soft,
              ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Space.snug,
          children: [
            if (isCopied)
              const Words(
                AppCopy.scriptCopied,
                style: TypeStyles.strong,
                ink: Ink.accent,
              ),
            KeyRow(
              main: ActionKey(
                (isCopied ? UiText.copied : UiText.copyText).text,
                label: '${UiText.copyText.text}, ${script.title}',
                glyph: isCopied ? Glyph.check : null,
                isMain: true,
                isOn: isCopied ? true : null,
                onTap: () => onCopy(filled.text),
              ),
              other: ActionKey(
                UiText.shareText.text,
                label: '${UiText.shareText.text}, ${script.title}',
                onTap: () {},
              ),
            ),
          ],
        ),
      ],
    ),
  );

  static String _listed(List<String> items) => switch (items) {
    [final only] => only,
    [final a, final b] => '$a and $b',
    _ => '${items.take(items.length - 1).join(', ')}, and ${items.last}',
  };
}

/// A message with its blanks. An empty one is a dark chip nobody can overlook.
/// A filled one is underlined, so a wrong name is easy to spot.
final class MessageText extends StatelessWidget {
  /// Creates a text.
  const MessageText(this.filled, {super.key});

  /// The pieces.
  final FilledScript filled;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final paint = ground.paint;
    final block = ground.zone.block;
    const sides = 7.0;
    TextStyle set(TypeStyle style, Color color, {double less = 0}) => fitted(
      filled.text,
      style: style,
      room: ground.room - less,
      look: look,
      color: color,
    );
    final normal = set(TypeStyles.body, paint.text);
    // Names are bold, and bold letters are wider. If one of them needs smaller
    // letters to stay in one piece, the whole message gets them.
    final name = set(TypeStyles.strong, paint.text);
    final size = math.min(normal.fontSize!, name.fontSize!);
    return Text.rich(
      TextSpan(
        style: normal.copyWith(fontSize: size),
        children: [
          for (final piece in filled.pieces)
            if (piece.token == null)
              TextSpan(text: piece.text)
            else if (piece.filled)
              TextSpan(
                text: piece.text,
                style: name.copyWith(
                  fontSize: size,
                  height: normal.height,
                  decoration: TextDecoration.underline,
                  decorationColor: paint.accent,
                  decorationThickness: 3,
                ),
              )
            else
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: sides,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: block.fill,
                    borderRadius: BorderRadius.circular(Radii.plate),
                  ),
                  child: Text(
                    piece.text,
                    style: set(TypeStyles.status, block.accent, less: 14),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- still us

/// A new question every day, on top of a pile, and another one whenever
/// today's is no good.
final class _StillUs extends StatefulWidget {
  const _StillUs(this.model);

  final TwinModel model;

  @override
  State<_StillUs> createState() => _StillUsState();
}

final class _StillUsState extends State<_StillUs> {
  var _skipped = 0;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final ground = Ground.of(context);
    final prompts = widget.model.edition.stillUsPrompts;
    final today = widget.model.today;
    final day = today.difference(DateTime.utc(today.year)).inDays + 1;
    final prompt = prompts[(day + _skipped) % prompts.length];
    final inset = look.stacks ? 0.0 : 8.0;
    return Section(
      title: UiText.stillUsTitle.text,
      children: [
        Words(UiText.stillUsLead.text),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: inset, vertical: inset),
          child: Room(
            ground.room - 2 * inset,
            child: Stack(
              children: [
                // The rest of the pile. It leans the other way.
                if (!look.stacks)
                  for (final degrees in [3.4, -2.6])
                    Positioned.fill(
                      child: Lean(
                        degrees,
                        child: const Board(child: SizedBox.expand()),
                      ),
                    ),
                Lean(1.1, child: _Prompt(prompt)),
              ],
            ),
          ),
        ),
        KeyRow(
          main: ActionKey(
            UiText.anotherPrompt.text,
            glyph: Glyph.restart,
            isMain: true,
            onTap: () => setState(() => _skipped++),
          ),
          other: ActionKey(
            UiText.shareText.text,
            glyph: Glyph.share,
            onTap: () =>
                widget.model.shared.add('${prompt.title}\n${prompt.body}'),
          ),
        ),
        if (_skipped > 0)
          KeyRow(
            main: ActionKey(
              UiText.previousPrompt.text,
              glyph: Glyph.back,
              onTap: () => setState(() {
                if (_skipped > 0) _skipped--;
              }),
            ),
          ),
      ],
    );
  }
}

final class _Prompt extends StatelessWidget {
  const _Prompt(this.prompt);

  final StillUsPrompt prompt;

  @override
  Widget build(BuildContext context) => Board(
    radius: 18,
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Space.snug,
      children: [
        Words(prompt.title, style: TypeStyles.section, isHeading: true),
        Words(prompt.body, style: TypeStyles.lead),
        Words(
          UiText.minutes.fill([prompt.minutes]),
          style: TypeStyles.status,
          ink: Ink.accent,
        ),
      ],
    ),
  );
}
