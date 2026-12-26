import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../model/list_places.dart';
import 'editor_styles.dart';

/// Where a block's text starts, in points: `outer` before its quote bars, `inside` after them,
/// then its `gutter` (a list item's or a footnote's own; 0 for a line without one).
typedef BlockIndent = ({double outer, double inside, double gutter});

/// The points of the lists' gutters in the note's look: each number of digits measured once.
class ListGutters {
  ListGutters(this.styles, this.scaler);

  final EditorStyles styles;
  final TextScaler scaler;
  final _widths = <int, double>{};

  /// A gutter with room for numbers of [digits] digits (0: a bullet, a box).
  double width(int digits) => _widths[digits] ??= digits == 0
      ? styles.gutterWidth
      : (_numberWidth(digits) + styles.numberGap * 1.5).clamp(styles.gutterWidth, double.infinity);

  double _numberWidth(int digits) {
    final painter = TextPainter(
      text: TextSpan(text: '${'0' * digits}.', style: styles.listNumber),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width.ceilToDouble();
  }

  /// Where [block] at [place] starts.
  BlockIndent of(SourceBlock block, ListPlace place) {
    double sum(List<int> gutters) => gutters.fold(0, (at, digits) => at + width(digits));
    return (
      outer: sum(place.outer),
      inside: sum(place.inside) + place.extra * styles.indentColumn,
      gutter: switch (block.kind) {
        BlockKind.bullet || BlockKind.ordered || BlockKind.task || BlockKind.footnote => width(place.digits),
        _ => 0,
      },
    );
  }
}
