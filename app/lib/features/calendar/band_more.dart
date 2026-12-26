import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show editTodo;
import 'cal_state.dart';
import 'common.dart';
import 'event_detail.dart';
import 'event_editor.dart';
import 'time_event.dart';
import 'time_grid.dart';
import 'time_tiles.dart';

/// "+N more" under a day's first [TimeGrid.bandRows] rows of all-day events and tasks in the
/// band over the hours (kalender keeps the rest out): forui's popover with all of the day's. A
/// task there opens its editor; an event its details, in the same popover (back to the list
/// from them).
class BandMore extends StatefulWidget {
  const BandMore({
    super.key,
    required this.day,
    required this.events,
    required this.hidden,
    required this.height,
  });

  /// [date] is kalender's (UTC midnight of the day).
  factory BandMore.of(DateTime date, List<KalenderEvent> events, int hidden, double height) => BandMore(
    key: Key('band-more-${date.month}-${date.day}'),
    day: DateTime(date.year, date.month, date.day),
    events: [for (final e in events) e as TimeEvent],
    hidden: hidden,
    height: height,
  );

  final DateTime day;
  final List<TimeEvent> events;
  final int hidden;

  /// A row of the band.
  final double height;

  @override
  State<BandMore> createState() => _BandMoreState();
}

class _BandMoreState extends State<BandMore> {
  /// The event whose details the popover shows instead of the list.
  Occurrence? _open;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    final words = isPhone(context) ? '+${widget.hidden}' : '+${widget.hidden} more';
    return FPopover(
      control: .managed(
        onChange: (shown) {
          if (!shown && _open != null) setState(() => _open = null);
        },
      ),
      popoverAnchor: Alignment.topLeft,
      childAnchor: Alignment.bottomLeft,
      constraints: const FPortalConstraints(minWidth: 300, maxWidth: 300),
      popoverBuilder: (_, controller) => CalScope(
        state: CalScope.read(context),
        // Its own place: the events' details here aren't the band's.
        child: DetailPlace(name: 'band-more', child: _content(controller)),
      ),
      builder: (context, controller, _) => FTappable(
        semanticsLabel: '${widget.hidden} more on ${longDay(widget.day)}',
        onPress: controller.toggle,
        builder: (context, variants, _) => Container(
          height: widget.height,
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.symmetric(horizontal: 5),
          alignment: Alignment.centerLeft,
          decoration: BoxDecoration(
            color: variants.contains(FTappableVariant.pressed) || variants.contains(FTappableVariant.hovered)
                ? colors.secondary
                : null,
            borderRadius: BorderRadius.all(context.tokens.cornerAt(4)),
          ),
          child: Text(
            words,
            maxLines: 1,
            overflow: TextOverflow.clip,
            softWrap: false,
            style: context.text.mutedXs.medium.copyWith(fontSize: 11, height: 1.2),
          ),
        ),
      ),
    );
  }

  Widget _content(FPopoverController controller) => Builder(
    builder: (context) {
      final tokens = context.tokens;
      if (_open case final o?) {
        return SingleChildScrollView(
          padding: EdgeInsets.all(tokens.padding),
          child: EventDetail(
            o,
            onClose: () => setState(() => _open = null),
            onEdit: () {
              controller.hide();
              openEventEditor(this.context, o: o);
            },
          ),
        );
      }
      return ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 380),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(tokens.gap),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(tokens.gap * 0.5, 2, tokens.gap * 0.5, tokens.gap),
                child: Text(longDay(widget.day), style: context.text.sm.semiBold),
              ),
              for (final e in widget.events)
                FTappable(
                  key: Key('band-item-${e.task?.title ?? e.occurrence!.event.title}'),
                  onPress: () => _pick(controller, e),
                  builder: (context, variants, child) => AnimatedOpacity(
                    duration: context.motion(Motion.light),
                    opacity: variants.contains(FTappableVariant.pressed) ? 0.7 : 1,
                    child: child,
                  ),
                  child: SizedBox(height: widget.height + 4, child: TimeTile(e)),
                ),
            ],
          ),
        ),
      );
    },
  );

  void _pick(FPopoverController controller, TimeEvent e) {
    if (e.task case final task?) {
      controller.hide();
      editTodo(context, task.todo);
    } else {
      setState(() => _open = e.occurrence);
    }
  }
}

/// kalender's band layout (longest first), its tiles kept to the events it places. Its
/// free-scrolling band moves its window a frame before it hears that window's events: an
/// event just left behind had a tile and no place ("Each child must be laid out exactly once";
/// Week's glide past a busy day).
class BandLayout extends MultiDayLayoutStrategy {
  const BandLayout();

  @override
  MultiDayLayoutFrame generateFrame({
    required FloatingDateTimeRange visibleRange,
    required List<KalenderEvent> events,
    required TextDirection textDirection,
    required Location? location,
    required MultiDayLayoutFrameCache? cache,
  }) {
    final frame = defaultMultiDayFrameGenerator(
      visibleRange: visibleRange,
      events: events,
      textDirection: textDirection,
      location: location,
      cache: cache,
    );
    final placed = {for (final info in frame.layoutInfo) info.id};
    if (frame.events.every((e) => placed.contains(e.id))) return frame;
    return MultiDayLayoutFrame(
      range: frame.range,
      layoutInfo: frame.layoutInfo,
      events: [
        for (final e in frame.events)
          if (placed.contains(e.id)) e,
      ],
      totalNumberOfRows: frame.totalNumberOfRows,
      textDirection: frame.textDirection,
    );
  }

  @override
  bool operator ==(Object other) => other is BandLayout;

  @override
  int get hashCode => (BandLayout).hashCode;
}
