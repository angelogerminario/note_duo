// Simulator only (scripts/test-ui.sh) — never run against a real vault. A Kanban board
// on the test vault (mock files only; with `--dart-define=SHOTS=true`, a picture of each step):
// Home, the test vault's board on its lanes, a card held near the edge (the lanes scroll) and
// dropped into Done (checked), a card's menu, the board's text.
import 'dart:io';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/kanban/lane_view.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets("the test vault's board: its lanes, a card dragged into Done, a card's menu", (tester) async {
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
    ProviderContainer container() => ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));

    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await showPage(tester);
    await pumpUntilIndexed(tester, await mockFileCount());
    await pumpUntil(tester, homeNew);
    await tester.pumpAndSettle();
    await shot(tester, 'home-tiles');

    const path = 'Demo/Kanban.md';
    container().read(workspaceProvider.notifier).open(NoteDestination(VaultPath(path)));
    await pumpUntil(tester, find.byKey(const Key('board-page')));
    await tester.pumpAndSettle();
    expect(find.text('3 lanes · 9 cards'), findsOneWidget);
    await shot(tester, 'board');

    // Held near the window's right edge, the lanes scroll; dropped into Done, it is checked.
    final from = tester.getCenter(find.byKey(const ValueKey('board-card-0-0')));
    final gesture = await tester.startGesture(from);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(12, 4));
    await tester.pump();
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await gesture.moveTo(Offset(width - 8, from.dy));
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await shot(tester, 'board-drag-edge');
    // Off the edge, the lanes stop (their speed follows the frames: where Done ends up varies);
    // then under Done's last card (a phone's lane has no Add Card there, internal 1206).
    await gesture.moveTo(Offset(width / 2, from.dy));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final lastCard = find.byKey(const ValueKey('board-card-2-1'));
    final last = tester.getRect(lastCard);
    expect(last.center.dx, inInclusiveRange(0, width), reason: 'Done in view');
    // Inside the lane, which ends a little under its last card.
    final lane = tester.getRect(find.ancestor(of: lastCard, matching: find.byType(LaneView)));
    await gesture.moveTo(Offset(last.center.dx, (last.bottom + lane.bottom) / 2));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -4));
    await tester.pump();
    await shot(tester, 'board-drop-place');
    await gesture.up();
    await tester.pumpAndSettle();
    final text = container().read(openVaultProvider).value!.documents.openText(VaultPath(path))!;
    expect(text, contains('- [x] Hold a card, then drag it to another lane\n\n\n***'));
    await shot(tester, 'board-dropped');

    await tester.longPress(find.byKey(const ValueKey('board-card-2-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('board-card-archive')), findsOneWidget);
    await shot(tester, 'board-card-menu');
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('board-lane-menu-2')));
    await tester.pumpAndSettle();
    await shot(tester, 'board-lane-menu');
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
  });
}
