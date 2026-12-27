// A file dropped into a note goes to an `attachments` folder next to the note (internal 1227). Mock files.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/note_editor.dart';

import '../platform/external_drop_test.dart' show pngDrop, sendDrop;
import '../shell/support.dart';

void main() {
  testWidgets('a picture dropped into a note is saved in an attachments folder beside it', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Projects/Plan.md': 'First step.\n', 'Top.md': 'x'}),
      alphaOpen(),
      size: const Size(1100, 900),
    );
    tabsOf(tester).open(note('Projects/Plan.md'));
    await tester.pumpAndSettle();
    await sendDrop(tester, 'drop', pngDrop(tester.getCenter(find.text('First step.', findRichText: true))));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final paths = [for (final i in await sessionOf(tester).vault.allItems()) i.path.value];
    expect(
      paths.where((p) => p.startsWith('Projects/attachments/Pasted image ') && p.endsWith('.png')),
      hasLength(1),
    );
    expect(paths.where((p) => p.startsWith('attachments/')), isEmpty, reason: 'not the root’s');
    await closeApp(tester);
  });

  testWidgets('a row of the file list dragged over a note marks the line it goes under', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plan.md': 'First step.\n\nSecond step.\n', 'Trip.md': 'x'}),
      alphaOpen(),
      size: const Size(1100, 900),
    );
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    final line = tester.getCenter(find.text('First step.', findRichText: true));
    final drag = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('sidebar-file-Trip.md'))),
      kind: PointerDeviceKind.mouse,
    );
    await drag.moveBy(const Offset(0, 20));
    await tester.pump();
    await drag.moveTo(line);
    await tester.pump();
    await drag.moveBy(const Offset(2, 0));
    await tester.pump();
    final editor = tester.state<NoteEditorState>(find.byType(NoteEditor));
    expect(editor.dropLine.mark, isNotNull);
    await drag.up();
    await tester.pumpAndSettle();
    expect(editor.dropLine.mark, isNull);
    expect(editor.doc.text, 'First step.\n\n![[Trip]]\n\nSecond step.\n');
    await closeApp(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
