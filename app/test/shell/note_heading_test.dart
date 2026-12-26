// A note opens with its name large (internal 1061, 1072): always its name, as Obsidian's inline
// title. On a phone one plain line under it: its folder and when it was edited; a computer's bar over
// the page says both.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:theme_files/theme_files.dart';

import '../layout_rules.dart';
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));

void main() {
  final notes = {'Projects/Plan.md': 'First step.', 'Ideas.md': '# Ideas\n\nA list.'};

  testWidgets('a phone’s note: its name large, its folder and when it was edited; the folder opens on '
      'Home, the sidebar’s page', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(390, 844));
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(nameShown(tester, _key('note-heading-title')), 'Plan');
    expect(
      find.descendant(of: _key('note-folder'), matching: find.textContaining('Projects · Edited ')),
      findsOneWidget,
    );
    expectHittable(tester, _key('note-folder'));
    expect(
      tester.getRect(_key('note-heading-title')).bottom,
      lessThanOrEqualTo(tester.getRect(find.textContaining('First step.')).top),
      reason: 'over the text',
    );

    await tester.tap(_key('note-folder'));
    await tester.pumpAndSettle();
    expect(
      workspaceOf(tester).current,
      isA<HomeDestination>(),
      reason: 'Home is the sidebar (internal 1179)',
    );
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('sidebar-file-Projects/Plan.md')),
      200,
      scrollable: find.descendant(of: _key('home-page'), matching: find.byType(Scrollable)).first,
    );
    expect(
      find.byKey(const ValueKey('sidebar-file-Projects/Plan.md')),
      findsOneWidget,
      reason: 'its folder open in the tree',
    );
    await closeApp(tester);
  });

  testWidgets('a note opening with its name as a heading has its name too, the line under it', (
    tester,
  ) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(390, 844));
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(nameShown(tester, _key('note-heading-title')), 'Ideas');
    expect(
      find.descendant(of: _key('note-folder'), matching: find.textContaining('Alpha · ')),
      findsOneWidget,
      reason: 'the vault for a note at its top',
    );
    expect(
      tester.getRect(_key('note-heading-title')).bottom,
      lessThanOrEqualTo(tester.getRect(_key('note-folder')).top + 1),
      reason: 'the name over the line',
    );
    await closeApp(tester);
  });

  testWidgets('a computer: the name over the text; its folders and when it was edited in the bar, the '
      'name only once', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 900));
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(nameShown(tester, _key('note-heading-title')), 'Plan');
    expect(_key('note-folder'), findsNothing);
    Finder inBar(Finder what) => find.descendant(of: _key('page-bar'), matching: what);
    expect(inBar(find.text('Alpha')), findsOneWidget);
    expect(inBar(find.text('Projects')), findsOneWidget);
    expect(inBar(find.text('Plan')), findsNothing);
    expect(inBar(find.textContaining('Edited ')), findsOneWidget);
    expect(find.textContaining('Edited '), findsOneWidget);
    expect(
      tester.getRect(_key('note-heading-title')).bottom,
      lessThanOrEqualTo(tester.getRect(find.textContaining('First step.')).top),
      reason: 'over the text',
    );
    await closeApp(tester);
  });

  testWidgets('a narrow bar leaves out when the note was edited, not the path', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(720, 900));
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Edited '), findsNothing);
    expect(find.descendant(of: _key('page-bar'), matching: find.text('Projects')), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('“Edited” goes on counting while the note is open', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: const Size(1100, 900));
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    Element text() => tester.element(find.textContaining('Edited '));
    final before = text().widget;
    await tester.pump(const Duration(minutes: 1));
    expect(text().widget, isNot(same(before)));
    await closeApp(tester);
  });

  test('the bar’s words can be read in every built-in theme, on the side you aren’t in too', () {
    for (final theme in builtinThemes) {
      for (final brightness in Brightness.values) {
        final options = ThemeOptions(theme: 'builtin:${theme.id}'),
            tokens = DuoTokens(
              appTheme(options, brightness, TargetPlatform.macOS),
              look: resolveTheme(options, const VaultThemes()),
            );
        for (final ground in [tokens.pageBar, tokens.idleTab]) {
          double read(Color c) => contrastOf(c.toARGB32(), ground.toARGB32());
          expect(read(tokens.barMuted), greaterThanOrEqualTo(4.5), reason: '${theme.id} ${brightness.name}');
          expect(read(tokens.barText), greaterThanOrEqualTo(6), reason: '${theme.id} ${brightness.name}');
        }
      }
    }
  });
}
