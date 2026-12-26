import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

// The changes a vault reports, its own and other apps'.

void main() {
  onEachFileSystem((make) {
    test('own operations are reported in order', () async {
      final t = make();
      final log = ChangeLog(t.vault.changes);
      await t.vault.writeText(t.p('Dir/A.md'), 'a'); // created Dir, created A
      await t.vault.writeText(t.p('Dir/A.md'), 'b'); // modified
      await t.vault.move(t.p('Dir'), t.p('Moved')); // moved Dir, moved A
      await t.vault.trash(t.p('Moved')); // deleted A, deleted Moved
      await t.vault.writeMetadata('x', {'k': 'v'}); // created .noteduo, created .noteduo/x.json
      await t.vault.deleteMetadata('x'); // deleted .noteduo/x.json
      await t.vault.deleteMetadata('x'); // nothing: it is gone
      final expected = [
        VaultCreated(t.p('Dir')), VaultCreated(t.p('Dir/A.md')), VaultModified(t.p('Dir/A.md')),
        VaultMoved(t.p('Dir'), t.p('Moved')), VaultMoved(t.p('Dir/A.md'), t.p('Moved/A.md')),
        VaultDeleted(t.p('Moved/A.md')), VaultDeleted(t.p('Moved')),
        VaultCreated(t.p('.noteduo')), VaultCreated(t.p('.noteduo/x.json')),
        VaultDeleted(t.p('.noteduo/x.json')),
      ];
      expect(await log.waitFor((e) => e.length >= expected.length), isTrue);
      expect(log.events, expected);
      await log.stop();
    });

    test('every listener gets the events', () async {
      final t = make();
      final a = ChangeLog(t.vault.changes), b = ChangeLog(t.vault.changes);
      await t.vault.writeText(t.p('N.md'), '');
      final created = [VaultCreated(t.p('N.md'))];
      expect(await a.waitFor((e) => e.length == 1), isTrue);
      expect(await b.waitFor((e) => e.length == 1), isTrue);
      expect(a.events, created);
      expect(b.events, created);
    });

    test('own writes are not reported again by a later look', () async {
      final t = make();
      final log = ChangeLog(t.vault.changes);
      await t.vault.writeText(t.p('A.md'), 'x');
      await t.vault.move(t.p('A.md'), t.p('Sub/B.md'));
      await t.vault.writeMetadata('bookmarks', {'items': <Object>[]});
      await t.vault.createFolder(t.p('Empty/Inner'));
      await t.vault.pollNow();
      await t.vault.pollNow();
      expect(log.events, [
        VaultCreated(t.p('A.md')),
        VaultCreated(t.p('Sub')),
        VaultMoved(t.p('A.md'), t.p('Sub/B.md')),
        VaultCreated(t.p('.noteduo')),
        VaultCreated(t.p('.noteduo/bookmarks.json')),
        VaultCreated(t.p('Empty')),
        VaultCreated(t.p('Empty/Inner')),
      ]);
    });

    test('external changes are found by looking', () async {
      final t = make();
      await t.externalWrite('Existing.md', 'old');
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow(); // the first snapshot is in

      await t.externalWrite('Ext/New.md', 'new');
      await t.vault.pollNow();
      expect(log.events, [VaultCreated(t.p('Ext')), VaultCreated(t.p('Ext/New.md'))]);

      await t.externalWrite('Existing.md', 'changed!');
      await t.vault.pollNow();
      expect(log.events.last, VaultModified(t.p('Existing.md')));

      await t.externalDelete('Ext/New.md');
      await t.vault.pollNow();
      expect(log.events.last, VaultDeleted(t.p('Ext/New.md')));

      await t.externalMove('Existing.md', 'Renamed.md');
      await t.vault.pollNow();
      expect(log.events.last, VaultMoved(t.p('Existing.md'), t.p('Renamed.md')));

      // Hidden files other than .noteduo/*.json are ignored.
      final before = log.events.length;
      await t.externalWrite('.obsidian/app.json', '{}');
      await t.externalWrite('.noteduo/bookmarks.json', '{}');
      await t.vault.pollNow();
      expect(log.events.sublist(before), [VaultCreated(t.p('.noteduo/bookmarks.json'))]);
    });

    test('the timer looks by itself', () async {
      final t = make(pollInterval: const Duration(milliseconds: 50));
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow();
      await t.externalWrite('Later.md', 'x');
      expect(await log.waitFor((e) => e.contains(VaultCreated(t.p('Later.md')))), isTrue);
    });

    test('a hint from the file presenter looks soon', () async {
      final t = make();
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow();
      await t.externalWrite('Hinted.md', 'x');
      t.vault
        ..hint()
        ..hint(); // debounced
      expect(await log.waitFor((e) => e.isNotEmpty, timeout: const Duration(seconds: 2)), isTrue);
      expect(log.events, [VaultCreated(t.p('Hinted.md'))]);
    });

    test('stop and start watching', () async {
      final t = make();
      ChangeLog(t.vault.changes);
      expect(t.vault.isWatching, isTrue);
      t.vault.stopWatching();
      expect(t.vault.isWatching, isFalse);
      t.vault.startWatching();
      expect(t.vault.isWatching, isTrue);
    });

    test('many external changes at once: rescan', () async {
      final t = make();
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow();
      for (var i = 0; i < Vault.rescanThreshold + 1; i++) {
        await t.externalWrite('bulk/$i.md', '$i');
      }
      await t.vault.pollNow();
      expect(log.events, [const VaultRescanNeeded()]);
    });
  });

  group('snapshot diff', () {
    final t0 = DateTime.utc(2026);
    FileStamp file(int size, DateTime at) => FileStamp(modified: at, size: size);
    final folder = FileStamp(modified: t0, isFolder: true);
    VaultPath p(String s) => VaultPath(s);

    test('created, modified, deleted', () {
      final old = {p('a.md'): file(1, t0), p('b.md'): file(2, t0)};
      final next = {p('a.md'): file(5, t0.add(const Duration(seconds: 1))), p('c.md'): file(3, t0)};
      expect(diffSnapshots(old, next),
          [VaultDeleted(p('b.md')), VaultCreated(p('c.md')), VaultModified(p('a.md'))]);
    });

    test('an unambiguous delete + create is a move', () {
      final old = {p('a.md'): file(10, t0)};
      final next = {p('Sub'): folder, p('Sub/a.md'): file(10, t0)};
      expect(diffSnapshots(old, next), [VaultMoved(p('a.md'), p('Sub/a.md')), VaultCreated(p('Sub'))]);
    });

    test('ambiguous moves stay deletes and creates', () {
      final old = {p('a.md'): file(10, t0), p('b.md'): file(10, t0)};
      final next = {p('x.md'): file(10, t0), p('y.md'): file(10, t0)};
      final changes = diffSnapshots(old, next);
      expect(changes.whereType<VaultMoved>(), isEmpty);
      expect(changes, hasLength(4));
    });

    test('folder mtimes are ignored; children before parents when deleting', () {
      final old = {p('D'): folder, p('D/x.md'): file(1, t0)};
      final next = {
        p('D'): FileStamp(modified: t0.add(const Duration(seconds: 5)), isFolder: true),
        p('E'): folder,
        p('E/F'): folder,
      };
      expect(diffSnapshots(old, next),
          [VaultDeleted(p('D/x.md')), VaultCreated(p('E')), VaultCreated(p('E/F'))]);
      expect(diffSnapshots({p('G'): folder, p('G/y.md'): file(1, t0)}, {}),
          [VaultDeleted(p('G/y.md')), VaultDeleted(p('G'))]);
    });

    test('a file replaced by a folder', () {
      expect(diffSnapshots({p('x'): file(1, t0)}, {p('x'): folder}),
          [VaultDeleted(p('x')), VaultCreated(p('x'))]);
    });
  });

  test('hidden, the watcher looks seldom; on show again at once', () async {
    final fs = _CountingFiles(), vault = Vault(fs, pollInterval: const Duration(milliseconds: 5));
    final log = ChangeLog(vault.changes);
    await vault.exists(VaultPath('A.md')); // the first look is over
    vault.watchSeldom(true);
    await vault.pollNow();
    final before = fs.looks, clock = Stopwatch()..start();
    while (clock.elapsedMilliseconds < 200) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final ticks = clock.elapsedMilliseconds ~/ 5;
    expect(fs.looks - before, lessThanOrEqualTo(ticks ~/ Vault.seldom + 1));
    await fs.write('A.md', Uint8List(1));
    vault.watchSeldom(false);
    expect(await log.waitFor((e) => e.contains(VaultCreated(VaultPath('A.md')))), isTrue);
    await log.stop();
    await vault.close();
  });
}

/// Files in memory that count the looks at the whole folder.
final class _CountingFiles implements FileSystem {
  final _files = MemoryFileSystem();
  int looks = 0;

  @override
  Future<List<FsEntry>> list(String path) {
    if (path.isEmpty) looks++;
    return _files.list(path);
  }

  @override
  Future<FsStat?> stat(String path) => _files.stat(path);

  @override
  Future<void> write(String path, Uint8List bytes, {DateTime? modified}) =>
      _files.write(path, bytes, modified: modified);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
