// Simulator only (scripts/test-ui.sh) — never run against a real vault. The app's
// screens on the test vault (mock files only): the bar at the sidebar's bottom switches Notes,
// To-do and Calendar with the morph; a phone's sidebar makes way for the screen picked; Notes
// waits as it was.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/tab_page.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../support.dart';

/// Screen [key]'s title [text], where a tap reaches it.
Finder _title(String key, String text) =>
    find.descendant(of: find.byKey(Key(key)), matching: find.text(text)).hitTestable();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bar switches the screens; Notes waits as it was', (tester) async {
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
    container.read(workspaceProvider.notifier).open(NoteDestination(VaultPath('To-do.md')));
    await pumpUntil(tester, find.byKey(const Key('note-view')));
    await tester.pumpAndSettle();
    await shot(tester, 'screens-notes');
    // A phone's bar of screens is on Home, To-do and Calendar (internal 1181): the switch is
    // from Home, back from the note.
    final phone = find.byKey(const Key('phone-buttons')).evaluate().isNotEmpty;
    await goHome(tester);
    final page = tester.state(find.byType(TabPage));

    await goToScreen(tester, 'todo');
    // With room the title is the view on show.
    expect(_title('todo-screen', phone ? 'To-do' : 'Upcoming'), findsOneWidget);
    await shot(tester, 'screens-todo');
    // The sidebar by its button where it is hidden: the header's, or a phone's ☰ beside the bar
    // of screens (internal 1079).
    if (find.byKey(const Key('todo-side')).hitTestable().evaluate().isEmpty) {
      final header = find.byKey(const Key('screen-toggle-sidebar')).hitTestable();
      await tester.tap(header.evaluate().isNotEmpty ? header : find.byKey(const Key('toggle-sidebar')));
      await tester.pumpAndSettle();
    }
    expect(find.byKey(const Key('todo-side')).hitTestable(), findsOneWidget);
    await shot(tester, 'screens-todo-sidebar');

    await goToScreen(tester, 'calendar');
    // Its title is the month's name; Today is in its header on every device.
    expect(
      find
          .descendant(of: find.byKey(const Key('calendar-screen')), matching: find.byKey(const Key('today')))
          .hitTestable(),
      findsOneWidget,
    );
    await shot(tester, 'screens-calendar');

    await goToScreen(tester, 'notes');
    expect(find.byKey(Key(phone ? 'home-page' : 'note-view')).hitTestable(), findsOneWidget);
    expect(identical(tester.state(find.byType(TabPage)), page), isTrue);
  });
}
