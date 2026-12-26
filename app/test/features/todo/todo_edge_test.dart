// To-do on one edge: the title over its list, search and Upcoming first beside it, on a phone chips. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart' show CatEyes, CatPicture;
import 'package:note_duo/features/todo/todo_view.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/planner.dart' show todoPath;

import '../../layout_rules.dart';
import '../../shell/support.dart';

const _todo = '''## Inbox

- [ ] Call the bank 📅 2026-11-27
- [ ] Book the dentist

## Home

- [ ] Fix the tap 📅 2026-12-02
- [x] Call the plumber ✅ 2026-11-28

## Someday
''';

Finder _key(String key) => find.byKey(Key(key));

CatEyes _eyes(WidgetTester tester) => tester.widget<CatPicture>(find.byType(CatPicture)).eyes;

String? _view(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(find.byType(WorkspaceScreen, skipOffstage: false)),
).read(todoViewProvider);

Future<void> _pump(WidgetTester tester, Size size) async {
  await pumpNoteDuo(
    tester,
    await hostWith({todoPath: _todo}),
    alphaOpen(),
    size: size,
    preferences: MemoryPreferencesStore({'screen': 'todo'}),
    overrides: [clockProvider.overrideWithValue(() => DateTime(2026, 11, 29, 10))],
  );
  await tester.pumpAndSettle();
}

/// The title stands over the list: on its edge, above its field, clear of the sidebar's button.
void _expectOneEdge(WidgetTester tester) {
  final title = find.descendant(of: _key('screen-title'), matching: find.text('Upcoming')).hitTestable();
  final words = tester.getRect(title), field = tester.getRect(_key('quick-add-upcoming'));
  expect(words.left, closeTo(field.left, 1));
  expect(words.bottom, lessThanOrEqualTo(field.top));
  expect(tester.getRect(find.text('Late')).left, closeTo(field.left, 1));
  expect(tester.getRect(_key('todo-more')).right, lessThanOrEqualTo(field.right + 20));
  expectClear(tester, title, _key('toggle-sidebar'));
  expect(_key('show-done').hitTestable(), findsOneWidget);
  expect(_key('todo-more').hitTestable(), findsOneWidget);
}

void main() {
  for (final size in const [Size(1440, 900), Size(1200, 800), Size(834, 1112)]) {
    testWidgets('the title is on its list’s edge at ${size.width.round()}', (tester) async {
      await _pump(tester, size);
      _expectOneEdge(tester);
      await closeApp(tester);
    });
  }

  testWidgets('so with the sidebar hidden, the lists a column of the page', (tester) async {
    await _pump(tester, const Size(1200, 800));
    await tester.tap(_key('toggle-sidebar'));
    await tester.pumpAndSettle();
    _expectOneEdge(tester);
    await closeApp(tester);
  });

  testWidgets('beside it Search, then Upcoming, then the lists', (tester) async {
    await _pump(tester, const Size(1200, 800));
    final tops = [
      for (final k in ['todo-search', 'side-upcoming', 'my-lists', 'side-list-Inbox'])
        tester.getRect(_key(k)).top,
    ];
    expect(tops, [...tops]..sort());
    await closeApp(tester);
  });

  testWidgets('a list all ticked says All done, an empty one that there is nothing', (tester) async {
    await _pump(tester, const Size(1200, 800));
    await tester.tap(_key('side-list-Home'));
    await tester.pumpAndSettle();
    expect(_key('list-empty'), findsNothing);
    await tester.tap(_key('check-Fix the tap'));
    await tester.pumpAndSettle();
    expect(find.text('All done'), findsOneWidget);
    expect(_eyes(tester), CatEyes.happy);
    expect(find.text('Show 2 done'), findsOneWidget, reason: 'the done ones are still a tap away');
    expect(
      tester.getRect(find.text('Show 2 done')).left,
      closeTo(tester.getRect(find.descendant(of: _key('screen-title'), matching: find.text('Home'))).left, 1),
    );
    await tester.tap(_key('side-list-Someday'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to do'), findsOneWidget);
    expect(_eyes(tester), CatEyes.open);
    await tester.tap(_key('side-upcoming'));
    await tester.pumpAndSettle();
    await tester.tap(_key('check-Call the bank'));
    await tester.pumpAndSettle();
    expect(_key('upcoming-empty'), findsNothing);
    await tester.tap(_key('check-Book the dentist'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _key('upcoming-empty'), matching: find.text('All done')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('search finds open to-dos of every list; a tap shows one in its list, open', (tester) async {
    await _pump(tester, const Size(1280, 800));
    final field = find.descendant(of: _key('todo-search'), matching: find.byType(EditableText));
    Finder found(String title) => find.descendant(of: _key('todo-found'), matching: _key('todo-$title'));
    await tester.enterText(field, 'call');
    await tester.pumpAndSettle();
    expect(found('Call the bank'), findsOneWidget);
    expect(found('Call the plumber'), findsNothing, reason: 'done');
    await tester.enterText(field, 'TAP');
    await tester.pumpAndSettle();
    await tester.tap(found('Fix the tap'));
    await tester.pumpAndSettle();
    expect(_view(tester), 'Home');
    expect(_key('todo-details'), findsOneWidget);
    await tester.enterText(field, 'zebra');
    await tester.pumpAndSettle();
    expect(find.text('No results for “zebra”'), findsOneWidget);
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(_key('side-upcoming'), findsOneWidget);
    await closeApp(tester);
  });
}
