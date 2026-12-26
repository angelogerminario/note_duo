// A file left out because its name differed from another only in capitals (WorkTree) comes back
// once the other one goes: it was never lost, and stays out of the folder only as long as it must.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_dart/git_dart_backend.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  final ignoresCase = Directory(Directory.systemTemp.path.toUpperCase()).existsSync();

  test('the other spelling deleted on another device: the one left out is written', () async {
    // Made from blobs: this disk can't hold both either.
    git(['init', '-b', 'main', box.mac], box.root, home: box.root);
    for (final (name, text) in [('Todo.md', 'big\n'), ('todo.md', 'small\n')]) {
      write(box.root, 'blob', text);
      final id = box.macGit(['hash-object', '-w', p.join(box.root, 'blob')]);
      box.macGit(['update-index', '--add', '--cacheinfo', '100644,$id,$name']);
    }
    box.macGit(['commit', '-m', 'two']);
    box.macGit(['push', box.remote, 'main']);

    final repo = await engine.create(box.folder('pc'));
    await repo.setRemote(box.url, branch: 'main');
    final pc = GitDartBackend.open(box.folder('pc'));
    await pull(pc);
    expect(await pc.leftOut(), ['todo.md']);
    expect(read(pc.folder, 'Todo.md'), 'big\n');

    box.macGit(['rm', '--cached', '-q', 'Todo.md']);
    box.macGit(['commit', '-m', 'one']);
    box.macGit(['push', box.remote, 'main']);
    await pull(pc);
    final names = [for (final f in Directory(pc.folder).listSync()) p.basename(f.path)]..sort();
    expect(names, ['.git', 'todo.md']);
    expect(read(pc.folder, 'todo.md'), 'small\n');
    expect(await pc.leftOut(), isEmpty);
    expect(await statusPaths(pc), isEmpty);
  }, skip: ignoresCase ? false : 'this disk keeps both names');
}
