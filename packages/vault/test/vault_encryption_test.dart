// Encrypted local vaults at the vault level (with a toy cipher: git-crypt's is tested
// in `sync`).
import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';

/// `ENC!` then the bytes XOR 0x5A: easy to tell apart on disk, reversible.
final class ToyCipher implements VaultFileCipher {
  const ToyCipher();

  static final _tag = ascii.encode('ENC!');

  @override
  Uint8List encrypt(Uint8List data) => Uint8List.fromList([..._tag, for (final b in data) b ^ 0x5A]);

  @override
  Uint8List decrypt(Uint8List data) =>
      isEncrypted(data) ? Uint8List.fromList([for (final b in data.skip(4)) b ^ 0x5A]) : data;

  @override
  bool isEncrypted(Uint8List header) =>
      header.length >= 4 && header[0] == 0x45 && header[1] == 0x4E && header[2] == 0x43 && header[3] == 0x21;

  @override
  int get headerLength => 4;
}

void main() {
  const cipher = ToyCipher();

  onEachFileSystem((make) {
    Future<bool> encryptedOnDisk(TestVault t, String path) async =>
        cipher.isEncrypted(await t.fs.read(path));

    test('the trash: its record is encrypted, and survives turning encryption off', () async {
      final t = make();
      await t.vault.setCipher(cipher);
      await t.vault.writeText(t.p('Dir/Note.md'), 'secret');
      final inTrash = await t.vault.trash(t.p('Dir/Note.md'));
      expect(await encryptedOnDisk(t, '.trash/.noteduo-trash.json'), isTrue);
      expect(await encryptedOnDisk(t, '.trash/Note.md'), isTrue);
      await t.vault.convertAllFiles(encrypt: false, cipher: cipher);
      await t.vault.setCipher(null);
      expect((await t.vault.restore(inTrash)).path, t.p('Dir/Note.md'));
      expect(await t.rawRead('Dir/Note.md'), 'secret');
    });

    test('turning on encrypts every file, reads stay plain, turning off decrypts', () async {
      final t = make();
      await t.vault.bootstrap();
      await t.externalWrite('Note.md', '# Secret\n');
      await t.externalWrite('Folder/Deep.md', 'deep\n');
      await t.externalWrite('.trash/Old.md', 'old\n');
      final marker = VaultEncryptionMarker(keyFingerprint: 'abc123');

      await t.vault.writeEncryptionMarker(marker);
      await t.vault.setCipher(cipher);
      final changed = await t.vault.convertAllFiles(encrypt: true, cipher: cipher);
      expect(changed, 4);
      for (final path in ['Note.md', 'Folder/Deep.md', '.trash/Old.md', '.noteduo/vault.json']) {
        expect(await encryptedOnDisk(t, path), isTrue, reason: path);
      }
      expect(await t.rawRead('.noteduo/encryption.json'), contains('abc123'), reason: 'the marker stays plain');
      expect(await Vault.encryptionMarker(t.fs), marker);
      expect(await t.vault.readText(t.p('Note.md')), '# Secret\n');
      expect((await t.vault.bootstrap()).toJson(), const VaultConfig().toJson(), reason: 'metadata reads');
      await t.vault.writeText(t.p('New.md'), 'new\n');
      expect(await encryptedOnDisk(t, 'New.md'), isTrue);
      expect(await t.vault.convertAllFiles(encrypt: true, cipher: cipher), 0, reason: 'idempotent');

      // A file another app put there shows, and is encrypted by the next sweep.
      await t.externalWrite('Dropped.md', 'dropped\n');
      expect(await t.vault.readText(t.p('Dropped.md')), 'dropped\n');
      expect(await t.vault.unencryptedFiles(cipher), [t.p('Dropped.md')]);
      await t.vault.convertAllFiles(encrypt: true, cipher: cipher);
      expect(await t.vault.unencryptedFiles(cipher), isEmpty);

      // Turning off: marker "off", reads still decrypt while files go back to plain.
      await t.vault.writeEncryptionMarker(marker.turningOff());
      await t.vault.convertAllFiles(encrypt: false, cipher: cipher);
      await t.vault.writeEncryptionMarker(null);
      await t.vault.setCipher(null);
      expect(await t.rawRead('Note.md'), '# Secret\n');
      expect(await t.rawRead('New.md'), 'new\n');
      expect(await t.fileExists('.noteduo/encryption.json'), isFalse);
      expect(await Vault.encryptionMarker(t.fs), isNull);
      await t.vault.writeText(t.p('After.md'), 'plain\n');
      expect(await t.rawRead('After.md'), 'plain\n');
    });

    test('an interrupted conversion finishes on the next sweep', () async {
      final t = make();
      await t.externalWriteBytes('A.md', cipher.encrypt(utf8.encode('a\n')));
      await t.externalWrite('B.md', 'b\n');
      await t.vault.setCipher(cipher);
      expect(await t.vault.readText(t.p('A.md')), 'a\n');
      expect(await t.vault.readText(t.p('B.md')), 'b\n', reason: 'a plain file reads during the sweep');
      expect(await t.vault.convertAllFiles(encrypt: true, cipher: cipher), 1);
      expect(await encryptedOnDisk(t, 'B.md'), isTrue);
      expect(await t.vault.readText(t.p('B.md')), 'b\n');
    });

    test('conversion keeps modification dates and reports nothing', () async {
      final t = make();
      await t.externalWrite('Note.md', 'note\n');
      final before = (await t.fs.stat('Note.md'))!.modified;
      final log = ChangeLog(t.vault.changes);
      await t.vault.pollNow();
      await t.vault.convertAllFiles(encrypt: true, cipher: cipher);
      await t.vault.pollNow();
      expect((await t.fs.stat('Note.md'))!.modified, before);
      expect(log.events, isEmpty);
      await log.stop();
    });

    test('big files go through a worker isolate both ways', () async {
      final t = make();
      await t.vault.setCipher(cipher);
      final big = Uint8List.fromList([for (var i = 0; i < 300 * 1024; i++) i % 251]);
      await t.vault.write(t.p('Big.bin'), big);
      expect(await encryptedOnDisk(t, 'Big.bin'), isTrue);
      expect(await t.vault.readBytes(t.p('Big.bin')), big);
    });

    test('.git and our temporary files are left alone', () async {
      final t = make();
      await t.externalWrite('.git/HEAD', 'ref: refs/heads/main\n');
      await t.externalWrite('Note.md', 'note\n');
      await t.vault.convertAllFiles(encrypt: true, cipher: cipher);
      expect(await t.rawRead('.git/HEAD'), 'ref: refs/heads/main\n');
    });
  });

  test('the marker in its set shape; anything else is no marker', () {
    final marker = VaultEncryptionMarker.decode(
        utf8.encode('{"format":"git-crypt","keyFingerprint":"f1","state":"off"}'));
    expect(marker, const VaultEncryptionMarker(keyFingerprint: 'f1', state: 'off'));
    expect(marker!.isTurningOff, isTrue);
    expect(VaultEncryptionMarker.decode(utf8.encode('not json')), isNull);
    expect(VaultEncryptionMarker.decode(utf8.encode('{"format":"git-crypt"}')), isNull);
  });
}
