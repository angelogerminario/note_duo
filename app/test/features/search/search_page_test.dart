// A phone's search, part of Home as the sidebar's is of the sidebar: the page stays until something is typed, then names, notes
// that say it, to-dos and events, a button for each kind; a to-do and an event open on their screens; no commands. Mock files in memory.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/features/search/search.dart';
import 'package:note_duo/shell/app_screen.dart';
import 'package:vault/vault.dart';

import '../../layout_rules.dart';
import '../../shell/support.dart';
import '../calendar/support.dart' show container, loadHolidays, pumpCalendar, settle;

Finder _key(String key) => find.byKey(ValueKey(key));
final Finder _page = find.byType(HomeSearch);

const _files = {
  'Dentists.md': '# Dentists\n\nNumbers.',
  'Notes/Bills.md': '# Bills\n\nThe dentist costs money.',
  'Pictures/Dentist.png': 'x',
  'Events/Personal/Dentist visit.md':
      '---\ntitle: Dentist visit\nallDay: false\ndate: 2026-12-02\nstartTime: "09:30"\nendTime: "10:00"\n---\n',
  'To-do.md':
      '---\nkanban-plugin: board\n---\n\n## Home\n\n- [ ] Call the dentist 📅 2026-12-01\n- [x] Pay the dentist\n',
};

Future<void> _open(WidgetTester tester) async {
  await pumpCalendar(tester, files: _files, preferences: {'screen': 'notes'});
  await settle(tester);
  await tester.tap(_key('home-search'));
  await settle(tester);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_key('command-field'), text);
  await tester.pump(const Duration(milliseconds: 200));
  await settle(tester);
}

void main() {
  loadHolidays();

  testWidgets(
    'a tap only brings the keyboard; typing puts what is found in the page’s place; every kind once',
    (tester) async {
      await pumpCalendar(tester, files: _files, preferences: {'screen': 'notes'});
      await settle(tester);
      final field = tester.getRect(_key('home-search'));
      final words = tester.getRect(
        find.descendant(of: _key('home-search'), matching: find.byType(EditableText)),
      );
      expect(words.center.dy, closeTo(field.center.dy, 0.5), reason: 'in the middle, as its icon');
      expect(find.text('Recent').hitTestable(), findsOneWidget);
      await tester.tapAt(field.centerLeft + const Offset(20, 0)); // its icon
      await settle(tester);
      expect(tester.testTextInput.isVisible, isTrue, reason: 'the field ready');
      final typing = tester.getRect(_key('home-search')), leave = tester.getRect(_key('search-leave'));
      expect(typing.topLeft, field.topLeft, reason: 'where it was');
      expect(leave.left, greaterThan(typing.right), reason: 'shorter, for the ×');
      expect(leave.right, closeTo(field.right, 0.5));
      expect(leave.center.dy, closeTo(typing.center.dy, 0.5));
      expect(leave.height, closeTo(typing.height, 0.5), reason: 'as high as the field');
      expectHittable(tester, _key('search-leave'));
      expect(find.text('Recent').hitTestable(), findsOneWidget, reason: 'the page stays');
      expect(_key('open-vaults').hitTestable(), findsOneWidget, reason: 'the vault stays');
      expect(_key('command-filter-all'), findsNothing);

      await _type(tester, 'dentist');
      expect(find.text('Recent').hitTestable(), findsNothing);
      expect(tester.getRect(_key('home-search')), typing);
      for (final part in [_key('command-filter-all'), find.byType(ItemGroup).hitTestable().first]) {
        expect(tester.getRect(part).left, closeTo(field.left, 0.5), reason: 'on the field’s edge');
      }
      expect(_key('open-vaults').hitTestable(), findsOneWidget);
      expect(_key('quick-switcher:Dentists.md'), findsOneWidget);
      expect(_key('quick-switcher:Pictures/Dentist.png'), findsOneWidget, reason: 'any file by its name');
      expect(_key('quick-switcher-hit:Notes/Bills.md'), findsOneWidget);
      expect(find.descendant(of: _page, matching: find.text('Call the dentist')), findsOneWidget);
      expect(
        find.descendant(of: _page, matching: find.text('Pay the dentist')),
        findsNothing,
        reason: 'done',
      );
      expect(find.text('Home · Tomorrow'), findsOneWidget, reason: 'its list and day');
      expect(_key('search-event:Events/Personal/Dentist visit.md'), findsOneWidget);
      expect(
        _key('quick-switcher:Events/Personal/Dentist visit.md'),
        findsNothing,
        reason: 'an event, not its note too',
      );
      for (final id in ['all', 'names', 'texts', 'note', 'image', 'todos', 'events']) {
        expect(_key('command-filter-$id'), findsOneWidget, reason: id);
      }

      // One kind of file; then where it was found.
      await tester.ensureVisible(_key('command-filter-image')); // the buttons slide
      await tester.pump();
      await tester.tap(_key('command-filter-image'));
      await settle(tester);
      expect(_key('quick-switcher:Pictures/Dentist.png'), findsOneWidget);
      expect(_key('quick-switcher:Dentists.md'), findsNothing);
      await tester.ensureVisible(_key('command-filter-texts'));
      await tester.pump();
      await tester.tap(_key('command-filter-texts'));
      await settle(tester);
      expect(_key('quick-switcher-hit:Notes/Bills.md'), findsOneWidget);
      expect(_key('quick-switcher:Pictures/Dentist.png'), findsNothing);

      await _type(tester, '');
      expect(find.text('Recent').hitTestable(), findsOneWidget, reason: 'cleared: the page again');
      await _type(tester, 'new note');
      expect(find.textContaining('No results for'), findsOneWidget, reason: 'no commands');
      await closeApp(tester);
    },
  );

  testWidgets('its × leaves the search: the keyboard, the words, then itself', (tester) async {
    await pumpCalendar(tester, files: _files, preferences: {'screen': 'notes'});
    await settle(tester);
    final field = tester.getRect(_key('home-search'));
    expect(_key('search-leave'), findsNothing);
    for (final words in ['', 'bills']) {
      await tester.tap(_key('home-search'));
      await settle(tester);
      if (words.isNotEmpty) await _type(tester, words);
      await tester.tap(_key('search-leave'));
      await settle(tester);
      expect(tester.testTextInput.isVisible, isFalse);
      expect(find.text('Recent').hitTestable(), findsOneWidget);
      expect(_key('search-leave'), findsNothing);
      expect(tester.getRect(_key('home-search')), field, reason: 'as wide as before');
    }
    await closeApp(tester);
  });

  testWidgets('the field’s icon and words stand over the rows’, those of what is found too', (tester) async {
    await pumpCalendar(tester, files: _files, preferences: {'screen': 'notes'});
    await settle(tester);
    ({double icon, double words}) at(Finder row, String words) => (
      icon: tester.getRect(find.descendant(of: row, matching: find.byType(Icon)).first).left,
      words: tester
          .getRect(find.descendant(of: row, matching: find.text(words, findRichText: true)).first)
          .left,
    );
    final field = at(_key('home-search'), 'Search');
    final hint = tester.widget<Text>(find.descendant(of: _key('home-search'), matching: find.text('Search')));
    expect(hint.style?.letterSpacing, 0, reason: 'spaced as the rows are, not as Material’s fields');
    final trash = at(_key('sidebar-trash'), 'Trash');
    expect(field.icon, closeTo(trash.icon, 0.5));
    expect(field.words, closeTo(trash.words, 0.5));
    await tester.tap(_key('home-search'));
    await _type(tester, 'bills');
    final found = at(_key('quick-switcher:Notes/Bills.md'), 'Bills');
    expect(found.icon, closeTo(field.icon, 0.5));
    expect(found.words, closeTo(field.words, 0.5));
    await closeApp(tester);
  });

  testWidgets('the field stays over the page as it scrolls', (tester) async {
    await pumpCalendar(tester, files: _files, preferences: {'screen': 'notes'});
    await settle(tester);
    final field = tester.getRect(_key('home-search'));
    await tester.drag(_key('home-page'), const Offset(0, -300));
    await settle(tester);
    expect(tester.getRect(_key('home-search')), field);
    expectHittable(tester, _key('home-search'));
    await closeApp(tester);
  });

  testWidgets('Android’s Back clears the search first', (tester) async {
    await _open(tester);
    await _type(tester, 'bills');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(_key('quick-switcher:Notes/Bills.md'), findsNothing);
    expect(find.text('Recent').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a note opens; ↵ takes the first row', (tester) async {
    await _open(tester);
    await _type(tester, 'bills');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await settle(tester);
    expect(workspaceOf(tester).activeTab.destination.path, VaultPath('Notes/Bills.md'));
    expect(tester.testTextInput.isVisible, isFalse);
    // Back on Home: what was found is still there, as in the sidebar, and no keyboard.
    await tester.tap(_key('tab-back'));
    await settle(tester);
    expect(_key('quick-switcher:Notes/Bills.md').hitTestable(), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
    await closeApp(tester);
  });

  testWidgets('an event opens on the Calendar, a to-do on To-do', (tester) async {
    await _open(tester);
    await _type(tester, 'dentist');
    await tester.ensureVisible(_key('command-filter-events'));
    await tester.pump();
    await tester.tap(_key('command-filter-events'));
    await settle(tester);
    await tester.tap(_key('search-event:Events/Personal/Dentist visit.md'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(container(tester).read(appScreenProvider), AppScreen.calendar);
    expect(find.text('Dentist visit'), findsWidgets);
    expect(find.byKey(const Key('app-sheet')), findsOneWidget, reason: 'its details');
    await closeApp(tester);
  });

  testWidgets('a to-do opens on To-do', (tester) async {
    await _open(tester);
    await _type(tester, 'call');
    await tester.tap(find.descendant(of: _page, matching: find.text('Call the dentist')));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 600));
    await settle(tester);
    expect(container(tester).read(appScreenProvider), AppScreen.todo);
    expect(find.byKey(const Key('app-sheet')), findsOneWidget, reason: 'its panel');
    await closeApp(tester);
  });
}
