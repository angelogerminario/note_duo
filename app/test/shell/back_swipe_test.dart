// A phone's page swiped away from its middle (iOS): a note goes back, a canvas keeps the drag for
// itself.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import 'support.dart';

Future<void> _swipe(WidgetTester tester) async {
  await tester.timedDragFrom(const Offset(120, 420), const Offset(260, 0), const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a note goes back, a canvas doesn’t', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({
        'Ideas.md': 'One line of text.\n\nAnother one.\n',
        'Board.canvas': '{"nodes":[],"edges":[]}',
      }),
      alphaOpen(),
      size: const Size(393, 852),
    );
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    expect(pageTitle(tester), 'Ideas');
    await _swipe(tester);
    expect(workspaceOf(tester).activeTab.destination, isA<HomeDestination>());

    tabsOf(tester).open(CanvasDestination(VaultPath('Board.canvas')));
    await tester.pumpAndSettle();
    await _swipe(tester);
    expect(workspaceOf(tester).activeTab.destination, isNot(isA<HomeDestination>()));
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
