import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import 'chrome.dart';
import 'frame.dart';
import 'generated/design_tokens.g.dart';
import 'lettering.dart';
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
            child: FocusScope(
              autofocus: true,
              child: Stack(
                children: [
                  ExcludeFocus(
                    excluding: sheet != null,
                    child: ExcludeSemantics(
                      excluding: sheet != null,
                      child: _MainScreen(model),
                    ),
                  ),
                  if (sheet != null) SheetFrame(model: model, sheet: sheet),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A page on its painted wall. Two things float over it: the dock, and the row
/// at the top with 988, Comfort and About.
final class _MainScreen extends StatelessWidget {
  const _MainScreen(this.model);

  final TwinModel model;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final window = MediaQuery.sizeOf(context);
    final insets = MediaQuery.paddingOf(context);
    final (thumb, other) = look.isRightHanded
        ? (insets.right, insets.left)
        : (insets.left, insets.right);
    final margin = LayoutRules.marginPt(
      widthPt: window.width.floor(),
      scaleMilli: look.scaleMilli,
    ).toDouble();
    final isRail = LayoutRules.usesRail(
      widthPt: window.width.floor(),
      heightPt: window.height.floor(),
    );
    final isStage = model.stageReset != null;
    final keyboardIsUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showsDock = !isStage && !keyboardIsUp;
    // Both the dock at the side and the keys above it end here.
    final edge = math.max(margin, thumb);
    // The page keeps its width while somebody types, so its lines stay as they
    // are.
    final besidePage = isRail && !isStage ? edge + LayoutRules.railPt : thumb;
    final below = LayoutRules.dockBottomPt(
      insetPt: insets.bottom,
      marginPt: margin,
    );

    final pageWidth = window.width - other - besidePage;
    final pageMargin = LayoutRules.marginPt(
      widthPt: pageWidth.floor(),
      scaleMilli: look.scaleMilli,
    ).toDouble();
    final start =
        other +
        math.max(pageMargin, (pageWidth - LayoutRules.contentMaxPt) / 2);
    final stampRoom =
        window.width - start - edge - LayoutRules.clusterPt - Space.tight;
    final stampIsOnTop = LayoutRules.stampIsOnTop(
      roomPt: stampRoom,
      scaleMilli: look.scaleMilli,
    );
    EdgeInsets sides(double other, double thumb) => look.isRightHanded
        ? EdgeInsets.only(left: other, right: thumb)
        : EdgeInsets.only(left: thumb, right: other);

    final zone = zoneOf(model.state.tab, look.colors);
    final dock = Dock(model: model, isRail: isRail);
    return Wall(
      zone: zone,
      child: Column(
        children: [
          Padding(
            padding: sides(
              start,
              edge,
            ).copyWith(top: insets.top + Space.hair, bottom: Space.hair),
            child: Ground(
              zone: zone,
              role: SurfaceRole.field,
              room: stampRoom,
              child: TopRow(
                lead: isStage
                    ? BackKey(
                        title: UiText.allResets.text,
                        onTap: model.closeReset,
                      )
                    : stampIsOnTop
                    ? Words(model.stamp, style: TypeStyles.stamp, ink: Ink.soft)
                    : null,
                keys: PageKeys.of(model),
              ),
            ),
          ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  // A page ends where the dock over it is widest, so nothing
                  // looks out below.
                  bottom: isRail || !showsDock
                      ? 0
                      : below + LayoutRules.dockPt / 2,
                  child: Padding(
                    padding: sides(other, besidePage),
                    child: ClipRect(
                      child: SmallPrint(
                        words: stampIsOnTop ? null : model.stamp,
                        child: switch (model.state.tab) {
                          AppTab.lifelines => LifelinesTab(model),
                          AppTab.resets => ResetsTab(model),
                          AppTab.shield => ShieldTab(model),
                        },
                      ),
                    ),
                  ),
                ),
                if (showsDock)
                  Positioned.fill(
                    child: Padding(
                      padding: sides(margin, edge).copyWith(bottom: below),
                      child: Align(
                        alignment: isRail
                            ? look.thumbEdge
                            : Alignment.bottomCenter,
                        child: dock,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
