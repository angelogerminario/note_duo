// Git vaults on real folders: a clone over real git's smart HTTP server (package:sync/testing),
// in worker isolates as the app runs it; the open vault syncs; closing commits. Mock files
// only. Needs git installed.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/services/services.dart';
import 'package:sync/sync.dart';
import 'package:sync/testing.dart';
import 'package:vault/vault.dart';

import 'support.dart';

String git(List<String> args, String dir) {
  final result = Process.runSync(
    'git',
    args,
    workingDirectory: dir,
    environment: {
      'GIT_AUTHOR_NAME': 'Mac',
      'GIT_AUTHOR_EMAIL': 'mac@example.com',
      'GIT_COMMITTER_NAME': 'Mac',
      'GIT_COMMITTER_EMAIL': 'mac@example.com',
      'GIT_CONFIG_NOSYSTEM': '1',
      'HOME': dir,
    },
  );
  if (result.exitCode != 0) throw StateError('git ${args.join(' ')}: ${result.stderr}');
  return (result.stdout as String).trim();
}

GitVaultRequest request(String url, {String? branch}) => GitVaultRequest(
  url: url,
  branch: branch,
  authorName: 'Phone',
  authorEmail: 'phone@example.com',
  deviceName: 'iPhone',
);

void main() {
  late AppDirectories dirs;
  late LocalVaultHost host;
  late GitHttpServer server;
  late String remotes;
  final troubles = <String>[];

  setUp(() async {
    dirs = await tempDirectories();
    troubles.clear();
    host = LocalVaultHost(
      dirs: dirs,
      folders: FakeFolderAccess(),
      testFiles: () async => {},
      onTrouble: (error, _, during) => troubles.add('$during: $error'),
    );
    remotes = (await Directory.systemTemp.createTemp('note-duo-remotes-')).path;
    addTearDown(() => Directory(remotes).delete(recursive: true));
    git(['init', '--bare', '-q', '-b', 'main', 'notes.git'], remotes);
    git(['clone', '-q', 'notes.git', 'mac'], remotes);
    File('$remotes/mac/Welcome.md').writeAsStringSync('# Welcome\n');
    File('$remotes/mac/Ideas/One.md').createSync(recursive: true);
    File('$remotes/mac/Ideas/One.md').writeAsStringSync('one\n');
    git(['add', '.'], '$remotes/mac');
    git(['commit', '-q', '-m', 'first'], '$remotes/mac');
    git(['push', '-q', 'origin', 'main'], '$remotes/mac');
    server = await GitHttpServer.start(remotes);
    addTearDown(server.close);
  });

  test('the branches of a repository; a wrong address says so', () async {
    final refs = await host.gitBranches(request(server.url('notes.git')));
    expect(refs.branches, ['main']);
    expect(refs.defaultBranch, 'main');
    await expectLater(
      host.gitBranches(request(server.url('missing.git'))),
      throwsA(isA<GitRepositoryNotFound>()),
    );
  });

  test('a clone becomes a git vault folder named after the repository', () async {
    final progress = <GitPhase>[];
    final record = await host.cloneGit(
      request(server.url('notes.git')),
      progress: (p) => progress.add(p.phase),
    );
    expect(record.kind, VaultKind.git);
    expect(record.folderName, 'notes');
    expect(progress, contains(GitPhase.writingFiles));
    final root = '${dirs.documents}/notes';
    expect(File('$root/Ideas/One.md').readAsStringSync(), 'one\n');
    final settings = await GitVaultSettings.load(root);
    expect(settings!.branch, 'main');
    expect(settings.deviceName, 'iPhone');

    final again = await host.cloneGit(request(server.url('notes.git')));
    expect(again.folderName, 'notes 2');

    await expectLater(host.cloneGit(request(server.url('missing.git'))), throwsA(isA<GitException>()));
    expect(Directory('${dirs.documents}/notes 3').existsSync(), isFalse, reason: 'nothing left behind');
  });

  test('an upload that is cut off goes on by itself; a server in trouble gets written down', () async {
    final session = await host.open(await host.cloneGit(request(server.url('notes.git'))));
    addTearDown(session.close);
    final sync = session.sync!;
    await sync.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
    final random = Random(1);
    final photo = [for (var i = 0; i < 300000; i++) random.nextInt(256)];
    File('${session.root}/Photo.jpg').writeAsBytesSync(photo);
    var cuts = 0;
    server.cutWhen = (bytes) => bytes > 100000 && cuts++ == 0;
    await sync.syncNow();
    expect(cuts, greaterThan(1));
    expect(sync.state.problem, isNull);
    expect(sync.state.unpushedCount, 0);
    expect(troubles, isEmpty);
    git(['pull', '-q', 'origin', 'main'], '$remotes/mac');
    expect(File('$remotes/mac/Photo.jpg').readAsBytesSync(), photo);

    server.fault = (status: 503, headers: const {}, body: 'down');
    await sync.syncNow();
    expect(sync.state.problem, isA<SyncServerTrouble>());
    expect(troubles, ['syncing: GitServerError(503)']);
  });

  test('an upload cut off at its last byte goes on by itself too', () async {
    final session = await host.open(await host.cloneGit(request(server.url('notes.git'))));
    addTearDown(session.close);
    final sync = session.sync!;
    await sync.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
    final random = Random(2);
    File('${session.root}/Photo.jpg').writeAsBytesSync([for (var i = 0; i < 300000; i++) random.nextInt(256)]);
    var cuts = 0;
    server.cutWhen = (bytes) => bytes > 300000 && cuts++ == 0;
    await sync.syncNow();
    expect(cuts, greaterThan(1));
    expect(sync.state.problem, isNull);
    expect(sync.state.unpushedCount, 0);
  });

  test('an open git vault syncs; closing it commits what is left', () async {
    final record = await host.cloneGit(request(server.url('notes.git')));
    final session = await host.open(record);
    final sync = session.sync!;
    await sync.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);

    // From the Mac: arrives with the next sync.
    git(['pull', '-q', '--no-rebase', 'origin', 'main'], '$remotes/mac');
    File('$remotes/mac/Welcome.md').writeAsStringSync('# Welcome\n\nFrom the Mac.\n');
    git(['commit', '-q', '-am', 'mac edit'], '$remotes/mac');
    git(['push', '-q', 'origin', 'main'], '$remotes/mac');
    await sync.syncNow();
    expect(await session.vault.readText(VaultPath('Welcome.md')), contains('From the Mac.'));

    // From the phone: committed and pushed by the next sync.
    await session.vault.writeText(VaultPath('Ideas/Two.md'), 'two\n');
    await sync.syncNow();
    expect(git(['--git-dir', 'notes.git', 'show', 'main:Ideas/Two.md'], remotes), 'two');

    // Left when the vault closes: committed (pushed by the next sync).
    await session.vault.writeText(VaultPath('Ideas/Three.md'), 'three\n');
    await session.close();
    final log = git(['log', '-1', '--format=%an %s', '--name-only'], '${dirs.documents}/notes');
    expect(log, contains('Phone'));
    expect(log, contains('Ideas/Three.md'));
  });

  test('the writing guide is one small commit; a changed one comes back and stays', () async {
    final record = await host.cloneGit(request(server.url('notes.git')));
    var session = await host.open(record);
    await session.sync!.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
    await session.sync!.syncNow();
    String onServer(List<String> args) => git(['--git-dir', 'notes.git', ...args], remotes);
    final guide = WritingGuide.path.value;
    expect(onServer(['log', '--format=%an', 'main', '--', guide]), 'Phone');
    expect(onServer(['ls-tree', '-r', '--name-only', 'main']), isNot(contains('.gitkeep')));
    await session.close();

    // Another device's newer version, or somebody's own.
    git(['pull', '-q', '--no-rebase', 'origin', 'main'], '$remotes/mac');
    File('$remotes/mac/$guide').writeAsStringSync('# Another one\n');
    git(['commit', '-q', '-am', 'guide'], '$remotes/mac');
    git(['push', '-q', 'origin', 'main'], '$remotes/mac');
    for (var i = 0; i < 2; i++) {
      session = await host.open(record);
      await session.sync!.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
      await session.sync!.syncNow();
      expect(await session.vault.readText(WritingGuide.path), '# Another one\n');
      await session.close();
    }
    expect(onServer(['log', '--format=%an', 'main', '--', guide]), 'Mac\nPhone');
    expect(troubles, isEmpty);
  });

  test('an open note with an edit takes the Mac\u2019s change; both are pushed', () async {
    final session = await host.open(await host.cloneGit(request(server.url('notes.git'))));
    addTearDown(session.close);
    final sync = session.sync!;
    await sync.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
    final path = VaultPath('Welcome.md');
    // No save of its own: only the sync's (before its commit) and the merge's.
    final note = NoteDocument(
      vault: session.vault,
      path: path,
      text: await session.vault.readText(path),
      saveDelay: const Duration(hours: 1),
    );
    final remove = session.addDocument(note);
    addTearDown(() {
      remove();
      note.dispose();
    });

    git(['pull', '-q', '--no-rebase', 'origin', 'main'], '$remotes/mac');
    File('$remotes/mac/Welcome.md').writeAsStringSync('# Welcome\n\nFrom the Mac.\n');
    git(['commit', '-q', '-am', 'mac edit'], '$remotes/mac');
    git(['push', '-q', 'origin', 'main'], '$remotes/mac');
    const at = '# Welcome'.length;
    note.apply(
      keyboardEdit(note.doc, note.engine, at, at, '!', const TextSel.collapsed(at + 1), composing: false),
    );

    await sync.syncNow();
    const both = '# Welcome!\n\nFrom the Mac.\n';
    expect(note.doc.text, both);
    expect(await session.vault.readText(path), both);
    expect(note.isDirty, isFalse);
    await sync.syncNow();
    expect(git(['--git-dir', 'notes.git', 'show', 'main:Welcome.md'], remotes), both.trim());
  });

  test('a built-in vault connects in place, both sides merged; disconnected, the notes stay', () async {
    final mine = await host.createBuiltIn('Mine');
    final root = '${dirs.documents}/Mine';
    File('$root/Mine.md').writeAsStringSync('mine\n');
    final record = await host.connectGit(mine, request(server.url('notes.git')));
    expect((record.id, record.kind, record.folderName), (mine.id, VaultKind.git, 'Mine'));

    final session = await host.open(record);
    final sync = session.sync!;
    await sync.states.firstWhere((s) => !s.phase.isBusy && s.lastSync != null);
    expect(await session.vault.readText(VaultPath('Welcome.md')), '# Welcome\n');
    expect(git(['--git-dir', 'notes.git', 'show', 'main:Mine.md'], remotes), 'mine');
    await session.close();

    final plain = await host.disconnectGit(record);
    expect((plain.id, plain.kind), (mine.id, VaultKind.builtIn));
    expect(Directory('$root/.git').existsSync(), isFalse);
    expect(File('$root/Mine.md').readAsStringSync(), 'mine\n');
    expect(File('$root/Welcome.md').existsSync(), isTrue);
  });

  test('a picked folder is copied into a new git vault; the original stays as it is', () async {
    final picked = (await Directory.systemTemp.createTemp('note-duo-picked-')).path;
    addTearDown(() => Directory(picked).delete(recursive: true));
    for (final (path, text) in [
      ('Note.md', 'note\n'),
      ('Sub/A.md', 'a\n'),
      ('.trash/Old.md', 'old\n'),
      ('.git/HEAD', 'not ours\n'),
    ]) {
      File('$picked/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }
    final folders = FakeFolderAccess();
    host = LocalVaultHost(dirs: dirs, folders: folders, testFiles: () async => {});
    final record = VaultRecord(id: 'p', kind: VaultKind.folder, name: 'Picked', bookmark: 'bm:$picked');

    await expectLater(
      host.connectGit(record, request(server.url('missing.git'))),
      throwsA(isA<GitRepositoryNotFound>()),
    );
    expect(Directory('${dirs.documents}/Picked').existsSync(), isFalse, reason: 'nothing left behind');

    final copy = await host.connectGit(record, request(server.url('notes.git')));
    expect((copy.kind, copy.folderName), (VaultKind.git, 'Picked'));
    expect(copy.id, isNot('p'));
    final root = '${dirs.documents}/Picked';
    expect(File('$root/Note.md').readAsStringSync(), 'note\n');
    expect(File('$root/Sub/A.md').readAsStringSync(), 'a\n');
    expect(File('$root/.trash/Old.md').existsSync(), isFalse);
    expect(
      File('$root/.git/HEAD').readAsStringSync(),
      isNot('not ours\n'),
      reason: 'a repository of its own',
    );
    expect(File('$picked/.git/HEAD').readAsStringSync(), 'not ours\n');
    expect(Directory(picked).listSync().map((e) => e.path.split(Platform.pathSeparator).last).toSet(), {
      'Note.md',
      'Sub',
      '.trash',
      '.git',
    });
    expect(folders.released, hasLength(folders.opened.length));
  });

  test('a built-in vault has no sync', () async {
    final session = await host.open(await host.createBuiltIn('Plain'));
    addTearDown(session.close);
    expect(session.sync, isNull);
  });

  group('accounts', () {
    test('kept in a file without their tokens; tokens in the token store', () async {
      final tokens = MemoryTokenStore();
      final path = '${dirs.support}/git-accounts.json';
      final store = await GitAccountStore.load(path, tokens);
      final account = await store.save(host: 'GitHub.com', username: 'me', token: ' secret-token \n');
      expect(account.host, 'github.com');
      expect(tokens.tokens[account.id], 'secret-token');
      expect(File(path).readAsStringSync(), isNot(contains('secret')));
      final credentials = await store.credentials(account.id);
      expect((credentials!.username, credentials.token), ('me', 'secret-token'));

      store.markFailed(account.id);
      await store.written;
      final reloaded = await GitAccountStore.load(path, tokens);
      expect(reloaded.accounts.single.lastFailure, isNotNull);
      expect(reloaded.forHost('github.com').single.displayName, 'me · github.com');
      expect(reloaded.forHost('gitlab.com'), isEmpty);

      await reloaded.remove(reloaded.accounts.single);
      expect(tokens.tokens, isEmpty);
      expect(jsonDecode(File(path).readAsStringSync()), isEmpty);
    });

    test('an unreadable file means no accounts', () async {
      final path = '${dirs.support}/git-accounts.json';
      File(path).writeAsStringSync('{not json');
      expect((await GitAccountStore.load(path, MemoryTokenStore())).accounts, isEmpty);
    });
  });
}
