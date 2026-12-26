import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart';

/// An event's words in its block in the hours: whole lines only, as many as fit. Its [name]
/// first, a little smaller when a word of it is wider than the block; then its [time] if a line is
/// left; then its [place] if one more is and the block is [placeWidth] wide. A [short] event (or a
/// block one line tall) has its name, and its time after it when both fit.
class TileWords extends StatelessWidget {
  const TileWords({
    super.key,
    required this.name,
    required this.time,
    this.place,
    required this.style,
    required this.nameStyle,
    this.short = false,
  });

  final String name, time;
  final String? place;

  /// The time's and the place's look (its size and line height the block's), and what the name adds.
  final TextStyle style, nameStyle;
  final bool short;

  /// A place in a column narrower than this is a word and an "…".
  static const placeWidth = 96.0;

  /// The smallest a name gets for its longest word, or to fit a block less than a line tall.
  static const smallest = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scaler = MediaQuery.textScalerOf(context);
      final named = style.merge(nameStyle), size = named.fontSize!;
      final line = scaler.scale(size) * named.height!;
      final lines = (box.maxHeight / line + 0.02).floor();
      if (short || lines < 2) {
        // One line, its letters whole in a quarter of an hour's block too.
        final fit = math.min(size, size * box.maxHeight / (scaler.scale(size) * 1.12));
        final one = named.copyWith(fontSize: math.max(smallest, fit), height: math.min(named.height!, 1.12));
        final both =
            textWidth(context, name, one) +
                textWidth(context, ' · $time', style.copyWith(fontSize: one.fontSize)) <=
            box.maxWidth;
        return Text.rich(
          TextSpan(
            text: name,
            children: [
              if (both)
                TextSpan(
                  text: ' · $time',
                  style: TextStyle(fontWeight: style.fontWeight ?? FontWeight.normal, color: style.color),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: one,
        );
      }
      final widest = name
          .split(RegExp(r'\s+'))
          .fold(0.0, (most, word) => math.max(most, textWidth(context, word, named)));
      final small = widest <= box.maxWidth ? size : (size * box.maxWidth / widest * 0.98);
      // Still too long at its smallest: one line of it, ended by "…", never cut in the middle.
      final cut = small < smallest;
      final shown = math.max(smallest, small);
      final big = named.copyWith(fontSize: shown, height: line / scaler.scale(shown));
      final painter = TextPainter(
        text: TextSpan(text: name, style: big),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: cut ? 1 : lines,
        ellipsis: '…',
      )..layout(maxWidth: box.maxWidth);
      final taken = painter.computeLineMetrics().length;
      painter.dispose();
      final timed = lines > taken && textWidth(context, time, style) <= box.maxWidth;
      final placed = timed && lines > taken + 1 && box.maxWidth >= placeWidth;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name, style: big, maxLines: cut ? 1 : lines, overflow: TextOverflow.ellipsis),
          if (timed) Text(time, style: style, maxLines: 1, softWrap: false),
          if (placed)
            if (place case final place?)
              Text(place, style: style, maxLines: lines - taken - 1, overflow: TextOverflow.ellipsis),
        ],
      );
    },
  );
}
