import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'dock.dart';
import 'generated/design_tokens.g.dart';
import 'lifelines_tab.dart';
import 'look.dart';
import 'paper.dart';
import 'resets_tab.dart';
import 'sheets.dart';
import 'shield_tab.dart';
import 'twin_model.dart';

/// The whole app on one screen.
///
/// Text size, light, contrast, bold text and motion come from the
/// [MediaQuery] around it, the way iOS hands them to the shipped app.
final class SteadyishTwin extends StatelessWidget {
  /// Creates the app.
  const SteadyishTwin({required this.model, super.key});

  /// Its state.
  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final device = MediaQuery.of(context);
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final look = Look.from(model.state.comfort, device);
        final sheet = model.sheet;
        return LookScope(
          look: look,
          // The styles already follow the reader's size and weight.
          child: MediaQuery(
            data: device.copyWith(
              textScaler: TextScaler.noScaling,
              boldText: false,
            ),
            child: Stack(
              children: [
                ExcludeSemantics(
                  excluding: sheet != null,
                  child: _MainScreen(model),
                ),
                if (sheet != null) SheetFrame(model: model, sheet: sheet),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Three equal tabs, and three small buttons that are never far away.
final class _MainScreen extends StatelessWidget {
  const _MainScreen(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final keyboardIsUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showsUtilities = !look.utilitiesInFlow && !keyboardIsUp;
    final utilities = UtilityBar(open: model.show);
    final dock = Dock(selection: model.state.tab, onSelect: model.select);
    return PadGrid(
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final oneBar = LayoutRules.oneBar(widthPt: box.maxWidth.floor());
            return Column(
              children: [
                if (showsUtilities && !oneBar)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.page,
                      vertical: Space.tight,
                    ),
                    child: utilities,
                  ),
                // The page always ends at a line, also below the clock.
                const Hairline(),
                Expanded(child: ClipRect(child: _page())),
                if (!keyboardIsUp) ...[
                  const Hairline(),
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: LayoutRules.dockMarginPt.toDouble(),
                      vertical: Space.tight,
                    ),
                    child: oneBar && showsUtilities
                        ? _BottomRow(dock: dock, utilities: utilities)
                        : Align(
                            alignment: look.isRightHanded
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            heightFactor: 1,
                            child: dock,
                          ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _page() => switch (model.state.tab) {
    AppTab.lifelines => LifelinesTab(model),
    AppTab.resets => ResetsTab(model),
    AppTab.shield => ShieldTab(model),
  };
}

/// Everything in one row, for screens with the width. Dock and buttons get half
/// each, until the dock is as wide as it needs to be.
final class _BottomRow extends StatelessWidget {
  const _BottomRow({required this.dock, required this.utilities});

  final Widget dock;
  final Widget utilities;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final children = [
        Expanded(child: utilities),
        SizedBox(
          width: min(
            (box.maxWidth - Space.base) / 2,
            LayoutRules.dockMaxWidthPt.toDouble(),
          ),
          child: dock,
        ),
      ];
      return Row(
        spacing: Space.base,
        children: Look.of(context).isRightHanded
            ? children
            : children.reversed.toList(),
      );
    },
  );
}
