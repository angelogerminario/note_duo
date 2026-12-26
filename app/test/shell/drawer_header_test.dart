// A phone's drawer (To-do's, the Calendar's sidebar) has the vault where Home has it: on the top
// band's line under the status bar (internal 1166), not lower.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/library_sections.dart' show VaultHeader;

import 'support.dart';

Finder _vault() => find.byType(VaultHeader).hitTestable();

void main() {
  testWidgets("a phone's drawer: the vault on Home's line (internal 1166)", (tester) async {
    tester.view.padding = FakeViewPadding(top: 59 * tester.view.devicePixelRatio);
    addTearDown(tester.view.resetPadding);
    await pumpNoteDuo(tester, await hostWith({'Plan.md': '# Plan\n'}), alphaOpen());
    final home = tester.getCenter(_vault()).dy;
    expect(home, greaterThan(59), reason: 'under the status bar');

    await tester.tap(find.byKey(const Key('nav-todo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-sidebar')));
    await tester.pumpAndSettle();
    final drawer = find.descendant(of: find.byKey(const Key('sidebar')), matching: _vault());
    expect(drawer, findsOneWidget);
    expect(tester.getCenter(drawer).dy, moreOrLessEquals(home, epsilon: 0.5));
  });
}
