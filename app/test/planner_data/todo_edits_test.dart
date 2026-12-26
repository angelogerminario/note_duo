// To-do.md through its open note (internal 891: one set of to-dos): the To-do screen's and the
// calendar's changes are edits of the same NoteDocument a tab shows, one undo step each, saved
// as typing is; a vault without the note gets it with its first to-do. Mock files in memory.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/planner_data/planner_data.dart';
import 'package:obsidian_md/obsidian_md.dart' show LocalDate, TaskPriority;
import 'package:planner/planner.dart';
import 'package:vault/vault.dart';

import '../refusing_file_system.dart';
import 'support.dart';

const _todo = '''## Inbox

- [ ] Call the bank 📅 2026-11-30
- [ ] Pick up the parcel ⏫
    📍 Post office

## Home

- [x] Fix the tap ✅ 2026-11-27
''';

void main() {
  final today = DateTime(2026, 11, 29, 10);

  test('a vault without To-do.md gets it, with an Inbox, at its first to-do', () async {
    final (c, session) = await plannerVault({'Plan.md': '# Plan'});
    expect((await until(c, todoFileProvider, (f) => f != null))!.lists, isEmpty);
    await c.read(todoEditsProvider)!.add('Buy milk', due: const LocalDate(2026, 12, 1));
    expect(await session.vault.readText(todoNotePath), '## Inbox\n\n- [ ] Buy milk 📅 2026-12-01\n');
    // The note opens when it appears; the screens read it.
    final file = await until(c, todoFileProvider, (f) => f != null && f.all.isNotEmpty);
    expect(file!.all.single.title, 'Buy milk');
  });

  test('ticking edits the open note: one undo step, the day it was done, saved', () async {
    final (c, session) = await plannerVault(
      {todoPath: _todo},
      overrides: [clockProvider.overrideWithValue(() => today)],
    );
    final file = (await until(c, todoFileProvider, (f) => f != null && f.all.isNotEmpty))!;
    final edits = c.read(todoEditsProvider)!;
    edits.toggle(file.all.first);
    final document = c.read(todoDocumentProvider).requireValue!;
    expect(document.doc.text, contains('- [x] Call the bank 📅 2026-11-30 ✅ 2026-11-29\n'));
    expect(document.history.canUndo, isTrue);
    await document.flush();
    expect(await session.vault.readText(todoNotePath), document.doc.text);
    // The screens read the new text.
    final now = await until(c, todoFileProvider, (f) => f!.all.first.done);
    expect(now!.all.first.doneOn, const LocalDate(2026, 11, 29));
  });

  test('a to-do changed meanwhile (a sync, the note tab) is left alone', () async {
    final (c, _) = await plannerVault({todoPath: _todo});
    final file = (await until(c, todoFileProvider, (f) => f != null && f.all.isNotEmpty))!;
    final document = c.read(todoDocumentProvider).requireValue!;
    final edits = c.read(todoEditsProvider)!;
    final bank = file.all.first;
    // Typed in the note's tab: the line isn't what the screen read any more.
    final at = document.doc.text.indexOf('the bank');
    document.apply(DocEdit(at, at + 'the bank'.length, 'Dana', TextSel.collapsed(at + 4)));
    final before = document.doc.text;
    edits.toggle(bank);
    edits.delete(bank);
    expect(document.doc.text, before);
  });

  test('lists and details: added, renamed, moved, deleted, each one edit', () async {
    final (c, _) = await plannerVault({todoPath: _todo});
    final document = (await until(c, todoDocumentProvider, (d) => d.value != null)).requireValue!;
    final edits = c.read(todoEditsProvider)!;
    TodoFile file() => TodoFile(document.doc.text);
    await edits.addList('Errands');
    expect(file().lists.map((l) => l.title), ['Inbox', 'Home', 'Errands']);
    edits.move(file().all.first, file().lists[2]);
    expect(file().lists[2].items.single.title, 'Call the bank');
    edits.setPriority(file().lists[2].items.single, TaskPriority.high);
    edits.setDetails(file().lists[2].items.single, place: 'Mill Street 1', notes: 'Ask about the card');
    final bank = file().lists[2].items.single;
    expect((bank.flagged, bank.place, bank.notes), (true, 'Mill Street 1', 'Ask about the card'));
    edits.renameList(file().lists[1], 'House');
    edits.deleteList(file().lists[0]);
    expect(file().lists.map((l) => l.title), ['House', 'Errands']);
    // A stale list is left alone.
    final house = file().lists[0];
    edits.renameList(house, 'Flat');
    edits.renameList(house, 'Cottage');
    expect(file().lists.map((l) => l.title), ['Flat', 'Errands']);
  });

  test('a first to-do after the note appeared meanwhile goes into it', () async {
    final (c, session) = await plannerVault({});
    final edits = c.read(todoEditsProvider)!; // read while there was no note
    await session.vault.writeText(todoNotePath, '## Work\n\n- [ ] Send the report\n');
    await edits.add('Book the room');
    expect(
      await session.vault.readText(todoNotePath),
      '## Work\n\n- [ ] Send the report\n- [ ] Book the room\n',
    );
  });

  test('one edit between what both texts share; never half an emoji; the caret kept', () async {
    final (c, _) = await plannerVault({todoPath: '- [ ] Pay 🔺 rent\n- [ ] Next\n'});
    final document = (await until(c, todoDocumentProvider, (d) => d.value != null)).requireValue!;
    final caret = document.doc.text.indexOf('Next');
    document.select(TextSel.collapsed(caret));
    // 🔺 and 🔼 share their first code unit: the edit takes both of each.
    final change = applyText(document, '- [ ] Pay 🔼 rent\n- [ ] Next\n')!;
    expect((change.removed, change.inserted), ('🔺', '🔼'));
    expect(document.doc.selection, TextSel.collapsed(caret));
    applyText(document, '- [ ] Pay 🔼 the rent\n- [ ] Next\n');
    expect(document.doc.selection, TextSel.collapsed(caret + 4));
    expect(applyText(document, document.doc.text), isNull);
  });

  test('a first to-do when To-do.md can’t be made: said, and not taken', () async {
    final failed = <Object>[];
    final files = RefusingFileSystem(MemoryFileSystem(), (_) => true);
    final edits = TodoEdits(
      vault: Vault(files),
      document: null,
      today: () => DateTime(2026, 11, 30),
      onFailed: (error, _) => failed.add(error),
    );
    expect(await edits.add('Book the room'), isFalse);
    expect(failed.single, isA<VaultIoError>());
    files.refuses = (_) => false;
    expect(await edits.add('Book the room'), isTrue);
    expect(failed, hasLength(1));
  });
}
