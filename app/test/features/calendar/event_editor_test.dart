// The event editor: rows that unfold, Cancel and Add in the header, nothing typed lost unasked.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planner/planner.dart';

import '../../layout_rules.dart';
import 'support.dart';

final _today = dayOnly(now);

Future<void> _new(WidgetTester tester) async {
  await press(tester, key('add'));
  await press(tester, key('new-event'));
}

void main() {
  setUpAll(loadFonts);

  for (final (name, size) in [('a phone', phone), ('a window', wide)]) {
    testWidgets('$name: Add waits for a name, then writes the event', (tester) async {
      await pumpCalendar(tester, size: size);
      await _new(tester);
      expectOnScreen(tester, key('event-save'));
      expectOnScreen(tester, key('event-cancel'));
      expect(key('sheet-close'), findsNothing, reason: 'Cancel in its place');
      await press(tester, key('event-save'));
      expect(key('event-title'), findsOneWidget, reason: 'no name yet');
      await type(tester, 'event-title', 'Pizza night');
      await settle(tester);
      await press(tester, key('event-save'));
      expect(key('event-title'), findsNothing);
      expect(calState(tester).events.map((e) => e.title), contains('Pizza night'));
    });

    testWidgets('$name: Cancel asks before typed words go; closed beside it, they come back', (tester) async {
      await pumpCalendar(tester, size: size);
      await _new(tester);
      await press(tester, key('event-cancel'));
      expect(key('event-title'), findsNothing, reason: 'nothing typed: nothing asked');

      await _new(tester);
      await type(tester, 'event-title', 'Pizza night');
      await press(tester, key('event-cancel'));
      await press(tester, key('cancel-keep'));
      expect(key('event-title'), findsOneWidget);

      await tester.tapAt(Offset(size.width / 2, 4));
      await settle(tester);
      await press(tester, key('event-keep'));
      expect(tester.widget<EditableText>(field('event-title')).controller.text, 'Pizza night');

      await press(tester, key('event-cancel'));
      await press(tester, key('cancel-discard'));
      expect(key('event-title'), findsNothing);
      expect(key('event-discard'), findsNothing, reason: 'asked once');
      expect(calState(tester).events.map((e) => e.title), isNot(contains('Pizza night')));
    });
  }

  testWidgets('every field is a row: the day, the hours, all day, until when, the words', (tester) async {
    await pumpCalendar(tester, size: const Size(590, 1600));
    await _new(tester);
    await type(tester, 'event-title', 'Choir');
    await tap(tester, key('event-day'));
    expect(key('event-day-calendar'), findsOneWidget);
    await tap(tester, key('event-time'));
    expect(key('event-day-calendar'), findsNothing, reason: 'one unfolded at a time');
    expect(key('event-start'), findsOneWidget);
    expect(key('event-end'), findsOneWidget);
    await tap(tester, key('all-day'));
    expect(key('event-time'), findsNothing);
    expect(key('event-last-day'), findsOneWidget);
    await tap(tester, key('all-day'));

    expect(key('picker-Until'), findsNothing);
    await tap(tester, key('picker-Repeat'));
    await press(tester, find.text('Every day'));
    await tap(tester, key('picker-Until'));
    await press(tester, key('until-pick'));
    expect(key('event-until-calendar'), findsOneWidget);
    for (final k in ['picker-Calendar', 'picker-Color', 'picker-Reminder', 'picker-Urgency']) {
      expect(key(k), findsOneWidget, reason: k);
    }
    for (final (k, text) in [
      ('event-place', 'Town hall'),
      ('event-link', 'https://example.org/choir'),
      ('event-notes', 'Bring the scores'),
    ]) {
      await tap(tester, key(k));
      await type(tester, k, text);
    }
    await press(tester, key('event-save'));
    final e = calState(tester).events.firstWhere((e) => e.title == 'Choir');
    expect((e.location, e.link, e.notes), ('Town hall', 'https://example.org/choir', 'Bring the scores'));
    expect(e.repeats, isTrue);
    expect(sameDay(e.start, _today), isTrue);
  });
}
