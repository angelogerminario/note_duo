// Files this disk can't hold (WorkTree): never written, never committed as deleted.
import 'dart:io';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_crypt_filter.dart';
import 'package:sync/src/git/git_dart/git_dart_backend.dart';
import 'package:sync/src/git/git_errors.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart' show windowsRefusesPath;

import 'support/sandbox.dart';

/// The Mac's side writes such names to the disk, which Windows can't.
const _mac = '!windows';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  /// A PC's clone of the remote: Windows' rule for names, on this disk.
  Future<GitDartBackend> pc() async {
    final repo = await engine.create(box.folder('pc'));
    await repo.setRemote(box.url, branch: 'main');
    return GitDartBackend.open(box.folder('pc'), refuses: windowsRefusesPath);
  }

  List<String> remoteFiles() => git(['ls-tree', '-r', '--name-only', '-z', 'main'], box.remote).split('\x00')
    ..removeWhere((f) => f.isEmpty)
    ..sort();

  test('names Windows refuses: left out, listed, kept through commits both ways', testOn: _mac, () async {
    box.macCommit({'What?.md': 'why\n', 'con/a.md': 'a\n', 'ok.md': 'one\n'});
    final repo = await pc();
    await pull(repo);
    expect(read(repo.folder, 'ok.md'), 'one\n');
    expect(read(repo.folder, 'What?.md'), isNull);
    expect(await repo.leftOut(), ['What?.md', 'con/a.md']);
    expect(await statusPaths(repo), isEmpty);

    write(repo.folder, 'ok.md', 'two\n');
    await repo.commitWorkTree('edit', testAuthor);
    await repo.push();
    expect(remoteFiles(), ['What?.md', 'con/a.md', 'ok.md']);

    // Changed, then renamed and deleted on the Mac: the new name arrives, the folder stays clean.
    box.macPull();
    box.macCommit({'What?.md': 'because\n'});
    await pull(repo);
    expect(await statusPaths(repo), isEmpty);
    box.macCommit({'What?.md': null, 'What.md': 'because\n', 'con/a.md': null});
    await pull(repo);
    expect(read(repo.folder, 'What.md'), 'because\n');
    expect(await repo.leftOut(), isEmpty);
    expect(await statusPaths(repo), isEmpty);
  });

  test('encryption turned on or off reaches a file left out', testOn: _mac, () async {
    box.macCommit({'What?.md': 'why\n', 'ok.md': 'one\n'});
    final repo = await pc();
    await pull(repo);
    expect(await repo.leftOut(), ['What?.md']);
    List<int> stored(String path) => gitBytes(['cat-file', 'blob', 'main:$path'], box.remote);

    await repo.setFilter(GitCryptFilter(GitCryptKey.generate()));
    write(repo.folder, '.gitattributes', GitCryptFilter.attributesAdding(null));
    await repo.commitWorkTree('on', testAuthor);
    await repo.push();
    expect(GitCrypt.isEncrypted(stored('What?.md')), isTrue);
    expect(GitCrypt.isEncrypted(stored('ok.md')), isTrue);
    expect(await statusPaths(repo), isEmpty);

    File(p.join(repo.folder, '.gitattributes')).deleteSync();
    await expectLater(repo.commitWorkTree('off', testAuthor), throwsA(isA<GitEncryptionLost>()));
    await repo.acceptEncryptionRules();
    await repo.commitWorkTree('off', testAuthor);
    await repo.push();
    expect(String.fromCharCodes(stored('What?.md')), 'why\n');
    expect(String.fromCharCodes(stored('ok.md')), 'one\n');
    expect(await repo.leftOut(), ['What?.md']);
    expect(await statusPaths(repo), isEmpty);
  });

  final ignoresCase = Directory(Directory.systemTemp.path.toUpperCase()).existsSync();

  test('two names that differ in capitals: one is here, the other is never lost', () async {
    // Made from blobs: this disk can't hold both either.
    git(['init', '-b', 'main', box.mac], box.root, home: box.root);
    for (final (name, text) in [('Todo.md', 'big\n'), ('todo.md', 'small\n')]) {
      write(box.root, 'blob', text);
      final id = box.macGit(['hash-object', '-w', p.join(box.root, 'blob')]);
      box.macGit(['update-index', '--add', '--cacheinfo', '100644,$id,$name']);
    }
    box.macGit(['commit', '-m', 'two']);
    box.macGit(['push', box.remote, 'main']);
    final repo = await pc();
    await pull(repo);
    expect(await repo.leftOut(), ['todo.md']);
    expect(await statusPaths(repo), isEmpty);

    write(repo.folder, 'Todo.md', 'edited\n');
    await repo.commitWorkTree('edit', testAuthor);
    await repo.push();
    expect(remoteFiles(), ['Todo.md', 'todo.md']);
    expect(git(['show', 'main:todo.md'], box.remote), 'small');

    // The one here deleted: the other stays in the repository, commit after commit.
    File(p.join(repo.folder, 'Todo.md')).deleteSync();
    await repo.commitWorkTree('delete', testAuthor);
    write(repo.folder, 'other.md', 'x\n');
    await repo.commitWorkTree('more', testAuthor);
    await repo.push();
    expect(remoteFiles(), ['other.md', 'todo.md']);
  }, skip: ignoresCase ? false : 'this disk keeps both names');

  test('a capital renamed on another device', () async {
    box.macCommit({'note.md': 'text\n', 'z.md': 'z\n'});
    final repo = await pc();
    await pull(repo);
    box.macGit(['mv', '-f', 'note.md', 'Note.md']);
    box.macGit(['commit', '-m', 'capital']);
    box.macGit(['push', 'origin', 'HEAD:main']);
    await pull(repo);
    final names = [for (final f in Directory(repo.folder).listSync()) p.basename(f.path)]..sort();
    expect(names, ['.git', 'Note.md', 'z.md']);
    expect(await statusPaths(repo), isEmpty);
  });
}
