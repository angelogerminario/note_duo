// To-do on a phone (internal 1079, 1087): no bar of its own; the title large over the page,
// Show Done and ⋯ in its header, the lists as chips under it; the bar of screens under the page, ☰ beside it
// opening the lists. Mock files.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/features/todo/todo_view.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';
import 'package:planner/planner.dart' show todoPath;

import '../../layout_rules.dart';
import '../../shell/support.dart';

const _phone = Size(390, 844);

final _now = DateTime(2026, 11, 29, 10);

String _todo({int many = 0}) =>
    '## Inbox\n\n- [ ] Call the bank 📅 2026-11-27\n'
    '${[for (var i = 0; i < many; i++) '- [ ] Errand $i 📅 2026-11-30\n'].join()}'
    '\n## Home\n\n- [ ] Fix the tap 📅 2026-12-02\n';

ProviderContainer _c(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(WorkspaceScreen, skipOffstage: false)));

Finder _key(String key) => find.byKey(Key(key));

Future<void> _pump(WidgetTester tester, {String? todo}) async {
  await pumpNoteDuo(
    tester,
    await hostWith({'Plan.md': '# Plan', todoPath: todo ?? _todo()}),
    alphaOpen(),
    size: _phone,
    preferences: MemoryPreferencesStore({'screen': 'todo'}),
    overrides: [clockProvider.overrideWithValue(() => _now)],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the header: Show Done, ⋯; the bar of screens under the page, ☰ opens the lists', (
    tester,
  ) async {
    await _pump(tester);
    expect(_key('phone-bar'), findsNothing);
    for (final k in ['show-done', 'todo-more', 'toggle-sidebar', 'nav-todo']) {
      expect(_key(k).hitTestable(), findsOneWidget, reason: k);
      expectHittable(tester, _key(k));
    }
    expect(find.text('To-do'), findsOneWidget, reason: 'the title over the page');
    expectClear(tester, _key('show-done'), _key('screen-bar'));

    await tester.tap(_key('show-done'));
    await tester.pumpAndSettle();
    expect(_c(tester).read(showDonePreference.provider), isTrue);

    await tester.tap(_key('todo-more'));
    await tester.pumpAndSettle();
    for (final k in ['open-todo-note', 'new-list']) {
      expect(_key(k), findsOneWidget, reason: k);
    }
    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();

    // ☰ shows the sidebar, To-do's lists in it; one picked shows.
    await tester.tap(_key('toggle-sidebar'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: _key('side-list-Home'), matching: find.byType(Text)).hitTestable().first,
    );
    await tester.pumpAndSettle();
    expect(_c(tester).read(todoViewProvider), 'Home');
    await closeApp(tester);
  });

  testWidgets('the lists are chips: a tap shows one, its to-dos added to it; Upcoming again', (tester) async {
    await _pump(tester);
    expect(_key('todo-Call the bank').hitTestable(), findsOneWidget, reason: 'Upcoming first');
    for (final k in ['chip-upcoming', 'chip-list-Inbox', 'chip-list-Home']) {
      await tester.ensureVisible(_key(k));
      await tester.pumpAndSettle();
      expectHittable(tester, _key(k));
    }
    await tester.tap(_key('chip-list-Home'));
    await tester.pumpAndSettle();
    expect(_key('todo-Fix the tap'), findsOneWidget);
    expect(_key('todo-Call the bank'), findsNothing);
    final field = find.descendant(of: _key('quick-add-Home'), matching: find.byType(EditableText));
    await tester.enterText(field, 'Paint the door');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    final text = _c(tester).read(todoFileProvider)!.text;
    expect(text.indexOf('Paint the door'), greaterThan(text.indexOf('## Home')));
    await tester.ensureVisible(_key('chip-upcoming'));
    await tester.pumpAndSettle();
    await tester.tap(_key('chip-upcoming'));
    await tester.pumpAndSettle();
    expect(_key('todo-Call the bank'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('New List is the last chip; a hold on one, or ⋯ with it shown, renames and deletes it', (
    tester,
  ) async {
    await _pump(tester);
    String text() => _c(tester).read(todoFileProvider)!.text;
    Future<void> name(String name) async {
      await tester.enterText(
        find.descendant(of: _key('name-field'), matching: find.byType(EditableText)),
        name,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(_key('chip-new-list'));
    await tester.pumpAndSettle();
    await tester.tap(_key('chip-new-list'));
    await tester.pumpAndSettle();
    await name('Work');
    expect(text(), contains('## Work'));

    await tester.ensureVisible(_key('chip-list-Work'));
    await tester.pumpAndSettle();
    await tester.longPress(_key('chip-list-Work'));
    await tester.pumpAndSettle();
    await tester.tap(_key('rename-list'));
    await tester.pumpAndSettle();
    await name('Office');
    expect(text(), contains('## Office'));

    await tester.tap(_key('chip-list-Office'));
    await tester.pumpAndSettle();
    await tester.tap(_key('todo-more'));
    await tester.pumpAndSettle();
    await tester.tap(_key('delete-list'));
    await tester.pumpAndSettle();
    await tester.tap(_key('delete-list-confirm'));
    await tester.pumpAndSettle();
    expect(text(), isNot(contains('Office')));
    expect(_c(tester).read(todoViewProvider), upcomingView);
    await closeApp(tester);
  });

  testWidgets('the list ends clear of the bar of screens, which stays whole as it scrolls', (tester) async {
    await _pump(tester, todo: _todo(many: 30));
    final list = _key('todo-page');
    await tester.fling(list, const Offset(0, -3000), 3000);
    await tester.pumpAndSettle();
    final last = find.text('Fix the tap');
    expect(last.hitTestable(), findsOneWidget);
    expectClear(tester, last, _key('screen-bar'), reason: 'the last row above the bar');
    expect(find.byKey(const Key('nav-circle')), findsNothing, reason: 'only a note folds it (internal 1088)');
    await closeApp(tester);
  });

  testWidgets('a wide window keeps the header’s buttons and has no bar', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({todoPath: _todo()}),
      alphaOpen(),
      size: const Size(1100, 800),
      preferences: MemoryPreferencesStore({'screen': 'todo'}),
      overrides: [clockProvider.overrideWithValue(() => _now)],
    );
    await tester.pumpAndSettle();
    expect(_key('phone-bar'), findsNothing);
    expectHittable(tester, _key('show-done'));
    expectHittable(tester, _key('todo-more'));
    await closeApp(tester);
  });
}
