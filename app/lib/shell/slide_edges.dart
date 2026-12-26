import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';

import 'side_column_controller.dart';

/// The side columns beside the page, for what follows their slide: the sidebar's button and the rows
/// that make room for it ([AtEdge]).
class SlideEdges extends InheritedWidget {
  const SlideEdges({super.key, required this.left, required this.right, required super.child});

  final SideColumnController left, right;

  static SlideEdges? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SlideEdges>();

  /// Whether the sidebar stands beside the page: its button is then in its own top row, else first at
  /// the page's edge. Changes before a slide shuts it and after one opens it. Never without side
  /// columns (a compact window).
  static ValueListenable<bool> sidebarBesideOf(BuildContext context) =>
      maybeOf(context)?.left.settled ?? const AlwaysStoppedAnimation(false);

  @override
  bool updateShouldNotify(SlideEdges old) => old.left != left || old.right != right;
}

/// [child], at the start of a row of the page. While the sidebar comes or goes, it slides over the row's
/// own button for it, [button] wide: nothing jumps when that button goes.
class AtEdge extends StatelessWidget {
  const AtEdge({super.key, required this.button, required this.child});

  final double button;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final column = SlideEdges.maybeOf(context)?.left;
    if (column == null) return child;
    return ListenableBuilder(
      listenable: column,
      child: child,
      builder: (context, child) {
        final by = math.min(button, column.beside);
        return ClipRect(
          clipBehavior: by > 0 ? Clip.hardEdge : Clip.none,
          child: Transform.translate(offset: Offset(-by, 0), child: child),
        );
      },
    );
  }
}
