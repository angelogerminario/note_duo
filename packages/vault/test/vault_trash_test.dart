import 'dart:convert';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

// The trash and putting back from it (FILE_FORMATS.md, "Trash"), on every file system.

const _record = '.trash/.noteduo-trash.json';

void main() {
  onEachFileSystem((make) {
    group('trash', () {
      test('put back goes where it was, its folder made again', () async {
        final t = make();
        await t.vault.writeText(t.p('Travel/Rome/Packing.md'), 'socks');
        final inTrash = await t.vault.trash(t.p('Travel/Rome/Packing.md'));
        expect(inTrash, t.p('.trash/Packing.md'));
        await t.vault.trash(t.p('Travel'));
        final back = await t.vault.restore(inTrash);
        expect(back.path, t.p('Travel/Rome/Packing.md'));
        expect(back.from, back.path);
        expect(await t.rawRead('Travel/Rome/Packing.md'), 'socks');
        expect((await t.vault.trashed()).map((i) => i.name), ['Travel']);
      });

      test('the place survives a restart', () async {
        final t = make();
        await t.vault.writeText(t.p('Travel/Packing.md'), 'x');
        await t.vault.trash(t.p('Travel/Packing.md'));
        final again = Vault(t.fs);
        final item = (await again.trashed()).single;
        expect(item.from, t.p('Travel/Packing.md'));
        expect(DateTime.now().difference(item.deleted!).inMinutes, 0);
        expect((await again.restore(item.path)).path, t.p('Travel/Packing.md'));
        await again.close();
      });

      test('never over what is there again', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), 'old');
        final inTrash = await t.vault.trash(t.p('A.md'));
        await t.vault.writeText(t.p('A.md'), 'new');
        final back = await t.vault.restore(inTrash);
        expect(back.path, t.p('A 1.md'));
        expect(back.from, t.p('A.md'));
        expect(await t.rawRead('A.md'), 'new');
        expect(await t.rawRead('A 1.md'), 'old');
      });

      test('a folder that is there again is not merged into', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), 'old');
        final inTrash = await t.vault.trash(t.p('Dir'));
        await t.vault.writeText(t.p('Dir/a.md'), 'new');
        expect((await t.vault.restore(inTrash)).path, t.p('Dir 1'));
        expect(await t.rawRead('Dir/a.md'), 'new');
        expect(await t.rawRead('Dir 1/a.md'), 'old');
      });

      test('two of one name go back each to its own place', () async {
        final t = make();
        await t.vault.writeText(t.p('A/Note.md'), 'a');
        await t.vault.writeText(t.p('B/Note.md'), 'b');
        final a = await t.vault.trash(t.p('A/Note.md'));
        final b = await t.vault.trash(t.p('B/Note.md'));
        expect(b, t.p('.trash/Note 1.md'));
        expect((await t.vault.trashed()).map((i) => i.name).toSet(), {'Note.md'});
        await t.vault.restore(b);
        await t.vault.restore(a);
        expect(await t.rawRead('A/Note.md'), 'a');
        expect(await t.rawRead('B/Note.md'), 'b');
      });

      test('another app’s has no place: the root, and it says so', () async {
        final t = make();
        await t.externalWrite('.trash/Theirs.md', 'x');
        final item = (await t.vault.trashed()).single;
        expect(item.from, isNull);
        expect(item.deleted, isNull);
        expect(await t.vault.restore(item.path), (path: t.p('Theirs.md'), from: null));
      });

      test('another file under a remembered name is not taken for it', () async {
        final t = make();
        await t.vault.writeText(t.p('Travel/Note.md'), 'mine');
        await t.vault.trash(t.p('Travel/Note.md'));
        await t.externalDelete('.trash/Note.md');
        await t.fs.write('.trash/Note.md', utf8.encode('theirs'), modified: DateTime.utc(2020));
        expect((await t.vault.trashed()).single.from, isNull);
      });

      test('a file where its folder was: the root', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), 'x');
        final inTrash = await t.vault.trash(t.p('Dir/a.md'));
        await t.vault.trash(t.p('Dir'));
        await t.externalWrite('Dir', 'a file now');
        expect(await t.vault.restore(inTrash), (path: t.p('a.md'), from: null));
      });

      test('a record that is broken or points outside is passed over', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), 'a');
        final inTrash = await t.vault.trash(t.p('A.md'));
        final json = jsonDecode(await t.rawRead(_record)) as Map<String, Object?>;
        for (final from in ['../A.md', '.git/config', '', 7]) {
          ((json['items']! as Map)['A.md']! as Map)['from'] = from;
          await t.externalWrite(_record, jsonEncode(json));
          expect((await t.vault.trashed()).single.from, isNull, reason: '$from');
        }
        await t.externalWrite(_record, '{nope');
        expect((await t.vault.trashed()).single.from, isNull);
        await t.vault.writeText(t.p('Dir/B.md'), 'b');
        await t.vault.trash(t.p('Dir/B.md'));
        expect((await t.vault.trashed()).first.from, t.p('Dir/B.md'));
        expect((await t.vault.restore(inTrash)).path, t.p('A.md'));
      });

      test('a folder says how much is in it, and its look comes back with it', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), '');
        await t.vault.writeText(t.p('Dir/In/b.md'), '');
        await t.vault.writeText(t.p('Dir/In/c.png'), '');
        await t.vault.setFolderLook(t.p('Dir'), const FolderLook(color: 'blue'));
        final inTrash = await t.vault.trash(t.p('Dir'));
        final item = (await t.vault.trashed()).single;
        expect((item.isFolder, item.notes, item.files), (true, 2, 3));
        await t.vault.restore(inTrash);
        expect((await t.vault.folderLooks())[t.p('Dir')]?.color, 'blue');
      });

      test('everything put back is reported, once', () async {
        final t = make();
        await t.vault.writeText(t.p('Out/Dir/In/b.md'), '');
        final inTrash = await t.vault.trash(t.p('Out/Dir'));
        await t.vault.trash(t.p('Out'));
        final seen = <VaultChange>[];
        final sub = t.vault.changes.listen(seen.add);
        await t.vault.pollNow();
        await t.vault.restore(inTrash);
        await t.vault.pollNow();
        expect(seen, [
          for (final p in ['Out', 'Out/Dir', 'Out/Dir/In', 'Out/Dir/In/b.md']) VaultCreated(t.p(p)),
        ]);
        await sub.cancel();
      });

      test('only what is in the trash is put back', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), '');
        await t.vault.trash(t.p('Dir'));
        for (final path in ['Dir', '.trash/Gone.md', '.trash/Dir/a.md', _record]) {
          await expectLater(t.vault.restore(t.p(path)), throwsVault(VaultNotFound(t.p(path))));
        }
      });

      test('emptied for good: what was listed, folders whole; later and hidden ones stay', () async {
        final t = make();
        await t.vault.writeText(t.p('Dir/a.md'), 'a');
        await t.vault.writeText(t.p('B.md'), 'b');
        await t.vault.writeText(t.p('Later.md'), 'later');
        await t.vault.writeText(t.p('Kept.md'), 'kept');
        await t.vault.trash(t.p('Dir'));
        await t.vault.trash(t.p('B.md'));
        final listed = [for (final i in await t.vault.trashed()) i.path];
        await t.vault.trash(t.p('Later.md'));
        await t.vault.emptyTrash(listed);
        final left = (await t.vault.trashed()).single;
        expect(left.from, t.p('Later.md'));
        expect((jsonDecode(await t.rawRead(_record)) as Map)['items'], hasLength(1));
        expect(await t.rawRead('Kept.md'), 'kept');
        await t.vault.emptyTrash(listed); // already gone: nothing happens
        expect((await t.vault.restore(left.path)).path, t.p('Later.md'));
      });

      test('only what is in the trash is deleted for good', () async {
        final t = make();
        await t.vault.writeText(t.p('A.md'), 'a');
        await t.vault.writeText(t.p('B.md'), 'b');
        final b = await t.vault.trash(t.p('B.md'));
        for (final path in ['A.md', '.trash', _record]) {
          await expectLater(t.vault.emptyTrash([b, t.p(path)]), throwsA(isA<VaultNotFound>()));
        }
        expect(await t.rawRead('A.md'), 'a');
        expect(await t.vault.trashed(), hasLength(1));
      });

      test('an empty trash, and none', () async {
        final t = make();
        expect(await t.vault.trashed(), isEmpty);
        await t.vault.writeText(t.p('A.md'), '');
        await t.vault.restore(await t.vault.trash(t.p('A.md')));
        expect(await t.vault.trashed(), isEmpty);
      });
    });
  });

  test('a read-only vault lists its trash and refuses to put back', () async {
    final memory = MemoryFileSystem();
    final writable = Vault(memory);
    await writable.writeText(VaultPath('Dir/A.md'), 'x');
    final inTrash = await writable.trash(VaultPath('Dir/A.md'));
    final vault = Vault(ReadOnlyFileSystem(memory));
    expect((await vault.trashed()).single.from, VaultPath('Dir/A.md'));
    await expectLater(vault.restore(inTrash), throwsA(isA<VaultAccessDenied>()));
    expect(await memory.stat('.trash/A.md'), isNotNull);
    await writable.close();
    await vault.close();
  });
}
