// What a day shows first in the month, and its to-dos in Schedule. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/day_tile.dart';
import 'package:note_duo/features/calendar/schedule_day.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:planner/planner.dart';

import 'support.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('a day shows what happens once before what repeats', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final state = calState(tester);
    bool often(Occurrence o) =>
        o.event.series != null || (o.event.repeats && o.event.repeat != Repeat.yearly);
    List<Occurrence> timed(Iterable<Occurrence> all) => [
      for (final o in all)
        if (!o.event.allDay) o,
    ];
    // A day with something that repeats earlier than something that happens once.
    final day = [for (var i = 0; i < 60; i++) addDays(dayOnly(busyDay), i - 20)].firstWhere((d) {
      final on = timed(state.on(d));
      return on.length > 1 && often(on.first) && on.any((o) => !often(o));
    });
    final items = tileItems(tester.element(key('calendar-screen')), state, day);
    final shown = timed([for (final i in items) ?i.o]);
    expect(often(shown.first), isFalse, reason: 'once first, though later in the day');
    expect(often(shown.last), isTrue);
  });

  testWidgets('a full day on a phone shows two names, and +N beside its number', (tester) async {
    await pumpCalendar(tester, at: busyDay);
    await press(tester, key('title'));
    await frames(tester, 40);
    final more = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('pill-more-'),
    );
    expect(more, findsWidgets);
    final id = (tester.widget(more.first).key! as ValueKey<String>).value.replaceFirst('pill-more-', '');
    final number = tester.getRect(key('pill-day-$id'));
    final names = find.byWidgetPredicate(
      (w) => w.key is ValueKey<String> && RegExp('^pill-$id-.').hasMatch((w.key! as ValueKey<String>).value),
    );
    expect(names, findsAtLeast(2));
    expect(tester.getRect(more.first).bottom, lessThanOrEqualTo(tester.getRect(names.first).top + 1));
    expect(number.overlaps(tester.getRect(more.first)), isTrue, reason: 'on its own day');
  });

  testWidgets("a day's to-dos are in one box, over its events, without today's date", (tester) async {
    await pumpCalendar(tester, at: busyDay);
    final box = key('todo-11-27');
    expect(tester.widget(box), isA<DayTodos>());
    expect(find.descendant(of: box, matching: find.byType(TodoRow)), findsAtLeast(2));
    expect(find.descendant(of: box, matching: find.text('Today')), findsNothing);
    expect(
      find.descendant(of: box, matching: find.text('25 Nov')),
      findsOneWidget,
      reason: 'late: its day',
    );
    expect(find.text('To-dos'), findsNothing);
  });
}
