// The note view in the app on a fake vault: editing saves through the vault, the tabs showing
// a note share one document (and its undo), closing the last one saves, and a picked folder
// opens read-only.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/services/services.dart';
import 'package:obsidian_md/obsidian_md.dart' show InsertNewline;
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'support.dart' show backspace, insert, send, typeKeys;

const plan = '# Plan\n\nFirst step.\n- one\n';

NoteEditorState editorOf(WidgetTester t) => t.state<NoteEditorState>(find.byType(NoteEditor));

Future<String> saved(FakeVaultHost host, String id, String path) async =>
    utf8.decode(await host.files[id]!.read(path));

Future<void> tapAndType(WidgetTester t, String text, String typed) async {
  await t.tap(find.text(text, findRichText: true));
  await t.pump();
  final e = editorOf(t);
  e.select(TextSel.collapsed(e.doc.text.indexOf(text) + text.length));
  await t.pump();
  await typeKeys(t, e, typed);
}

void main() {
  testWidgets('typing in a note saves it through the vault after a pause', (t) async {
    final host = await hostWith({'Plan.md': plan});
    await pumpNoteDuo(t, host, alphaOpen());
    tabsOf(t).open(note('Plan.md'));
    await t.pumpAndSettle();
    await tapAndType(t, 'First step.', ' Then more');
    expect(await saved(host, 'a', 'Plan.md'), plan);
    await t.pump(const Duration(seconds: 1));
    expect(await saved(host, 'a', 'Plan.md'), plan.replaceFirst('First step.', 'First step. Then more'));
    await closeApp(t);
  });

  testWidgets('two tabs on one note share its document; the last one closed saves', (t) async {
    final host = await hostWith({'Plan.md': plan, 'Other.md': '# Other'});
    await pumpNoteDuo(t, host, alphaOpen());
    tabsOf(t).open(note('Plan.md'));
    await t.pumpAndSettle();
    final first = editorOf(t).document;
    tabsOf(t).openInNewTab(note('Plan.md'));
    await t.pumpAndSettle();
    expect(editorOf(t).document, same(first));
    await tapAndType(t, 'one', '!');
    final e = editorOf(t);
    await send(t, e, insert(e, '\n'));
    expect(first.doc.text, '# Plan\n\nFirst step.\n- one!\n- \n');
    // The other tab: the same text, and its undo undoes the list item.
    tabsOf(t).activateTab(1);
    await t.pumpAndSettle();
    expect(first.undo(), isTrue);
    expect(first.doc.text, '# Plan\n\nFirst step.\n- one!\n');
    // Both tabs go elsewhere before the save delay: the document goes and saves.
    tabsOf(t).open(note('Other.md'));
    tabsOf(t).activateTab(2);
    tabsOf(t).open(note('Other.md'));
    await t.pumpAndSettle();
    expect(await saved(host, 'a', 'Plan.md'), '# Plan\n\nFirst step.\n- one!\n');
    await closeApp(t);
  });

  testWidgets('the Return and Backspace rules run through the app’s editor', (t) async {
    final host = await hostWith({'Plan.md': plan});
    await pumpNoteDuo(t, host, alphaOpen());
    tabsOf(t).open(note('Plan.md'));
    await t.pumpAndSettle();
    await tapAndType(t, 'one', '');
    final e = editorOf(t);
    await send(t, e, insert(e, '\n'));
    await typeKeys(t, e, 'two');
    expect(e.doc.text, '# Plan\n\nFirst step.\n- one\n- two\n');
    e.select(TextSel.collapsed(e.doc.text.indexOf('two')));
    await t.pump();
    await send(t, e, backspace(e));
    expect(e.doc.text, '# Plan\n\nFirst step.\n- one\ntwo\n');
    await closeApp(t);
  });

  testWidgets('a picked folder opens read-only: no keyboard, nothing written', (t) async {
    const picked = VaultRecord(id: 'p', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm');
    final host = FakeVaultHost();
    final fs = host.files['p'] = MemoryFileSystem();
    await fs.write('Plan.md', utf8.encode(plan));
    await pumpNoteDuo(t, host, MemoryVaultRegistryStore(const VaultList([picked], 'p')));
    tabsOf(t).open(note('Plan.md'));
    await t.pumpAndSettle();
    await t.tap(find.text('First step.', findRichText: true));
    await t.pump();
    final e = editorOf(t);
    expect(e.document.canEdit, isFalse);
    expect(e.ime.attached, isFalse);
    expect(e.document.run(const InsertNewline()), isFalse);
    await t.pump(const Duration(seconds: 1));
    expect(await saved(host, 'p', 'Plan.md'), plan);
    await closeApp(t);
  });
}
