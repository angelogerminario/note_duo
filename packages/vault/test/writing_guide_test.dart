// The app's writing guide in a vault: written when missing, never over somebody's own file.
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

import 'vault_encryption_test.dart' show ToyCipher;

void main() {
  final path = WritingGuide.path;

  group('the text', () {
    test('is one of the known versions, the last', () {
      expect(
        WritingGuide.versionOf(WritingGuide.bytes),
        WritingGuide.version,
        reason:
            'The text changed: raise its version and add ${WritingGuide.hashOf(WritingGuide.bytes)} to WritingGuide.versions.',
      );
      expect(utf8.decode(WritingGuide.bytes), contains('version: "${WritingGuide.version}"'));
    });

    test('is the same with Windows’ line endings, not with a word changed', () {
      final text = utf8.decode(WritingGuide.bytes);
      expect(WritingGuide.versionOf(utf8.encode(text.replaceAll('\n', '\r\n'))), WritingGuide.version);
      expect(WritingGuide.versionOf(utf8.encode('$text\nMine too.\n')), isNull);
    });
  });

  group('in a vault', () {
    late Vault vault;
    late MemoryFileSystem files;
    setUp(() {
      vault = Vault(files = MemoryFileSystem());
      addTearDown(vault.close);
    });
    Future<void> put(String text) async {
      await files.createFolder(path.parent!.value);
      await files.write(path.value, utf8.encode(text));
    }

    test('it is written when missing, once, and no list shows it', () async {
      expect(await vault.settleWritingGuide(on: true), isTrue);
      expect(await files.read(path.value), WritingGuide.bytes);
      expect(await vault.settleWritingGuide(on: true), isFalse);
      expect(await vault.allItems(), isEmpty);
    });

    test('a changed one, somebody’s own and a newer app’s stay, on or off', () async {
      for (final text in ['${utf8.decode(WritingGuide.bytes)}\nMine too.\n', '', 'x' * 100000]) {
        await put(text);
        for (final on in [true, false]) {
          expect(await vault.settleWritingGuide(on: on), isFalse);
          expect(utf8.decode(await files.read(path.value)), text);
        }
      }
    });

    test('off takes it away with the folders it leaves empty, not with others’ guides', () async {
      await vault.settleWritingGuide(on: true);
      expect(await vault.settleWritingGuide(on: false), isTrue);
      expect(await files.list(''), isEmpty);
      expect(await vault.settleWritingGuide(on: false), isFalse);

      await vault.settleWritingGuide(on: true);
      await files.createFolder('.agents/skills/other');
      await vault.settleWritingGuide(on: false);
      expect([for (final e in await files.list('.agents/skills')) e.name], ['other']);
    });

    test('an encrypted vault has it encrypted, as every file', () async {
      await vault.setCipher(const ToyCipher());
      expect(await vault.settleWritingGuide(on: true), isTrue);
      expect(await files.read(path.value), isNot(WritingGuide.bytes));
      expect(await vault.readBytes(path), WritingGuide.bytes);
      expect(await vault.settleWritingGuide(on: true), isFalse);
      expect(await vault.settleWritingGuide(on: false), isTrue);
    });

    test('a file in its folder’s place, or a folder in its own, is left alone', () async {
      await files.write('.agents', utf8.encode('mine'));
      expect(await vault.settleWritingGuide(on: true), isFalse);
      expect(utf8.decode(await files.read('.agents')), 'mine');
      await files.delete('.agents');
      await files.createFolder(path.value);
      for (final on in [true, false]) {
        expect(await vault.settleWritingGuide(on: on), isFalse);
      }
      expect((await files.stat(path.value))!.isFolder, isTrue);
    });
  });

  test('the setting is in vault.json only when it is off', () {
    const config = VaultConfig();
    expect(config.toJson(), isNot(contains('writingGuide')));
    final off = config.withWritingGuide(on: false).withFolders(newNoteFolder: 'Inbox');
    expect(off.toJson()['writingGuide'], isFalse);
    expect(VaultConfig.fromJson(off.toJson()).writingGuide, isFalse);
    expect(off.withWritingGuide(on: true), config.withFolders(newNoteFolder: 'Inbox'));
    expect(VaultConfig.fromJson(const {'writingGuide': 'no'}).writingGuide, isTrue);
  });

  group('a vault made by somebody else', () {
    late Directory place;
    late Vault vault;
    setUp(() {
      place = Directory.systemTemp.createTempSync('hostile_guide_');
      addTearDown(() => place.deleteSync(recursive: true));
      Directory('${place.path}/vault/.git').createSync(recursive: true);
      Directory('${place.path}/outside').createSync();
      vault = Vault(IoFileSystem('${place.path}/vault', flush: false));
      addTearDown(vault.close);
    });

    // Every step of the way to the file as a link: out of the vault, and into its .git.
    final steps = path.components;
    for (final target in ['outside', 'vault/.git']) {
      for (var i = 0; i < steps.length; i++) {
        test('a link to $target at ${steps[i]} is not followed', () async {
          final to = '${place.path}/$target';
          final link = '${place.path}/vault/${steps.take(i + 1).join('/')}';
          Directory(link).parent.createSync(recursive: true);
          final isFile = i == steps.length - 1;
          // Where the link leads, the app's own guide lies: turning it off must not delete it.
          final there = File([to, ...steps.skip(i + 1), if (isFile) 'guide'].join('/'));
          Link(link).createSync(isFile ? there.path : to);
          expect(await vault.settleWritingGuide(on: true), isFalse);
          expect(Directory(to).listSync(recursive: true), isEmpty);

          there
            ..createSync(recursive: true)
            ..writeAsBytesSync(WritingGuide.bytes);
          expect(await vault.settleWritingGuide(on: false), isFalse);
          expect(there.existsSync(), isTrue);
          expect(FileSystemEntity.isLinkSync(link), isTrue);
        });
      }
    }

    test('turning it off keeps a folder with a link to nowhere in it', () async {
      await vault.settleWritingGuide(on: true);
      final link = Link('${place.path}/vault/.agents/skills/theirs')..createSync('nowhere');
      expect(await vault.settleWritingGuide(on: false), isTrue);
      expect(FileSystemEntity.isLinkSync(link.path), isTrue);
      expect(Directory('${place.path}/vault/.agents/skills/note-duo').existsSync(), isFalse);
    });
  }, testOn: '!windows');
}
