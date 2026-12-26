// The open vault's files for Quick Look and the share sheet, on real temporary folders: a
// plain vault's file is the file itself; an encrypted one's is a decrypted copy, protected,
// gone when its view is done, and every copy left over goes before the first new one.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/file_protection.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart';

import '../bootstrap/support.dart' show FakeFileProtection;

void main() {
  late Directory temp;
  late FakeFileProtection protection;
  late bool encrypted;
  late String folder;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('note-duo-readable-');
    protection = FakeFileProtection();
    encrypted = false;
    folder = '${temp.path}/caches/decrypted';
  });
  tearDown(() => temp.delete(recursive: true));

  ReadableFiles files() => ReadableFiles(
    root: '${temp.path}/vault',
    encrypted: () => encrypted,
    read: (path) async {
      if (path.value == 'Gone.pdf') throw VaultNotFound(path);
      return Uint8List.fromList(utf8.encode('plain ${path.value}'));
    },
    folder: folder,
    protection: protection,
  );

  test('a plain vault’s file is the file itself', () async {
    final file = await files().open(VaultPath('Pictures/Cat.png'));
    expect(file.path, '${temp.path}/vault/Pictures/Cat.png');
    await file.done();
    expect(Directory(folder).existsSync(), isFalse, reason: 'no copy made');
    expect(protection.calls, isEmpty);
  });

  test('an encrypted vault’s file is a protected decrypted copy, gone when done', () async {
    encrypted = true;
    final readable = files();
    final file = await readable.open(VaultPath('Papers/Report.pdf'));
    expect(file.path, startsWith('$folder/'));
    expect(file.path, endsWith('/Report.pdf'), reason: 'the name Quick Look and Share show');
    expect(File(file.path).readAsStringSync(), 'plain Papers/Report.pdf');
    expect(protection.calls, [(file.path, ProtectionClass.completeUnlessOpen)]);

    final other = await readable.open(VaultPath('Report.pdf'));
    expect(other.path, isNot(file.path), reason: 'two copies of the same name side by side');

    await file.done();
    expect(File(file.path).existsSync(), isFalse);
    expect(File(file.path).parent.existsSync(), isFalse);
    expect(File(other.path).existsSync(), isTrue);
    await other.done();
  });

  test('copies left over go before the first new one, and all of them on removeAll', () async {
    encrypted = true;
    final left = File('$folder/old/Left.pdf')..createSync(recursive: true);
    final readable = files();
    final file = await readable.open(VaultPath('New.pdf'));
    expect(left.existsSync(), isFalse);
    expect(File(file.path).existsSync(), isTrue);
    await readable.removeAll();
    expect(Directory(folder).existsSync(), isFalse);
    await file.done(); // already gone: nothing to do
  });

  test('a file that can’t be read makes no copy', () async {
    encrypted = true;
    await expectLater(files().open(VaultPath('Gone.pdf')), throwsA(isA<VaultNotFound>()));
    expect(Directory(folder).existsSync(), isFalse);
  });
}
