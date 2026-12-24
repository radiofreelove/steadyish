import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';
import 'controls.dart';
import 'dock.dart';
import 'look.dart';
import 'paper.dart';
import 'twin_model.dart';

enum _Part {
  today(UiText.partToday),
  texts(UiText.partTexts),
  stillUs(UiText.stillUsTitle);

  const _Part(this.title);

  final UiText title;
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
  var _part = _Part.today;

  void _show(_Part part) => setState(() => _part = part);

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return ReadingPage(
      name: 'shield',
      children: [
        if (Look.of(context).utilitiesInFlow) UtilityBar(open: model.show),
        PageTitle(title: AppCopy.tabShield, lead: UiText.shieldLead.text),
        ChoiceBar(
          name: AppCopy.tabShield,
          choices: _Part.values,
          selection: _part,
          title: (part) => part.title.text,
          onSelect: _show,
        ),
        switch (_part) {
          _Part.today => _Triage(
            model: model,
            onFindText: () => _show(_Part.texts),
          ),
          _Part.texts => _Texts(model),
          _Part.stillUs => _StillUs(model),
        },
      ],
    );
  }
}

// -------------------------------------------------------------------- today

/// Two things, one to hand off, and one to let go. There is no third.
final class _Triage extends StatelessWidget {
  const _Triage({required this.model, required this.onFindText});

  final TwinModel model;
  final VoidCallback onFindText;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final card = model.state.personal.triage;
    return Section(
      title: AppCopy.triageTitle,
      children: [
        PadCard(
          children: ruled([
            CardBody(
              children: [
                for (final (slot, hint) in [
                  UiText.urgentFirst,
                  UiText.urgentSecond,
                ].indexed)
                  _TriageLine(
                    item: card.urgent[slot],
                    label: hint.text,
                    onEdit: (text) => model.send(EditUrgent(slot, text)),
                    onToggle: () => model.send(ToggleUrgent(slot)),
                  ),
              ],
            ),
            CardBody(
              gap: Space.tight,
              children: [
                Words(UiText.delegateLabel.text, kind: TextKind.strong),
                _TriageLine(
                  item: card.delegate,
                  label: UiText.delegateHint.text,
                  onEdit: (text) => model.send(EditDelegate(text)),
                  onToggle: () => model.send(const ToggleDelegate()),
                ),
                ActionButton(UiText.findText.text, onTap: onFindText),
              ],
            ),
            CardBody(
              gap: Space.tight,
              children: [
                Words(
                  AppCopy.triageDropLabel,
                  kind: TextKind.strong,
                  color: colors.accentSecondary,
                ),
                LineField(
                  label: AppCopy.triageDropLabel,
                  hint: UiText.leaveHint.text,
                  value: card.leaveUndone,
                  onChange: (text) => model.send(EditLeaveUndone(text)),
                ),
              ],
            ),
          ]),
        ),
        Words(UiText.staysHere.text, color: colors.textSecondary),
        if (model.state.clearedTriage != null)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.base,
            runSpacing: Space.tight,
            children: [
              Words(UiText.cardCleared.text),
              ActionButton(
                UiText.undo.text,
                onTap: () => model.send(const UndoReset()),
              ),
            ],
          )
        else if (!card.isBlank)
          ActionButton(
            UiText.resetTomorrow.text,
            onTap: () => model.send(const ResetForTomorrow()),
          ),
      ],
    );
  }
}

final class _TriageLine extends StatelessWidget {
  const _TriageLine({
    required this.item,
    required this.label,
    required this.onEdit,
    required this.onToggle,
  });

  final TriageItem item;
  final String label;
  final ValueChanged<String> onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final box = CheckBox(
      label: item.isBlank ? label : item.text,
      isOn: item.done,
      showsLabel: false,
      onChange: item.isBlank ? null : onToggle,
    );
    final field = LineField(
      label: label,
      hint: label,
      value: item.text,
      onChange: onEdit,
    );
    return Look.of(context).stacks
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.hair,
            children: [box, field],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Space.tight,
            children: [
              box,
              Expanded(child: field),
            ],
          );
  }
}

// -------------------------------------------------------------------- texts

final class _Texts extends StatefulWidget {
  const _Texts(this.model);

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
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.loose,
      children: [
        Section(
          title: UiText.textsTitle.text,
          children: [
            PadCard(
              children: [
                CardBody(
                  gap: Space.base,
                  children: [
                    for (final token in ScriptToken.values)
                      LineField(
                        label: switch (token) {
                          ScriptToken.name => UiText.theirName,
                          ScriptToken.partner => UiText.partnerName,
                          ScriptToken.day => UiText.whichDay,
                        }.text,
                        value: values[token] ?? '',
                        onChange: (text) {
                          setState(() => _copiedId = null);
                          model.send(SetFillValue(token, text));
                        },
                      ),
                    Words(
                      UiText.staysHere.text,
                      color: Look.of(context).colors.textSecondary,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        for (final category in ScriptCategory.values)
          if (scripts.any((s) => s.category == category))
            Section(
              title: category.label,
              children: [
                for (final script in scripts)
                  if (script.category == category)
                    _ScriptCard(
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
    );
  }
}

final class _ScriptCard extends StatelessWidget {
  const _ScriptCard({
    required this.script,
    required this.filled,
    required this.isCopied,
    required this.onCopy,
    super.key,
  });

  final ShieldScript script;
  final FilledScript filled;
  final bool isCopied;
  final ValueChanged<String> onCopy;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    return PadCard(
      children: [
        CardBody(
          children: [
            Words(script.title, kind: TextKind.cardTitle, isHeading: true),
            Words(script.promptHint, color: colors.textSecondary),
            Text.rich(
              TextSpan(
                style: look.text(TextKind.body),
                children: [
                  for (final piece in filled.pieces)
                    TextSpan(
                      text: piece.text,
                      style: piece.token == null
                          ? null
                          : TextStyle(
                              backgroundColor: piece.filled
                                  ? colors.vial
                                  : colors.inset,
                              color: piece.filled
                                  ? colors.vialMark
                                  : colors.accent,
                            ),
                    ),
                ],
              ),
            ),
            if (filled.missing.isNotEmpty)
              Words(
                UiText.stillBlank.fill([
                  _listed([for (final t in filled.missing) t.placeholder]),
                ]),
                kind: TextKind.note,
                color: colors.textSecondary,
              ),
            ActionRow(
              main: ActionButton.main(
                UiText.copyText.text,
                label: '${UiText.copyText.text}, ${script.title}',
                onTap: () => onCopy(filled.text),
              ),
              other: ActionButton(
                UiText.shareText.text,
                label: '${UiText.shareText.text}, ${script.title}',
                onTap: () {},
              ),
            ),
            if (isCopied)
              Words(AppCopy.scriptCopied, color: colors.accentSecondary),
          ],
        ),
      ],
    );
  }

  static String _listed(List<String> items) => switch (items) {
    [final only] => only,
    [final a, final b] => '$a and $b',
    _ => '${items.take(items.length - 1).join(', ')}, and ${items.last}',
  };
}

// ----------------------------------------------------------------- still us

/// A new question every day, and another one whenever today's is no good.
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
    final colors = Look.of(context).colors;
    final prompts = widget.model.edition.stillUsPrompts;
    final today = widget.model.today;
    final day = today.difference(DateTime.utc(today.year)).inDays + 1;
    final prompt = prompts[(day + _skipped) % prompts.length];
    return Section(
      title: UiText.stillUsTitle.text,
      children: [
        Words(UiText.stillUsLead.text, color: colors.textSecondary),
        PadCard(
          children: [
            CardBody(
              children: [
                Words(prompt.title, kind: TextKind.cardTitle, isHeading: true),
                Words(prompt.body, kind: TextKind.lead),
                Words(
                  UiText.minutes.fill([prompt.minutes]),
                  kind: TextKind.status,
                  color: colors.textSecondary,
                ),
                ActionRow(
                  main: ActionButton(
                    UiText.anotherPrompt.text,
                    onTap: () => setState(() => _skipped++),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
