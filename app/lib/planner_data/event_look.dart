import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../design/design.dart';

// How an event looks wherever the app shows one: its calendar's colour, its line in a day's list
// (the calendar's sidebar, Home's Today).

/// The holidays' colours by their place in the list, until one is picked (internal 1008).
const holidayColors = ['red', 'orange', 'green', 'purple', 'teal', 'yellow', 'cyan', 'blue', 'gray'];
String holidayColorAt(int i) => holidayColors[i % holidayColors.length];
const defaultEventColor = 'blue';

/// A colour's name (the folder looks') or `#RRGGBB` in this brightness's shade; another: blue.
extension ColorNameOn on String {
  Color on(BuildContext context) {
    final named = context.tokens.named;
    return namedFolderColor(this, named) ??
        switch (parseHex(this)) {
          final int rgb => Color(0xFF000000 | rgb),
          null => named.blue,
        };
  }
}

/// The times' column: as wide as the widest time ("10:00 PM"), and "all day".
double timesWidth(BuildContext context) =>
    math.max(44, textWidth(context, context.clock(DateTime(2000, 1, 1, 22)), context.text.xs.medium) + 1);

/// An event on one line of [day]'s: when it starts ("all day", "…" when on an earlier day), a bar
/// of its [color], its name. [inset]: from the list's sides to its words (the pressed line's fill
/// reaches half of it).
class EventLineRow extends StatelessWidget {
  const EventLineRow(
    this.o, {
    super.key,
    required this.day,
    required this.color,
    required this.onPress,
    this.inset,
  });

  final Occurrence o;
  final DateTime day;
  final Color color;
  final VoidCallback onPress;
  final double? inset;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final e = o.event, side = (inset ?? tokens.padding) / 2;
    return FTappable(
      key: Key('event-${e.title}'),
      onPress: onPress,
      builder: (context, variants, child) => RowPress(variants, side: side, child: child!),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side, vertical: tokens.gap * 0.75),
        child: Row(
          spacing: tokens.gap * 1.25,
          children: [
            SizedBox(
              width: timesWidth(context),
              child: Text(
                e.allDay
                    ? 'all day'
                    : sameDay(o.start, day)
                    ? context.clock(o.start)
                    : '…',
                maxLines: 1,
                style: context.text.xs.medium,
              ),
            ),
            Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.all(tokens.capsule(4))),
            ),
            Expanded(
              child: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.sm),
            ),
          ],
        ),
      ),
    );
  }
}
