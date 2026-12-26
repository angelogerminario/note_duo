// Encrypted local vaults with git-crypt's format, and connecting one to git
// (`carryOverEncryption`).
import 'dart:io';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import '../git/support/sandbox.dart';

Uint8List? raw(String folder, String path) {
  final file = File(p.join(folder, path));
  return file.existsSync() ? file.readAsBytesSync() : null;
}

/// Turns encryption on for [vault] as the app will: marker, cipher, sweep.
Future<void> encrypt(Vault vault, VaultKeyRecord record) async {
  await vault.writeEncryptionMarker(VaultEncryptionMarker(keyFingerprint: record.fingerprint));
  await vault.setCipher(GitCryptFileCipher(record.key));
  await vault.convertAllFiles(encrypt: true, cipher: GitCryptFileCipher(record.key));
}

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() async => box.cleanup());

  test('files on disk are git-crypt blobs of the vault key; the vault reads them plain', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final folder = box.folder('local');
    write(folder, 'Note.md', '# Secret\n');
    final vault = Vault(IoFileSystem(folder));
    await vault.bootstrap();
    await encrypt(vault, record);
    for (final path in ['Note.md', '.noteduo/vault.json']) {
      expect(GitCrypt.isEncrypted(raw(folder, path)!), isTrue, reason: path);
    }
    expect(String.fromCharCodes(GitCrypt.decrypt(raw(folder, 'Note.md')!, record.key)), '# Secret\n');
    expect(await vault.readText(VaultPath('Note.md')), '# Secret\n');
    expect((await Vault.encryptionMarker(IoFileSystem(folder)))?.keyFingerprint, record.fingerprint);
    await vault.close();

    // Another vault on the folder with the wrong key can't read it.
    final wrong = Vault(IoFileSystem(folder));
    await wrong.setCipher(GitCryptFileCipher(GitCryptKey.generate()));
    await expectLater(wrong.readText(VaultPath('Note.md')), throwsA(isA<VaultIoError>()));
    await wrong.close();
  });

  test('connecting an encrypted local vault decrypts it and sets up git-crypt with its key', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    box.macCommit({'Seed.md': 'from the Mac\n'});
    final folder = box.folder('local');
    write(folder, 'Note.md', 'note\n');
    final vault = Vault(IoFileSystem(folder));
    await encrypt(vault, record);
    await vault.close();
    GitVaultRequest request() =>
        GitVaultRequest(url: box.url, authorName: 'Mac', authorEmail: 'mac@example.com', deviceName: 'Mac');

    // Without its key: refused, the vault untouched.
    await expectLater(GitVaultSetup.connect(engine, folder, request(), keys: MemoryVaultKeyStore()),
        throwsA(const VaultKeyMissing()));
    expect(GitCrypt.isEncrypted(raw(folder, 'Note.md')!), isTrue);

    final settings = await GitVaultSetup.connect(engine, folder, request(), keys: MemoryVaultKeyStore([record]));
    expect(settings.encryptionKey, record.fingerprint);
    expect(read(folder, 'Note.md'), 'note\n', reason: 'a git vault is plain on the device');
    expect(raw(folder, '.noteduo/encryption.json'), isNull);
    expect(read(folder, '.gitattributes'), contains('filter=git-crypt'));

    final plain = Vault(IoFileSystem(folder));
    final sync = SyncController(
        repository: await engine.open(folder),
        settings: settings,
        vault: plain,
        keys: MemoryVaultKeyStore([record]));
    await sync.start();
    await sync.syncNow();
    expect(sync.state.problem, isNull);
    expect(sync.state.isEncrypted, isTrue);
    expect(read(folder, 'Seed.md'), 'from the Mac\n');
    box.macPull();
    expect(GitCrypt.isEncrypted(raw(box.mac, 'Note.md')!), isTrue, reason: 'nothing reaches the repository readable');
    await sync.stop();
    await plain.close();
  });

  test('a connection that fails leaves an encrypted vault encrypted', () async {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    final folder = box.folder('local');
    write(folder, 'A.md', 'a\n');
    write(folder, 'Note.md', 'note\n');
    final vault = Vault(IoFileSystem(folder));
    await encrypt(vault, record);
    await vault.close();
    Future<void> connect(String url) => GitVaultSetup.connect(
        engine, folder, GitVaultRequest(url: url, authorName: 'Mac', authorEmail: 'mac@example.com', deviceName: 'Mac'),
        keys: MemoryVaultKeyStore([record]));
    Future<void> stillEncrypted() async {
      for (final path in ['A.md', 'Note.md']) {
        expect(GitCrypt.isEncrypted(raw(folder, path)!), isTrue, reason: path);
      }
      final marker = await Vault.encryptionMarker(IoFileSystem(folder));
      expect((marker?.keyFingerprint, marker?.isTurningOff), (record.fingerprint, false));
    }

    // The address isn't a repository.
    await expectLater(connect('${box.url}-missing'), throwsA(isA<Exception>()));
    await stillEncrypted();

    // It fails after the files were decrypted: the attributes can't be written.
    Directory(p.join(folder, '.gitattributes')).createSync();
    await expectLater(connect(box.url), throwsA(isA<Exception>()));
    await stillEncrypted();
  });

  group('a new repository encrypted from its first commit (encryptWith)', () {
    final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    GitVaultRequest request({String? encryptWith}) => GitVaultRequest(
        url: box.url, authorName: 'Mac', authorEmail: 'mac@example.com', deviceName: 'Mac', encryptWith: encryptWith);

    Future<void> syncOnce(String folder, GitVaultSettings settings) async {
      final plain = Vault(IoFileSystem(folder));
      final sync = SyncController(
          repository: await engine.open(folder), settings: settings, vault: plain, keys: MemoryVaultKeyStore([record]));
      await sync.start();
      await sync.syncNow();
      expect(sync.state.problem, isNull);
      expect(sync.state.isEncrypted, isTrue);
      await sync.stop();
      await plain.close();
    }

    test('connecting a plain vault: nothing reaches the repository readable', () async {
      final folder = box.folder('local');
      write(folder, 'Note.md', 'note\n');
      await expectLater(
          GitVaultSetup.connect(engine, folder, request(encryptWith: record.fingerprint), keys: MemoryVaultKeyStore()),
          throwsA(const VaultKeyMissing()),
          reason: 'its key must be in the store');
      final settings = await GitVaultSetup.connect(engine, folder, request(encryptWith: record.fingerprint),
          keys: MemoryVaultKeyStore([record]));
      expect(settings.encryptionKey, record.fingerprint);
      expect(read(folder, '.gitattributes'), contains('filter=git-crypt'));
      await syncOnce(folder, settings);
      expect(read(folder, 'Note.md'), 'note\n', reason: 'plain on the device');
      box.cloneMac();
      expect(GitCrypt.isEncrypted(raw(box.mac, 'Note.md')!), isTrue);
    });

    test('cloning into a new vault: its first notes go up encrypted', () async {
      final folder = box.folder('clone');
      final settings = await GitVaultSetup.clone(engine, folder, request(encryptWith: record.fingerprint),
          keys: MemoryVaultKeyStore([record]));
      expect(settings.encryptionKey, record.fingerprint);
      write(folder, 'First.md', 'first\n');
      await syncOnce(folder, settings);
      box.cloneMac();
      expect(GitCrypt.isEncrypted(raw(box.mac, 'First.md')!), isTrue);
    });
  });
}
