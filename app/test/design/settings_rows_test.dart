// Settings rows on forui's tiles (internal FORUI F7, L14): a section is a tile group whose plain
// children get a tile of their own; a switch row flips once whether the row or the switch is
// tapped; a choice row opens its list and reports the one picked.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: SingleChildScrollView(padding: const EdgeInsets.all(24), child: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a section: its heading and footnote around a tile group; a plain child gets a tile', (
    tester,
  ) async {
    await _pump(
      tester,
      SettingsSection(
        title: 'Sync',
        footer: 'Every 30 seconds.',
        children: [
          SettingsValue(title: 'Branch', value: 'main', key: const Key('row')),
          const Text('A note in the section', key: Key('plain')),
        ],
      ),
    );
    expect(find.text('Sync'), findsOneWidget);
    expect(find.text('Every 30 seconds.'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(TileGroup), matching: find.byKey(const Key('row'))),
      findsOneWidget,
    );
    expect(find.ancestor(of: find.byKey(const Key('plain')), matching: find.byType(FTile)), findsOneWidget);
    expect(find.text('main'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(SettingsSection), matching: find.byType(Scrollable)),
      findsNothing,
      reason: 'a plain box, not a scroll view of its own (internal 1040)',
    );
  });

  testWidgets('a section with no rows: only its words', (tester) async {
    await _pump(tester, const SettingsSection(title: 'Key', footer: 'None yet.', children: []));
    expect(find.text('Key'), findsOneWidget);
    expect(find.text('None yet.'), findsOneWidget);
    expect(find.byType(TileGroup), findsNothing);
  });

  testWidgets('a switch row flips once from the row or the switch; off without onChanged', (tester) async {
    var value = false;
    final changes = <bool>[];
    Widget row(bool enabled) => StatefulBuilder(
      builder: (context, setState) => SettingsSwitch(
        key: const Key('row'),
        switchKey: const Key('switch'),
        title: 'Sync on Cellular',
        value: value,
        onChanged: enabled
            ? (v) => setState(() {
                changes.add(v);
                value = v;
              })
            : null,
      ),
    );
    await _pump(tester, row(true));
    await tester.tap(find.text('Sync on Cellular'));
    await tester.pumpAndSettle();
    expect(changes, [true]);
    await tester.tap(find.byKey(const Key('switch')));
    await tester.pumpAndSettle();
    expect(changes, [true, false], reason: 'the switch itself: one change, not the row’s too');
    expect(tester.widget<AppSwitch>(find.byKey(const Key('switch'))).value, isFalse);

    await _pump(tester, row(false));
    await tester.tap(find.text('Sync on Cellular'));
    await tester.pumpAndSettle();
    expect(changes, [true, false]);
  });

  testWidgets('a choice row: its value at the end, the list in a menu, the pick reported', (tester) async {
    var value = 'Small';
    final picks = <String>[];
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SettingsChoice<String>(
          id: 'width',
          title: 'Width',
          value: value,
          values: const ['Small', 'Medium', 'Large'],
          label: (v) => v,
          onChanged: (v) => setState(() {
            picks.add(v);
            value = v;
          }),
        ),
      ),
    );
    expect(find.descendant(of: find.byKey(const Key('width')), matching: find.text('Small')), findsOneWidget);
    await tester.tap(find.byKey(const Key('width')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('width-2')));
    await tester.pumpAndSettle();
    expect(picks, ['Large']);
    expect(find.byKey(const Key('width-2')), findsNothing, reason: 'the menu closes');
    expect(find.descendant(of: find.byKey(const Key('width')), matching: find.text('Large')), findsOneWidget);

    // The chosen row again: nothing changes.
    await tester.tap(find.byKey(const Key('width')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('width-2')));
    await tester.pumpAndSettle();
    expect(picks, ['Large']);
  });
}
