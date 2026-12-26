// Simulator only (scripts/test-ui.sh) — never run against a real vault. The To-do
// screen on the generated vault's To-do.md (mock files only): a list opened (its chip on a phone, the
// sidebar's row beside with room), a tick, a to-do typed in, the editor (a sheet, or the details beside
// the list); Upcoming by day.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:note_duo/services/services.dart';

import '../support.dart';

/// A list's (`list-Home`) or `upcoming`'s chip on a phone, its row in the sidebar beside.
Finder _view(String id) =>
    find.byWidgetPredicate((w) => w.key == Key('chip-$id') || w.key == Key('side-$id'));

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a list, a tick, a to-do typed in, the editor; Upcoming by day', (tester) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await pumpUntil(tester, screenSwitch);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    String text() => container.read(todoFileProvider)!.text;

    await goToScreen(tester, 'todo');
    await pumpUntil(tester, _view('list-Home').hitTestable());
    await shot(tester, 'todo-first');
    await tester.tap(_view('list-Home').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-add-Home')), findsOneWidget);

    await tester.tap(find.byKey(const Key('check-Water the plants')));
    await tester.pumpAndSettle();
    expect(text(), contains('- [x] Water the plants'));

    final field = find.descendant(
      of: find.byKey(const Key('quick-add-Home')),
      matching: find.byType(EditableText),
    );
    await tester.tap(field);
    await tester.enterText(field, 'Paint the door tomorrow');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-add-heard')), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pumpUntil(tester, find.byKey(const Key('todo-Paint the door')));
    expect(text(), contains('- [ ] Paint the door 📅'));
    await shot(tester, 'todo-list');

    await tapVisible(tester, find.byKey(const Key('todo-Paint the door')));
    await tester.pumpAndSettle();
    for (final key in ['due', 'due-None']) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }
    expect(text(), contains('- [ ] Paint the door\n'));
    await shot(tester, 'todo-editor');
    final beside = find.byKey(const Key('todo-details-close'));
    if (beside.evaluate().isEmpty) {
      await closePanel(tester);
    } else {
      await tester.tap(beside);
      await tester.pumpAndSettle();
    }

    // A phone's row of chips keeps the list shown in its middle, Upcoming partly off its start.
    final chip = find.byKey(const Key('chip-upcoming'));
    if (chip.evaluate().isNotEmpty) await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(_view('upcoming').hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const Key('group-Late')), matching: find.text('Late')).hitTestable(),
      findsOneWidget,
    );
    expect(find.byKey(const Key('todo-Call the bank about the new card')), findsOneWidget);
    await shot(tester, 'todo-upcoming');
  });
}
