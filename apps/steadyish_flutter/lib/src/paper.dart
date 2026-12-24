import 'package:flutter/widgets.dart';
import 'package:steadyish_core/steadyish_core.dart';

import '../generated/design_tokens.g.dart';
import 'first_that_fits.dart';
import 'glyphs.dart';
import 'look.dart';

/// The faint squares of a computation pad, behind everything.
final class PadGrid extends StatelessWidget {
  /// Creates a pad.
  const PadGrid({required this.child, super.key});

  /// What lies on the pad.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    return CustomPaint(
      painter: _GridPen(colors.canvas, colors.gridLine),
      child: child,
    );
  }
}

final class _GridPen extends CustomPainter {
  const _GridPen(this.canvasColor, this.lineColor);

  final Color canvasColor;
  final Color lineColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = canvasColor);
    final line = Paint()..color = lineColor;
    for (var x = 0.0; x <= size.width; x += Sizes.gridStep) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), line);
    }
    for (var y = 0.0; y <= size.height; y += Sizes.gridStep) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), line);
    }
  }

  @override
  bool shouldRepaint(_GridPen oldDelegate) =>
      oldDelegate.canvasColor != canvasColor ||
      oldDelegate.lineColor != lineColor;
}

/// A line between two things.
final class Hairline extends StatelessWidget {
  /// Creates a line.
  const Hairline({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    width: double.infinity,
    child: ColoredBox(color: Look.of(context).colors.hairline),
  );
}

/// A sheet from the pad: square where it was torn off, rounded at the bottom.
final class PadCard extends StatelessWidget {
  /// Creates a card. [children] run from edge to edge.
  const PadCard({required this.children, super.key});

  /// Parts from top to bottom.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Look.of(context).colors;
    const shape = BorderRadius.vertical(
      top: Radius.circular(Radii.sheetTop),
      bottom: Radius.circular(Radii.sheetBottom),
    );
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.card,
        border: Border.all(color: colors.hairline),
        borderRadius: shape,
      ),
      child: ClipRRect(
        borderRadius: shape,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      ),
    );
  }
}

/// The padded part of a card.
final class CardBody extends StatelessWidget {
  /// Creates a padded column.
  const CardBody({required this.children, this.gap = Space.snug, super.key});

  /// Parts from top to bottom.
  final List<Widget> children;

  /// Room between them.
  final double gap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.all(Look.of(context).cardPadding),
    child: SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap,
        children: children,
      ),
    ),
  );
}

/// The two cells along the top of a card, like the title block of a drawing.
final class TitleBlock extends StatelessWidget {
  /// Creates a title block.
  const TitleBlock({required this.leading, required this.trailing, super.key});

  /// Left or upper cell.
  final Widget leading;

  /// Right or lower cell.
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final line = Look.of(context).colors.hairline;
    Widget cell(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.base,
        vertical: Space.snug,
      ),
      child: child,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: FirstThatFits(
        row: Row(
          children: [
            cell(leading),
            const Spacer(),
            DecoratedBox(
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: line)),
              ),
              child: cell(trailing),
            ),
          ],
        ),
        column: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [cell(leading), const Hairline(), cell(trailing)],
        ),
      ),
    );
  }
}

/// What the last check saw. Color never says it alone.
final class StatusLabel extends StatelessWidget {
  /// Creates a label.
  const StatusLabel(this.status, {super.key});

  /// Status to show.
  final LiveStatus status;

  @override
  Widget build(BuildContext context) {
    final look = Look.of(context);
    final color = look.status(status);
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: Space.tight,
      children: [
        GlyphIcon(
          switch (status) {
            LiveStatus.open => Glyph.check,
            LiveStatus.waitlistOrSeasonal => Glyph.clock,
            LiveStatus.paused => Glyph.pause,
            LiveStatus.verifyOnSite => Glyph.search,
          },
          size: TextKind.status.size(look.scaleMilli) * 1.15,
          color: color,
        ),
        Flexible(
          child: Words(status.label, kind: TextKind.status, color: color),
        ),
      ],
    );
  }
}

/// A remark with a colored rule beside it, for the catch and for the skeptic.
final class MarginNote extends StatelessWidget {
  /// Creates a remark.
  const MarginNote({
    required this.label,
    required this.text,
    required this.color,
    super.key,
  });

  /// Who is talking.
  final String label;

  /// What they say.
  final String text;

  /// Color of the rule and the label.
  final Color color;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Container(
      padding: const EdgeInsets.only(left: Space.base),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Space.hair,
        children: [
          Words(label, kind: TextKind.strong, color: color),
          Words(text),
        ],
      ),
    ),
  );
}

/// A label over its answer.
final class LabeledText extends StatelessWidget {
  /// Creates a pair.
  const LabeledText({required this.label, required this.text, super.key});

  /// Question or topic.
  final String label;

  /// Answer.
  final String text;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.hair,
      children: [
        Words(
          label,
          kind: TextKind.strong,
          color: Look.of(context).colors.textSecondary,
        ),
        Words(text),
      ],
    ),
  );
}

/// A title and what belongs to it.
final class Section extends StatelessWidget {
  /// Creates a section.
  const Section({
    required this.title,
    required this.children,
    this.gap = Space.base,
    super.key,
  });

  /// Its title.
  final String title;

  /// Parts from top to bottom.
  final List<Widget> children;

  /// Room between them.
  final double gap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: gap,
    children: [
      Words(title, kind: TextKind.sectionTitle, isHeading: true),
      ...children,
    ],
  );
}

/// One scrolling page, no wider than is comfortable to read.
final class ReadingPage extends StatelessWidget {
  /// Creates a page. [name] keeps its place when it is shown again.
  const ReadingPage({
    required this.name,
    required this.children,
    this.isLocked = false,
    super.key,
  });

  /// Unique name.
  final String name;

  /// Parts from top to bottom.
  final List<Widget> children;

  /// Whether scrolling is off.
  final bool isLocked;

  @override
  Widget build(BuildContext context) {
    final margin = Look.of(context).margin;
    return SingleChildScrollView(
      key: PageStorageKey(name),
      physics: isLocked ? const NeverScrollableScrollPhysics() : null,
      padding: EdgeInsets.fromLTRB(margin, Space.page, margin, Space.section),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: LayoutRules.readingWidthPt.toDouble(),
          ),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: Space.loose,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Title and one sentence at the top of a page.
final class PageTitle extends StatelessWidget {
  /// Creates a title.
  const PageTitle({required this.title, required this.lead, super.key});

  /// Name of the page.
  final String title;

  /// What it is for.
  final String lead;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: Space.tight,
    children: [
      Words(title, kind: TextKind.screenTitle, isHeading: true),
      Words(lead, color: Look.of(context).colors.textSecondary),
    ],
  );
}
