// A vault made by somebody else: links in circles and out of it, things that aren't files, odd settings.
@TestOn('!windows')
library;

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'vault_encryption_test.dart' show ToyCipher;

void main() {
  late Directory place;
  late IoFileSystem files;
  setUp(() {
    place = Directory.systemTemp.createTempSync('hostile_vault_');
    addTearDown(() => place.deleteSync(recursive: true));
    Directory('${place.path}/vault').createSync();
    files = IoFileSystem('${place.path}/vault', flush: false);
  });

  /// Every path a walk through the vault finds.
  Future<List<String>> walk() async {
    final found = <String>[];
    Future<void> into(String folder) async {
      for (final e in await files.list(folder)) {
        final path = folder.isEmpty ? e.name : '$folder/${e.name}';
        found.add(path);
        if (found.length > 5000) fail('no end: $path');
        if (e.stat.isFolder) await into(path);
      }
    }

    await into('');
    return found..sort();
  }

  test('folders that link to each other are listed once each', () async {
    Directory('${files.root}/a').createSync();
    Directory('${files.root}/b').createSync();
    Link('${files.root}/a/to b').createSync('../b');
    Link('${files.root}/b/to a').createSync('../a');
    expect(await walk(), ['a', 'a/to b', 'b', 'b/to a']);
  });

  test('many folders full of links to each other have an end', () async {
    for (var i = 0; i < 6; i++) {
      Directory('${files.root}/$i').createSync();
      for (var j = 0; j < 6; j++) {
        if (i != j) Link('${files.root}/$i/$j').createSync('../$j');
      }
    }
    expect((await walk()).length, 6 + 6 * 5 + 6 * 5 * 4 + 6 * 5 * 4 * 3);
  });

  test('a pipe and a link to a device are no files', () async {
    expect(Process.runSync('mkfifo', ['${files.root}/pipe.md']).exitCode, 0);
    Link('${files.root}/zero.md').createSync('/dev/zero');
    File('${files.root}/note.md').writeAsStringSync('hello');
    expect(await walk(), ['note.md']);
    expect(await files.stat('pipe.md'), isNull);
    await expectLater(files.read('pipe.md'), throwsA(isA<FsFailure>()));
    await expectLater(files.read('zero.md'), throwsA(isA<FsNotFound>()));
    await expectLater(files.read('missing.md'), throwsA(isA<FsNotFound>()));
  });

  test('turning encryption on leaves what is outside alone', () async {
    Directory('${place.path}/other').createSync();
    final outside = File('${place.path}/other/mine.txt')..writeAsStringSync('mine');
    File('${files.root}/note.md').writeAsStringSync('hello');
    Link('${files.root}/folder').createSync('../other');
    Link('${files.root}/file.txt').createSync('../other/mine.txt');
    Link('${files.root}/same.md').createSync('note.md');
    final vault = Vault(files);
    addTearDown(vault.close);
    expect(await vault.convertAllFiles(encrypt: true, cipher: const ToyCipher()), 1);
    expect(outside.readAsStringSync(), 'mine');
    expect(await vault.unencryptedFiles(const ToyCipher()), isEmpty);
  });

  test('odd values in vault.json: the defaults, and the vault opens', () {
    for (final odd in ['"one"', '[]', 'true', '1e999', 'null']) {
      expect(migrateConfig('{"formatVersion": $odd, "newNoteFolder": 3}').config.newNoteFolder, '');
    }
    expect(Bookmark.fromJson({'id': 'a', 'path': 'A.md', 'anchor': 3, 'title': <Object>[]})?.title, isNull);
  });

  test('no folder for new things leads into .git or .noteduo', () {
    const d = VaultConfig();
    for (final bad in ['.git/hooks', './.git/hooks', r'a\.GIT\hooks', '.noteduo', 'git~1/hooks', '/.git']) {
      final config = VaultConfig.fromJson({
        for (final key in ['attachmentFolder', 'drawingFolder', 'newNoteFolder', 'dailyNoteFolder']) key: bad,
        'scratchpadPath': '$bad/x',
      });
      expect(config.newNoteFolder, d.newNoteFolder, reason: bad);
      expect(config.drawingFolder, d.drawingFolder, reason: bad);
      expect(config.scratchpadPath, d.scratchpadPath, reason: bad);
      expect(config.attachmentFolderFor(null), VaultPath('attachments'), reason: bad);
      expect(config.dailyNoteOf(DateTime(2026, 3, 4)), VaultPath('Daily/2026-03-04.md'), reason: bad);
      expect(
        d.withFolders(attachmentFolder: bad, newNoteFolder: bad),
        d,
        reason: bad,
      );
    }
    final format = VaultConfig.fromJson(
      jsonDecode('{"dailyNoteFolder": "", "dailyNoteFormat": ".git/hooks/DD"}') as Map<String, Object?>,
    );
    expect(format.dailyNoteOf(DateTime(2026, 3, 4)), VaultPath('2026-03-04.md'));
  });
}
