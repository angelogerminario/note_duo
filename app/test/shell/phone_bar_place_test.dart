// A phone's bar of screens stays in one place, centred, on Home, To-do and Calendar (its
// buttons moved aside on the screens with ☰).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/calendar/support.dart' show settle;
import 'support.dart';

Finder _key(String key) => find.byKey(Key(key));

void main() {
  testWidgets('the bar keeps its place, centred, on every screen', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    final places = {'Home': tester.getRect(_key('screen-bar'))};
    for (final (screen, key) in [
      ('To-do', 'nav-todo'),
      ('Calendar', 'nav-calendar'),
      ('Home again', 'nav-notes'),
    ]) {
      await tester.tap(_key(key));
      await settle(tester);
      places[screen] = tester.getRect(_key('screen-bar'));
    }
    final home = places['Home']!;
    expect(home.center.dx, moreOrLessEquals(width / 2, epsilon: 1), reason: 'centred');
    for (final MapEntry(key: screen, value: rect) in places.entries) {
      expect(rect.left, moreOrLessEquals(home.left, epsilon: 0.5), reason: screen);
    }
  });
}
