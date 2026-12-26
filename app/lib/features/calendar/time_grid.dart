// The hours come from the kalender package (internal 723), on Material (`KalenderMaterial`).
import 'package:flutter/widgets.dart';
import 'package:kalender/kalender.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show editTodo;
import 'band_more.dart';
import 'cal_state.dart';
import 'common.dart';
import 'event_detail.dart';
import 'event_editor.dart';
import 'kalender_material.dart';
import 'time_event.dart';
import 'time_tiles.dart';
import 'week_look.dart';
import 'week_scroll.dart';

/// Day, 3 Days and Week: the days' hours side by side, events as blocks at their times, all-day
/// ones and the days' tasks in the band on top. A drag moves an event (one time of a repeating
/// one: that time only), its edge changes its end; a drag on a free hour (a long press on a
/// phone) makes one there. Holidays and subscribed calendars can't be moved. A swipe goes on.
///
/// A day picked elsewhere a page away turns the page; further, new pages begin there, at the hour
/// shown and the zoom (kalender flew past every page between, and its free-scrolling band broke on
/// the way).
///
/// Week's days scroll freely, a swipe gliding across them ([WeekScroller]), and picks no day: a day
/// picked out of them brings its week in. With more than one column, today's is shaded.
///
/// The band keeps [bandRows] rows; a day with more shows "+N more" under them ([BandMore]): a
/// day of six to-dos took a sixth of the window, the other days' room empty.
///
/// Without [dates] the days' names are left to the strip above (`FoldCalendar`): the hours'
/// column is [gutter] wide, so a week's days stand under the strip's, and the band is one "all day"
/// row with the days' lines through it ([AllDayRow]).
class TimeGrid extends StatefulWidget {
  const TimeGrid({super.key, required this.days, this.dates = true});

  /// The hours' column.
  static const gutter = 52.0;

  /// The band's rows of all-day events and tasks, "+N more" under them.
  static const bandRows = 2;

  /// 3 or 7.
  final int days;
  final bool dates;

  @override
  State<TimeGrid> createState() => _TimeGridState();
}

class _TimeGridState extends State<TimeGrid> {
  /// The shown pages' controller and events; each [_Owns] disposes its own once its pages are gone.
  late KalenderController _kalender;
  late DefaultEventsController _events;

  /// The shown pages' number (their key).
  int _made = 0;
  late DateTime _seenDay;

  /// Week's: its columns scroll on their own ([WeekScroller]).
  WeekScroller? _scroller;
  bool get _linked => widget.days == 7;

  /// What [_events] were made from: rebuilt when one changes or the day leaves [_window].
  Object? _madeFrom;
  (DateTime, DateTime)? _window;

  @override
  void initState() {
    super.initState();
    final state = CalScope.read(context);
    _seenDay = state.day;
    if (_linked) {
      _scroller = WeekScroller(
        state.week,
        far: _far,
        glide: () => context.glide,
        fling: (speed) => AppScrollBehavior.glide(context, speed),
      );
    }
    _begin(_seenDay);
  }

  /// New pages at [day] (Week's: at its Monday), from [from] if there are some.
  void _begin(DateTime day, {KalenderController? from}) {
    final first = _linked ? mondayOf(day) : day;
    _kalender = _controller(first, from: from);
    _scroller?.attach(_kalender, first);
    _events = DefaultEventsController();
    _madeFrom = _window = null;
    _made++;
  }

  @override
  void didUpdateWidget(TimeGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.days != widget.days) _begin(_seenDay);
  }

  @override
  void dispose() {
    _scroller?.detach();
    super.dispose();
  }

  /// Week's columns to [monday]'s week, too far to glide to: new pages begin there.
  void _far(DateTime monday) {
    if (!mounted) return;
    setState(() {
      _begin(monday, from: _kalender);
      _sync(CalScope.read(context));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = CalScope.of(context);
    if (_seenDay != state.day) _follow(state.day);
    _sync(state);
  }

  /// The pages to [day]: turned when it is a page away, begun anew there when further.
  void _follow(DateTime day) {
    _seenDay = day;
    if (_scroller case final s?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) s.reveal(day);
      });
      return;
    }
    final range = _kalender.visibleDateTimeRange.value;
    final start = dayOnly(range.start.toLocal());
    if (!day.isBefore(start) && day.isBefore(range.end.toLocal())) return;
    final pages = widget.days == 7
        ? daysBetween(mondayOf(start), mondayOf(day)) ~/ 7
        : daysBetween(start, day);
    if (pages.abs() <= 1) {
      final k = _kalender;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(k, _kalender)) return;
        final over = context.glide;
        over == Duration.zero ? k.jumpToDate(day) : k.animateToDate(day, duration: over, curve: Motion.ease);
      });
    } else {
      _begin(day, from: _kalender);
    }
  }

  /// The events' times and the open tasks from six weeks before the day to ten after (Week's:
  /// around the days it shows, which leave the picked one as they scroll).
  void _sync(CalState state) {
    final from = (state.events, state.tasks, state.hidden);
    final around = _linked ? (state.week.firstDay.value ?? state.day) : state.day;
    final w = _window;
    final inside = w != null && !around.isBefore(addDays(w.$1, 14)) && around.isBefore(addDays(w.$2, -14));
    if (inside && from == _madeFrom) return;
    _madeFrom = from;
    final start = addDays(mondayOf(around), -42), end = addDays(start, 16 * 7);
    _window = (start, end);
    final seen = <String>{};
    final made = <KalenderEvent>[];
    for (var d = start; d.isBefore(end); d = addDays(d, 1)) {
      for (final o in state.on(d)) {
        if (seen.add(o.key)) made.add(TimeEvent.of(o, readOnly: state.calendarOf(o.event.calendar).readOnly));
      }
      if (d.isBefore(state.today)) continue;
      for (final t in state.tasksDue(d)) {
        made.add(TimeEvent.task(t, d));
      }
    }
    _events.replaceEvents(made);
  }

  /// Pages at [day]; [from] the ones shown: at their hour and zoom.
  KalenderController _controller(DateTime day, {KalenderController? from}) {
    final seen = from?.viewController.snapshot();
    // Begins a little before 8:00, so the first hour's label isn't cut in half.
    final morning = seen?.timeOfDay ?? const KalenderTime(hour: 7, minute: 45);
    return KalenderController(
      // The days scroll freely, the first one given (Week's moved by [WeekScroller]; 3 Days'
      // pages of three start anywhere). The Day view too, one day wide: kalender's paged single
      // day kept its all-day band at its first height (56 for 144 of to-dos, cut off); the
      // free-scrolling band measures itself.
      viewConfiguration: MultiDayViewConfiguration.freeScroll(
        numberOfDays: widget.days,
        initialDateTime: day,
        initialTimeOfDay: morning,
        initialHeightPerMinute: seen?.heightPerMinute ?? (_linked ? 0.95 : 1.2),
      ),
    );
  }

  void _tapped(BuildContext context, KalenderEvent e) {
    final t = e as TimeEvent;
    if (t.task case final task?) {
      editTodo(context, task.todo);
    } else if (isPhone(context)) {
      openDetail(context, t.occurrence!);
    } else {
      CalScope.read(context).detail.value = detailKey(context, t.occurrence!);
    }
  }

  /// [old] moved or stretched to [updated]'s times: one time of a repeating event becomes an event
  /// of its own (as "This Event Only"; Google asks).
  void _changed(CalState state, TimeEvent old, KalenderEvent updated) {
    final o = old.occurrence;
    if (o == null) return;
    final moved = old.moved(updated);
    final series = state.byId[o.event.id];
    if (series != null && series.repeats) {
      state.saveEvent(moved, only: o.day);
    } else {
      state.saveEvent(moved.copyWith(id: o.event.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), plain = !widget.dates;
    const band = MultiDayHeaderConfiguration(
      maximumNumberOfVerticalEvents: TimeGrid.bandRows,
      multiDayLayoutStrategy: BandLayout(),
    );
    final tiles = TileComponents(
      tileBuilder: (context, event, range) => TimeTile(event as TimeEvent, range: range),
      feedbackTileBuilder: (context, event, size) =>
          SizedBox.fromSize(size: size, child: TimeTile(event as TimeEvent, dragging: true)),
    );
    final pages = _Owns(
      key: ValueKey(_made),
      controller: _kalender,
      events: _events,
      child: KalenderView(
        eventsController: _events,
        kalenderController: _kalender,
        components: KalenderComponents(
          overlayBuilders: OverlayBuilders(
            multiDayOverlayPortalBuilder:
                (
                  _, {
                  required date,
                  required events,
                  required numberOfHiddenRows,
                  required tileHeight,
                  required overlayBuilders,
                }) => BandMore.of(date, events, numberOfHiddenRows, tileHeight),
          ),
          multiDayComponents: MultiDayComponents(
            headerComponents: MultiDayHeaderComponents(
              weekNumberBuilder: (_, _) =>
                  plain ? AllDayWords(height: band.tileHeight) : const SizedBox.shrink(),
              dayHeaderBuilder: plain ? (_, _) => const SizedBox.shrink() : null,
            ),
            bodyComponents: MultiDayBodyComponents(
              dayCellBuilder: _todayCell,
              hourLines: plain ? wholeHours : null,
              timelineWidth: (_, _) => TimeGrid.gutter,
              // Whole hours only: the half hours' labels crowded the column.
              timelineStringBuilder: (context, t) => t.minute == 0 ? context.hour(t.hour) : '',
            ),
          ),
        ),
        views: [
          MultiDayViewParts(
            header: plain
                ? AllDayRow(
                    child: MultiDayHeader(tileComponents: tiles, configuration: band),
                  )
                : MultiDayHeader(tileComponents: tiles, configuration: band),
            body: MultiDayBody(
              tileComponents: tiles,
              // Week's moved by its own drag ([WeekDrag]).
              configuration: _linked
                  ? const MultiDayBodyConfiguration(pageScrollPhysics: NeverScrollableScrollPhysics())
                  : null,
            ),
          ),
        ],
        callbacks: KalenderCallbacks(
          onEventTapped: (e) => _tapped(context, e),
          onEventCreated: (e) => openEventEditor(context, start: e.start.toLocal(), end: e.end.toLocal()),
          onEventChanged: (old, updated) => _changed(state, old as TimeEvent, updated),
          onPageChanged: (range) {
            final start = range.start.toLocal(), end = range.end.toLocal();
            if (_linked) {
              // Nothing picked: the month shown (the title's, Month's) is the middle
              // column's, the events follow the days.
              state.showMonth(addDays(dayOnly(start), 3));
              _sync(state);
              return;
            }
            if (state.day.isBefore(start) || !state.day.isBefore(end)) {
              _seenDay = DateTime(start.year, start.month, start.day);
              state.selectDay(start);
            }
          },
        ),
      ),
    );
    return KalenderMaterial(
      child: _linked
          ? WeekDrag(
              link: state.week,
              child: plain ? WeekLook(child: pages) : pages,
            )
          : pages,
    );
  }

  /// Today's column shaded (today stands out among Week's days), lightly
  /// under plain days.
  /// The calendar's today, not kalender's clock (the same on a device; a test's day differs).
  Widget _todayCell(BuildContext context, DayCellDetails day) =>
      sameDay(day.date, CalScope.read(context).today)
      ? ColoredBox(
          key: const Key('today-column'),
          color: widget.dates ? context.theme.colors.secondary : AllDayRow.todayShade(context),
        )
      : const SizedBox.shrink();
}

/// Keeps [controller] and [events] for its pages and disposes them once they are gone.
class _Owns extends StatefulWidget {
  const _Owns({super.key, required this.controller, required this.events, required this.child});

  final KalenderController controller;
  final DefaultEventsController events;
  final Widget child;

  @override
  State<_Owns> createState() => _OwnsState();
}

class _OwnsState extends State<_Owns> {
  @override
  void dispose() {
    widget.controller.dispose();
    widget.events.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
