import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lifelines_tab.dart';
import 'look.dart';
import 'resets_tab.dart';
import 'sheets.dart';
import 'shield_tab.dart';
import 'surfaces.dart';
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
        final sheet = model.sheet;
        return LookScope(
          look: Look.from(model.state.comfort, device),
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

/// A page on its painted wall, and the handle.
final class _MainScreen extends StatelessWidget {
  const _MainScreen(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final window = MediaQuery.sizeOf(context);
    final insets = MediaQuery.paddingOf(context);
    final keyboardIsUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final isRail = LayoutRules.usesRail(
      widthPt: window.width.floor(),
      heightPt: window.height.floor(),
    );
    final page = ClipRect(
      child: switch (model.state.tab) {
        AppTab.lifelines => LifelinesTab(model),
        AppTab.resets => ResetsTab(model),
        AppTab.shield => ShieldTab(model),
      },
    );
    final handle = Handle(model: model, isRail: isRail);
    // The page goes on behind the round corners of the handle.
    final covered = keyboardIsUp
        ? 0.0
        : Handle.heightAbove(insets.bottom) - Radii.dock;
    return Wall(
      zone: zoneOf(model.state.tab, look.colors),
      child: isRail
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: look.towardThumb([
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: insets.top,
                      left: look.isRightHanded ? insets.left : 0,
                      right: look.isRightHanded ? 0 : insets.right,
                    ),
                    child: page,
                  ),
                ),
                if (!keyboardIsUp) handle,
              ]),
            )
          : Stack(
              children: [
                Positioned.fill(top: insets.top, bottom: covered, child: page),
                if (!keyboardIsUp)
                  Positioned(left: 0, right: 0, bottom: 0, child: handle),
              ],
            ),
    );
  }
}
