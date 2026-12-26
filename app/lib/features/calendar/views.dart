import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show newTodo;
import 'agenda.dart';
import 'cal_state.dart';
import 'event_editor.dart';
import 'time_grid.dart';

/// [view]'s page, under the calendar on top. With room, Schedule stands in a readable
/// column. Week leaves its dates to the strip above (its days stand over Week's
/// columns, moving with them); 3 Days keeps its own (three columns under seven days); Month is
/// the calendar on top unfolded (nothing under it).
Widget viewOf(CalView view, {required bool wide}) => switch (view) {
  CalView.schedule => AgendaDays(
    key: const Key('view-schedule'),
    maxWidth: wide ? 720 : null,
    draggable: wide,
  ),
  CalView.threeDays => const TimeGrid(key: Key('view-3days'), days: 3),
  CalView.week => const TimeGrid(key: Key('view-week'), days: 7, dates: false),
  CalView.month => const SizedBox.shrink(key: Key('view-month')),
};

/// How small a view's title gets before its short form takes its place.
const _smallest = 0.7;

/// [ViewTitle] of [titleOf], following the month shown and Week's columns too ([CalState.shownDays]).
Widget titleFor(CalState state, CalView view, {TextStyle? style}) => ListenableBuilder(
  listenable: state.shownDays,
  builder: (context, _) => LayoutBuilder(
    builder: (context, box) {
      // The whole name, a little smaller when it must be; "Nov 2026" when that isn't enough.
      final long = titleOf(state, view);
      final wide = textWidth(context, long, style ?? context.text.lg.semiBold);
      if (wide <= box.maxWidth) return ViewTitle(long, style: style);
      if (wide * _smallest > box.maxWidth) return ViewTitle(titleOf(state, view, short: true), style: style);
      return FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: ViewTitle(long, style: style),
      );
    },
  ),
);

/// The view's title: the month and year of the picked day ("November 2026"), Month's the month
/// it shows, Week's the days in its columns (they scroll on their own); a week across two
/// months names both ("Nov – Dec 2026"). [short]: "Nov 2026".
String titleOf(CalState state, CalView view, {bool short = false}) {
  final d = view == CalView.month ? state.month : state.day;
  if (view == CalView.week || view == CalView.threeDays) {
    final first = view == CalView.week ? (state.week.firstDay.value ?? mondayOf(d)) : d;
    final last = addDays(first, view == CalView.week ? 6 : 2);
    if (first.month != last.month) {
      return first.year == last.year
          ? '${monthShort[first.month - 1]} – ${monthShort[last.month - 1]} ${last.year}'
          : '${monthShort[first.month - 1]} ${first.year} – ${monthShort[last.month - 1]} ${last.year}';
    }
  }
  return '${(short ? monthShort : monthNames)[d.month - 1]} ${d.year}';
}

/// ‹ › : the picked day [by] steps of [view] away (3 Days: three; Schedule: a week);
/// Month turns the month it shows, Week its columns a week on (nothing picked in either).
void step(CalState state, CalView view, int by) => switch (view) {
  CalView.month => state.showMonth(DateTime(state.month.year, state.month.month + by)),
  CalView.week when state.week.driver != null => state.week.driver!.by(7 * by),
  CalView.threeDays => state.selectDay(addDays(state.day, 3 * by)),
  _ => state.selectDay(addDays(state.day, 7 * by)),
};

/// Week · Month in the wide header: forui's tabs without pages.
class ViewTabs extends StatelessWidget {
  const ViewTabs({super.key, this.maxWidth = double.infinity});

  /// Past it (a narrow window, a big text size) the tabs scroll.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    const views = CalView.wide;
    return FitTabs(
      key: const Key('view-tabs'),
      labels: [for (final v in views) (text: v.label, key: Key('tab-${v.name}'))],
      index: views.indexOf(state.wideView.within(views)),
      onChange: (i) => state.showView(views[i], wide: true),
      maxWidth: maxWidth,
    );
  }
}

/// The header's "+": New Event, New To-do (on the picked day; to-dos while To-do.md can be written).
class AddButton extends StatelessWidget {
  const AddButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    void open(BuildContext button) => showMenuOverlay(
      context: button,
      key: const Key('add-new-menu'),
      menu: [
        FItemGroup(
          children: [
            // No ⌘N: the app's is New Note.
            MenuAction(
              key: const Key('new-event'),
              icon: FLucideIcons.calendarPlus,
              title: 'New Event',
              onPress: () => openEventEditor(context, day: state.day),
            ),
            if (state.canEditTasks)
              MenuAction(
                key: const Key('new-task'),
                icon: FLucideIcons.listPlus,
                title: 'New To-do',
                onPress: () => newTodo(context, due: state.day),
              ),
          ],
        ),
      ],
    );
    return Builder(
      builder: (button) => HeaderButton(
        key: const Key('add'),
        icon: AppIcons.add,
        label: 'New',
        onPress: () => open(button),
      ),
    );
  }
}

/// "Today", in a header: picks today (the views go to it; Week's columns too, when they
/// scrolled away from it with today picked).
class TodayButton extends StatelessWidget {
  const TodayButton({super.key});

  @override
  Widget build(BuildContext context) {
    final state = CalScope.of(context);
    return ListenableBuilder(
      listenable: state.shownDays,
      builder: (context, _) => FButton(
        key: const Key('today'),
        variant: .outline,
        size: .sm,
        mainAxisSize: .min,
        onPress:
            sameDay(state.day, state.today) &&
                state.month == DateTime(state.today.year, state.today.month) &&
                (state.week.driver == null || state.week.shows(state.today))
            ? null
            : () => goToday(state),
        child: const Text('Today'),
      ),
    );
  }
}

/// Today picked: the views go to it (Week's columns too, when they scrolled away from it).
void goToday(CalState state) {
  state.selectDay(state.today);
  state.week.driver?.reveal(state.today);
}

/// The header's title, the next one fading in as the month changes.
class ViewTitle extends StatelessWidget {
  const ViewTitle(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FadeNew(
    child: Text(
      text,
      key: ValueKey(text),
      style: style ?? context.text.lg.semiBold,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}
