import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';
import 'controls.dart';
import 'look.dart';
import 'twin_model.dart';

/// The three tabs, drawn as a spirit level. The bubble sits on the open one.
final class Dock extends StatelessWidget {
  /// Creates a dock.
  const Dock({required this.selection, required this.onSelect, super.key});

  /// The open tab.
  final AppTab selection;

  /// Opens a tab.
  final ValueChanged<AppTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    final mark = SizedBox(
      width: Sizes.minGap,
      height: Sizes.dockTab / 2,
      child: Center(
        child: SizedBox(
          width: 1.5,
          height: double.infinity,
          child: ColoredBox(color: colors.controlBorder),
        ),
      ),
    );
    return Container(
      constraints: BoxConstraints(
        maxWidth: LayoutRules.dockMaxWidthPt.toDouble(),
      ),
      padding: const EdgeInsets.all(4.5),
      decoration: BoxDecoration(
        color: colors.dock,
        border: Border.all(color: colors.controlBorder, width: 1.5),
        borderRadius: BorderRadius.circular(Radii.dock),
      ),
      child: Row(
        children: [
          _tab(context, AppTab.lifelines, AppCopy.tabLifelines),
          mark,
          _tab(context, AppTab.resets, AppCopy.tabResets),
          mark,
          _tab(context, AppTab.shield, AppCopy.tabShield),
        ],
      ),
    );
  }

  Widget _tab(BuildContext context, AppTab tab, String title) {
    final colors = Look.of(context).colors;
    final isSelected = tab == selection;
    final label = SizedBox(
      height: Sizes.dockTab,
      child: Center(
        child: Words(
          title,
          kind: TextKind.dock,
          color: isSelected ? colors.vialMark : colors.textPrimary,
        ),
      ),
    );
    return Expanded(
      child: Tap(
        key: ValueKey('tab.${tab.wire}'),
        label: title,
        isSelected: isSelected,
        onTap: () => onSelect(tab),
        child: isSelected
            ? CustomPaint(painter: _BubblePen(colors), child: label)
            : label,
      ),
    );
  }
}

final class _BubblePen extends CustomPainter {
  const _BubblePen(this.colors);

  final PaletteColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final vial = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(Radii.dock - 6),
    );
    canvas
      ..drawRRect(vial, Paint()..color = colors.vial)
      ..drawRRect(
        vial.deflate(0.75),
        Paint()
          ..color = colors.vialEdge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      )
      ..drawRRect(
        RRect.fromLTRBR(
          Space.loose,
          7,
          size.width - Space.loose,
          12,
          const Radius.circular(2.5),
        ),
        Paint()..color = colors.bubble.withValues(alpha: 0.55),
      );
  }

  @override
  bool shouldRepaint(_BubblePen oldDelegate) => oldDelegate.colors != colors;
}

/// 988, Comfort and About.
///
/// A row on top of the page. With very large text it becomes part of the page,
/// where each button gets the full width.
final class UtilityBar extends StatelessWidget {
  /// Creates a bar.
  const UtilityBar({required this.open, super.key});

  /// Opens a sheet.
  final ValueChanged<TwinSheet> open;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final colors = look.colors;
    final comfort = _button(
      look,
      UiText.comfort.text,
      TwinSheet.comfort,
      text: colors.textPrimary,
      fill: colors.card,
    );
    final about = _button(
      look,
      UiText.about.text,
      TwinSheet.about,
      text: colors.textPrimary,
      fill: colors.card,
    );
    final crisis = _button(
      look,
      UiText.crisisShort.text,
      TwinSheet.crisis,
      label: '${UiText.crisisShort.text}. ${AppCopy.crisisLinkLabel}',
      text: colors.crisisText,
      fill: colors.crisisFill,
    );
    if (look.utilitiesInFlow) {
      return Column(spacing: Space.tight, children: [crisis, comfort, about]);
    }
    // The free space sits next to 988, so 320 points still hold all three.
    return Row(
      spacing: Space.tight,
      children: look.isRightHanded
          ? [
              about,
              comfort,
              Expanded(
                child: Align(
                  alignment: Alignment.centerRight,
                  heightFactor: 1,
                  child: crisis,
                ),
              ),
            ]
          : [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: crisis,
                ),
              ),
              comfort,
              about,
            ],
    );
  }

  Widget _button(
    Look look,
    String title,
    TwinSheet sheet, {
    required Color text,
    required Color fill,
    String? label,
  }) => Tap(
    label: label ?? title,
    onTap: () => open(sheet),
    child: Container(
      width: look.utilitiesInFlow ? double.infinity : null,
      constraints: const BoxConstraints(
        minWidth: Sizes.utility,
        minHeight: Sizes.utility,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: look.utilitiesInFlow ? Space.base : Space.snug,
        vertical: Space.tight,
      ),
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(
          color: fill == look.colors.card ? look.colors.controlBorder : fill,
          width: 1.5,
        ),
        borderRadius: BorderRadius.circular(Radii.control),
      ),
      child: Align(
        widthFactor: 1,
        heightFactor: 1,
        child: Words(
          title,
          kind: look.utilitiesInFlow ? TextKind.control : TextKind.dock,
          color: text,
          isCentered: true,
        ),
      ),
    ),
  );
}
