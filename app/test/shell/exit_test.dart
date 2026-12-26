// A desktop's window closing (AppLifecycleListener.onExitRequested): the tabs are written first, and
// the window closes even when that fails (Windows and Linux keep it open on an error, internal 1346).
import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/workspace_screen.dart' show saveBeforeExit;
import 'package:note_duo/workspace/workspace.dart';

import 'support.dart';

void main() {
  final notes = {'A.md': '# A', 'B.md': '# B'};
  const wide = Size(1100, 800);

  testWidgets('closing writes the tabs waiting to be saved, then closes', (tester) async {
    final workspaces = MemoryWorkspaceStore();
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), workspaces: workspaces, size: wide);
    final before = workspaces.saves;
    tabsOf(tester).open(note('B.md'), newTab: true);
    expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(workspaces.saves, before + 1);
    await closeApp(tester);
  });

  test('a save that fails, at once or later, or never ends: closed all the same', () async {
    var saved = false;
    Future<void> save() async => saved = true;
    expect(
      await saveBeforeExit([
        () => throw StateError('the disk refused'),
        save,
        () async => throw StateError('later'),
      ]),
      AppExitResponse.exit,
    );
    expect(saved, isTrue);
    expect(
      await saveBeforeExit([() => Completer<void>().future], limit: const Duration(milliseconds: 10)),
      AppExitResponse.exit,
    );
  });
}
