import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

enum _Slot { row, column }

/// Shows [row] if it fits on one line, and [column] if it does not.
///
/// The twin of SwiftUI's `ViewThatFits`.
final class FirstThatFits
    extends SlottedMultiChildRenderObjectWidget<Object, RenderBox> {
  /// Creates a pair of layouts.
  const FirstThatFits({required this.row, required this.column, super.key});

  /// Preferred layout.
  final Widget row;

  /// Layout for less room.
  final Widget column;

  @override
  Iterable<Object> get slots => _Slot.values;

  @override
  Widget? childForSlot(Object slot) => slot == _Slot.row ? row : column;

  @override
  SlottedContainerRenderObjectMixin<Object, RenderBox> createRenderObject(
    BuildContext context,
  ) => RenderFirstThatFits();
}

/// Draws one of two children.
final class RenderFirstThatFits extends RenderBox
    with SlottedContainerRenderObjectMixin<Object, RenderBox> {
  RenderBox? _shown;

  /// The child on the page.
  RenderBox? get shown => _shown;

  RenderBox _pick(double maxWidth) {
    final row = childForSlot(_Slot.row)!;
    return row.getMaxIntrinsicWidth(double.infinity) <= maxWidth
        ? row
        : childForSlot(_Slot.column)!;
  }

  @override
  Iterable<RenderBox> get children => [
    ?childForSlot(_Slot.row),
    ?childForSlot(_Slot.column),
  ];

  @override
  double computeMinIntrinsicWidth(double height) =>
      childForSlot(_Slot.column)!.getMinIntrinsicWidth(height);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      childForSlot(_Slot.row)!.getMaxIntrinsicWidth(height);

  @override
  double computeMinIntrinsicHeight(double width) =>
      _pick(width).getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _pick(width).getMaxIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _pick(constraints.maxWidth).getDryLayout(constraints);

  @override
  void performLayout() {
    final shown = _pick(constraints.maxWidth);
    _shown = shown;
    // Flutter's own test tools ask every child for its size, so the other one
    // gets one too.
    for (final child in children) {
      child.layout(constraints, parentUsesSize: child == shown);
    }
    size = shown.size;
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      context.paintChild(_shown!, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _shown!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      visitor(_shown!);
}
