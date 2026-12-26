// Test support: a bare "remote" served over smart HTTP by the real `git http-backend`, a "Mac"
// that uses real git on the command line, and the phone side (GitDartEngine).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';

import 'package:sync/testing.dart';

const testAuthor = GitAuthor('Phone', 'phone@example.com');

/// The phone side's engine: git_dart in the test's isolate, or (`SYNC_ISOLATE=1`) in worker
/// isolates as the app runs it.
final GitEngine engine = Platform.environment['SYNC_ISOLATE'] == '1'
    ? const IsolateGitEngine()
    : const GitDartEngine();

Map<String, String> gitEnv(String home) => {
  ...Platform.environment,
  'GIT_AUTHOR_NAME': 'Mac',
  'GIT_AUTHOR_EMAIL': 'mac@example.com',
  'GIT_COMMITTER_NAME': 'Mac',
  'GIT_COMMITTER_EMAIL': 'mac@example.com',
  'GIT_CONFIG_NOSYSTEM': '1',
  'HOME': home,
};

/// Runs real git; throws with stderr on failure. Returns trimmed stdout.
String git(List<String> args, String cwd, {String? home}) {
  final result = Process.runSync(
    'git',
    args,
    workingDirectory: cwd,
    environment: gitEnv(home ?? cwd),
    stdoutEncoding: utf8,
  );
  if (result.exitCode != 0) throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  return (result.stdout as String).trim();
}

/// Raw stdout of real git (blobs).
Uint8List gitBytes(List<String> args, String cwd, {String? home}) {
  final result = Process.runSync(
    'git',
    args,
    workingDirectory: cwd,
    environment: gitEnv(home ?? cwd),
    stdoutEncoding: null,
  );
  if (result.exitCode != 0) throw StateError('git ${args.join(' ')} failed: ${result.stderr}');
  return Uint8List.fromList(result.stdout as List<int>);
}

/// Whether the real `git-crypt` (Homebrew) is installed.
final bool hasGitCrypt = Process.runSync('which', ['git-crypt']).exitCode == 0;

/// A scratch folder: a bare remote served over HTTP, and a Mac-side clone made by real git.
class GitSandbox {
  GitSandbox._(this.root, this.server);
  final String root;
  final GitHttpServer server;

  String get remote => p.join(root, 'remote.git');
  String get mac => p.join(root, 'mac');
  String get url => server.url('remote.git');

  /// [idle]: how long the server keeps a quiet connection.
  static Future<GitSandbox> create({Duration idle = const Duration(seconds: 30)}) async {
    final root = Directory.systemTemp.createTempSync('sync-git-').resolveSymbolicLinksSync();
    git(['init', '--bare', '-b', 'main', p.join(root, 'remote.git')], root);
    return GitSandbox._(root, await GitHttpServer.start(root, idle: idle));
  }

  String folder(String name) => p.join(root, name);

  String macGit(List<String> args) => git(args, mac, home: root);

  void cloneMac() => git(['clone', remote, mac], root);

  /// Commits on the Mac's one local branch and pushes it to [branch] on the remote.
  void macCommit(Map<String, String?> files, {String message = 'mac edit', String branch = 'main'}) {
    if (!Directory(mac).existsSync()) {
      Directory(mac).createSync(recursive: true);
      macGit(['init', '-b', branch]);
      macGit(['remote', 'add', 'origin', remote]);
    }
    files.forEach((path, content) {
      final file = File(p.join(mac, path));
      if (content == null) {
        file.deleteSync();
      } else {
        file.parent.createSync(recursive: true);
        file.writeAsStringSync(content);
      }
    });
    macGit(['add', '-A']);
    macGit(['commit', '-m', message]);
    macGit(['push', 'origin', 'HEAD:$branch']);
  }

  void macPull() => macGit(['pull', '--no-rebase', 'origin', 'main']);

  void fsck({bool strict = true}) => git(['fsck', if (strict) '--strict'], remote, home: root);

  /// A phone repository connected to the remote.
  Future<GitBackend> phone(String name) async {
    final repo = await engine.create(folder(name));
    await repo.setRemote(url, branch: 'main');
    return repo;
  }

  Future<void> cleanup() async {
    await server.close();
    await deleteFolder(Directory(root));
  }
}

/// Plain line merge for tests: lines changed on one side only; else conflict = keep ours.
class TestMerger implements GitContentMerger {
  const TestMerger();

  @override
  ContentMergeResult merge(String path, Uint8List? base, Uint8List ours, Uint8List theirs) {
    final o = utf8.decode(ours), t = utf8.decode(theirs);
    if (base == null) return ContentMerged(Uint8List.fromList(utf8.encode(o + t)));
    final bl = utf8.decode(base).split('\n'), ol = o.split('\n'), tl = t.split('\n');
    if (bl.length != ol.length || bl.length != tl.length) return ContentConflict(ours);
    final out = <String>[];
    for (var i = 0; i < bl.length; i++) {
      if (ol[i] == tl[i] || tl[i] == bl[i]) {
        out.add(ol[i]);
      } else if (ol[i] == bl[i]) {
        out.add(tl[i]);
      } else {
        return ContentConflict(ours);
      }
    }
    return ContentMerged(Uint8List.fromList(utf8.encode(out.join('\n'))));
  }
}

String copyName(String path) {
  final dot = path.lastIndexOf('.');
  return '${path.substring(0, dot)} (conflict, Mac)${path.substring(dot)}';
}

String? read(String folder, String path) {
  final file = File(p.join(folder, path));
  return file.existsSync() ? file.readAsStringSync() : null;
}

void write(String folder, String path, String text) {
  final file = File(p.join(folder, path));
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

Future<PendingCheckout?> prepare(GitBackend repo, GitId theirs, {String message = 'merge'}) =>
    repo.prepareMerge(
      theirs,
      merger: const TestMerger(),
      copyName: copyName,
      author: testAuthor,
      message: message,
    );

Future<List<MergeEvent>> complete(GitBackend repo, PendingCheckout pending, {Set<String> skip = const {}}) =>
    repo.completeCheckout(pending, skip: skip, merger: const TestMerger(), copyName: copyName);

/// fetch → prepareMerge → completeCheckout, as the sync loop does.
Future<List<MergeEvent>> pull(GitBackend repo, {String message = 'merge'}) async {
  final remote = await repo.fetch();
  if (remote == null) return [];
  final pending = await prepare(repo, remote, message: message);
  if (pending == null) return [];
  return [...pending.events, ...await complete(repo, pending)];
}

Future<List<String>> statusPaths(GitBackend repo) async => [for (final c in await repo.status()) c.path];

/// Deletes a test's [folder]. Windows refuses while a file in it is still being let go: tried again.
Future<void> deleteFolder(Directory folder) async {
  for (var left = 40;; left--) {
    try {
      return folder.deleteSync(recursive: true);
    } on FileSystemException {
      if (!Platform.isWindows || left == 0) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }
}
