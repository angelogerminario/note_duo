import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

// The indexer following a vault, on both file systems and both runners.

/// A vault with an indexer, plus a way to change files behind the vault's back.
final class Fixture {
  Fixture._(this.fs, this.runner, this._dir) : vault = Vault(fs, pollInterval: const Duration(minutes: 1)) {
    indexer = VaultIndexer(vault, runner);
  }

  final FileSystem fs;
  final IndexRunner runner;
  final Directory? _dir;
  final Vault vault;
  late final VaultIndexer indexer;
  int _writes = 0;

  Future<void> write(String path, String text) async {
    final slash = path.lastIndexOf('/');
    if (slash > 0) await fs.createFolder(path.substring(0, slash));
    await fs.write(path, Uint8List.fromList(utf8.encode(text)));
    // Windows keeps whole seconds: every write is given a later date than the one before.
    if (_dir case final dir?) {
      File('${dir.path}/$path').setLastModifiedSync(DateTime.now().add(Duration(seconds: 10 * ++_writes)));
    }
  }

  Future<void> delete(String path) => fs.delete(path);

  Future<List<String>> paths() async => [for (final p in await runner.allIndexedPaths()) p.value]..sort();

  Future<List<String>> hits(String query) async =>
      [for (final h in await runner.search(query, limit: 10)) h.path.value]..sort();

  Future<void> dispose() async {
    await indexer.stop();
    await vault.close();
    await runner.close();
    if (_dir case final dir? when dir.existsSync()) dir.deleteSync(recursive: true);
  }
}

typedef MakeFixture = Future<Fixture> Function(Map<String, String> files);

void onEachSetup(void Function(MakeFixture make) body) {
  for (final onDisk in [false, true]) {
    for (final inIsolate in [false, true]) {
      group('${onDisk ? 'dart:io' : 'memory'}, ${inIsolate ? 'isolate' : 'inline'}', () {
        body((files) async {
          final dir = onDisk ? Directory.systemTemp.createTempSync('vault_index_') : null;
          final fs = dir == null ? MemoryFileSystem(caseInsensitive: true) : IoFileSystem(dir.path, flush: false);
          final runner = inIsolate ? await IsolateIndexRunner.spawn() : InlineIndexRunner.inMemory();
          final f = Fixture._(fs, runner, dir);
          addTearDown(f.dispose);
          for (final MapEntry(:key, :value) in files.entries) {
            await f.write(key, value);
          }
          return f;
        });
      });
    }
  }
}

/// Polls until [condition] holds or [timeout] passes; whether it holds.
Future<bool> eventually(Future<bool> Function() condition, {Duration timeout = const Duration(seconds: 5)}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await condition()) return true;
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  return condition();
}

bool _same(List<String> a, List<String> b) => a.join('\n') == b.join('\n');

void main() {
  onEachSetup((make) {
    test('the first scan indexes notes and attachments, not hidden files', () async {
      final f = await make({
        'Welcome.md': 'Hello zebra',
        'Projects/Duo.md': 'Folding giraffe',
        'attachments/pic.png': 'png',
        '.noteduo/vault.json': '{}',
        '.obsidian/workspace.md': 'hidden note',
      });
      await f.indexer.start();
      expect(await f.paths(), ['Projects/Duo.md', 'Welcome.md', 'attachments/pic.png']);
      expect(await f.hits('zebra'), ['Welcome.md']);
      expect(await f.runner.resolve('pic.png'), p('attachments/pic.png'));
    });

    test('a rescan removes stale entries and picks up edits', () async {
      final f = await make({'A.md': 'apple', 'B.md': 'banana'});
      await f.indexer.start();
      await f.indexer.stop();
      await f.delete('B.md');
      await f.write('A.md', 'cherry');
      await f.indexer.start();
      expect(await f.paths(), ['A.md']);
      expect(await f.hits('cherry'), ['A.md']);
      expect(await f.hits('apple'), isEmpty);
    });

    test('an unchanged file is not read again', () async {
      final f = await make({'A.md': 'apple'});
      await f.indexer.start();
      var writes = 0;
      final sub = f.runner.changes.listen((_) => writes++);
      await f.indexer.scan();
      await Future<void>.delayed(Duration.zero);
      expect(writes, 0);
      await sub.cancel();
    });

    test('reindex and removal', () async {
      final f = await make({'A.md': 'first'});
      await f.indexer.start();
      await f.indexer.stop(); // away from the change stream
      await f.write('A.md', 'second version');
      await f.indexer.reindex(p('A.md'));
      expect(await f.hits('second'), ['A.md']);
      await f.delete('A.md');
      await f.indexer.reindex(p('A.md'));
      expect(await f.paths(), isEmpty);
    });

    test('follows the vault changes', () async {
      final f = await make({'A.md': 'alpha'});
      await f.indexer.start();

      await f.vault.writeText(p('New.md'), 'brand new kiwi');
      expect(await eventually(() async => _same(await f.hits('kiwi'), ['New.md'])), isTrue);

      await f.vault.move(p('New.md'), p('Folder/Moved.md'));
      expect(await eventually(() async => _same(await f.paths(), ['A.md', 'Folder/Moved.md'])), isTrue);

      await f.vault.move(p('Folder'), p('Other'));
      expect(await eventually(() async => _same(await f.paths(), ['A.md', 'Other/Moved.md'])), isTrue);
      expect(await f.hits('kiwi'), ['Other/Moved.md']);

      await f.vault.trash(p('Other/Moved.md'));
      expect(await eventually(() async => _same(await f.paths(), ['A.md'])), isTrue);

      await f.vault.writeMetadata('x', {'k': 'v'}); // hidden: ignored
      await f.vault.writeText(p('B.md'), 'beta');
      expect(await eventually(() async => _same(await f.paths(), ['A.md', 'B.md'])), isTrue);
    });

    test('external edits come in through the watcher', () async {
      final f = await make({'A.md': 'alpha'});
      await f.indexer.start();
      await f.write('Ext.md', 'outside mango');
      await f.vault.pollNow();
      expect(await eventually(() async => _same(await f.hits('mango'), ['Ext.md'])), isTrue);
      await f.delete('Ext.md');
      await f.vault.pollNow();
      expect(await eventually(() async => _same(await f.paths(), ['A.md'])), isTrue);
    });

    test('progress ends idle', () async {
      final f = await make({'A.md': 'a', 'B.md': 'b', 'C.md': 'c'});
      final seen = <IndexProgress>[];
      final sub = f.indexer.progress.listen(seen.add);
      await f.indexer.start();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen.first, IndexProgress.idle);
      expect(seen, contains(const IndexProgress(0, 3)));
      expect(seen.last, IndexProgress.idle);
    });
  });
}
