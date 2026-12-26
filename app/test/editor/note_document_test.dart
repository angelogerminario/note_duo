import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:sync/sync.dart' show IncomingResult, TextMerge;
import 'package:vault/vault.dart';

import '../refusing_file_system.dart';

// The open note on a vault in memory, in real time (a short save delay).

final path = VaultPath('Notes/Day.md');
const note = '# Day\n\nFirst line\n- item\n';
const delay = Duration(milliseconds: 40);

late MemoryFileSystem fs;
late Vault vault;
final writes = <VaultPath>[];

Future<NoteDocument> open({String text = note, bool readOnly = false, FileSystem? on}) async {
  fs = MemoryFileSystem();
  await fs.createFolder('Notes');
  await fs.write(path.toString(), utf8.encode(text));
  vault = Vault(on ?? fs, pollInterval: const Duration(hours: 1));
  writes.clear();
  vault.changes.listen((c) {
    if (c case VaultModified(:final path) || VaultCreated(:final path)) writes.add(path);
  });
  await vault.pollNow();
  return NoteDocument(
    vault: vault,
    path: path,
    text: await vault.readText(path),
    readOnly: readOnly,
    saveDelay: delay,
  );
}

Future<String> file([VaultPath? at]) async => utf8.decode(await fs.read((at ?? path).toString()));

/// Someone else writes the file (sync, another app); the watcher sees it.
Future<void> external(String text) async {
  await fs.write(path.toString(), utf8.encode(text));
  await vault.pollNow();
  await settle();
}

/// Waits [d] of real time, then lets what that time set off finish: on a busy machine the save's
/// timer can fire late, its work queued behind this wait's own timer.
Future<void> settle([Duration d = Duration.zero]) async {
  await Future<void>.delayed(d + const Duration(milliseconds: 5));
  for (var turn = 0; turn < 20; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Types [text] at the end of the line holding [after] (as the keyboard would).
void typeAfter(NoteDocument d, String after, String text) {
  final at = d.doc.text.indexOf(after) + after.length;
  d.select(TextSel.collapsed(at), jump: false);
  for (final ch in text.split('')) {
    final s = d.doc.selection.head;
    d.apply(
      keyboardEdit(d.doc, d.engine, s, s, ch, TextSel.collapsed(s + 1), composing: false),
      typing: true,
    );
  }
}

/// The note, its folder taking no changes until the files say so.
(NoteDocument, RefusingFileSystem) refusing() {
  final files = RefusingFileSystem(fs, (_) => true);
  final stuck = Vault(files, pollInterval: const Duration(hours: 1));
  addTearDown(stuck.close);
  return (NoteDocument(vault: stuck, path: path, text: note, saveDelay: delay), files);
}

void main() {
  tearDown(() => vault.close());

  group('saving', () {
    test('edits are saved once, after the delay', () async {
      final d = await open();
      typeAfter(d, 'First line', ' and more');
      expect(d.isDirty, isTrue);
      expect(await file(), note, reason: 'not yet');
      await settle(delay * 2);
      expect(await file(), note.replaceFirst('First line', 'First line and more'));
      expect(d.isDirty, isFalse);
      expect(writes, [path], reason: 'one write for the whole burst');
      d.dispose();
    });

    test('flush writes at once; close saves what is left', () async {
      final d = await open();
      typeAfter(d, '# Day', '!');
      await d.flush();
      expect(await file(), startsWith('# Day!\n'));
      typeAfter(d, '# Day!', '?');
      await d.close();
      expect(await file(), startsWith('# Day!?\n'));
      d.dispose();
    });

    test('untouched blocks round-trip byte for byte (CRLF, BOM-free UTF-8, emoji)', () async {
      const crlf = '# T\r\n\r\nline 😀\r\n- a\r\n```\r\ncode\r\n```\r\n';
      final d = await open(text: crlf);
      d.select(TextSel.collapsed(crlf.indexOf('- a') + 3));
      d.apply(
        keyboardEdit(
          d.doc,
          d.engine,
          d.doc.selection.head,
          d.doc.selection.head,
          '\n',
          TextSel.collapsed(d.doc.selection.head + 1),
          composing: false,
        ),
      );
      await d.flush();
      expect(await file(), crlf.replaceFirst('- a\r\n', '- a\r\n- \r\n'));
      d.dispose();
    });

    test('a failed save keeps the edits and reports it; the next one tries again', () async {
      final d = await open();
      final memory = fs;
      await vault.close();
      vault = Vault(ReadOnlyFileSystem(memory), pollInterval: const Duration(hours: 1));
      final stuck = NoteDocument(vault: vault, path: path, text: note, saveDelay: delay);
      typeAfter(stuck, 'item', 's');
      await stuck.flush();
      expect(stuck.saveError, isA<VaultException>());
      expect(stuck.isDirty, isTrue);
      expect(stuck.doc.text, contains('- items'));
      stuck.dispose();
      d.dispose();
    });

    test('a save that fails is told once; the next edit and a flush try again', () async {
      final d = await open();
      final (stuck, files) = refusing();
      final told = <bool>[];
      stuck.onSaveFailed = (_, _, {required first}) => told.add(first);
      typeAfter(stuck, 'item', 's');
      await stuck.flush();
      typeAfter(stuck, 'items', '!');
      await settle(delay * 2);
      expect(told, [true, false], reason: 'the edit tried again');
      expect(stuck.saveError, isNotNull);

      files.refuses = (_) => false;
      await stuck.flush();
      expect(stuck.saveError, isNull);
      expect(await file(), contains('- items!'));
      stuck.dispose();
      d.dispose();
    });

    test('undone back to what the file says: nothing is unsaved, so nothing failed', () async {
      final d = await open();
      final (stuck, _) = refusing();
      typeAfter(stuck, 'item', 's');
      await stuck.flush();
      expect(stuck.saveError, isNotNull);
      stuck.undo();
      expect(stuck.saveError, isNull);
      stuck.dispose();
      d.dispose();
    });

    test('a restored version the file refuses: the note stays as it was', () async {
      final d = await open();
      final (stuck, _) = refusing();
      expect(await stuck.replaceText('# Old\n'), isFalse);
      expect(stuck.doc.text, note);
      expect(stuck.saveError, isNull, reason: 'who restores it tells');
      stuck.dispose();
      d.dispose();
    });

    test('a save tells nothing', () async {
      final d = await open();
      var told = 0;
      typeAfter(d, 'item', 's');
      d.addListener(() => told++);
      await d.flush();
      expect((d.isDirty, told), (false, 0));
      d.dispose();
    });

    test('a failed save tells as it comes and as it goes', () async {
      final d = await open();
      final (stuck, files) = refusing();
      var told = 0;
      typeAfter(stuck, 'First line', '!');
      stuck.addListener(() => told++);
      await stuck.flush();
      expect((stuck.saveError != null, told), (true, 1));
      files.refuses = (_) => false;
      await stuck.flush();
      expect((stuck.saveError, stuck.isDirty, told), (null, false, 2));
      stuck.dispose();
      d.dispose();
    });

    test('its own write is not taken for someone else’s: the undo history stays', () async {
      final d = await open();
      typeAfter(d, 'item', 's');
      await d.flush();
      await settle();
      expect(d.history.canUndo, isTrue);
      d.dispose();
    });
  });

  group('read-only (a picked folder)', () {
    test('the text never changes; the selection does', () async {
      final d = await open(readOnly: true);
      typeAfter(d, 'item', 's');
      expect(d.doc.text, note);
      expect(d.run(const ToggleTask()), isFalse);
      d.select(const TextSel(0, 5));
      expect(d.doc.selection, const TextSel(0, 5));
      await d.flush();
      expect(writes, isEmpty);
      d.dispose();
    });
  });

  group('undo', () {
    test('undo and redo replay the edits and save', () async {
      final d = await open();
      typeAfter(d, 'item', ' one');
      d.run(const InsertNewline());
      expect(d.doc.text, note.replaceFirst('- item\n', '- item one\n- \n'));
      expect(d.undo(), isTrue);
      expect(d.doc.text, note.replaceFirst('- item\n', '- item one\n'));
      expect(d.undo(), isTrue);
      expect(d.doc.text, note);
      expect(d.doc.selection, TextSel.collapsed(note.indexOf('item') + 4));
      expect(d.undo(), isFalse);
      expect(d.redo(), isTrue);
      expect(d.doc.text, note.replaceFirst('- item\n', '- item one\n'));
      await settle(delay * 2);
      expect(await file(), d.doc.text);
      d.dispose();
    });

    test("an edit aside (a card's record) is saved, not undone; the selection maps through", () async {
      final d = await open();
      typeAfter(d, 'item', ' one');
      final caret = d.doc.selection;
      expect(d.applyAside(TextEdit(SourceRange.at(0), '> x\n')), isTrue);
      expect(d.doc.text, '> x\n${note.replaceFirst('- item\n', '- item one\n')}');
      expect(d.doc.selection, TextSel.collapsed(caret.head + 4));
      expect(d.undo(), isFalse, reason: 'the history cleared: its offsets no longer hold');
      expect(d.applyAside(TextEdit(SourceRange.at(0), '')), isFalse);
      await settle(delay * 2);
      expect(await file(), d.doc.text);
      d.dispose();
    });
  });

  group('the file changing elsewhere', () {
    test('a clean document takes the change: other blocks keep ids, undo is cleared', () async {
      final d = await open();
      final heading = d.doc.blocks.first.id;
      typeAfter(d, 'item', 's');
      await d.flush();
      await external('# Day\n\nFirst line, edited elsewhere\n- items\n');
      expect(d.doc.text, '# Day\n\nFirst line, edited elsewhere\n- items\n');
      expect(d.doc.blocks.first.id, heading);
      expect(d.history.canUndo, isFalse);
      d.dispose();
    });

    test('a dirty document merges: its edits and the other side\'s both stay, and are saved', () async {
      final d = await open(text: note);
      final slow = NoteDocument(vault: vault, path: path, text: note, saveDelay: const Duration(seconds: 5));
      d.dispose();
      typeAfter(slow, 'item', 's');
      final caret = slow.doc.selection.head;
      await external('# Day\n\nFirst line, edited elsewhere\n- item\n');
      const merged = '# Day\n\nFirst line, edited elsewhere\n- items\n';
      expect(slow.doc.text, merged);
      expect(slow.doc.selection.head, caret + ', edited elsewhere'.length, reason: 'the caret maps through');
      expect([for (final r in slow.incoming) merged.substring(r.start, r.end)], [', edited elsewhere']);
      expect(slow.incomingId, 1);
      await slow.flush();
      expect(await file(), merged);
      slow.dispose();
    });

    test('the same words changed on both sides: the note keeps its own, theirs goes to a copy', () async {
      final d = await open(text: note);
      final slow = NoteDocument(vault: vault, path: path, text: note, saveDelay: const Duration(seconds: 5));
      d.dispose();
      typeAfter(slow, 'item', 's');
      const theirs = '# Day\n\nFirst line\n- thing\n';
      await external(theirs);
      expect(slow.doc.text, note.replaceFirst('- item', '- items'));
      await settle(const Duration(milliseconds: 20));
      final copies = [
        for (final e in await fs.list('Notes'))
          if (e.name.contains('(conflict, elsewhere, ')) 'Notes/${e.name}',
      ];
      expect(copies, hasLength(1));
      expect(utf8.decode(await fs.read(copies.single)), theirs);
      await slow.flush();
      expect(await file(), slow.doc.text);
      slow.dispose();
    });

    test('deleted: missing and not editable; it comes back when the file does', () async {
      final d = await open();
      await vault.trash(path);
      await settle();
      expect(d.isMissing, isTrue);
      expect(d.canEdit, isFalse);
      await vault.writeText(path, '# Back\n');
      await settle();
      expect(d.isMissing, isFalse);
      expect(d.doc.text, '# Back\n');
      d.dispose();
    });

    test('moved: the document follows and saves at the new path', () async {
      final d = await open();
      final to = VaultPath('Notes/Renamed.md');
      typeAfter(d, 'item', 's');
      await vault.move(path, to);
      await settle();
      expect(d.path, to);
      await d.flush();
      expect(await file(to), note.replaceFirst('- item', '- items'));
      expect(await fs.stat(path.toString()), isNull);
      d.dispose();
    });
  });

  group('a change not seen yet; a git sync', () {
    const theirs = '# Day\n\nFirst line\n- item\n- theirs\n';
    const both = '# Day\n\nFirst line and more\n- item\n- theirs\n';

    test('a save takes a change it hasn\u2019t seen instead of writing over it', () async {
      final d = await open();
      typeAfter(d, 'First line', ' and more');
      await fs.write(path.toString(), utf8.encode(theirs)); // its news not here yet
      await d.flush();
      expect(await file(), both);
      expect((d.doc.text, d.isDirty), (both, false));
      expect(d.incoming, isNotEmpty, reason: 'tinted');
    });

    test('a note closing merges a change it hasn\u2019t seen', () async {
      final d = await open();
      typeAfter(d, 'First line', ' and more');
      await fs.write(path.toString(), utf8.encode(theirs));
      await d.close();
      expect(await file(), both);
      d.dispose();
    });

    test('another device\u2019s version merges with unsaved edits and is written at once', () async {
      final d = await open();
      typeAfter(d, 'First line', ' and more');
      final result = await d.takeIncoming(base: note, incoming: theirs, device: 'Mac');
      expect(result, IncomingResult.merged);
      expect((d.doc.text, await file(), d.isDirty), (both, both, false));
      expect(d.incoming, isNotEmpty);
      expect(d.remoteUpdate?.device, 'Mac', reason: '“Updated from Mac”');
      d.clearRemoteUpdate();
      expect(d.remoteUpdate, isNull);
      await settle(delay * 2);
      expect(await file(), both, reason: 'no pending save writes over it');
    });

    test('the same words changed on both sides: ours stays; the sync keeps the copy', () async {
      final d = await open();
      typeAfter(d, 'First line', ' of mine');
      final result = await d.takeIncoming(
        base: note,
        incoming: note.replaceFirst('First line', 'First line of theirs'),
        device: 'Mac',
      );
      expect(result, IncomingResult.conflicted);
      expect(d.doc.text, note.replaceFirst('First line', 'First line of mine'));
      await vault.pollNow();
      expect(writes.toSet(), {path}, reason: 'no copy of its own');
    });

    test('both created the note: both kept, ours first', () async {
      final d = await open();
      final result = await d.takeIncoming(base: null, incoming: 'Theirs\n', device: 'Mac');
      expect(result, IncomingResult.merged);
      expect(await file(), TextMerge.union(note, 'Theirs\n'));
    });

    test('a restored version is taken as edits and saved; a remote delete marks it missing', () async {
      final d = await open();
      final restored = note.replaceFirst('- item', '- restored');
      expect(await d.replaceText(restored), isTrue);
      expect((d.doc.text, await file(), d.isDirty), (restored, restored, false));
      expect(d.openText, restored);
      await settle(); // its own write's news
      await fs.delete(path.toString()); // the checkout
      d.deletedRemotely('Mac');
      expect((d.isMissing, d.canEdit, d.deletedOn), (true, false, 'Mac'));
      expect(await d.takeIncoming(base: note, incoming: theirs, device: 'Mac'), IncomingResult.notOpen);
    });

    test('a note deleted on another device is restored as it was here', () async {
      final d = await open();
      typeAfter(d, 'First line', ' kept');
      await fs.delete(path.toString());
      d.deletedRemotely('iPad');
      expect(await d.restoreDeleted(), isTrue);
      final kept = note.replaceFirst('First line', 'First line kept');
      expect((d.isMissing, d.deletedOn, d.canEdit), (false, null, true));
      expect(await file(), kept);
      expect(await d.restoreDeleted(), isFalse, reason: 'not missing any more');
    });
  });
}
