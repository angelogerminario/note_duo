// What a page shows when there is nothing in it: the cat, a few words and, where something can be
// made, the button that makes it. Mock files in memory.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(Key(key));

CatEyes _eyes(WidgetTester tester, String page) =>
    tester.widget<CatPicture>(find.descendant(of: _key(page), matching: find.byType(CatPicture))).eyes;

void main() {
  for (final (device, size) in [('a phone', const Size(393, 852)), ('a Mac', const Size(1200, 900))]) {
    testWidgets('$device: a new vault says so on Home, and its button makes the first note', (tester) async {
      await pumpNoteDuo(tester, await hostWith({}), alphaOpen(), size: size);
      expect(find.text('No notes yet'), findsOneWidget);
      expect(find.text('Recent'), findsNothing);
      await tester.tap(_key('home-first-note'));
      await tester.pumpAndSettle();
      expect(workspaceOf(tester).activeTab.destination, isA<NoteDestination>());
      tabsOf(tester).open(Destination.home);
      await tester.pumpAndSettle();
      expect(find.text('No notes yet'), findsNothing);
      expect(find.text('Recent'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('$device: a Trash and a tag with nothing in them', (tester) async {
      await pumpNoteDuo(tester, await hostWith({'Ideas.md': 'x'}), alphaOpen(), size: size);
      expect(find.text('No notes yet'), findsNothing);
      tabsOf(tester).open(const TrashDestination());
      await tester.pumpAndSettle();
      expect(find.text('Trash is empty').hitTestable(), findsOneWidget);
      expect(_eyes(tester, 'trash-empty'), CatEyes.shut);
      tabsOf(tester).open(const TagDestination('garden'));
      await tester.pumpAndSettle();
      expect(find.text('No notes with #garden').hitTestable(), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('a vault that can’t be written offers no note', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    await pumpNoteDuo(tester, await hostWith({}), MemoryVaultRegistryStore(const VaultList([picked], 'a')));
    expect(find.text('No notes yet'), findsOneWidget);
    expect(_key('home-first-note'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a phone’s search that finds nothing shows the cat, looking aside', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'A.md': 'x'}), alphaOpen());
    await tester.enterText(find.byType(EditableText).first, 'zebra');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('No results for “zebra”'), findsOneWidget);
    expect(tester.widget<CatPicture>(find.byType(CatPicture)).eyes, CatEyes.aside);
    await closeApp(tester);
  });
}
