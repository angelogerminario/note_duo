// A conflict settled from its two versions, on real git: the version chosen is what the note, its
// repository and the other device get; the other one can be had back. Plain and with git-crypt.
import 'dart:convert';
import 'dart:io';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import '../git/support/sandbox.dart';
import 'support/devices.dart';

const base = '# Trip\nMeet at 8:45.\nPack light.\n';
const mine = '# Trip\nMeet at 9:30.\nPack light.\n';
const theirs = '# Trip\nMeet at 10:15.\nPack light.\n';

void main() {
  late GitSandbox box;
  final devices = <Device>[];
  setUp(() async => box = await GitSandbox.create());
  tearDown(() async {
    for (final d in devices) {
      await d.dispose();
    }
    devices.clear();
    await box.cleanup();
  });

  for (final encrypted in [false, true]) {
    for (final open in [false, true]) {
      for (final (keep, kept) in [
        (ConflictKeep.mine, mine),
        (ConflictKeep.theirs, theirs),
        (ConflictKeep.both, '# Trip\nMeet at 9:30.\nMeet at 10:15.\nPack light.\n'),
      ]) {
        test(
          '${keep.name} kept${open ? ', the note open' : ''}${encrypted ? ', git-crypt on' : ''}',
          () async {
            final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
            Future<Device> make(String name) async {
              final d = await device(
                box,
                name,
                keys: MemoryVaultKeyStore([if (encrypted) record]),
                filter: encrypted && devices.isNotEmpty ? GitCryptFilter(record.key) : null,
              );
              devices.add(d);
              return d;
            }

            box.macCommit({'Plan.md': base});
            final phone = await make('iPhone');
            if (encrypted) {
              await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
              await phone.sync.syncNow();
            }
            final ipad = await make('iPad');
            ipad.write('Plan.md', theirs);
            await ipad.sync.syncNow();
            phone.write('Plan.md', mine);
            await phone.sync.syncNow();
            if (open) await phone.docs.open('Plan.md');
            final conflict = phone.sync.state.conflicts.single;

            final mineNow = (await phone.sync.textAt(conflict.notePath))!;
            final theirsNow = (await phone.sync.textAt(conflict.copyPath))!;
            expect(
              (mineNow, theirsNow),
              (mine, theirs),
              reason: 'this device’s is the note, theirs the copy',
            );
            await phone.sync.resolve(
              conflict,
              text: resolvedText(TextMerge.blocks(mineNow, theirsNow), (_) => keep),
            );
            expect(phone.read('Plan.md'), kept);
            if (open) expect(phone.docs.text('Plan.md'), kept);
            expect(phone.sync.state.conflicts, isEmpty);

            // Theirs is in the trash, mine in the history.
            final trashed = [
              for (final f in Directory(p.join(phone.folder, '.trash')).listSync().whereType<File>())
                if (!p.basename(f.path).startsWith('.')) f, // not the trash's record of places
            ].single;
            expect(trashed.readAsStringSync(), theirs);
            await phone.sync.syncNow();
            expect(phone.problem, isNull);
            final versions = await phone.sync.versions(VaultPath('Plan.md'));
            expect([for (final v in versions) utf8.decode(await phone.sync.content(v))], contains(mine));

            // The other device gets the same note; the repository's is scrambled when encrypted.
            await ipad.sync.syncNow();
            expect(ipad.read('Plan.md'), kept);
            expect(ipad.sync.state.conflicts, isEmpty);
            box.macPull();
            final stored = File(p.join(box.mac, 'Plan.md')).readAsBytesSync();
            expect(GitCrypt.isEncrypted(stored), encrypted);
            if (!encrypted) expect(utf8.decode(stored), kept);
          },
        );
      }
    }
  }
}
