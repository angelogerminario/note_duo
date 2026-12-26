// The sidebar's "what is next": today, the next seven days, Show all, the calendars' title.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:planner/mock_planner.dart';
import 'package:planner/planner.dart';

import 'support.dart';

final _today = dayOnly(now);
String _due(int days) => '📅 ${localDateOf(addDays(_today, days))}';

/// The mock files with to-dos of our own.
Map<String, String> _files(List<String> todos) => {
  ...mockPlannerFiles(_today),
  'To-do.md': '## Inbox\n${todos.map((t) => '- [ ] $t\n').join()}',
};

void main() {
  testWidgets('a to-do typed in Today is due today; a day typed wins', (tester) async {
    await pumpCalendar(tester, size: wide, files: _files(['Old ${_due(-2)}']));
    Future<void> add(String words) async {
      await tester.enterText(
        find.descendant(of: inSide(key('quick-add-upcoming')), matching: find.byType(EditableText)),
        words,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);
    }

    await add('Buy stamps');
    await add('Call Sam tomorrow');
    final text = await noteText(tester, 'To-do.md');
    expect(text, contains('- [ ] Buy stamps ${_due(0)}'));
    expect(text, contains('- [ ] Call Sam ${_due(1)}'));
  });

  testWidgets('the next seven days have events and to-dos together; Show all goes on', (tester) async {
    await pumpCalendar(
      tester,
      size: const Size(1400, 2400),
      files: _files([
        'Soon ${_due(1)}',
        'Seventh ${_due(7)}',
        'Later ${_due(9)}',
        'Far ${_due(90)}',
        'Someday',
      ]),
    );
    expect(inSide(key('group-Tomorrow')), findsOneWidget);
    expect(inSide(key('todo-Soon')), findsOneWidget);
    expect(inSide(key('todo-Seventh')), findsOneWidget);
    for (final t in ['Later', 'Far', 'Someday']) {
      expect(inSide(key('todo-$t')), findsNothing, reason: t);
    }
    await press(tester, inSide(key('side-next-action')));
    for (final t in ['Soon', 'Later', 'Far', 'Someday']) {
      expect(inSide(key('todo-$t')), findsOneWidget, reason: t);
    }
    await press(tester, inSide(key('side-next-action')));
    expect(inSide(key('todo-Far')), findsNothing);
  });

  testWidgets('Calendars says how many show', (tester) async {
    await pumpCalendar(tester, size: const Size(1400, 2400));
    final state = calState(tester), all = state.calendars.length;
    expect(inSide(find.text('$all of $all shown')), findsOneWidget);
    await press(tester, inSide(key('calendar-Events/Work')));
    expect(inSide(find.text('${all - 1} of $all shown')), findsOneWidget);
  });
}
