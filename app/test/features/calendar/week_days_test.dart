// Week with room: plain days over one all-day row. What the day cards did is still reached: a day
// picked, something new on it, a to-do dropped on it, the month. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/day_tile.dart';
import 'package:planner/planner.dart';

import '../../layout_rules.dart';
import 'fold_test.dart' show pull;
import 'support.dart';

/// Holds the sidebar's to-do [title] and lets it go at [to].
Future<void> _drop(WidgetTester tester, String title, Offset to) async {
  final row = inSide(key('todo-$title'));
  await tester.ensureVisible(row);
  await settle(tester);
  final from = tester.getCenter(row);
  final gesture = await tester.startGesture(from);
  await tester.pump(const Duration(milliseconds: 600));
  await gesture.moveTo(Offset.lerp(from, to, 0.5)!);
  await tester.pump();
  await gesture.moveTo(to);
  await tester.pump();
  await gesture.up();
  await settle(tester);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('a day is its name and number only; what it holds is in Week under it', (tester) async {
    await pumpCalendar(tester, size: wide);
    expect(key('fold-strip'), findsOneWidget);
    expect(find.descendant(of: key('fold-strip'), matching: find.byType(MorphPill)), findsNothing);
    expect(find.text('all day'), findsWidgets);
    expect(key('all-day').hitTestable(), findsOneWidget);
    expect(key('month-toggle').hitTestable(), findsOneWidget);
    for (var i = 0; i < 7; i++) {
      final d = addDays(today, i);
      expectHittable(tester, key('strip-day-${d.month}-${d.day}'));
    }
  });

  testWidgets('a tap on a day picks it and opens New under it, for an event or a to-do', (tester) async {
    await pumpCalendar(tester, size: wide);
    final state = calState(tester);
    await press(tester, key('strip-day-12-2'));
    expect(state.day, DateTime(2026, 12, 2));
    expect(state.wideView, CalView.week);
    await closed(tester);
    expect(key('quick-close').hitTestable(), findsOneWidget);
    final monday = tester.getRect(key('strip-day-11-30'));
    await tester.enterText(field('quick-title'), 'Call Ada');
    await frames(tester, 20);
    expect(tester.getRect(key('strip-day-11-30')), monday, reason: 'typing scrolls no days');
    await tap(tester, key('quick-save'));
    await closed(tester);
    expect(state.on(DateTime(2026, 12, 2)).map((o) => o.event.title), contains('Call Ada'));
    await frames(tester, 40);
    expect(key('quick-new'), findsNothing);
  });

  testWidgets('a to-do dropped on a day, its name or its hours, moves there', (tester) async {
    await pumpCalendar(tester, size: wide);
    await press(tester, inSide(key('side-today-header')));
    await _drop(tester, 'Water the plants', tester.getCenter(key('strip-day-12-3')));
    expect(await noteText(tester, 'To-do.md'), contains('- [ ] Water the plants 📅 2026-12-03'));
    final column = tester.getRect(key('week-drop-12-4'));
    await _drop(tester, 'Water the plants', Offset(column.center.dx, column.bottom - 200));
    expect(await noteText(tester, 'To-do.md'), contains('- [ ] Water the plants 📅 2026-12-04'));
  });

  testWidgets('a pull on the days opens the month, its grabber folds it back and opens it', (tester) async {
    await pumpCalendar(tester, size: wide);
    final state = calState(tester);
    await pull(tester, 600);
    expect(state.wideView, CalView.month);
    await tester.tap(key('month-toggle'));
    await frames(tester, 60);
    expect(state.wideView, CalView.week);
    await tester.tap(key('month-toggle'));
    await frames(tester, 60);
    expect(state.wideView, CalView.month, reason: 'and opens it');
  });

  testWidgets('a narrow window with room keeps every day whole on the screen', (tester) async {
    await pumpCalendar(tester, size: const Size(834, 1112));
    for (var i = 0; i < 7; i++) {
      final d = addDays(today, i);
      expectHittable(tester, key('strip-day-${d.month}-${d.day}'));
    }
    expect(tester.takeException(), isNull);
  });
}
