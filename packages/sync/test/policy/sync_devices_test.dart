// The sync policy end to end: devices on real git (GitDartEngine over `git http-backend`), open
// documents merged in memory, conflict copies and notices, link fixes after a rename, history,
// reset.
import 'dart:io';

import 'package:obsidian_md/obsidian_md.dart' show SourceRange;
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';
import 'package:vault/vault.dart';

import '../git/support/sandbox.dart';
import 'support/devices.dart';

void main() {
  late GitSandbox box;
  final devices = <Device>[];
  setUp(() async => box = await GitSandbox.create());
  tearDown(() async {
    for (final d in devices) {
      await d.dispose();
    }
    devices.clear();
    await box.cleanup();
  });

  Future<Device> make(String name) async => (await device(box, name))..also(devices.add);

  test('two devices editing the same open note', () async {
    box.macCommit({'Meeting.md': 'Para one.\n\nPara two.\n'});
    final phone = await make('iPhone'), ipad = await make('iPad');

    // The iPad edits paragraph two and syncs.
    await ipad.docs.open('Meeting.md');
    ipad.docs.type('Meeting.md', 'Para one.\n\nPara two, from the iPad.\n');
    await ipad.sync.syncNow();
    expect(ipad.problem, isNull);

    // The phone has the note open and types in paragraph one.
    await phone.docs.open('Meeting.md');
    phone.docs.type('Meeting.md', 'Para one, typed on the phone.\n\nPara two.\n');
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
    const merged = 'Para one, typed on the phone.\n\nPara two, from the iPad.\n';
    expect(phone.docs.text('Meeting.md'), merged);
    expect(phone.read('Meeting.md'), merged);
    expect(phone.docs.updatedBy[VaultPath('Meeting.md')], 'iPad');
    expect(await statusPaths(phone.sync.repository), isEmpty);

    // The iPad gets the merged note.
    await phone.sync.syncNow();
    await ipad.sync.syncNow();
    expect(ipad.docs.text('Meeting.md'), merged);
    expect(phone.sync.state.unpushedCount, 0);
    expect(ipad.sync.state.recentCommits.first.summary, 'iPhone: merged changes from iPad');
  });

  test('overlapping edits make a conflict copy and a notice; an edit beats a delete', () async {
    box.macCommit({'Plan.md': 'Meeting at 10.\n', 'Keep.md': 'keep me\n'});
    final phone = await make('iPhone'), ipad = await make('iPad');
    ipad
      ..write('Plan.md', 'Meeting at 12.\n')
      ..delete('Keep.md');
    await ipad.sync.syncNow();

    phone
      ..write('Plan.md', 'Meeting at 11.\n')
      ..write('Keep.md', 'keep me, edited\n');
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
    expect(phone.read('Plan.md'), 'Meeting at 11.\n');
    expect(phone.read('Keep.md'), 'keep me, edited\n');
    final notices = phone.sync.state.notices;
    expect(notices.whereType<ConflictNotice>().single, isA<ConflictNotice>().having((n) => (n.path, n.device), 'path, device', ('Plan.md', 'iPad')));
    expect(notices.whereType<KeptEditedNotice>().single.path, 'Keep.md');
    final conflict = phone.sync.state.conflicts.single;
    expect(conflict.notePath, 'Plan.md');
    expect(conflict.device, 'iPad');
    expect(await phone.sync.textAt(conflict.copyPath), 'Meeting at 12.\n');

    await phone.sync.resolve(conflict, text: 'Meeting at 11 or 12.\n');
    expect(phone.sync.state.conflicts, isEmpty);
    expect(phone.read('Plan.md'), 'Meeting at 11 or 12.\n');
    expect(phone.read(conflict.copyPath), isNull);
    expect(
      Directory(p.join(phone.folder, '.trash')).listSync().map((f) => p.basename(f.path)),
      unorderedEquals([p.basename(conflict.copyPath), '.noteduo-trash.json']),
    );

    // The iPad deleted Keep.md, the phone edited it: it comes back there, with a notice.
    await phone.sync.syncNow();
    await ipad.sync.syncNow();
    expect(ipad.read('Keep.md'), 'keep me, edited\n');
    expect(ipad.sync.state.notices.whereType<RestoredFileNotice>(), isEmpty); // fast-forward
    phone.sync.dismissAllNotices();
    expect(phone.sync.state.notices, isEmpty);
  });

  test('typing in an open note while it merges: ours stays, theirs becomes a copy', () async {
    box.macCommit({'Plan.md': 'Meeting at 10.\n'});
    final phone = await make('iPhone'), ipad = await make('iPad');
    ipad.write('Plan.md', 'Meeting at 12.\n');
    await ipad.sync.syncNow();

    // Typed after the save that started the cycle: the commit doesn't have it, the open
    // document does.
    await phone.docs.open('Plan.md');
    phone.docs
      ..type('Plan.md', 'Meeting at 11.\n')
      ..held.add(VaultPath('Plan.md'));
    await phone.sync.syncNow();
    expect(phone.read('Plan.md'), 'Meeting at 11.\n'); // written by the document
    expect(phone.docs.text('Plan.md'), 'Meeting at 11.\n');
    final notice = phone.sync.state.notices.whereType<ConflictNotice>().single;
    expect(phone.read(notice.copy), 'Meeting at 12.\n');
    expect(phone.sync.state.conflicts.single.copyPath, notice.copy);
  });

  test('an open note another device deleted is marked', () async {
    box.macCommit({'Gone.md': 'bye\n', 'Stay.md': 'stay\n'});
    final phone = await make('iPhone'), ipad = await make('iPad');
    ipad.delete('Gone.md');
    await ipad.sync.syncNow();
    await phone.docs.open('Gone.md');
    await phone.sync.syncNow();
    expect(phone.read('Gone.md'), isNull);
    expect(phone.docs.deletedBy[VaultPath('Gone.md')], 'iPad');
  });

  test('links to a note another device renamed are updated after the merge', () async {
    box.macCommit({'Old.md': 'the old note\n', 'Links.md': 'links\n'});
    final phone = await make('iPhone'), ipad = await make('iPad');
    ipad
      ..delete('Old.md')
      ..write('New.md', 'the old note\n');
    await ipad.sync.syncNow();

    phone.write('Links.md', 'links [[Old]]\n');
    phone.docs.planner = (from, to) async {
      if (from.value != 'Old.md' || to.value != 'New.md') return const [];
      final text = await phone.vault.readText(VaultPath('Links.md'));
      final at = text.indexOf('[[Old]]') + 2;
      return [LinkFix(path: VaultPath('Links.md'), range: SourceRange(at, at + 3), replacement: 'New', expected: 'Old')];
    };
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
    expect(phone.read('Links.md'), 'links [[New]]\n');
    expect(phone.read('New.md'), 'the old note\n');
    final notice = phone.sync.state.notices.whereType<LinksUpdatedNotice>().single;
    expect((notice.from, notice.to, notice.count), ('Old.md', 'New.md', 1));

    await phone.sync.syncNow();
    box.macPull();
    expect(read(box.mac, 'Links.md'), 'links [[New]]\n');
  });

  test('files stored with Git LFS arrive as pointers, with a notice', () async {
    final phone = await make('iPhone');
    box.macCommit({'big.bin': 'version https://git-lfs.github.com/spec/v1\noid sha256:abc\nsize 123456\n', 'N.md': 'n\n'});
    await phone.sync.syncNow();
    expect(phone.sync.state.notices.whereType<LargeFileStorageNotice>().single.paths, ['big.bin']);
  });

  test('history: versions, restoring one, recovering a deleted file', () async {
    box.macCommit({'A.md': 'one\n'});
    final phone = await make('iPhone');
    phone.write('A.md', 'two\n');
    await phone.sync.syncNow();
    final versions = await phone.sync.versions(VaultPath('A.md'));
    expect(versions, hasLength(2));
    expect(String.fromCharCodes(await phone.sync.content(versions.last)), 'one\n');
    await phone.sync.restoreVersion(versions.last, VaultPath('A.md'));
    expect(phone.read('A.md'), 'one\n');

    await phone.sync.syncNow();
    phone.delete('A.md');
    await phone.sync.syncNow();
    final deleted = (await phone.sync.deletedFiles()).single;
    expect(deleted.path, 'A.md');
    expect(await phone.sync.restoreDeleted(deleted), VaultPath('A.md'));
    expect(phone.read('A.md'), 'one\n');
    // Something is there now: restored beside it.
    expect(await phone.sync.restoreDeleted(deleted), VaultPath('A (restored).md'));
    // An open document takes the text through the app.
    await phone.docs.open('A.md');
    await phone.sync.restoreVersion(versions.first, VaultPath('A.md'));
    expect(phone.docs.text('A.md'), 'two\n');
    expect(phone.read('A.md'), 'two\n');
  });

  test('a rewritten remote stops sync; reset to remote keeps what was here', () async {
    box.macCommit({'A.md': 'a\n'});
    final phone = await make('iPhone');
    // Someone replaces the history (a force push of a new root).
    final other = box.folder('other');
    git(['init', '-b', 'main', other], box.root, home: box.root);
    write(other, 'B.md', 'b\n');
    git(['add', '-A'], other, home: box.root);
    git(['commit', '-m', 'new root'], other, home: box.root);
    git(['push', '--force', box.remote, 'HEAD:main'], other, home: box.root);

    phone.write('A.md', 'edited here\n');
    await phone.sync.syncNow();
    expect(phone.problem, const SyncRemoteRewritten());
    expect(phone.read('B.md'), isNull);
    await phone.sync.syncNow(); // still asks the user
    expect(phone.problem, const SyncRemoteRewritten());

    await phone.sync.resetToRemote();
    expect(phone.problem, isNull);
    expect(phone.read('B.md'), 'b\n');
    expect(phone.read('A.md'), isNull);
    final backups = Directory(p.join(phone.folder, '.trash')).listSync();
    expect(p.basename(backups.single.path), startsWith('Before reset '));
    expect(read(backups.single.path, 'A.md'), 'edited here\n');
    final refs = git(['for-each-ref', '--format=%(refname)', 'refs/noteduo'], phone.folder, home: box.root);
    expect(refs, startsWith('refs/noteduo/before-reset-'));
    expect(await statusPaths(phone.sync.repository), isEmpty);
    await phone.sync.syncNow();
    expect(phone.problem, isNull);
  });

  test('merging a rewritten remote anyway keeps both sides', () async {
    box.macCommit({'A.md': 'a\n'});
    final phone = await make('iPhone');
    final other = box.folder('other');
    git(['init', '-b', 'main', other], box.root, home: box.root);
    write(other, 'B.md', 'b\n');
    git(['add', '-A'], other, home: box.root);
    git(['commit', '-m', 'new root'], other, home: box.root);
    git(['push', '--force', box.remote, 'HEAD:main'], other, home: box.root);
    await phone.sync.syncNow();
    expect(phone.problem, const SyncRemoteRewritten());
    await phone.sync.mergeRewrittenRemote();
    expect(phone.problem, isNull);
    expect((phone.read('A.md'), phone.read('B.md')), ('a\n', 'b\n'));
    expect(phone.sync.state.unpushedCount, 0);
  });

  test('stop commits what is left; disconnect removes git and keeps the notes', () async {
    box.macCommit({'A.md': 'a\n'});
    final phone = await device(box, 'iPhone');
    phone.write('A.md', 'last words\n');
    await phone.sync.stop();
    expect(git(['log', '-1', '--format=%s'], phone.folder, home: box.root), 'iPhone: edited A');
    expect(git(['status', '--porcelain'], phone.folder, home: box.root), '');
    await phone.sync.disconnect();
    expect(Directory(p.join(phone.folder, '.git')).existsSync(), isFalse);
    expect(phone.read('A.md'), 'last words\n');
    await phone.vault.close();
  });

  group('setup', () {
    GitVaultRequest request({String? url}) => GitVaultRequest(
        url: url ?? box.url,
        authorName: 'Phone',
        authorEmail: 'phone@example.com',
        deviceName: 'iPhone');

    test('clone saves the settings; a failed clone leaves no folder', () async {
      box.macCommit({'A.md': 'a\n'});
      final settings = await GitVaultSetup.clone(engine, box.folder('c'), request());
      expect(settings.branch, 'main');
      expect(await GitVaultSettings.load(box.folder('c')), settings);
      expect(read(box.folder('c'), 'A.md'), 'a\n');
      expect(GitVaultSettings.isGitVault(box.folder('c')), isTrue);

      await expectLater(GitVaultSetup.clone(engine, box.folder('d'), request(url: box.server.url('missing.git'))),
          throwsA(isA<GitException>()));
      expect(Directory(box.folder('d')).existsSync(), isFalse);
    });

    test('connect: a vault with notes and a remote with notes merge file by file', () async {
      box.macCommit({'Remote.md': 'remote\n', 'Both.md': 'from the remote\n'});
      final folder = box.folder('local');
      write(folder, 'Local.md', 'local\n');
      write(folder, 'Both.md', 'from here\n');
      final settings = await GitVaultSetup.connect(engine, folder, request());
      expect(settings.branch, 'main');
      final vault = Vault(IoFileSystem(folder));
      final sync = SyncController(repository: await engine.open(folder), settings: settings, vault: vault);
      await sync.syncNow();
      expect(sync.state.problem, isNull);
      expect(read(folder, 'Remote.md'), 'remote\n');
      expect(read(folder, 'Both.md'), 'from here\nfrom the remote\n'); // both created: union
      box.macPull();
      expect(read(box.mac, 'Local.md'), 'local\n');
      await sync.stop();
      await vault.close();
    });
  });
}

extension<T> on T {
  void also(void Function(T) f) => f(this);
}
