// Vault.append: a PDF's update added at the end of the file (docs/formats/PDF.md), on both
// file systems; written whole, encrypted, in an encrypted vault.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';
import 'vault_encryption_test.dart' show ToyCipher;

void main() {
  Uint8List bytes(String s) => utf8.encode(s);

  onEachFileSystem((make) {
    test('adds at the end, reported as our own change', () async {
      final t = make();
      await t.vault.bootstrap();
      await t.vault.write(t.p('A.pdf'), bytes('%PDF-1.7 body %%EOF\n'));
      final changes = <VaultChange>[];
      final sub = t.vault.changes.listen(changes.add);
      addTearDown(sub.cancel);
      await t.vault.append(t.p('A.pdf'), bytes('update %%EOF\n'), length: 20);
      expect(await t.rawRead('A.pdf'), '%PDF-1.7 body %%EOF\nupdate %%EOF\n');
      expect(changes.whereType<VaultModified>().map((c) => c.path), [t.p('A.pdf')]);
      await t.dispose();
    });

    test('a file of another length is left alone', () async {
      final t = make();
      await t.vault.bootstrap();
      await t.vault.write(t.p('A.pdf'), bytes('%PDF-1.7 body %%EOF\n'));
      await expectLater(
        t.vault.append(t.p('A.pdf'), bytes('update'), length: 19),
        throwsA(isA<VaultFileChanged>()),
      );
      expect(await t.rawRead('A.pdf'), '%PDF-1.7 body %%EOF\n');
      await expectLater(t.vault.append(t.p('B.pdf'), bytes('x'), length: 0), throwsA(isA<VaultNotFound>()));
      await t.dispose();
    });

    test('an encrypted vault writes the file whole, encrypted', () async {
      const cipher = ToyCipher();
      final t = make();
      await t.vault.bootstrap();
      await t.vault.setCipher(cipher);
      await t.vault.write(t.p('A.pdf'), bytes('%PDF body'));
      await t.vault.append(t.p('A.pdf'), bytes(' more'), length: 9);
      expect(utf8.decode(await t.vault.readBytes(t.p('A.pdf'))), '%PDF body more');
      expect(cipher.isEncrypted(await t.fs.read('A.pdf')), isTrue);
      await expectLater(
        t.vault.append(t.p('A.pdf'), bytes('x'), length: 9),
        throwsA(isA<VaultFileChanged>()),
      );
      await t.dispose();
    });
  });

  test('a read-only vault refuses', () async {
    final memory = MemoryFileSystem();
    await memory.write('A.pdf', Uint8List(2));
    final vault = Vault(ReadOnlyFileSystem(memory));
    await expectLater(
      vault.append(VaultPath('A.pdf'), Uint8List(1), length: 2),
      throwsA(isA<VaultAccessDenied>()),
    );
    unawaited(vault.close());
  });
}
