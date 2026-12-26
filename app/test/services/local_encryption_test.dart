// Encrypted local vaults through the host, on real temporary folders: turned on and off,
// resumed at open, files other apps added.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import 'support.dart';

void main() {
  late AppDirectories dirs;
  late FakeFolderAccess folders;
  late MemoryVaultKeyStore keys;
  late LocalVaultHost host;
  final record = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());

  setUp(() async {
    dirs = await tempDirectories();
    folders = FakeFolderAccess();
    keys = MemoryVaultKeyStore();
    host = LocalVaultHost(dirs: dirs, folders: folders, testFiles: () async => const {}, keys: keys);
  });

  Future<VaultSession> open(VaultRecord vault) async {
    final session = await host.open(vault);
    addTearDown(session.close);
    return session;
  }

  Uint8List raw(String root, String path) => File('$root/$path').readAsBytesSync();

  test('turning on encrypts the files; the vault and its index read them; turning off', () async {
    final vault = await host.createBuiltIn('Vault');
    final root = '${dirs.documents}/Vault';
    File('$root/Note.md').writeAsStringSync('# Hinge\nsecret words\n');
    final session = await open(vault);
    final encryption = session.encryption!;
    expect(encryption.state.value.phase, LocalEncryptionPhase.off);

    final phases = <LocalEncryptionPhase>[];
    encryption.state.addListener(() => phases.add(encryption.state.value.phase));
    await encryption.turnOn(record);
    expect(phases.first, LocalEncryptionPhase.encrypting);
    expect(encryption.state.value.phase, LocalEncryptionPhase.on);
    expect(await keys.byFingerprint(record.fingerprint), isNotNull, reason: 'the key is saved first');
    expect(GitCrypt.isEncrypted(raw(root, 'Note.md')), isTrue);
    expect(GitCrypt.isEncrypted(raw(root, '.noteduo/vault.json')), isTrue);
    expect(await session.vault.readText(VaultPath('Note.md')), '# Hinge\nsecret words\n');
    await session.vault.writeText(VaultPath('New.md'), 'new\n');
    expect(GitCrypt.isEncrypted(raw(root, 'New.md')), isTrue);
    await session.indexer.scan();
    expect(await session.index.search('secret'), isNotEmpty, reason: 'the index reads through the vault');

    await encryption.turnOff();
    expect(encryption.state.value.phase, LocalEncryptionPhase.off);
    expect(File('$root/Note.md').readAsStringSync(), '# Hinge\nsecret words\n');
    expect(File('$root/New.md').readAsStringSync(), 'new\n');
    expect(File('$root/.noteduo/encryption.json').existsSync(), isFalse);
  });

  test('an encrypted vault opens with its key; without it, VaultLocked', () async {
    final vault = await host.createBuiltIn('Vault');
    final root = '${dirs.documents}/Vault';
    File('$root/Note.md').writeAsStringSync('note\n');
    final first = await host.open(vault);
    await first.encryption!.turnOn(record);
    await first.close();

    final session = await open(vault);
    expect(session.encryption!.state.value.phase, LocalEncryptionPhase.on);
    expect(await session.vault.readText(VaultPath('Note.md')), 'note\n');
    await session.close();

    await keys.remove(record.fingerprint);
    await expectLater(
      host.open(vault),
      throwsA(isA<VaultLocked>().having((e) => e.marker.keyFingerprint, 'fingerprint', record.fingerprint)),
    );
    expect(GitCrypt.isEncrypted(raw(root, 'Note.md')), isTrue, reason: 'nothing was touched');
  });

  test('opening finishes an interrupted turn-off and encrypts files other apps added', () async {
    final vault = await host.createBuiltIn('Vault');
    final root = '${dirs.documents}/Vault';
    File('$root/A.md').writeAsStringSync('a\n');
    final first = await host.open(vault);
    await first.encryption!.turnOn(record);
    await first.close();

    // Another app drops a file in: encrypted when the vault opens.
    File('$root/Dropped.md').writeAsStringSync('dropped\n');
    var session = await host.open(vault);
    await session.encryption!.resume();
    expect(GitCrypt.isEncrypted(raw(root, 'Dropped.md')), isTrue);
    expect(session.encryption!.state.value.unencrypted, isEmpty);
    await session.close();

    // The app quit while turning encryption off: the marker says "off", one file is plain.
    await host.known.set(vault.id, null);
    File(
      '$root/.noteduo/encryption.json',
    ).writeAsStringSync('{"format":"git-crypt","keyFingerprint":"${record.fingerprint}","state":"off"}');
    File('$root/A.md').writeAsStringSync('a\n');
    session = await open(vault);
    expect(await session.vault.readText(VaultPath('Dropped.md')), 'dropped\n');
    await session.encryption!.resume();
    expect(session.encryption!.state.value.phase, LocalEncryptionPhase.off);
    expect(File('$root/Dropped.md').readAsStringSync(), 'dropped\n');
    expect(File('$root/A.md').readAsStringSync(), 'a\n');
    expect(File('$root/.noteduo/encryption.json').existsSync(), isFalse);
  });

  test('a mark taken away or changed outside stops the vault until the user says which holds', () async {
    final vault = await host.createBuiltIn('Vault');
    final root = '${dirs.documents}/Vault';
    final mark = File('$root/.noteduo/encryption.json');
    final first = await host.open(vault);
    await first.encryption!.turnOn(record);
    await first.close();
    // As the app finds it at the next launch.
    host = LocalVaultHost(dirs: dirs, folders: folders, testFiles: () async => const {}, keys: keys);
    Matcher changed({required bool otherKey}) =>
        throwsA(isA<VaultEncryptionChanged>().having((e) => e.otherKey, 'otherKey', otherKey));

    mark.deleteSync();
    await expectLater(host.open(vault), changed(otherKey: false));
    await host.settleEncryption(vault, keep: true);
    var session = await host.open(vault);
    await session.vault.writeText(VaultPath('New.md'), 'new\n');
    expect(GitCrypt.isEncrypted(raw(root, 'New.md')), isTrue);
    await session.close();

    mark.writeAsStringSync('{"keyFingerprint":"${record.fingerprint}","state":"off"}');
    await expectLater(host.open(vault), changed(otherKey: false));
    expect(GitCrypt.isEncrypted(raw(root, 'New.md')), isTrue, reason: 'nothing is decrypted');

    // Another key, one this device has too.
    final other = VaultKeyRecord.fromPhrase(RecoveryPhrase.generate());
    await keys.save(other);
    mark.writeAsStringSync('{"keyFingerprint":"${other.fingerprint}"}');
    await expectLater(host.open(vault), changed(otherKey: true));
    await host.settleEncryption(vault, keep: true);
    session = await host.open(vault);
    expect(await session.vault.readText(VaultPath('New.md')), 'new\n');

    // Turned off in the app: nothing to ask at the next open.
    await session.encryption!.turnOff();
    await session.close();
    session = await host.open(vault);
    await session.close();

    // Turned off elsewhere by the user: taken once, not asked again.
    session = await host.open(vault);
    await session.encryption!.turnOn(record);
    await session.close();
    mark.deleteSync();
    await expectLater(host.open(vault), changed(otherKey: false));
    await host.settleEncryption(vault, keep: false);
    session = await open(vault);
    await session.encryption!.resume();
    expect(session.encryption!.isOn, isFalse);
    expect(File('$root/New.md').readAsStringSync(), 'new\n', reason: 'what was still encrypted is not lost');
    expect(mark.existsSync(), isFalse);
  });

  test('a picked folder encrypted elsewhere reads with the key and is never rewritten', () async {
    final root = await tempFolder('Picked', {'Plain.md': 'plain\n'});
    File(
      '$root/Secret.md',
    ).writeAsBytesSync(GitCrypt.encrypt(Uint8List.fromList('secret\n'.codeUnits), record.key));
    Directory('$root/.noteduo').createSync();
    File('$root/.noteduo/encryption.json').writeAsStringSync('{"keyFingerprint":"${record.fingerprint}"}');
    await keys.save(record);
    folders.nextPick = root;
    final session = await open((await host.pickFolder())!);
    expect(await session.vault.readText(VaultPath('Secret.md')), 'secret\n');
    await session.encryption!.resume();
    await session.encryption!.turnOff();
    expect(File('$root/Plain.md').readAsStringSync(), 'plain\n', reason: 'read-only: not encrypted');
    expect(GitCrypt.isEncrypted(raw(root, 'Secret.md')), isTrue, reason: 'read-only: not decrypted');
  });
}
