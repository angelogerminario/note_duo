// Files brought in from other apps: their names are whatever someone else wrote, so none may lead out
// of the vault or into a `.git`, nothing is replaced, and one that fails doesn't stop the others.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'support.dart';
import 'vault_encryption_test.dart' show ToyCipher;

OutsideFile file(String path, [String text = 'x']) =>
    OutsideFile.read(path, () async => Uint8List.fromList(utf8.encode(text)));

void main() {
  test('a name is made safe, its extension kept', () {
    expect(incomingName('photo.png'), 'photo.png');
    expect(incomingName(' a:b?.png '), 'a b.png');
    expect(incomingName('name.'), 'name');
    expect(incomingName('gpj\u202e.exe'), 'gpj.exe');
    expect(incomingName('👩‍💻.png'), '👩‍💻.png', reason: 'an emoji keeps its joiner');
    expect(incomingName('???'), 'Untitled');
    expect(incomingName('Cafe\u0301.md'), 'Caf\u00e9.md');
    for (final long in ['${'a' * 400}.png', '${'日' * 400}.png', '${'👍' * 300}.png']) {
      final name = incomingName(long)!;
      expect(name, endsWith('.png'));
      expect(fileNameProblem(name), isNull);
    }
  });

  test('hidden names and every way to write .git are refused', () {
    for (final name in [
      '.git',
      '.GIT',
      '.DS_Store',
      '..',
      '.',
      '.g\u200cit',
      '\u200d.git',
      '.git ',
      '.git.',
      '.git::\$INDEX_ALLOCATION',
      '?.git',
      'git~1',
      'GIT~2',
      'git~1.',
      '\ufeff.git',
    ]) {
      expect(incomingName(name), isNull, reason: jsonEncode(name));
    }
  });

  onEachFileSystem((make) {
    test('hostile paths stay in the folder they were dropped on', () async {
      final t = make();
      await t.vault.createFolder(t.p('In'));
      final result = await t.vault.bringIn([
        file('../out.txt'),
        file('../../etc/out.txt'),
        file('Trip/../../out.txt'),
        file('.git/hooks/post-checkout'),
        file('Trip/.GIT/config'),
        file('Trip/git~1/config'),
        file(r'..\out.txt'),
        file(r'C:\Windows\out.txt'),
        file('/etc/out.txt'),
        file('ok.txt'),
      ], t.p('In'));
      expect(result.added.map((p) => p.value), ['In/C/Windows/out.txt', 'In/etc/out.txt', 'In/ok.txt']);
      expect(result.skipped, 7);
      expect(result.failed, isEmpty);
      for (final item in await t.vault.allItems()) {
        expect(item.path.isWithin(t.p('In')), isTrue, reason: '${item.path}');
      }
    });

    test('nothing is replaced, one that fails is named, the rest come in', () async {
      final t = make();
      await t.externalWrite('In/a.txt', 'old');
      final result = await t.vault.bringIn([
        file('a.txt', 'new'),
        OutsideFile.read('gone.txt', () async => throw const FormatException('gone')),
        file('A.txt', 'third'),
      ], t.p('In'));
      expect(result.failed, ['gone.txt']);
      expect(result.error, isFormatException);
      expect(await t.rawRead('In/a.txt'), 'old');
      expect(result.added, hasLength(2));
      expect([for (final p in result.added) await t.rawRead(p.value)], ['new', 'third']);
    });
  });

  group('a file on this device', () {
    late Directory outside;
    setUp(() => outside = Directory.systemTemp.createTempSync('bring_in_'));
    tearDown(() => outside.deleteSync(recursive: true));

    test('is copied whole, more than one piece long, its own left alone', () async {
      final t = IoTestVault();
      addTearDown(t.dispose);
      final bytes = Uint8List.fromList(List.generate((1 << 21) + 7, (i) => i * 31 % 251));
      final source = File('${outside.path}/big.bin')..writeAsBytesSync(bytes);
      final log = ChangeLog(t.vault.changes);
      final result = await t.vault.bringIn([OutsideFile.at('Trip/big.bin', source.path)], VaultPath.root);
      expect(result.added.single.value, 'Trip/big.bin');
      expect(File(t.abs('Trip/big.bin')).readAsBytesSync(), bytes);
      expect(source.existsSync(), isTrue);
      expect(log.events, contains(VaultCreated(t.p('Trip/big.bin'))));
      expect(await t.rawNames('Trip'), ['big.bin'], reason: 'no temporary file left');
      await log.stop();
    });

    test('gone, or a folder: named, nothing written', () async {
      for (final t in [IoTestVault(), MemoryTestVault()]) {
        addTearDown(t.dispose);
        final result = await t.vault.bringIn([
          OutsideFile.at('gone.txt', '${outside.path}/gone.txt'),
          OutsideFile.at('folder', outside.path),
        ], VaultPath.root);
        expect(result.failed, ['gone.txt', 'folder'], reason: t.label);
        expect(await t.vault.allItems(), isEmpty, reason: t.label);
      }
    });

    test('goes into an encrypted vault encrypted', () async {
      final t = IoTestVault();
      addTearDown(t.dispose);
      final source = File('${outside.path}/a.txt')..writeAsStringSync('secret words');
      await t.vault.setCipher(const ToyCipher());
      await t.vault.createFromFile(t.p('a.txt'), source.path);
      expect(File(t.abs('a.txt')).readAsBytesSync(), isNot(utf8.encode('secret words')));
      expect(await t.vault.readText(t.p('a.txt')), 'secret words');
    });
  });
}
