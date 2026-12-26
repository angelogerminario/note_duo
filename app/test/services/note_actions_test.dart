// The open vault's file operations: renames and moves rewrite links, new names are cleaned
// and unique, a read-only vault (a folder picked in Files) refuses every write before
// touching anything. Mock files in memory.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/pasteboard.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

Future<(NoteActions, Vault)> _actions(
  Map<String, String> notes, {
  VaultKind kind = VaultKind.builtIn,
  VaultConfig config = const VaultConfig(),
}) async {
  final fs = MemoryFileSystem();
  for (final MapEntry(key: path, value: text) in notes.entries) {
    final slash = path.lastIndexOf('/');
    if (slash > 0) await fs.createFolder(path.substring(0, slash));
    await fs.write(path, utf8.encode(text));
  }
  final vault = Vault(fs);
  final index = InlineIndexRunner.inMemory();
  final indexer = VaultIndexer(vault, index);
  await indexer.start();
  addTearDown(indexer.stop);
  final session = VaultSession(
    record: VaultRecord(id: 'a', kind: kind, name: 'Alpha', folderName: 'Alpha'),
    root: '/memory/Alpha',
    vault: vault,
    config: config,
    index: index,
    indexer: indexer,
  );
  return (NoteActions(session), vault);
}

void main() {
  test('a rename keeps the extension and rewrites the links to it', () async {
    final (actions, vault) = await _actions({
      'Plan.md': '# Plan',
      'Ideas.md': 'See [[Plan]] and [the plan](Plan.md).',
    });
    final renamed = await actions.rename(VaultPath('Plan.md'), ' Road/map? ');
    expect(renamed, VaultPath('Road map.md'));
    expect(await vault.exists(VaultPath('Plan.md')), isFalse);
    expect(await vault.readText(VaultPath('Ideas.md')), 'See [[Road map]] and [the plan](Road%20map.md).');
  });

  test('a folder moves with what is inside it; links follow', () async {
    final (actions, vault) = await _actions({
      'Projects/Plan.md': '# Plan',
      'Archive/Old.md': '',
      'Ideas.md': '[[Projects/Plan]]',
    });
    final moved = await actions.moveInto(VaultPath('Projects'), VaultPath('Archive'));
    expect(moved, VaultPath('Archive/Projects'));
    expect(await vault.exists(VaultPath('Archive/Projects/Plan.md')), isTrue);
    expect(await vault.readText(VaultPath('Ideas.md')), '[[Archive/Projects/Plan]]');
  });

  test('a move into its own folder or inside itself is not offered', () {
    expect(NoteActions.canMoveInto(VaultPath('A/b.md'), VaultPath('A')), isFalse);
    expect(NoteActions.canMoveInto(VaultPath('A'), VaultPath('A/B')), isFalse);
    expect(NoteActions.canMoveInto(VaultPath('A'), VaultPath('A')), isFalse);
    expect(NoteActions.canMoveInto(VaultPath('A/b.md'), VaultPath.root), isTrue);
    expect(NoteActions.canMoveInto(VaultPath('b.md'), VaultPath('A')), isTrue);
  });

  test('a name taken in the folder fails and changes nothing', () async {
    final (actions, vault) = await _actions({'A.md': 'a', 'B.md': 'b'});
    await expectLater(actions.rename(VaultPath('A.md'), 'B'), throwsA(isA<VaultAlreadyExists>()));
    expect(await vault.readText(VaultPath('A.md')), 'a');
    expect(await vault.readText(VaultPath('B.md')), 'b');
  });

  test('new notes, canvases and folders get unique names in the new-note folder', () async {
    final (actions, vault) = await _actions({
      'Inbox/Untitled.md': '',
    }, config: const VaultConfig(newNoteFolder: 'Inbox'));
    expect(await actions.createNote(), VaultPath('Inbox/Untitled 1.md'));
    expect(await actions.createNote(folder: VaultPath.root), VaultPath('Untitled.md'));
    final canvas = await actions.createCanvas();
    expect(canvas, VaultPath('Inbox/Canvas.canvas'));
    expect(jsonDecode(await vault.readText(canvas)), isA<Map<String, Object?>>());
    expect(await actions.createFolder(VaultPath.root), VaultPath('New folder'));
    expect(await actions.createFolder(VaultPath.root), VaultPath('New folder 1'));
  });

  test('a missing new-note folder is made with the first note', () async {
    final (actions, vault) = await _actions({}, config: const VaultConfig(newNoteFolder: 'Inbox/Day'));
    final path = await actions.createNote(title: 'First', body: '# First\n');
    expect(path, VaultPath('Inbox/Day/First.md'));
    expect(await vault.readText(path), '# First\n');
  });

  test('duplicate copies next to the file; trash moves it to .trash, restore back', () async {
    final (actions, vault) = await _actions({'Notes/Plan.md': '# Plan'});
    final copy = await actions.duplicate(VaultPath('Notes/Plan.md'));
    expect(copy, VaultPath('Notes/Plan copy.md'));
    expect(await vault.readText(copy), '# Plan');
    final inTrash = await actions.trash(VaultPath('Notes/Plan.md'));
    expect(await vault.exists(VaultPath('Notes/Plan.md')), isFalse);
    expect(await vault.fs.stat('.trash/Plan.md'), isNotNull);
    expect((await actions.restore(inTrash)).path, VaultPath('Notes/Plan.md'));
    expect(await vault.readText(VaultPath('Notes/Plan.md')), '# Plan');
  });

  test('pasted files go to the attachment folder, made when missing, under unique names', () async {
    final (actions, vault) = await _actions({
      'Duo.png': 'old',
    }, config: const VaultConfig(attachmentFolder: 'Media'));
    final bytes = utf8.encode('png');
    final saved = await actions.saveAttachments([
      (relativePath: 'Duo.png', bytes: bytes),
      (relativePath: 'Duo.png', bytes: bytes),
    ], beside: VaultPath('Notes/Plan.md'));
    expect([for (final p in saved) p.value], ['Media/Duo.png', 'Media/Duo 1.png']);
    expect(await vault.fs.read('Media/Duo 1.png'), bytes);
    final (root, _) = await _actions({}, config: const VaultConfig(attachmentFolder: ''));
    expect(root.attachmentFolderFor(null), VaultPath.root, reason: 'an empty folder is the vault’s root');
  });

  test('by default a note’s pasted files go to an attachments folder next to it', () async {
    final (actions, vault) = await _actions({'Projects/Plan.md': 'x'});
    final saved = await actions.saveAttachments([
      (relativePath: 'Duo.png', bytes: utf8.encode('png')),
    ], beside: VaultPath('Projects/Plan.md'));
    expect(saved.single.value, 'Projects/attachments/Duo.png');
    expect(await vault.fs.read('Projects/attachments/Duo.png'), utf8.encode('png'));
  });

  test('a pasted file without a name is named like Obsidian’s', () {
    final at = DateTime(2026, 11, 24, 9, 5, 7);
    expect(
      PastedFile(bytes: Uint8List(0), extension: 'png', isImage: true).fileName(at),
      'Pasted image 20261124090507.png',
    );
    expect(PastedFile(bytes: Uint8List(0), extension: 'pdf').fileName(at), 'Pasted file 20261124090507.pdf');
    expect(PastedFile(bytes: Uint8List(0), extension: 'pdf', name: 'Report').fileName(at), 'Report.pdf');
    expect(PastedFile(bytes: Uint8List(0), extension: 'jpeg', name: 'IMG.JPG').fileName(at), 'IMG.JPG');
  });

  test('a read-only vault refuses every write and touches nothing', () async {
    final (actions, vault) = await _actions({'A.md': 'a'}, kind: VaultKind.folder);
    expect(actions.canWrite, isFalse);
    final a = VaultPath('A.md');
    for (final write in <Future<Object?> Function()>[
      actions.createNote,
      actions.createCanvas,
      () => actions.createFolder(VaultPath.root),
      () => actions.rename(a, 'B'),
      () => actions.moveInto(a, VaultPath('X')),
      () => actions.duplicate(a),
      () => actions.trash(a),
      () => actions.restore(VaultPath('.trash/A.md')),
      () => actions.importFiles([(relativePath: 'x.txt', bytes: utf8.encode('x'))], VaultPath.root),
      () => actions.saveAttachments([(relativePath: 'x.png', bytes: utf8.encode('x'))], beside: null),
    ]) {
      await expectLater(write(), throwsA(isA<VaultReadOnly>()));
    }
    expect([for (final i in await vault.allItems()) i.path.value], ['A.md']);
    expect(await vault.fs.stat('.noteduo'), isNull, reason: 'no junk in a picked folder');
  });

  test('errors read as sentences', () {
    expect(describeFileError(const VaultReadOnly()), contains('read-only'));
    expect(describeFileError(VaultAlreadyExists(VaultPath('A/B.md'))), '“B.md” already exists.');
    expect(describeFileError(VaultNotFound(VaultPath('A.md'))), '“A.md” no longer exists.');
  });
}
