import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart' show KalenderDateTimeRange;

import '../../design/design.dart';
import 'cal_model.dart';
import 'cal_state.dart';
import 'common.dart';
import 'event_detail.dart';
import 'tile_words.dart';
import 'time_event.dart';

/// An event's block in the hours: a tint of its colour with a bar of it, its name, start and
/// place in the lines there is room for ([TileWords]); an all-day one filled; a task an outlined box
/// (with room a grey one) with its check (struck through once done, red when late). With room its
/// details open beside it ([DetailAnchor]).
class TimeTile extends StatelessWidget {
  const TimeTile(this.event, {super.key, this.range, this.dragging = false});

  final TimeEvent event;
  final KalenderDateTimeRange? range;
  final bool dragging;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.book(context), colors = context.theme.colors, named = context.tokens.named;
    final style = context.text.xs.copyWith(fontSize: 11, height: 1.2);
    if (event.task case final t?) {
      final late = t.isLate(state.today), plain = !isPhone(context);
      return Container(
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          // With room a plain grey, no frame of its own.
          border: plain ? null : Border.all(color: late ? named.red : colors.border),
          borderRadius: BorderRadius.all(context.tokens.cornerAt(4)),
          color: plain ? colors.secondary : colors.background,
        ),
        child: Row(
          spacing: 4,
          children: [
            Icon(
              t.isDone ? FLucideIcons.squareCheck : FLucideIcons.square,
              size: 11,
              color: late ? named.red : colors.mutedForeground,
            ),
            Expanded(
              child: Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style.copyWith(
                  color: t.isDone ? colors.mutedForeground : (late && plain ? named.red : colors.foreground),
                  decoration: t.isDone ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final o = event.occurrence!, e = o.event;
    final color = state.colorOfEvent(e).on(context);
    final Widget tile;
    if (e.allDay) {
      tile = Container(
        margin: const EdgeInsets.all(1),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        alignment: isPhone(context) ? null : AlignmentDirectional.centerStart,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.all(context.tokens.cornerAt(4))),
        child: Text(
          e.title,
          style: style.copyWith(color: context.tokens.onFill(color), fontWeight: FontWeight.w600),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    } else {
      final short = o.end.difference(o.start) < const Duration(minutes: 45);
      tile = Container(
        margin: const EdgeInsets.fromLTRB(1, 1, 2, 1),
        decoration: BoxDecoration(
          color: tint(context, color, dragging ? 0.32 : 0.2),
          borderRadius: BorderRadius.all(context.tokens.cornerAt(5)),
          border: Border(left: BorderSide(color: color, width: 3)),
          boxShadow: dragging ? context.tokens.windowShadow : null,
        ),
        padding: EdgeInsets.fromLTRB(4, short ? 0 : 2, 3, 0),
        child: TileWords(
          name: e.title,
          time: context.clock(o.start),
          place: e.location,
          style: style.copyWith(color: colors.mutedForeground),
          nameStyle: TextStyle(fontWeight: FontWeight.w600, color: ink(context, color)),
          short: short,
        ),
      );
    }
    if (dragging) return tile;
    return DetailAnchor(o: o, child: tile);
  }
}
