// A note's name renamed in place (NameField, internal 1167): a new note opens
// with "Untitled" selected in its name (the page's large title), a canvas's in the header's crumb; typing names
// it, leaving keeps it; a tap on an open note's name renames it too (links follow), Escape puts
// it back; a read-only vault shows only words. Mock files in memory.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import 'support.dart';

const _notes = {'Ideas.md': '# Ideas\n\nSee [[Plan]].', 'Plan.md': 'The plan.'};
const _phone = Size(390, 844), _wide = Size(1100, 800);

Finder _key(String k) => find.byKey(Key(k));
Finder _edit(Finder name) => find.descendant(of: name, matching: find.byType(EditableText));
EditableText _field(WidgetTester tester, Finder name) => tester.widget<EditableText>(_edit(name));

/// Lets the vault's listing catch up after a change (it waits for a burst to end).
Future<void> _relisted(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
}

Future<bool> _exists(WidgetTester tester, String path) => sessionOf(tester).vault.exists(VaultPath(path));

/// [name]'s field focused with all its words selected.
void _selectedAll(WidgetTester tester, Finder name, String words) {
  final field = _field(tester, name);
  expect(field.focusNode.hasFocus, isTrue);
  expect(field.controller.selection, TextSelection(baseOffset: 0, extentOffset: words.length));
}

void main() {
  final title = _key('note-heading-title'), crumb = _key('crumb-page');

  testWidgets("a phone's new note: its name selected; typed, Return names it", (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _phone);
    await newFromHome(tester, 'note');
    await _relisted(tester);
    _selectedAll(tester, title, 'Untitled');
    expect(_key('rename-dialog'), findsNothing);
    await tester.enterText(_edit(title), 'Groceries');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _relisted(tester);
    expect(await _exists(tester, 'Groceries.md'), isTrue);
    expect(await _exists(tester, 'Untitled.md'), isFalse);
    expect(nameShown(tester, title), 'Groceries');
    expect(_field(tester, title).focusNode.hasFocus, isFalse);
    await closeApp(tester);
  });

  testWidgets('a name typed and the page closed at once: the note has it', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _phone);
    await newFromHome(tester, 'note');
    await _relisted(tester);
    await tester.enterText(_edit(title), 'Groceries');
    await tester.binding.handlePopRoute();
    await _relisted(tester);
    expect(title, findsNothing);
    expect(await _exists(tester, 'Groceries.md'), isTrue);
    expect(await _exists(tester, 'Untitled.md'), isFalse);
    await closeApp(tester);
  });

  testWidgets('a new note left without a name stays Untitled', (tester) async {
    await pumpNoteDuo(tester, await hostWith(_notes), alphaOpen(), size: _phone);
    await newFromHome(tester, 'note');
    await _relisted(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await _relisted(tester);
    expect(await _exists(tester, 'Untitled.md'), isTrue);
    expect(nameShown(tester, title), 'Untitled');
    await closeApp(tester);
  });

  testWidgets(
    "with room: a canvas's name in the path, a click away from a field; Escape puts it back, Return "
    'renames (links follow)',
    (tester) async {
      await pumpNoteDuo(
        tester,
        await hostWith({'Ideas.md': 'See [[Plan.canvas]].', 'Plan.canvas': '{}'}),
        alphaOpen(),
        size: _wide,
      );
      tabsOf(tester).open(CanvasDestination(VaultPath('Plan.canvas')));
      await tester.pumpAndSettle();
      expect(_edit(crumb), findsNothing, reason: 'words, so a swipe scrolls the path');
      await tester.tap(crumb);
      await tester.pumpAndSettle();
      _selectedAll(tester, crumb, 'Plan');
      await tester.enterText(_edit(crumb), 'Roadmap');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await _relisted(tester);
      expect(nameShown(tester, crumb), 'Plan');
      expect(await _exists(tester, 'Plan.canvas'), isTrue);

      await tester.tap(crumb);
      await tester.pumpAndSettle();
      await tester.enterText(_edit(crumb), 'Roadmap');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _relisted(tester);
      expect(await _exists(tester, 'Roadmap.canvas'), isTrue);
      expect(await sessionOf(tester).vault.readText(VaultPath('Ideas.md')), contains('[[Roadmap.canvas]]'));
      expect(nameShown(tester, crumb), 'Roadmap');
      await closeApp(tester);
    },
  );

  testWidgets('a read-only vault: the name is words only', (tester) async {
    const picked = VaultRecord(id: 'a', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    final store = MemoryVaultRegistryStore(const VaultList([picked], 'a'));
    await pumpNoteDuo(tester, await hostWith(_notes), store, size: _phone);
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    expect(nameShown(tester, title), 'Plan');
    expect(_edit(title), findsNothing);
    await closeApp(tester);
  });
}
