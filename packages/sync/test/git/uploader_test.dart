// Uploads that get through whatever the connection does. Real git is the server, and reads what
// arrived.
@Timeout(Duration(minutes: 2)) // many real git programs, on a Mac that may be busy
library;

import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:git_dart/git_dart.dart' show Repository;
import 'package:path/path.dart' as p;
import 'package:sync/src/git/git_dart/git_dart_backend.dart';
import 'package:sync/src/git/git_dart/outgoing.dart';
import 'package:sync/src/git/git_dart/repo_core.dart' show largestFile;
import 'package:sync/src/git/git_dart/uploader.dart';
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

const _kb = 1 << 10, _mb = 1 << 20;

void main() {
  late GitSandbox box;
  late String folder;
  final random = Random(1);
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  /// The phone's vault, its uploads in parts of [part] bytes. Again: the app opened again.
  Future<GitBackend> phone({int part = _mb, int? largest}) async {
    folder = box.folder('phone');
    // As GitHub does: every object is looked at closely when it arrives.
    git(['config', 'receive.fsckObjects', 'true'], box.remote);
    if (!Directory(p.join(folder, '.git')).existsSync()) await (await box.phone('phone')).close();
    return GitDartBackend.open(
      folder,
      uploader: (core, http) => Uploader(core, http, part: part, smallestPart: min(part, 64 * _kb)),
      largest: (_) => largest,
    );
  }

  Uint8List noise(int size) => Uint8List.fromList([for (var i = 0; i < size; i++) random.nextInt(256)]);
  void write(String path, List<int> bytes) => File(p.join(folder, path))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(bytes);

  /// What a computer that clones the repository gets is what the phone has.
  void arrived() {
    box.fsck();
    final clone = box.folder('clone-${random.nextInt(1 << 30)}');
    git(['clone', '-q', box.remote, clone], box.root, home: box.root);
    List<File> files(String root) => [
      for (final f in Directory(root).listSync(recursive: true))
        if (f is File && !p.split(p.relative(f.path, from: root)).contains('.git')) f,
    ];
    final here = files(folder), there = files(clone);
    expect(
      {for (final f in there) p.relative(f.path, from: clone)},
      {for (final f in here) p.relative(f.path, from: folder)},
    );
    for (final f in here) {
      expect(File(p.join(clone, p.relative(f.path, from: folder))).readAsBytesSync(), f.readAsBytesSync());
    }
  }

  List<String> refs() => git(['for-each-ref', '--format=%(refname)'], box.remote).split('\n');
  Iterable<int> posts() => [
    for (final (i, r) in box.server.requests.indexed)
      if (r.startsWith('POST')) box.server.received[i],
  ];

  test('a big one goes in parts, nothing left behind', () async {
    final repo = await phone();
    for (var i = 0; i < 12; i++) {
      write('Lectures/$i.pdf', noise(500 * _kb));
    }
    write('Empty.md', const []);
    await repo.commitWorkTree('lectures', testAuthor);
    final seen = <GitProgress>[];
    await repo.push(progress: seen.add);
    arrived();
    expect(refs(), ['refs/heads/main']);
    expect(posts().length, greaterThan(2));
    expect(await repo.unpushedCount(), 0);
    final done = [for (final s in seen) s.completed];
    expect(done, [...done]..sort(), reason: 'never back');
    expect(seen.last.completed, seen.last.total);
    expect({for (final s in seen) s.total}, hasLength(1));
    expect(File(p.join(folder, '.git/noteduo/upload.pack')).existsSync(), isFalse);
  });

  test('a server that closes quiet connections', () async {
    await box.server.close();
    // Shorter than a part takes to pack, longer than a busy Mac takes to use a new connection (the
    // server's limit counts from its opening).
    box = await GitSandbox.create(idle: const Duration(milliseconds: 150));
    final repo = await phone(part: 16 * _mb);
    final files = noise(4 * _mb);
    for (var i = 0; i < 8; i++) {
      files[0] = i;
      write('$i.pdf', files);
    }
    await repo.commitWorkTree('files', testAuthor);
    await repo.push();
    arrived();
  });

  test('cut midway, the app closed: goes on from there', () async {
    var repo = await phone();
    for (var i = 0; i < 12; i++) {
      write('$i.pdf', noise(500 * _kb));
    }
    await repo.commitWorkTree('files', testAuthor);
    var sent = 0;
    box.server.cutWhen = (bytes) => bytes > 300 * _kb && sent++ >= 60;
    await expectLater(
      repo.push(),
      throwsA(isA<GitUploadInterrupted>().having((e) => e.kept, 'kept', greaterThan(_mb ~/ 2))),
    );
    box.server.cutWhen = null;
    expect(refs(), contains(startsWith(parkedRefs)));
    await repo.close();

    repo = await phone();
    final before = posts().length;
    await repo.push();
    expect(
      posts().skip(before).fold(0, (a, b) => a + b),
      lessThan(5500 * _kb),
      reason: 'not all of it again',
    );
    arrived();
    expect(refs(), ['refs/heads/main']);
  });

  test('less at a time after each cut', () async {
    final repo = await phone(part: 2 * _mb);
    for (var i = 0; i < 20; i++) {
      write('$i.pdf', noise(200 * _kb));
    }
    await repo.commitWorkTree('files', testAuthor);
    // This connection never carries more than 700 KB at once.
    box.server.cutWhen = (bytes) => bytes > 700 * _kb;
    var tries = 0;
    for (; tries < 40; tries++) {
      try {
        await repo.push();
        break;
      } on GitUploadInterrupted {
        continue;
      }
    }
    expect(tries, inInclusiveRange(1, 20));
    arrived();
  });

  test('the answer lost: what arrived is not sent again', () async {
    var repo = await phone();
    write('Note.md', 'hello\n'.codeUnits);
    await repo.commitWorkTree('note', testAuthor);
    box.server.loseAnswer = true;
    await expectLater(repo.push(), throwsA(isA<GitUploadInterrupted>()));
    final before = posts().length;
    await repo.push();
    expect(posts().length, before);
    expect(await repo.unpushedCount(), 0);

    // The same in the middle of a big one.
    for (var i = 0; i < 6; i++) {
      write('$i.pdf', noise(500 * _kb));
    }
    await repo.commitWorkTree('files', testAuthor);
    box.server.loseAnswer = true;
    await expectLater(repo.push(), throwsA(isA<GitUploadInterrupted>()));
    await repo.close();
    repo = await phone();
    final at = posts().length;
    await repo.push();
    expect(posts().skip(at).fold(0, (a, b) => a + b), lessThan(2600 * _kb));
    arrived();
    expect(refs(), ['refs/heads/main']);
  });

  test('a server that takes branches only: all in one go', () async {
    File(p.join(box.remote, 'hooks/update'))
      ..writeAsStringSync(
        '#!/bin/sh\ncase "\$1" in refs/heads/*) exit 0;; esac\necho "error: branches only"; exit 1\n',
      )
      ..parent.createSync();
    Process.runSync('chmod', ['+x', p.join(box.remote, 'hooks/update')]);
    final repo = await phone();
    for (var i = 0; i < 6; i++) {
      write('$i.pdf', noise(500 * _kb));
    }
    await repo.commitWorkTree('files', testAuthor);
    await repo.push();
    arrived();
    expect(refs(), ['refs/heads/main']);
  });

  test('another device uploads in the meantime: merged, and only the rest goes', () async {
    box.macCommit({'Start.md': 'start\n'});
    final repo = await phone();
    final theirs = await repo.fetch();
    Future<void> merge(GitId id) async {
      final pending = await repo.prepareMerge(
        id,
        merger: const TestMerger(),
        copyName: (path) => '$path.copy',
        author: testAuthor,
        message: 'merge',
      );
      await repo.completeCheckout(pending!, merger: const TestMerger(), copyName: (path) => '$path.copy');
    }

    await merge(theirs!);
    for (var i = 0; i < 6; i++) {
      write('$i.pdf', noise(500 * _kb));
    }
    await repo.commitWorkTree('files', testAuthor);
    var pushed = false;
    box.server.cutWhen = (bytes) {
      if (!pushed && bytes > 100 * _kb) {
        pushed = true;
        box.macCommit({'Theirs.md': 'theirs\n'});
      }
      return false;
    };
    await expectLater(repo.push(), throwsA(const GitPushRejectedStale()));
    await merge((await repo.fetch())!);
    await repo.push();
    arrived();
    expect(File(p.join(folder, 'Theirs.md')).readAsStringSync(), 'theirs\n');
    expect(refs(), ['refs/heads/main']);
  });

  test('a changed line in a big note sends that line', () async {
    final repo = await phone();
    final lines = [for (var i = 0; i < 20000; i++) 'Line $i says ${random.nextInt(1 << 32)}'];
    write('Notes/Big.md', lines.join('\n').codeUnits);
    await repo.commitWorkTree('one', testAuthor);
    await repo.push();
    for (var round = 0; round < 40; round++) {
      lines[random.nextInt(lines.length)] = 'Edited in round $round';
      write('Notes/Big.md', lines.join('\n').codeUnits);
      await repo.commitWorkTree('edit $round', testAuthor);
    }
    final before = posts().length;
    await repo.push();
    expect(posts().skip(before), hasLength(1));
    expect(posts().last, lessThan(40 * _kb));
    arrived();
  });

  test('a fresh history replaces the old one, in parts', () async {
    final repo = await phone();
    write('Old.md', 'old\n'.codeUnits);
    await repo.commitWorkTree('old', testAuthor);
    await repo.push();
    File(p.join(folder, 'Old.md')).deleteSync();
    for (var i = 0; i < 6; i++) {
      write('$i.pdf', noise(500 * _kb));
    }
    await repo.commitWorkTreeAsNewRoot('fresh', testAuthor, backupName: 'before');
    await expectLater(repo.push(), throwsA(const GitPushRejectedStale()));
    await repo.push(force: true);
    arrived();
    expect(git(['rev-list', '--count', 'main'], box.remote), '1');
    expect(refs(), ['refs/heads/main']);
  });

  test('a file too big for the host stays out, and holds nothing up', () async {
    final repo = await phone(largest: 300 * _kb) as GitDartBackend;
    write('Videos/Long one.mov', noise(301 * _kb));
    write('Note.md', 'hello\n'.codeUnits);
    await repo.commitWorkTree('video', testAuthor);
    expect(await repo.tooBig(), ['Videos/Long one.mov']);
    expect(await repo.status(), isEmpty);
    await repo.push();
    expect(git(['ls-tree', '-r', '--name-only', 'main'], box.remote), 'Note.md');

    // A file that grows past it stays as it was there.
    write('Note.md', noise(400 * _kb));
    expect(await repo.commitWorkTree('grown', testAuthor), isNull);
    expect(await repo.tooBig(), ['Note.md', 'Videos/Long one.mov']);
    expect(largestFile('https://github.com/me/notes.git'), 100 * _mb);
    expect(largestFile('https://git.example.org/notes.git'), isNull);
  });

  test('one already committed is taken out of the commits that wait', () async {
    var repo = await phone() as GitDartBackend;
    write('Note.md', 'one\n'.codeUnits);
    await repo.commitWorkTree('note', testAuthor);
    await repo.push();
    write('Long one.mov', noise(301 * _kb));
    await repo.commitWorkTree('video', testAuthor);
    write('Note.md', 'two\n'.codeUnits);
    await repo.commitWorkTree('edit', testAuthor);
    await repo.close();

    repo = await phone(largest: 300 * _kb) as GitDartBackend;
    final before = posts().length;
    await expectLater(repo.push(), throwsA(GitFileTooBig('Long one.mov', 301 * _kb, 300 * _kb)));
    expect(posts().length, before, reason: 'nothing is sent');
    await repo.leaveOutTooBig('without it', testAuthor, backupName: 'before-too-big');
    await repo.push();
    expect(git(['ls-tree', '-r', '--name-only', 'main'], box.remote), 'Note.md');
    expect(git(['show', 'main:Note.md'], box.remote), 'two');
    expect(File(p.join(folder, 'Long one.mov')).lengthSync(), 301 * _kb);
    expect(await repo.status(), isEmpty);
    box.fsck();
  });

  test('a refusal comes with what the server said', () async {
    File(p.join(box.remote, 'hooks/pre-receive'))
      ..parent.createSync()
      ..writeAsStringSync('#!/bin/sh\necho "working"; echo "error: No secrets, please." >&2; exit 1\n');
    Process.runSync('chmod', ['+x', p.join(box.remote, 'hooks/pre-receive')]);
    final repo = await phone();
    write('Note.md', 'secret\n'.codeUnits);
    await repo.commitWorkTree('note', testAuthor);
    await expectLater(repo.push(), throwsA(const GitPushRejected('No secrets, please.')));
  });

  test('what is sent is what the remote lacks', () async {
    box.macCommit({'A/One.md': 'one\n', 'A/Two.md': 'two\n', 'B/Three.md': 'three\n'});
    box.macCommit({'B/Three.md': 'three, again\n'});
    final had = git(['rev-parse', 'HEAD'], box.mac);
    box.macCommit({'A/One.md': 'one, edited\n'}, branch: 'later');
    box.macGit(['checkout', '-q', '-b', 'side', had]);
    box.macCommit({'C/Four.md': 'four\n', 'A/Moved.md': 'two\n', 'A/Two.md': null}, branch: 'later2');
    box.macGit(['merge', '-q', '-m', 'merge', 'main']);
    final repo = Repository.at(p.join(box.mac, '.git'), workTree: box.mac);
    addTearDown(repo.close);
    final head = repo.refs.resolve('refs/heads/side')!, from = repo.refs.resolve('refs/heads/side~0') ?? head;
    expect(from, head);
    Set<String> ids(Iterable<OutgoingObject> all) => {for (final o in all) o.id.hex};
    final out = Outgoing.find(repo, head, [repo.refs.resolve('refs/heads/main')!]);
    final git2 = box
        .macGit(['rev-list', '--objects', 'side', '^main'])
        .split('\n')
        .map((l) => l.split(' ').first);
    expect(ids([...out.content, ...out.commits]), git2.toSet());
    expect(
      {
        for (final o in out.content)
          if (o.path.endsWith('.md')) o.path,
      },
      {'C/Four.md'},
    );
    expect(Outgoing.find(repo, head, [head]).content, isEmpty);
  });
}
