import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show TodoHeading;
import 'cal_state.dart';
import 'schedule_day.dart';

/// Schedule (as Google's): the days one after the other with their events and tasks
/// ([ScheduleDay]), a week at a time without end either way; the empty days left out (today and
/// the day picked from elsewhere stay), a week with nothing saying so. A day picked elsewhere
/// scrolls to it (a far one: the list starts again at its week); scrolling picks the day on
/// top, so the strip above follows. [maxWidth]: a wide window's column.
class AgendaDays extends StatefulWidget {
  const AgendaDays({super.key, this.maxWidth, this.draggable = false});

  final double? maxWidth;
  final bool draggable;

  @override
  State<AgendaDays> createState() => _AgendaDaysState();
}

class _AgendaDaysState extends State<AgendaDays> {
  final _scroll = ScrollController();
  final _forward = UniqueKey();
  final _keys = <DateTime, GlobalKey>{};

  /// The Monday of the week at the list's start (offset 0; the weeks before it above).
  late DateTime _anchor;

  /// The day last picked from elsewhere (listed even when empty), and the one the list picked
  /// itself (not scrolled to).
  late DateTime _pinned;
  DateTime? _seen, _selfPick;

  /// A finger (or its fling) moves the list.
  bool _user = false;

  /// A finger moved the list since a day was last brought to its top.
  bool _moved = false;

  /// The events and to-dos listed: new ones (the vault read after the first frame, a note
  /// changed) grow the days above, which would push the picked day down.
  (Object, Object)? _listed;

  @override
  void initState() {
    super.initState();
    _pinned = CalScope.read(context).day;
    _anchor = mondayOf(_pinned);
  }

  /// A day picked while the list is hidden (under the open month): scrolled to once it shows.
  DateTime? _later;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = CalScope.of(context), day = state.day, first = _seen == null;
    final shown = TickerMode.valuesOf(context).enabled;
    final listed = (state.events, state.tasks);
    if (_listed != null && (!identical(listed.$1, _listed!.$1) || !identical(listed.$2, _listed!.$2))) {
      // Until a finger moves it, the picked day stays on top as the days fill.
      if (shown && !_moved && _later == null && sameDay(_pinned, day)) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_moved) _scrollTo(_pinned, animate: false);
        });
      }
    }
    _listed = listed;
    if (shown && _later != null) {
      final later = _later!;
      _later = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollTo(later, animate: false);
      });
    }
    if (_seen != null && sameDay(_seen!, day)) return;
    _seen = day;
    if (_selfPick != null && sameDay(_selfPick!, day)) return;
    _selfPick = null;
    // Hidden, it keeps still (its pinned day too): a hidden list that moves breaks the
    // semantics tree once an overlay opens over it.
    if (!shown && !first) {
      _later = day;
      return;
    }
    _pinned = day;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollTo(day, animate: !first);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollTo(DateTime day, {required bool animate}) {
    _moved = false;
    if (!sameDay(_pinned, day)) setState(() => _pinned = day);
    final target = _keys[day]?.currentContext;
    if (target != null && target.mounted) {
      Scrollable.ensureVisible(target, duration: animate ? context.glide : Duration.zero, curve: Motion.ease);
      return;
    }
    setState(() {
      _anchor = mondayOf(day);
      _keys.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[day]?.currentContext;
      if (mounted && target != null && target.mounted) Scrollable.ensureVisible(target);
    });
  }

  bool _scrolled(ScrollNotification n) {
    if (n.depth != 0) return false;
    if (n is ScrollStartNotification) _user = n.dragDetails != null;
    if (_user) _moved = true;
    if (_user && (n is ScrollUpdateNotification || n is ScrollEndNotification)) _followSoon();
    if (n is ScrollEndNotification) _user = false;
    return false;
  }

  bool _following = false;

  /// [_follow] once the frame is laid out: a scroll's notifications come before the list is
  /// laid out at its new offset (measured then, the days stand where they were: a drag behind).
  void _followSoon() {
    if (_following) return;
    _following = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _following = false;
        if (mounted) _follow();
      })
      ..ensureVisualUpdate();
  }

  /// Picks the day on top of the list.
  void _follow() {
    final viewport = context.findRenderObject();
    if (viewport is! RenderBox || !viewport.attached) return;
    DateTime? top;
    double best = double.infinity;
    for (final MapEntry(key: day, value: key) in _keys.entries) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      // The day whose block holds the list's top (a little under it).
      if (y <= 12 && y + box.size.height > 12 && y.abs() < best) {
        best = y.abs();
        top = day;
      }
    }
    final state = CalScope.read(context);
    if (top == null || sameDay(top, state.day)) return;
    _selfPick = top;
    state.selectDay(top);
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilt with the state: the weeks show what changed.
    CalScope.of(context);
    Widget week(DateTime monday) {
      final block = _Week(
        key: ValueKey(monday),
        monday: monday,
        pinned: _pinned,
        keys: _keys,
        draggable: widget.draggable,
      );
      return widget.maxWidth == null
          ? block
          : Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth!),
                child: block,
              ),
            );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: _scrolled,
      child: CustomScrollView(
        key: const Key('agenda-days'),
        controller: _scroll,
        center: _forward,
        slivers: [
          SliverList(delegate: SliverChildBuilderDelegate((_, i) => week(addDays(_anchor, -7 * (i + 1))))),
          SliverList(
            key: _forward,
            delegate: SliverChildBuilderDelegate((_, i) => week(addDays(_anchor, 7 * i))),
          ),
        ],
      ),
    );
  }
}

/// A week of Schedule: its heading, then its days that have something (today and [pinned]
/// always), each under its key in [keys]; "Nothing planned." when none.
class _Week extends StatelessWidget {
  const _Week({
    super.key,
    required this.monday,
    required this.pinned,
    required this.keys,
    required this.draggable,
  });

  final DateTime monday, pinned;
  final Map<DateTime, GlobalKey> keys;
  final bool draggable;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context), tokens = context.tokens, today = state.today;
    final days = [
      for (var i = 0; i < 7; i++)
        if (addDays(monday, i) case final d
            when sameDay(d, today) ||
                sameDay(d, pinned) ||
                state.on(d).isNotEmpty ||
                state.tasksDue(d).isNotEmpty)
          d,
    ];
    final heading = Padding(
      padding: EdgeInsets.only(top: tokens.gap),
      child: TodoHeading(_weekOf(monday, today)),
    );
    if (days.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          heading,
          Padding(
            padding: EdgeInsets.fromLTRB(tokens.padding, tokens.gap * 0.5, tokens.padding, tokens.gap),
            child: Text('Nothing planned', style: context.text.mutedSm),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, d) in days.indexed)
          Column(
            key: keys.putIfAbsent(d, GlobalKey.new),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A line between two days of the week; its heading over the first.
              if (i == 0)
                heading
              else
                FDivider(
                  style: .delta(padding: .value(EdgeInsets.symmetric(horizontal: tokens.padding))),
                ),
              ScheduleDay(d, draggable: draggable),
            ],
          ),
      ],
    );
  }

  static String _weekOf(DateTime monday, DateTime today) =>
      switch (daysBetween(mondayOf(today), monday) ~/ 7) {
        0 => 'This week',
        1 => 'Next week',
        -1 => 'Last week',
        _ when monday.year != today.year =>
          'Week of ${monday.day} ${monthNames[monday.month - 1]} ${monday.year}',
        _ => 'Week of ${monday.day} ${monthNames[monday.month - 1]}',
      };
}
