// The calendar's data apart from its view: a widget that asks only for what the calendar holds isn't
// drawn again for a day picked; and the writes, one after another.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/calendar/cal_queue.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/planner_data/planner_data.dart';

final _today = DateTime(2026, 11, 30);

final CalData _data = (
  today: _today,
  events: const [],
  calendars: const [],
  todos: null,
  holidays: const [],
  holidayPicks: const [],
  feeds: const [],
  subscriptionEdits: null,
  device: const DeviceData(),
  deviceEvents: null,
  calDavAccounts: const [],
  calDav: const {},
  calDavAccountEdits: null,
  calDavSync: null,
  hidden: const {},
  eventWrites: null,
  todoEdits: null,
  settings: null,
  alerts: (levels: const {}, reminder: null),
  clock: () => _today,
);

void main() {
  testWidgets('a day picked redraws what shows the day, not what shows the data', (tester) async {
    final state = CalState(_data);
    addTearDown(state.dispose);
    var all = 0, book = 0;
    await tester.pumpWidget(
      CalScope(
        state: state,
        child: Column(
          children: [
            Builder(
              builder: (context) {
                CalScope.of(context);
                all++;
                return const SizedBox();
              },
            ),
            Builder(
              builder: (context) {
                CalScope.book(context);
                book++;
                return const SizedBox();
              },
            ),
          ],
        ),
      ),
    );
    expect((all, book), (1, 1));
    state.selectDay(state.day.add(const Duration(days: 1)));
    await tester.pump();
    expect((all, book), (2, 1));
    state.setHidden({'Events/Work'});
    await tester.pump();
    expect((all, book), (3, 2));
  });

  test('writes go one after another; a failed one is told once, when the last is done', () async {
    final log = <String>[], gate = Completer<void>();
    final queue = EventQueue(
      refused: () => log.add('as read'),
      failed: (what, error, _) => log.add('$what: $error'),
    );
    final first = queue.add<int>(() async {
      await gate.future;
      log.add('first');
      throw const FormatException('full');
    }, what: 'this event');
    final second = queue.add(() async {
      log.add('second');
      return 2;
    });
    gate.complete();
    expect(await first, isNull);
    expect(await second, 2);
    expect(log, ['first', 'second', 'as read', 'this event: FormatException: full']);
  });
}
