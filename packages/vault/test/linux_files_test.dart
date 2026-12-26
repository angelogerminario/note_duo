import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

// What a Linux disk has more of: names that differ only in their capitals, and links.

void main() {
  test('a rename that only changes capitals keeps another file of that name', () async {
    final vault = Vault(MemoryFileSystem()); // tells capitals apart
    addTearDown(vault.close);
    final small = VaultPath('note.md'), capital = VaultPath('Note.md');
    await vault.writeText(small, 'small');
    await vault.writeText(capital, 'capital');
    await expectLater(vault.move(small, capital), throwsA(VaultAlreadyExists(capital)));
    expect(await vault.readText(small), 'small');
    expect(await vault.readText(capital), 'capital');

    await vault.move(capital, VaultPath('NOTE.md'));
    expect(await vault.readText(VaultPath('NOTE.md')), 'capital');
  });

  group('links', () {
    late Directory dir;
    late Vault vault;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('vault_links_');
      await Directory('${dir.path}/vault/Notes').create(recursive: true);
      vault = Vault(IoFileSystem('${dir.path}/vault', flush: false));
    });
    tearDown(() async {
      await vault.close();
      await dir.delete(recursive: true);
    });

    test(
      'a note that is a link: what it points at is written, renaming and deleting move the link',
      () async {
        final real = File('${dir.path}/real.md')..writeAsStringSync('old');
        final link = Link('${dir.path}/vault/Linked.md')..createSync(real.path);
        await vault.writeText(VaultPath('Linked.md'), 'new');
        expect(link.existsSync(), isTrue);
        expect(real.readAsStringSync(), 'new');

        await vault.move(VaultPath('Linked.md'), VaultPath('Notes/Moved.md'));
        expect(await vault.readText(VaultPath('Notes/Moved.md')), 'new');
        expect(Link('${dir.path}/vault/Notes/Moved.md').existsSync(), isTrue);
        await vault.fs.delete('Notes/Moved.md');
        expect(real.readAsStringSync(), 'new');
      },
    );

    test('a link to nothing is written as a file', () async {
      Link('${dir.path}/vault/Gone.md').createSync('${dir.path}/nowhere.md');
      await vault.fs.write('Gone.md', Uint8List.fromList([65]));
      expect(await vault.readText(VaultPath('Gone.md')), 'A');
    });

    test('a folder that leads back to the vault shows once, another folder shows its notes', () async {
      Directory('${dir.path}/other').createSync();
      File('${dir.path}/other/There.md').writeAsStringSync('x');
      Link('${dir.path}/vault/Notes/Up').createSync('..');
      Link('${dir.path}/vault/Notes/Other').createSync('${dir.path}/other');
      await vault.writeText(VaultPath('Notes/A.md'), 'a');
      final paths = [for (final item in await vault.allItems()) item.path.value];
      expect(paths, unorderedEquals(['Notes', 'Notes/A.md', 'Notes/Other', 'Notes/Other/There.md']));
    });
  }, skip: Platform.isWindows ? 'links need a permission there' : null);
}
