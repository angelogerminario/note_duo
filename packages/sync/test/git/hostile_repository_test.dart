// A repository made to write outside the vault or into its `.git`: nothing of it gets there.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_dart/unsafe_names.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

const _posix = '!windows';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  /// An object git's own commands refuse to make.
  Future<String> object(String type, List<int> data) async {
    final process = await Process.start('git', [
      'hash-object', '-t', type, '-w', '--stdin', '--literally', //
    ], workingDirectory: box.remote);
    process.stdin.add(data);
    await process.stdin.close();
    final id = (await utf8.decodeStream(process.stdout)).trim();
    expect(await process.exitCode, 0);
    return id;
  }

  /// A tree of [files] (name → text, or a map for a folder), with the names as they are.
  Future<String> tree(Map<String, Object> files) async {
    final out = BytesBuilder();
    for (final MapEntry(key: name, :value) in files.entries) {
      final folder = value is Map<String, Object>;
      final id = folder ? await tree(value) : await object('blob', utf8.encode('$value'));
      out
        ..add(utf8.encode('${folder ? '40000' : '100644'} $name'))
        ..addByte(0)
        ..add([for (var i = 0; i < 40; i += 2) int.parse(id.substring(i, i + 2), radix: 16)]);
    }
    return object('tree', out.takeBytes());
  }

  /// Puts a commit of [files] on the remote's branch.
  Future<void> publish(Map<String, Object> files) async {
    final parent = Process.runSync('git', ['rev-parse', '-q', '--verify', 'main'], workingDirectory: box.remote);
    final id = git([
      'commit-tree', await tree(files), '-m', 'x', //
      if (parent.exitCode == 0) ...['-p', '${parent.stdout}'.trim()],
    ], box.remote, home: box.root);
    git(['update-ref', 'refs/heads/main', id], box.remote);
  }

  final hostile = <String, Object>{
    '..': {'out.md': 'x\n', 'gone.md': 'x\n'},
    '../slash.md': 'x\n',
    '${Directory.systemTemp.path}/noteduo-absolute.md': 'x\n',
    '.GIT': {'planted': 'x\n'},
    '.git': {'planted': 'x\n', 'hooks': <String, Object>{'post-checkout': 'x\n'}},
    'folder': {
      '..': {'..': <String, Object>{'deep.md': 'x\n'}},
      '.git': {'config': 'x\n'},
    },
    'ok.md': 'one\n',
  };

  void nothingEscaped(String folder) {
    final parent = p.dirname(folder);
    for (final path in [
      p.join(parent, 'out.md'), p.join(parent, 'slash.md'), p.join(parent, 'deep.md'), //
      p.join(Directory.systemTemp.path, 'noteduo-absolute.md'),
      p.join(folder, '.git', 'planted'), p.join(folder, '.git', 'hooks', 'post-checkout'),
      p.join(folder, 'folder', '.git', 'config'),
    ]) {
      expect(File(path).existsSync(), isFalse, reason: path);
    }
  }

  test('a clone writes only the safe files, and commits go on', () async {
    await publish(hostile);
    final repo = await engine.clone(box.folder('phone'), url: box.url);
    nothingEscaped(repo.folder);
    expect(read(repo.folder, 'ok.md'), 'one\n');
    expect(await statusPaths(repo), isEmpty);
    write(repo.folder, 'ok.md', 'two\n');
    final commit = await repo.commitWorkTree('edit', testAuthor);
    expect([for (final c in commit!.changes) c.path], ['ok.md']);
    await repo.close();
  });

  test('a sync writes and deletes nothing outside', () async {
    await publish({'ok.md': 'one\n'});
    final repo = await engine.clone(box.folder('phone'), url: box.url);
    write(box.root, 'gone.md', 'x\n'); // the same content as the repository's `../gone.md`
    await publish(hostile);
    await pull(repo);
    nothingEscaped(repo.folder);
    expect(await statusPaths(repo), isEmpty);
    await publish({'ok.md': 'three\n'});
    await pull(repo);
    expect(read(box.root, 'gone.md'), 'x\n');
    expect(read(repo.folder, 'ok.md'), 'three\n');
    await repo.close();
  });

  test('a file is not written or read through a link', testOn: _posix, () async {
    await publish({'ok.md': 'one\n'});
    final repo = await engine.clone(box.folder('phone'), url: box.url);
    write(box.root, 'outside/secret.md', 'secret\n');
    Link(p.join(repo.folder, 'linked')).createSync(box.folder('outside'));
    Link(p.join(repo.folder, 'one.md')).createSync(p.join(box.folder('outside'), 'secret.md'));
    await publish({
      'linked': {'new.md': 'x\n', 'secret.md': 'x\n'},
      'ok.md': 'two\n',
      'one.md': 'x\n',
    });
    await pull(repo);
    expect(read(box.root, 'outside/new.md'), isNull);
    expect(read(box.root, 'outside/secret.md'), 'secret\n');
    expect(FileSystemEntity.isLinkSync(p.join(repo.folder, 'one.md')), isTrue);
    expect(read(repo.folder, 'ok.md'), 'two\n');
    expect(await statusPaths(repo), isEmpty);

    // The links gone, the next sync brings the files.
    Link(p.join(repo.folder, 'linked')).deleteSync();
    Link(p.join(repo.folder, 'one.md')).deleteSync();
    expect(await statusPaths(repo), isEmpty);
    await publish({
      'linked': {'new.md': 'x\n', 'secret.md': 'x\n'},
      'ok.md': 'three\n',
      'one.md': 'x\n',
    });
    await pull(repo);
    expect(read(repo.folder, 'linked/new.md'), 'x\n');
    expect(read(repo.folder, 'one.md'), 'x\n');
    await repo.close();
  });

  test('a repository inside the vault: its .git is not committed', () async {
    final repo = await box.phone('phone');
    write(repo.folder, 'code/.git/config', 'x\n');
    write(repo.folder, 'code/a.md', 'x\n');
    final commit = await repo.commitWorkTree('first', testAuthor);
    expect([for (final c in commit!.changes) c.path], ['code/a.md']);
    await repo.close();
  });

  test('every spelling of .git, and names that only look like it', () {
    for (final name in ['.git', '.GiT', '.g\u200cit', '\ufeff.git', 'git~1', 'GIT~1', '.git.', '.git . ', //
      r'.git::$INDEX_ALLOCATION', r'.git\config']) {
      expect(isDotGit(name), isTrue, reason: name);
    }
    for (final name in ['.gitignore', '.gitattributes', '.gitkeep', 'git', 'a.git', '.github', 'git~2', '...']) {
      expect(isDotGit(name), isFalse, reason: name);
    }
    for (final path in ['..', 'a/../b', '/etc/x', 'a//b', './a', 'a/.git/b']) {
      expect(isUnsafePath(path), isTrue, reason: path);
    }
    expect(isUnsafePath('a/..b/c...md'), isFalse);
  });
}
