// A phone's Home keeps its place: back from a note, it stays where it was left, not moving to its
// top by itself.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

const _phone = Size(390, 844);

Finder _key(String key) => find.byKey(Key(key));

void main() {
  testWidgets('back from a note, Home stays where it was', (tester) async {
    final notes = {
      for (var i = 0; i < 60; i++) 'Note ${i.toString().padLeft(2, '0')}.md': '# Note $i\n\nText.',
    };
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), size: _phone);
    await tester.pumpAndSettle();
    final home = find.descendant(of: _key('home-page'), matching: find.byType(Scrollable)).first;
    ScrollPosition position() => tester.state<ScrollableState>(home).position;
    await tester.scrollUntilVisible(find.text('Note 30'), 300, scrollable: home);
    await tester.pumpAndSettle();
    final left = position().pixels;
    final row = tester.getTopLeft(find.text('Note 30')).dy;
    expect(left, greaterThan(600));

    await tester.tap(find.text('Note 30'));
    await tester.pumpAndSettle();
    expect(_key('home-page'), findsNothing);
    await tester.tap(_key('tab-back'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    expect(position().pixels, moreOrLessEquals(left, epsilon: 1));
    expect(find.text('Note 30').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Note 30')).dy,
      moreOrLessEquals(row, epsilon: 1),
      reason: 'the same rows in view',
    );
  });
}
