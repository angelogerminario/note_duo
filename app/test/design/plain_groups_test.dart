// The plain groups (internal 1040): forui's frames of rows with no scroll view inside, so a
// drag that starts on a row scrolls the page; a tap on a row still reaches it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

const _page = Key('page');

/// [group] between tall boxes in a page that scrolls.
Future<void> _pump(WidgetTester tester, Widget group) async {
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: SingleChildScrollView(
          key: _page,
          padding: const EdgeInsets.all(24),
          child: Column(children: [const SizedBox(height: 300), group, const SizedBox(height: 1200)]),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

double _pageOffset(WidgetTester tester) =>
    tester.state<ScrollableState>(find.byType(Scrollable).first).position.pixels;

void main() {
  for (final (name, group, row) in [
    (
      'tile group',
      (List<String> taps) => TileGroup(
        label: const Text('Sync'),
        children: [
          for (final i in [0, 1, 2])
            FTile(key: Key('row-$i'), title: Text('Row $i'), onPress: () => taps.add('row-$i')),
        ],
      ),
      FTile,
    ),
    (
      'item group',
      (List<String> taps) => ItemGroup(
        children: [
          for (final i in [0, 1, 2])
            FItem(key: Key('row-$i'), title: Text('Row $i'), onPress: () => taps.add('row-$i')),
        ],
      ),
      FItem,
    ),
  ]) {
    testWidgets('a $name: no scroll view inside; a tap reaches a row; a drag from a row scrolls the page', (
      tester,
    ) async {
      final taps = <String>[];
      await _pump(tester, group(taps));
      expect(find.byType(row), findsNWidgets(3));
      expect(find.byType(Scrollable), findsOneWidget, reason: 'the page’s only');

      expect(find.byKey(const Key('row-1')).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(const Key('row-1')));
      await tester.pumpAndSettle();
      expect(taps, ['row-1']);

      await tester.drag(find.byKey(const Key('row-0')), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(_pageOffset(tester), greaterThan(150), reason: 'the page moved with the finger');
      expect(taps, ['row-1'], reason: 'a drag is no tap');
    });
  }
}
