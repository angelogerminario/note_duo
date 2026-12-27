import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Keeps one block at the same place on screen across the frames where focus moves (blocks
/// change height when they switch between rendered text and the raw field), or where the page
/// around the note changes ([keep]). The correction is applied during layout, so nothing jumps
/// for a frame. Places are the page's: from the top of the scroll view.
class ScrollAnchor {
  RenderBox? Function()? _target;
  double? _dy;
  int _corrections = 0;

  /// How far down the note the blocks began at the pin, while the page above them may change
  /// ([pin]'s `above`): kept for the first layout after it.
  double? _above;

  bool get isActive => _target != null;

  /// Pins [box] (a block's render box, laid out) at its current place for the next frames, or
  /// [shift] below it (the page's top inset grown by as much). With [above], what comes before
  /// the blocks is changing (a phone's title coming or going): the first layout after moves the
  /// note by its change in height first, so the block is still among those laid out.
  void pin(
    RenderBox box,
    RenderSliver sliver,
    RenderBox? Function() target, {
    double shift = 0,
    bool above = false,
  }) {
    if (!box.attached || !box.hasSize) return;
    _dy = _top(box, sliver) + shift;
    _target = target;
    _corrections = 0;
    _above = above ? sliver.constraints.precedingScrollExtent : null;
    // Two frames: the field lays out once, then once more after the caret settles.
    SchedulerBinding.instance.addPostFrameCallback((_) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _target = null);
    });
  }

  /// Keeps the first of [boxes] (the blocks laid out) whose top is [below] the page's top or
  /// lower where it is, [shift] lower (internal 334: the block first in view stays as the page
  /// around the note changes; [below] is the top inset the text starts under, [shift] how much
  /// it grows). Measured in the blocks' [sliver], laid out last frame: the page above it may
  /// have just moved, not laid out yet. The box itself is the target: its block's element moves
  /// with the list (inactive for a moment), and a box left behind is detached.
  void keep(Iterable<RenderBox> boxes, RenderSliver sliver, {required double below, required double shift}) {
    if (!sliver.attached || sliver.geometry == null) return;
    (RenderBox, double)? first;
    for (final box in boxes) {
      if (!box.attached || !box.hasSize) continue;
      final top = _top(box, sliver);
      if (top >= below - 0.5 && (first == null || top < first.$2)) first = (box, top);
    }
    if (first == null) return;
    final box = first.$1;
    pin(box, sliver, () => box, shift: shift, above: true);
  }

  /// The change in height of what comes before the blocks since the pin, once.
  double? _aboveChange(SliverConstraints constraints) {
    final above = _above;
    _above = null;
    return above == null ? null : constraints.precedingScrollExtent - above;
  }

  double? _correction(RenderSliver sliver) {
    final box = _target?.call();
    if (box == null || !box.attached || !box.hasSize || _corrections > 3) return null;
    final delta = _top(box, sliver) - _dy!;
    if (delta.abs() < 0.5) return null;
    _corrections++;
    return delta;
  }

  /// [box]'s top on the page: in [sliver], plus where the sliver starts (0 once the note is
  /// scrolled into it).
  static double _top(RenderBox box, RenderSliver sliver) =>
      box.localToGlobal(Offset.zero, ancestor: sliver).dy + startOf(sliver.constraints);

  /// How far down the page [c]'s sliver starts.
  static double startOf(SliverConstraints c) => c.viewportMainAxisExtent - c.remainingPaintExtent;
}

class AnchoredSliver extends SingleChildRenderObjectWidget {
  const AnchoredSliver({super.key, required this.anchor, required Widget sliver}) : super(child: sliver);
  final ScrollAnchor anchor;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderAnchoredSliver(anchor);

  @override
  void updateRenderObject(BuildContext context, RenderAnchoredSliver renderObject) {
    renderObject.anchor = anchor;
  }
}

class RenderAnchoredSliver extends RenderProxySliver {
  RenderAnchoredSliver(this.anchor);
  ScrollAnchor anchor;

  @override
  void performLayout() {
    // What came before the blocks changed height: the note moves by as much first.
    if (anchor.isActive && _correct(anchor._aboveChange(constraints))) return;
    child!.layout(constraints, parentUsesSize: true);
    final geometry = child!.geometry!;
    if (geometry.scrollOffsetCorrection == null && anchor.isActive && _correct(anchor._correction(this))) {
      return;
    }
    this.geometry = geometry;
  }

  /// Scrolls by [by], never above the top of the note (that would bounce back): whether it did.
  bool _correct(double? by) {
    if (by == null) return false;
    final c = constraints;
    final scrolled = c.scrollOffset + c.precedingScrollExtent - ScrollAnchor.startOf(c);
    final correction = math.max(by, -scrolled);
    if (correction.abs() < 0.5) return false;
    geometry = SliverGeometry(scrollOffsetCorrection: correction);
    return true;
  }
}
