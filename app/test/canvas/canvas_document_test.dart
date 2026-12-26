import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:note_duo/canvas/document/canvas_document.dart';
import 'package:sync/sync.dart' show IncomingResult;
import 'package:vault/vault.dart';

import '../refusing_file_system.dart';

// The open canvas on a vault in memory, in real time (a short save delay): undo steps,
// gestures, saving, read-only, and the file changing elsewhere (taken, merged, a conflict
// copy, deferred while a drag is on).

final path = VaultPath('Boards/Plan.canvas');
const delay = Duration(milliseconds: 40);

Map<String, Object?> card(String id, String text, double x) => {
  'id': id,
  'type': 'text',
  'text': text,
  'x': x,
  'y': 0,
  'width': 200,
  'height': 100,
};

String canvas(List<Map<String, Object?>> nodes) => jsonEncode({'nodes': nodes, 'edges': <Object>[]});

final initial = canvas([card('a', 'Alpha', 0), card('b', 'Beta', 300)]);

late MemoryFileSystem fs;
late Vault vault;

Future<CanvasDocument> open({String text = '', bool readOnly = false}) async {
  fs = MemoryFileSystem();
  await fs.createFolder('Boards');
  await fs.write(path.toString(), utf8.encode(text.isEmpty ? initial : text));
  vault = Vault(fs, pollInterval: const Duration(hours: 1));
  vault.changes.listen((_) {}); // the watcher takes its snapshot now
  await vault.pollNow();
  final read = await vault.readText(path);
  return CanvasDocument(
    vault: vault,
    path: path,
    text: read,
    doc: await decodeCanvasText(read),
    readOnly: readOnly,
    saveDelay: delay,
  );
}

Future<CanvasDoc> saved([VaultPath? at]) async =>
    CanvasDoc.decode(utf8.decode(await fs.read((at ?? path).toString())));

/// Someone else writes the file (sync, Obsidian on the Mac); the watcher sees it.
Future<void> external(String text) async {
  await fs.write(path.toString(), utf8.encode(text));
  await vault.pollNow();
  await settle();
}

/// Waits [d] of real time, then lets what that time set off finish: on a busy machine the save's
/// timer can fire late, its work queued behind this wait's own timer.
Future<void> settle([Duration d = Duration.zero]) async {
  await Future<void>.delayed(d + const Duration(milliseconds: 10));
  for (var turn = 0; turn < 20; turn++) {
    await Future<void>.delayed(Duration.zero);
  }
}

double xOf(CanvasDoc? doc, String id) => doc!.node(id)!.frame.left;
String? textOf(CanvasDoc? doc, String id) => doc!.node(id)!.text;

void main() {
  group('a board that can’t be saved', () {
    late RefusingFileSystem files;
    late CanvasDocument stuck;

    setUp(() async {
      final d = await open();
      files = RefusingFileSystem(fs, (_) => true);
      vault = Vault(files, pollInterval: const Duration(hours: 1));
      stuck = CanvasDocument(vault: vault, path: path, text: initial, doc: d.doc, saveDelay: delay);
      d.dispose();
    });
    tearDown(() async {
      stuck.dispose();
      await vault.close();
    });

    test('keeps its changes and says so; the next change, and a flush, try again', () async {
      final told = <bool>[];
      stuck.onSaveFailed = (_, _, {required first}) => told.add(first);
      stuck.apply((d) => d.move({'a'}, 40, 0));
      await stuck.flush();
      expect(stuck.saveError, isNotNull);
      stuck.apply((d) => d.move({'a'}, 10, 0));
      await settle(delay * 2);
      expect(told, [true, false]);
      files.refuses = (_) => false;
      await stuck.flush();
      expect(stuck.saveError, isNull);
      expect(xOf(await saved(), 'a'), 50);
    });

    test('undone: nothing is unsaved, so nothing failed', () async {
      stuck.apply((d) => d.move({'a'}, 40, 0));
      await stuck.flush();
      stuck.undo();
      await stuck.flush();
      expect(stuck.saveError, isNull);
    });

    test('a restored version the file refuses: the board stays as it was, its undo too', () async {
      files.refuses = (_) => false;
      stuck.apply((d) => d.move({'a'}, 40, 0));
      await stuck.flush();
      files.refuses = (_) => true;
      expect(await stuck.replaceText(canvas([card('z', 'Old', 0)])), isFalse);
      expect(xOf(stuck.doc, 'a'), 40);
      expect(stuck.saveError, isNull, reason: 'who restores it tells');
      stuck.undo();
      expect(xOf(stuck.doc, 'a'), 0);
    });

    test('a file that is no canvas any more is never written over: said too', () async {
      files.refuses = (_) => false;
      await fs.write(path.toString(), utf8.encode('not json'));
      stuck.apply((d) => d.move({'a'}, 40, 0));
      await stuck.flush();
      expect(stuck.saveError, isNotNull);
      expect(utf8.decode(await fs.read(path.toString())), 'not json');
    });
  });

  test('a command is one undo step, saved after a pause; undo and redo save too', () async {
    final document = await open();
    expect(document.apply((d) => d.move({'a'}, 40, 0)), isTrue);
    expect(document.isDirty, isTrue);
    expect(xOf(await saved(), 'a'), 0, reason: 'not before the pause');
    await settle(delay * 2);
    expect(xOf(await saved(), 'a'), 40);
    expect(document.isDirty, isFalse);

    expect(document.apply((d) => d), isFalse, reason: 'no change, no undo step');
    document.undo();
    expect(xOf(document.doc, 'a'), 0);
    await document.flush();
    expect(xOf(await saved(), 'a'), 0);
    document.redo();
    expect(xOf(document.doc, 'a'), 40);
    expect(document.canRedo, isFalse);
    await document.close();
    expect(xOf(await saved(), 'a'), 40, reason: 'closing saves what is left');
  });

  test('a gesture is one undo step, saved when it ends; a cancelled one leaves nothing', () async {
    final document = await open();
    document.begin();
    final start = document.doc!;
    for (final dx in <double>[10, 20, 30]) {
      document.update(start.move({'a'}, dx, 0));
    }
    await settle(delay * 2);
    expect(xOf(await saved(), 'a'), 0, reason: 'nothing is written during a drag');
    document.end();
    await document.flush();
    expect(xOf(await saved(), 'a'), 30);
    document.undo();
    expect(xOf(document.doc, 'a'), 0, reason: 'the whole drag in one step');

    document.begin();
    document.update(document.doc!.move({'b'}, 99, 0));
    document.cancel();
    expect(xOf(document.doc, 'b'), 300);
    expect(document.canRedo, isTrue, reason: 'a cancelled drag records nothing');
    await document.close();
  });

  test('read-only: nothing changes, nothing is written', () async {
    final document = await open(readOnly: true);
    expect(document.canEdit, isFalse);
    expect(document.apply((d) => d.move({'a'}, 40, 0)), isFalse);
    document.begin();
    document.update(document.doc!.move({'a'}, 40, 0));
    document.end();
    await document.close();
    expect(xOf(document.doc, 'a'), 0);
    expect(xOf(await saved(), 'a'), 0);
  });

  test('a change from elsewhere is taken when nothing is unsaved; our own save is not one', () async {
    final document = await open();
    document.apply((d) => d.move({'a'}, 40, 0));
    await document.flush();
    final ours = document.doc;
    await vault.pollNow();
    await settle();
    expect(document.doc, same(ours), reason: 'our own write comes back as ours');
    expect(document.canUndo, isTrue);

    await external(canvas([card('a', 'Alpha', 0), card('b', 'Beta from the Mac', 300)]));
    expect(textOf(document.doc, 'b'), 'Beta from the Mac');
    expect(document.isDirty, isFalse);
    expect(document.canUndo, isFalse, reason: 'the history ends where the file changed');
    await document.close();
  });

  test('a change from elsewhere merges with unsaved changes, card by card', () async {
    final document = await open();
    document.apply((d) => d.move({'a'}, 40, 0));
    await external(
      canvas([card('a', 'Alpha', 0), card('b', 'Beta from the Mac', 300), card('c', 'New', 600)]),
    );
    expect(xOf(document.doc, 'a'), 40, reason: 'our move stays');
    expect(textOf(document.doc, 'b'), 'Beta from the Mac', reason: 'their edit comes in');
    expect(document.doc!.node('c'), isNotNull);
    await settle(delay * 2);
    final file = await saved();
    expect((xOf(file, 'a'), textOf(file, 'b'), file.nodes.length), (40.0, 'Beta from the Mac', 3));
    expect(await fs.list('Boards'), hasLength(1), reason: 'no conflict, no copy');
    await document.close();
  });

  test('a card changed on both sides keeps ours, and theirs in a conflict copy', () async {
    final document = await open(text: canvas([card('a', 'one two three', 0)]));
    document.apply((d) => d.update('a', (n) => n.copyWith(content: const TextContent('one 2 three'))));
    final theirs = canvas([card('a', 'one deux three', 0)]);
    await external(theirs);
    expect(textOf(document.doc, 'a'), 'one 2 three');
    final copies = [
      for (final e in await fs.list('Boards'))
        if (e.name.contains('(conflict, elsewhere')) e.name,
    ];
    expect(copies, hasLength(1));
    expect(textOf(await saved(VaultPath('Boards/${copies.single}')), 'a'), 'one deux three');
    await document.close();
  });

  test('a change from elsewhere during a drag waits for its end', () async {
    final document = await open();
    document.begin();
    document.update(document.doc!.move({'a'}, 25, 0));
    await external(canvas([card('a', 'Alpha', 0), card('b', 'Beta from the Mac', 300)]));
    expect(textOf(document.doc, 'b'), 'Beta', reason: 'not under the finger');
    document.end();
    await settle();
    expect((xOf(document.doc, 'a'), textOf(document.doc, 'b')), (25.0, 'Beta from the Mac'));
    await document.close();
  });

  test('deleted while open: missing, nothing more is written', () async {
    final document = await open();
    await fs.delete(path.toString());
    await vault.pollNow();
    await settle();
    expect(document.isMissing, isTrue);
    expect(document.canEdit, isFalse);
    await document.close();
    expect(await fs.stat(path.toString()), isNull);
  });

  group('a change not seen yet; a git sync', () {
    final theirs = canvas([card('a', 'Alpha', 0), card('b', 'Beta', 300), card('c', 'Gamma', 600)]);

    test('a save takes a change it hasn\u2019t seen instead of writing over it', () async {
      final document = await open();
      document.apply((d) => d.move({'a'}, 40, 0));
      await fs.write(path.toString(), utf8.encode(theirs)); // its news not here yet
      await document.flush();
      final file = await saved();
      expect((xOf(file, 'a'), textOf(file, 'c')), (40, 'Gamma'));
      expect(document.isDirty, isFalse);
    });

    test('another device\u2019s version merges card by card with unsaved changes, written at once', () async {
      final document = await open();
      document.apply((d) => d.move({'a'}, 40, 0));
      final result = await document.takeIncoming(base: initial, incoming: theirs, device: 'Mac');
      expect(result, IncomingResult.merged);
      for (final doc in [document.doc, await saved()]) {
        expect((xOf(doc, 'a'), textOf(doc, 'c')), (40, 'Gamma'));
      }
      expect((document.isDirty, document.canUndo), (false, false));
      expect(document.openText, isNull, reason: 'the file counts');
    });

    test('during a drag the file route instead; a restored version replaces the board', () async {
      final document = await open();
      document
        ..begin()
        ..update(document.doc!.move({'a'}, 10, 0));
      expect(
        await document.takeIncoming(base: initial, incoming: theirs, device: 'Mac'),
        IncomingResult.notOpen,
      );
      document.end();
      await settle(delay * 2);
      expect(await document.replaceText(theirs), isTrue);
      expect((xOf(document.doc, 'a'), xOf(await saved(), 'a'), document.isDirty), (0, 0, false));
    });
  });
}
