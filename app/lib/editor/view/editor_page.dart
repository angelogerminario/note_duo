import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'anchored_sliver.dart';
import 'editor_styles.dart';

/// The note's page: the blocks ([sliver]) in a scroll view, the page's width at most and
/// centred, with room below to bring the last lines up from under the keyboard: a third of
/// the page, or [keyboardRoom] while the keyboard is taller.
class EditorPage extends StatelessWidget {
  const EditorPage({
    super.key,
    required this.scrollKey,
    required this.controller,
    required this.anchor,
    required this.sliverKey,
    required this.styles,
    required this.onScroll,
    required this.sliver,
    this.pageWidth = ShellMetrics.pageWidth,
    this.compact = false,
    this.keyboardRoom = 0,
    this.header,
  });

  final GlobalKey scrollKey, sliverKey;
  final ScrollController controller;
  final ScrollAnchor anchor;
  final EditorStyles styles;

  /// The widest the text column gets (Settings › Editor › Page width).
  final double pageWidth;

  /// A card on a canvas: thin margins all round, no room below (CANVAS.md §3).
  final bool compact;

  /// The room the note's end needs under it for its last line to show above the keyboard
  /// (and the keyboard's toolbar); 0 while the keyboard is down.
  final double keyboardRoom;
  final NotificationListenerCallback<ScrollNotification> onScroll;
  final Widget sliver;

  /// What comes before the blocks in the column (a phone's note: its title and line).
  final Widget? header;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final e = styles;
      final safe = MediaQuery.paddingOf(context);
      final side = compact ? 14.0 : math.max(e.sidePadding, (constraints.maxWidth - pageWidth) / 2);
      final inset = compact ? EdgeInsets.zero : safe;
      // A phone's page runs under the status bar: its text starts below it.
      final top = compact ? 8.0 : e.gap * 1.5 + inset.top;
      final header = compact ? null : this.header;
      return NotificationListener<ScrollNotification>(
        onNotification: onScroll,
        child: CustomScrollView(
          key: scrollKey,
          controller: controller,
          slivers: [
            if (header != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side + inset.left, top, side + inset.right, 0),
                sliver: SliverToBoxAdapter(child: header),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                side + inset.left,
                header == null ? top : 0,
                side + inset.right,
                0,
              ),
              sliver: AnchoredSliver(key: sliverKey, anchor: anchor, sliver: sliver),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: compact ? 8 : math.max(constraints.maxHeight / 3 + safe.bottom, keyboardRoom),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Asks what holds [box] to show [caret] (global), as a text field does (`showOnScreen`): a
/// card on a canvas has no scrollable around it, its board moves instead.
void showCaretAround(RenderBox box, Rect caret) {
  final toLocal = Matrix4.tryInvert(box.getTransformTo(null));
  if (toLocal != null) box.showOnScreen(rect: MatrixUtils.transformRect(toLocal, caret));
}

/// Scrolls [scroll] so [caret] (global; null when its block isn't built: [jump] brings the
/// block in) stays [margin] inside [viewport], above the keyboard ([bottomInset]).
void revealCaret(
  RenderBox viewport,
  ScrollController scroll,
  Rect? caret, {
  required double margin,
  required double bottomInset,
  required VoidCallback jump,
}) {
  if (caret == null) return jump();
  final top = viewport.localToGlobal(Offset.zero).dy;
  final bottom = top + viewport.size.height - bottomInset;
  final position = scroll.position;
  if (caret.top < top + margin) {
    scroll.jumpTo((position.pixels - (top + margin - caret.top)).clamp(0, position.maxScrollExtent));
  } else if (caret.bottom > bottom - margin) {
    scroll.jumpTo((position.pixels + caret.bottom - (bottom - margin)).clamp(0, position.maxScrollExtent));
  }
}
