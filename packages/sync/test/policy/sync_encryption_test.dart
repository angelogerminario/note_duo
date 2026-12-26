// Encrypted git vaults: turning git-crypt on and off, devices unlocking with a phrase or a
// stored key, a fresh history, and interop with the real git-crypt.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import '../git/support/sandbox.dart';
import 'support/devices.dart';

Uint8List? raw(String folder, String path) {
  final file = File(p.join(folder, path));
  return file.existsSync() ? file.readAsBytesSync() : null;
}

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

  Future<Device> make(String name, {VaultKeyStore? keys, GitFilter? filter}) async {
    final d = await device(box, name, keys: keys ?? MemoryVaultKeyStore(), filter: filter);
    devices.add(d);
    return d;
  }

  test('turning on encrypts the repository; other devices unlock', () async {
    box.macCommit({'Old.md': 'old\n', 'Folder/Note.md': 'note\n'});
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final phone = await make('iPhone');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
    expect(phone.sync.state.isEncrypted, isTrue);
    expect(phone.docs.protected, isTrue);
    expect(phone.read('Old.md'), 'old\n');
    final summary = phone.sync.state.recentCommits.first.summary;
    expect(summary, 'iPhone: turned on encryption');
    expect(phone.sync.settings.encryptionKey, record.fingerprint);
    expect((await GitVaultSettings.load(phone.folder))?.encryptionKey, record.fingerprint);

    // Desktop git without the key sees encrypted blobs.
    box.macPull();
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Old.md')!), isTrue);
    expect(read(box.mac, '.gitattributes'), contains('* filter=git-crypt diff=git-crypt'));

    // A device without the key is locked; a wrong key is refused; the right one unlocks.
    final ipad = await make('iPad');
    expect(ipad.problem, const SyncEncryptionLocked());
    expect(ipad.read('Old.md'), isNull);
    await expectLater(ipad.sync.unlock(VaultKeyRecord.fromPhrase(RecoveryPhrase.generate())),
        throwsA(const WrongVaultKey()));
    await ipad.sync.unlock(VaultKeyRecord.fromPhrase(RecoveryPhrase.parse(record.phrase!.words.join(' '))));
    expect(ipad.problem, isNull);
    expect(ipad.read('Folder/Note.md'), 'note\n');
    expect(await statusPaths(ipad.sync.repository), isEmpty);

    // With the key already stored, a device unlocks on its own.
    final mini = await make('mini', keys: MemoryVaultKeyStore([record]), filter: GitCryptFilter(record.key));
    expect(mini.problem, isNull);
    expect(mini.read('Old.md'), 'old\n');

    // Edits travel encrypted and merge in plaintext; commit messages name no notes.
    ipad.write('Folder/Note.md', 'note, from the iPad\n');
    await ipad.sync.syncNow();
    expect(ipad.sync.state.recentCommits.first.summary, 'iPad: updated notes');
    await phone.sync.syncNow();
    expect(phone.read('Folder/Note.md'), 'note, from the iPad\n');

    // Off again: new commits are readable, history keeps opening.
    await phone.sync.turnOffEncryption();
    await phone.sync.syncNow();
    expect(phone.sync.state.isEncrypted, isFalse);
    expect(phone.docs.protected, isFalse);
    box.macPull();
    expect(read(box.mac, 'Old.md'), 'old\n');
    expect(read(box.mac, '.gitattributes'), isNull);
    final first = (await phone.sync.versions(VaultPath('Folder/Note.md'))).last;
    expect(utf8.decode(await phone.sync.content(first)), 'note\n');

    // The iPad follows (its next sync sees the attributes change).
    await ipad.sync.syncNow();
    expect(ipad.sync.state.isEncrypted, isFalse);
  });

  test('a vault encrypted before PDFs were left out stops encrypting them when asked', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    box.macCommit({'Note.md': 'note\n'});
    final phone = await make('iPhone');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    expect(await phone.sync.encryptsPdfs(), isFalse, reason: 'a new block leaves PDFs out');
    // The block as it was before (internal 667).
    final old = [...GitCryptFilter.attributeLines]..removeWhere(GitCryptFilter.pdfLines.contains);
    phone.write('.gitattributes', '${old.join('\n')}\n');
    phone.write('Paper.pdf', '%PDF-1.7 page');
    await phone.sync.syncNow();
    expect(await phone.sync.encryptsPdfs(), isTrue);
    box.macPull();
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Paper.pdf')!), isTrue);

    await phone.sync.stopEncryptingPdfs();
    await phone.sync.syncNow();
    expect(await phone.sync.encryptsPdfs(), isFalse);
    expect(phone.sync.state.recentCommits.first.summary, 'iPhone: stopped encrypting PDFs');
    box.macPull();
    expect(read(box.mac, 'Paper.pdf'), '%PDF-1.7 page');
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Note.md')!), isTrue);
    expect(read(box.mac, '.gitattributes'), contains('*.pdf !filter !diff'));
  });

  test('a locked clone opens by itself once the key is stored', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    box.macCommit({'A.md': 'a\n'});
    final phone = await make('iPhone');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();

    final keys = MemoryVaultKeyStore();
    final locked = await device(box, 'iPad', keys: keys);
    expect(locked.problem, const SyncEncryptionLocked());
    await locked.dispose();
    await keys.save(record); // iCloud Keychain brought it
    final ipad = await device(box, 'iPad2', keys: keys);
    devices.add(ipad);
    expect(ipad.problem, isNull);
    expect(ipad.read('A.md'), 'a\n');
    expect(ipad.sync.state.isEncrypted, isTrue);
  });

  test('clone setup unlocks with a stored key', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    box.macCommit({'A.md': 'a\n'});
    final phone = await make('iPhone');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();
    GitVaultRequest request() => GitVaultRequest(
        url: box.url, authorName: 'Pad', authorEmail: 'pad@example.com', deviceName: 'iPad');

    final unlocked =
        await GitVaultSetup.clone(engine, box.folder('with'), request(), keys: MemoryVaultKeyStore([record]));
    expect(unlocked.encryptionKey, record.fingerprint);
    expect(read(box.folder('with'), 'A.md'), 'a\n');

    final locked = await GitVaultSetup.clone(engine, box.folder('without'), request(), keys: MemoryVaultKeyStore());
    expect(locked.encryptionKey, isNull);
    expect(read(box.folder('without'), 'A.md'), isNull);
    expect(GitVaultSettings.isGitVault(box.folder('without')), isTrue);
  });

  test('connecting a vault to an encrypted repository: locked, local notes untouched, unlocked merges',
      () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    box.macCommit({'Remote.md': 'remote\n'});
    final phone = await make('iPhone');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();
    GitVaultRequest request(String name) =>
        GitVaultRequest(url: box.url, authorName: name, authorEmail: '$name@example.com', deviceName: name);

    // Without the key: locked before anything is committed; nothing leaves readable.
    final folder = box.folder('local');
    write(folder, 'Local.md', 'local\n');
    final settings = await GitVaultSetup.connect(engine, folder, request('Mac'));
    expect(settings.encryptionKey, isNull);
    final vault = Vault(IoFileSystem(folder));
    final sync = SyncController(
        repository: await engine.open(folder), settings: settings, vault: vault, keys: MemoryVaultKeyStore());
    await sync.start();
    await sync.syncNow();
    expect(sync.state.problem, const SyncEncryptionLocked());
    expect(read(folder, 'Local.md'), 'local\n');
    expect(read(folder, 'Remote.md'), isNull);
    box.macPull();
    expect(read(box.mac, 'Local.md'), isNull, reason: 'nothing is pushed while locked');

    await sync.unlock(record);
    await sync.syncNow();
    expect(sync.state.problem, isNull);
    expect(sync.state.isEncrypted, isTrue);
    expect(read(folder, 'Remote.md'), 'remote\n');
    expect(read(folder, 'Local.md'), 'local\n');
    box.macPull();
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Local.md')!), isTrue, reason: 'pushed encrypted');
    await sync.stop();
    await vault.close();

    // With the key stored, connect remembers it and the first sync goes through.
    final other = box.folder('other');
    write(other, 'Other.md', 'other\n');
    final known = await GitVaultSetup.connect(engine, other, request('iPad'), keys: MemoryVaultKeyStore([record]));
    expect(known.encryptionKey, record.fingerprint);
    final otherVault = Vault(IoFileSystem(other));
    final otherSync = SyncController(
        repository: await engine.open(other), settings: known, vault: otherVault, keys: MemoryVaultKeyStore([record]));
    await otherSync.start();
    await otherSync.syncNow();
    expect(otherSync.state.problem, isNull);
    expect(read(other, 'Local.md'), 'local\n');
    box.macPull();
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Other.md')!), isTrue);
    await otherSync.stop();
    await otherVault.close();
  });

  test('start fresh replaces the history', () async {
    box.macCommit({'Old.md': 'old\n'});
    final phone = await make('iPhone');
    phone.write('Second.md', 'second\n');
    await phone.sync.syncNow();
    await phone.sync.turnOnEncryption(VaultKeyRecord.fromPhrase(RecoveryPhrase.generate()),
        history: EncryptionHistory.startFresh);
    final fresh = box.folder('fresh');
    git(['clone', box.remote, fresh], box.root, home: box.root);
    expect(git(['log', '--oneline'], fresh, home: box.root).split('\n'), hasLength(1));
    expect(GitCrypt.isEncrypted(raw(fresh, 'Second.md')!), isTrue);
    final backup = git(['for-each-ref', '--format=%(refname)', 'refs/noteduo'], phone.folder, home: box.root);
    expect(backup, startsWith('refs/noteduo/before-encryption-'));
    box.fsck();
  });

  test('the real git-crypt reads what the app writes, and the app what git-crypt writes', () async {
    box.macCommit({'Plain.md': 'plain\n'});
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final phone = await make('iPhone');
    phone.write('Città/Secret.md', 'secret 🙂\n');
    await phone.sync.turnOnEncryption(record, history: EncryptionHistory.keepHistory);
    await phone.sync.syncNow();

    box.macPull();
    final keyFile = p.join(box.root, 'key');
    File(keyFile).writeAsBytesSync(record.key.keyFile);
    final unlock = Process.runSync('git-crypt', ['unlock', keyFile], workingDirectory: box.mac, environment: gitEnv(box.root));
    expect(unlock.exitCode, 0, reason: '${unlock.stderr}');
    expect(read(box.mac, 'Città/Secret.md'), 'secret 🙂\n');
    expect(read(box.mac, 'Plain.md'), 'plain\n');

    // The Mac edits with git-crypt; the phone decrypts.
    box.macCommit({'Plain.md': 'edited on the Mac\n', 'FromMac.md': 'new on the Mac\n'});
    expect(gitBytes(['cat-file', 'blob', 'HEAD:FromMac.md'], box.mac, home: box.root).take(10), GitCrypt.header);
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
    expect(phone.read('Plain.md'), 'edited on the Mac\n');
    expect(phone.read('FromMac.md'), 'new on the Mac\n');
    expect(await statusPaths(phone.sync.repository), isEmpty);
    // Accented names were committed composed, as desktop git does.
    expect(box.macGit(['-c', 'core.quotepath=false', 'ls-files']), contains(nfc('Città/Secret.md')));
    box.fsck();
  }, skip: hasGitCrypt ? false : 'git-crypt is not installed');
}
