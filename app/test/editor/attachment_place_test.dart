// A file dropped into a note goes to an `attachments` folder next to the note (internal 1227). Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
