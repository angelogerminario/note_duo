// The guard on folders picked in Files (ReadOnlyFileSystem): a vault over it reads, lists and
// watches, and every change fails with VaultAccessDenied without touching the folder.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vault/vault.dart';

void main() {
  late Directory dir;
  late Vault vault;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('read-only-');
    await Directory('${dir.path}/Projects').create();
    await File('${dir.path}/Projects/Plan.md').writeAsString('# Plan\n');
    await File('${dir.path}/Note.md').writeAsString('text');
    vault = Vault(ReadOnlyFileSystem(IoFileSystem(dir.path)));
  });

  tearDown(() async {
    await vault.close();
    await dir.delete(recursive: true);
  });

  Future<List<String>> everything() async => [
        await for (final e in dir.list(recursive: true)) e.path.substring(dir.path.length + 1),
      ]..sort();

  test('reads and lists like the folder it wraps', () async {
    expect([for (final i in await vault.allItems()) i.path.value], ['Note.md', 'Projects', 'Projects/Plan.md']);
    expect(await vault.readText(VaultPath('Projects/Plan.md')), '# Plan\n');
    expect(await vault.readMetadata('vault'), isNull);
  });

  test('every change is refused and the folder stays as it was', () async {
    final before = await everything();
    final refusals = <Future<void> Function()>[
      () => vault.writeText(VaultPath('Note.md'), 'changed'),
      () => vault.create(VaultPath('New.md'), Uint8List(0)),
      () => vault.createFolder(VaultPath('Folder')),
      () => vault.writeMetadata('vault', const VaultConfig().toJson()),
      () => vault.bootstrap(),
      () => vault.move(VaultPath('Note.md'), VaultPath('Moved.md')),
      () => vault.trash(VaultPath('Note.md')),
    ];
    for (final refusal in refusals) {
      await expectLater(refusal(), throwsA(isA<VaultAccessDenied>()));
    }
    expect(await everything(), before);
    expect(utf8.decode(await File('${dir.path}/Note.md').readAsBytes()), 'text');
  });

  test('external changes are still seen', () async {
    final changes = <VaultChange>[];
    final sub = vault.changes.listen(changes.add);
    await vault.pollNow();
    await File('${dir.path}/Added.md').writeAsString('new');
    await vault.pollNow();
    expect(changes.whereType<VaultCreated>().map((c) => c.path.value), ['Added.md']);
    await sub.cancel();
  });
}
