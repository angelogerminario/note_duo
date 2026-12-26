// One repository from both sides: phone = GitDartEngine over smart HTTP, Mac = real git.
import 'dart:io';

import 'package:git_dart/git_dart.dart' show Blob;
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  test('object ids match git', () {
    write(box.root, 'f.txt', 'hello\n');
    expect(Blob.fromString('hello\n').id.hex, git(['hash-object', 'f.txt'], box.root));
  });

  test('clone reads deltas and unicode', () async {
    final buffer = StringBuffer();
    for (var i = 0; i < 30; i++) {
      buffer.write('Line $i with some words to make the file long enough for deltas.\n');
      box.macCommit({'Notes/Long.md': '$buffer', 'Città.md': 'accented $i\n'}, message: 'rev $i');
    }
    final text = '$buffer';
    git(['gc', '--aggressive'], box.remote, home: box.root);
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    addTearDown(repo.close); // Windows deletes no file that is open: its pack
    expect(read(phone, 'Notes/Long.md'), text);
    expect(read(phone, 'Città.md'), 'accented 29\n');
    expect(await repo.status(), isEmpty);
    expect(await repo.versions('Notes/Long.md'), hasLength(30));
    expect(box.server.requests, containsAll(['GET /remote.git/info/refs?service=git-upload-pack', 'POST /remote.git/git-upload-pack']));
  });

  test('commit and push reaches the Mac', () async {
    final phone = box.folder('phone');
    final repo = await box.phone('phone');
    write(phone, 'Hello.md', '# Hello\n');
    write(phone, 'Folder/Sub/Deep.md', 'deep\n');
    write(phone, '.trash/Old.md', 'ignored\n');
    final commit = await repo.commitWorkTree('first\n\nDevice: iPhone', testAuthor);
    expect(commit?.changes, [
      const GitChange('Folder/Sub/Deep.md', GitChangeKind.added),
      const GitChange('Hello.md', GitChangeKind.added),
    ]);
    await repo.push();
    box.fsck();
    box.cloneMac();
    expect(read(box.mac, 'Hello.md'), '# Hello\n');
    expect(read(box.mac, 'Folder/Sub/Deep.md'), 'deep\n');
    expect(read(box.mac, '.trash/Old.md'), isNull);
    expect(box.macGit(['log', '-1', '--format=%(trailers:key=Device,valueonly)']), 'iPhone');

    // The second push sends only the new objects.
    write(phone, 'Hello.md', '# Hello\nmore\n');
    await repo.commitWorkTree('second', testAuthor);
    expect(await repo.unpushedCount(), 1);
    await repo.push();
    expect(await repo.unpushedCount(), 0);
    expect(await repo.remoteHead(), await repo.head());
    box.macPull();
    expect(read(box.mac, 'Hello.md'), '# Hello\nmore\n');
    box.fsck();
    expect(box.server.requests,
        containsAll(['GET /remote.git/info/refs?service=git-receive-pack', 'POST /remote.git/git-receive-pack']));
  });

  test('concurrent edits merge and push', () async {
    box.macCommit({'Note.md': 'one\ntwo\nthree\n', 'Gone.md': 'bye\n', 'Kept.md': 'keep\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);

    // Mac: edits line 3, deletes Gone and Kept. Phone: edits line 1, edits Kept.
    box.macCommit({'Note.md': 'one\ntwo\nTHREE\n', 'Gone.md': null, 'Kept.md': null});
    write(phone, 'Note.md', 'ONE\ntwo\nthree\n');
    write(phone, 'Kept.md', 'keep, edited\n');
    await repo.commitWorkTree('phone', testAuthor);
    final pending = (await prepare(repo, (await repo.fetch())!))!;
    expect(pending.kind, CheckoutKind.merge);
    expect(pending.events, contains(const KeptEditedFile('Kept.md', MergeSide.theirs)));
    await complete(repo, pending);
    await repo.push();

    expect(read(phone, 'Note.md'), 'ONE\ntwo\nTHREE\n');
    expect(read(phone, 'Gone.md'), isNull);
    expect(read(phone, 'Kept.md'), 'keep, edited\n');
    box.macPull();
    expect(read(box.mac, 'Note.md'), 'ONE\ntwo\nTHREE\n');
    expect(read(box.mac, 'Kept.md'), 'keep, edited\n');
    box.fsck();
  });

  test('overlapping edits keep a conflict copy', () async {
    box.macCommit({'Note.md': 'meeting at 10\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    box.macCommit({'Note.md': 'meeting at 12\n'});
    write(phone, 'Note.md', 'meeting at 11\n');
    await repo.commitWorkTree('phone', testAuthor);
    expect(await pull(repo), [const MergeConflict('Note.md', 'Note (conflict, Mac).md')]);
    expect(read(phone, 'Note.md'), 'meeting at 11\n');
    expect(read(phone, 'Note (conflict, Mac).md'), 'meeting at 12\n');
    expect(await repo.status(), isEmpty);
  });

  test('a rename on the Mac keeps the phone edit', () async {
    box.macCommit({'Meeting.md': 'a\nb\nc\nd\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    box.macGit(['mv', 'Meeting.md', 'Standup.md']);
    box.macCommit({}, message: 'rename');
    write(phone, 'Meeting.md', 'a\nB\nc\nd\n');
    await repo.commitWorkTree('phone', testAuthor);
    expect(await pull(repo), contains(const Renamed('Meeting.md', 'Standup.md', MergeSide.theirs)));
    expect(read(phone, 'Meeting.md'), isNull);
    expect(read(phone, 'Standup.md'), 'a\nB\nc\nd\n');
  });

  test('a stale push is rejected', () async {
    box.macCommit({'A.md': 'a\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    box.macCommit({'B.md': 'b\n'});
    write(phone, 'C.md', 'c\n');
    await repo.commitWorkTree('phone', testAuthor);
    await expectLater(repo.push(), throwsA(const GitPushRejectedStale()));
    expect(const GitPushRejectedStale().isTransient, isTrue);
  });

  test('shallow clone, then fetch, merge and push', () async {
    for (var i = 0; i < 5; i++) {
      box.macCommit({'N.md': 'v$i\n'});
    }
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url, depth: 1);
    expect(read(phone, 'N.md'), 'v4\n');
    expect(await repo.isShallow(), isTrue);
    box.macCommit({'N.md': 'v5\n'});
    final pending = (await prepare(repo, (await repo.fetch())!))!;
    expect(pending.kind, CheckoutKind.fastForward);
    await complete(repo, pending);
    write(phone, 'N.md', 'v6\n');
    await repo.commitWorkTree('phone', testAuthor);
    await repo.push();
    box.macPull();
    expect(read(box.mac, 'N.md'), 'v6\n');
    box.fsck(strict: false);
  });

  test('connecting an existing vault merges unrelated histories', () async {
    box.macCommit({'Remote.md': 'from remote\n', 'Same.md': 'same\n'});
    final phone = box.folder('phone');
    write(phone, 'Local.md', 'from phone\n');
    write(phone, 'Same.md', 'same\n');
    final repo = await box.phone('phone');
    await repo.commitWorkTree('local', testAuthor);
    await pull(repo, message: 'connect');
    await repo.push();
    expect(read(phone, 'Remote.md'), 'from remote\n');
    box.macPull();
    expect(read(box.mac, 'Local.md'), 'from phone\n');
    expect(read(box.mac, 'Same.md'), 'same\n');
  });

  test('a local edit after the commit is not overwritten', () async {
    box.macCommit({'Note.md': '1\n2\n3\n'});
    final phone = box.folder('phone');
    final repo = await engine.clone(phone, url: box.url);
    box.macCommit({'Note.md': '1\n2\nthree\n'});
    final pending = (await prepare(repo, (await repo.fetch())!))!;
    write(phone, 'Note.md', 'one\n2\n3\n'); // the user types between merge and checkout
    await complete(repo, pending);
    expect(read(phone, 'Note.md'), 'one\n2\nthree\n');
    expect(await statusPaths(repo), ['Note.md']); // still to commit
  });

  test('ignore rules: built-in, .gitignore (nested too), tracked files stay', () async {
    final phone = box.folder('phone');
    final repo = await engine.create(phone);
    write(phone, '.gitignore', '*.tmp\nbuild/\n/root-only.md\ndocs/**/draft.md\n!keep.tmp\n');
    for (final path in [
      '.trash/x.md', '.obsidian/workspace.json', '.obsidian/workspaces.json', '.obsidian/cache', '.obsidian/app.json',
      'a/b.tmp', 'keep.tmp', 'x/build/f.md', 'root-only.md', 'sub/root-only.md', 'docs/a/b/draft.md', 'Ideas/.DS_Store',
      'nested/.gitignore', 'nested/secret.md', 'nested/open.md',
    ]) {
      write(phone, path, path == 'nested/.gitignore' ? 'secret.md\n' : 'x');
    }
    File(p.join(phone, 'x', 'build2')).writeAsStringSync('file named like a dir');
    expect((await statusPaths(repo)).toSet(), {
      '.gitignore', '.obsidian/app.json', 'keep.tmp', 'sub/root-only.md', 'x/build2', 'nested/.gitignore', 'nested/open.md',
      'Ideas/.gitkeep', // only an ignored file inside: an empty folder
      'docs/a/b/.gitkeep', 'a/.gitkeep', // their only files are ignored
    });

    // A file committed before a rule ignored it stays tracked (git's rule).
    await repo.commitWorkTree('first', testAuthor);
    write(phone, 'later.md', 'tracked\n');
    await repo.commitWorkTree('later', testAuthor);
    write(phone, '.gitignore', '*.tmp\nbuild/\n/root-only.md\ndocs/**/draft.md\n!keep.tmp\nlater.md\n');
    write(phone, 'later.md', 'edited\n');
    expect((await statusPaths(repo)).toSet(), {'.gitignore', 'later.md'});
  });

  test('the blob of an id round-trips', () async {
    final phone = box.folder('phone');
    final repo = await engine.create(phone);
    write(phone, 'A.md', 'a\n');
    final commit = await repo.commitWorkTree('a', testAuthor);
    final id = (await repo.changes(null, commit!.id)).single.after!.id;
    expect(String.fromCharCodes(await repo.blob(id)), 'a\n');
    expect(await repo.storedBlob(id), await repo.blob(id));
  });
}
