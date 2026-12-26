// What else the sync policy calls: the checkout journal, skipped paths, a fresh history
// with a backup ref and a forced push, history views, branches, progress, composed names
// and symlinks.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:test/test.dart';

import 'support/sandbox.dart';

void main() {
  late GitSandbox box;
  setUp(() async => box = await GitSandbox.create());
  tearDown(() => box.cleanup());

  File journal(String folder) => File(p.join(folder, '.git', 'noteduo', 'checkout.json'));

  group('working copies', () {
    test('exists and open look at the folder itself, never a parent', () async {
      final phone = box.folder('phone');
      expect(engine.exists(phone), isFalse);
      await expectLater(engine.open(phone), throwsA(GitNotARepository(phone)));
      await engine.create(phone);
      expect(engine.exists(phone), isTrue);
      final inner = p.join(phone, 'Inner');
      Directory(inner).createSync();
      expect(engine.exists(inner), isFalse);
      await expectLater(engine.open(inner), throwsA(isA<GitNotARepository>()));
      // Desktop git reads composed names, and the built-in ignores.
      expect(git(['config', 'core.precomposeunicode'], phone, home: box.root), 'true');
      expect(File(p.join(phone, '.git', 'info', 'exclude')).readAsStringSync(), contains('.trash/'));
    });

    test('listRemote names the branches and the default one', () async {
      expect((await engine.listRemote(box.url)).branches, isEmpty);
      box.macCommit({'A.md': 'a\n'});
      box.macCommit({'B.md': 'b\n'}, branch: 'drafts');
      final refs = await engine.listRemote(box.url);
      expect(refs.branches, ['drafts', 'main']);
      expect(refs.defaultBranch, 'main');
      expect(refs.refs['refs/heads/main']?.hex, git(['rev-parse', 'main'], box.remote, home: box.root));
    });

    test('clone takes the branch asked for, else the default one', () async {
      git(['symbolic-ref', 'HEAD', 'refs/heads/trunk'], box.remote, home: box.root);
      box.macCommit({'Trunk.md': 'trunk\n'}, branch: 'trunk');
      box.macCommit({'Other.md': 'other\n'}, branch: 'other');
      final a = await engine.clone(box.folder('a'), url: box.url);
      expect(await a.branch(), 'trunk');
      expect(read(box.folder('a'), 'Trunk.md'), 'trunk\n');
      final b = await engine.clone(box.folder('b'), url: box.url, branch: 'other');
      expect(await b.branch(), 'other');
      expect(read(box.folder('b'), 'Other.md'), 'other\n');
      expect(read(box.folder('a'), 'Other.md'), isNull);
      // One branch only.
      expect(git(['branch', '-r'], box.folder('b'), home: box.root), 'origin/other');
    });

    test('an empty remote fetches nothing; a missing branch is an error', () async {
      final repo = await box.phone('phone');
      expect(await repo.fetch(), isNull);
      expect(await repo.remoteHead(), isNull);
      box.macCommit({'A.md': 'a\n'}, branch: 'elsewhere');
      await expectLater(repo.fetch(), throwsA(const GitBranchNotFound('main')));
    });

    test('progress: connecting, downloading, indexing, writing files', () async {
      box.macCommit({for (var i = 0; i < 60; i++) 'N$i.md': 'note $i\n' * 50});
      final seen = <GitProgress>[];
      await engine.clone(box.folder('phone'), url: box.url, progress: seen.add);
      final phases = seen.map((e) => e.phase).toSet();
      expect(phases, GitPhase.values.toSet()..remove(GitPhase.uploading));
      final bytes = [for (final e in seen) if (e.phase == GitPhase.downloading) e.completed];
      expect(bytes.last, greaterThan(0));
      expect(bytes, orderedEquals([...bytes]..sort()));
      final shares = [for (final e in seen) if (e.phase == GitPhase.downloading) ?e.fraction];
      expect(shares, orderedEquals([...shares]..sort()));
      expect(shares.last, inInclusiveRange(0, 1));
      expect(seen.last, const GitProgress(GitPhase.writingFiles, completed: 60, total: 60));
      expect(seen.first.phase, GitPhase.connecting);
    });

    test('a check that finds nothing new downloads nothing', () async {
      box.macCommit({'A.md': 'a\n'});
      final repo = await box.phone('phone');
      await repo.fetch();
      final seen = <GitPhase>{};
      await repo.fetch(progress: (p) => seen.add(p.phase));
      expect(seen, {GitPhase.connecting});
    });

    test('an upload tells its bytes, of how many', () async {
      final repo = await box.phone('phone');
      final random = Random(1);
      for (var i = 0; i < 4; i++) {
        File('${box.folder('phone')}/$i.bin')
            .writeAsBytesSync([for (var n = 0; n < 200000; n++) random.nextInt(256)]);
      }
      await repo.commitWorkTree('big', testAuthor);
      final seen = <GitProgress>[];
      await repo.push(progress: seen.add);
      expect({for (final p in seen) p.phase}, {GitPhase.uploading});
      expect(seen.last.total, greaterThan(800000));
      expect(seen.last.completed, seen.last.total);
      expect(seen.last.fraction, 1);
    });

    test('setRemote keeps a hand-made refspec', () async {
      final phone = box.folder('phone');
      final repo = await box.phone('phone');
      expect(git(['config', 'remote.origin.fetch'], phone, home: box.root), '+refs/heads/main:refs/remotes/origin/main');
      git(['config', 'remote.origin.fetch', '+refs/heads/*:refs/remotes/origin/*'], phone, home: box.root);
      await repo.setRemote('${box.url}/', branch: 'main');
      expect(git(['config', 'remote.origin.fetch'], phone, home: box.root), '+refs/heads/*:refs/remotes/origin/*');
      expect(git(['config', 'remote.origin.url'], phone, home: box.root), '${box.url}/');
      expect(git(['config', 'branch.main.merge'], phone, home: box.root), 'refs/heads/main');
    });
  });

  group('checkout', () {
    test('a checkout interrupted by a crash is finished on the next launch', () async {
      box.macCommit({'Note.md': '1\n2\n3\n', 'Gone.md': 'gone\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      box.macCommit({'Note.md': '1\n2\nthree\n', 'Gone.md': null, 'New.md': 'new\n'});
      write(phone, 'Note.md', 'one\n2\n3\n');
      await repo.commitWorkTree('phone', testAuthor);
      final pending = (await prepare(repo, (await repo.fetch())!))!;
      expect(journal(phone).existsSync(), isTrue);
      await repo.close(); // the app dies here

      final reopened = await engine.open(phone);
      expect(await reopened.recoverInterruptedCheckout(merger: const TestMerger(), copyName: copyName), isTrue);
      expect(await reopened.head(), pending.target);
      expect(read(phone, 'Note.md'), 'one\n2\nthree\n');
      expect(read(phone, 'New.md'), 'new\n');
      expect(read(phone, 'Gone.md'), isNull);
      expect(await reopened.status(), isEmpty);
      expect(journal(phone).existsSync(), isFalse);
      expect(await reopened.recoverInterruptedCheckout(merger: const TestMerger(), copyName: copyName), isFalse);
    });

    test('a journal from another HEAD is dropped', () async {
      box.macCommit({'A.md': 'a\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      box.macCommit({'B.md': 'b\n'});
      await prepare(repo, (await repo.fetch())!);
      write(phone, 'C.md', 'c\n');
      await repo.commitWorkTree('moved on', testAuthor); // HEAD is no longer the journal's
      expect(await repo.recoverInterruptedCheckout(merger: const TestMerger(), copyName: copyName), isFalse);
      expect(journal(phone).existsSync(), isFalse);
      expect(read(phone, 'B.md'), isNull);
    });

    test('skipped paths are left to the app', () async {
      box.macCommit({'Open.md': 'open\n', 'Closed.md': 'closed\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      box.macCommit({'Open.md': 'open, from the Mac\n', 'Closed.md': 'closed, from the Mac\n'});
      final pending = (await prepare(repo, (await repo.fetch())!))!;
      expect(pending.changes.map((c) => c.path), ['Closed.md', 'Open.md']);
      final open = pending.changes.firstWhere((c) => c.path == 'Open.md');
      expect(utf8.decode(await repo.blob(open.after!.id)), 'open, from the Mac\n');
      expect(utf8.decode(await repo.blob(open.before!.id)), 'open\n');
      await complete(repo, pending, skip: {'Open.md'});
      expect(read(phone, 'Closed.md'), 'closed, from the Mac\n');
      expect(read(phone, 'Open.md'), 'open\n');
      expect(await statusPaths(repo), ['Open.md']); // the editor saves its merged text later
    });

    test('a fresh history: new root, backup ref, forced push', () async {
      box.macCommit({'Old.md': 'old\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      final before = (await repo.head())!;
      write(phone, 'Now.md', 'now\n');
      final root = await repo.commitWorkTreeAsNewRoot('fresh', testAuthor, backupName: 'before-encryption');
      expect((await repo.commitSummary(root)).parentCount, 0);
      expect(git(['rev-parse', 'refs/noteduo/before-encryption'], phone, home: box.root), before.hex);
      expect(await repo.isAncestor(before, root), isFalse);
      await expectLater(repo.push(), throwsA(const GitPushRejectedStale()));
      await repo.push(force: true);
      expect(git(['rev-list', '--count', 'main'], box.remote, home: box.root), '1');
      final mac2 = box.folder('mac2');
      git(['clone', box.remote, mac2], box.root);
      expect(read(mac2, 'Old.md'), 'old\n');
      expect(read(mac2, 'Now.md'), 'now\n');
      await repo.saveBackupRef('before-reset', root);
      expect(git(['rev-parse', 'refs/noteduo/before-reset'], phone, home: box.root), root.hex);
    });

    test('reset to remote discards local changes and keeps ignored files', () async {
      box.macCommit({'A.md': 'a\n', 'B.md': 'b\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      write(phone, 'A.md', 'local edit\n');
      write(phone, 'Local.md', 'local\n');
      write(phone, '.trash/Old.md', 'trashed\n');
      await repo.commitWorkTree('local', testAuthor);
      box.macCommit({'B.md': 'b2\n'});
      final remote = (await repo.fetch())!;
      final head = (await repo.head())!;
      expect((await repo.changes(head, remote)).map((c) => c.toString()), ['M A.md', 'M B.md', 'D Local.md']);
      await repo.hardReset(remote);
      expect(await repo.head(), remote);
      expect(read(phone, 'A.md'), 'a\n');
      expect(read(phone, 'B.md'), 'b2\n');
      expect(read(phone, 'Local.md'), isNull);
      expect(read(phone, '.trash/Old.md'), 'trashed\n');
      expect(await repo.status(), isEmpty);
      expect(Directory(p.join(phone, '.git', 'noteduo', 'tmp')).listSync(), isEmpty);
    });
  });

  group('history', () {
    test('commit summaries carry the device', () async {
      final phone = box.folder('phone');
      final repo = await box.phone('phone');
      write(phone, 'A.md', 'a\n');
      final first = (await repo.commitWorkTree('iPhone: added A\n\nDevice: iPhone', testAuthor))!.id;
      write(phone, 'A.md', 'a2\n');
      await repo.commitWorkTree('iPhone: edited A\n\nDevice: iPhone', testAuthor);
      expect(await repo.unpushedCount(), 2);
      final recent = await repo.recentCommits();
      expect(recent.map((c) => c.summary), ['iPhone: edited A', 'iPhone: added A']);
      expect(recent.first.device, 'iPhone');
      expect(recent.first.authorName, 'Phone');
      expect(recent.first.parentCount, 1);
      expect(DateTime.now().difference(recent.first.date).inMinutes, 0);
      expect((await repo.commitSummary(first)).id, first);
      expect((await repo.recentCommits(limit: 1)), hasLength(1));
      expect(await repo.isAncestor(first, recent.first.id), isTrue);
      expect(await repo.isAncestor(const GitId('0123456789012345678901234567890123456789'), first), isFalse);
    });

    test('not uploaded: the folder against the remote branch, committed or not', () async {
      const added = GitChangeKind.added, modified = GitChangeKind.modified, deleted = GitChangeKind.deleted;
      final phone = box.folder('phone');
      final repo = await box.phone('phone');
      write(phone, 'A.md', 'a\n');
      write(phone, 'B.md', 'b\n');
      expect(await repo.notUploaded(), const [GitChange('A.md', added), GitChange('B.md', added)],
          reason: 'the remote has nothing yet');
      await repo.commitWorkTree('first', testAuthor);
      await repo.push();
      expect(await repo.notUploaded(), isEmpty);
      write(phone, 'A.md', 'a2\n');
      await repo.commitWorkTree('edit A', testAuthor);
      write(phone, 'C.md', 'c\n');
      File(p.join(phone, 'B.md')).deleteSync();
      expect(await repo.status(), const [GitChange('B.md', deleted), GitChange('C.md', added)]);
      expect(await repo.notUploaded(),
          const [GitChange('A.md', modified), GitChange('B.md', deleted), GitChange('C.md', added)]);
      write(phone, 'A.md', 'a\n'); // as uploaded again
      expect(await repo.notUploaded(), const [GitChange('B.md', deleted), GitChange('C.md', added)]);
    });

    test('versions follow a rename; deleted files are listed', () async {
      final phone = box.folder('phone');
      final repo = await box.phone('phone');
      write(phone, 'Old.md', 'v1\n');
      write(phone, 'Gone.md', 'last words\n');
      await repo.commitWorkTree('one', testAuthor);
      write(phone, 'Old.md', 'v2\n');
      await repo.commitWorkTree('two', testAuthor);
      File(p.join(phone, 'Old.md')).renameSync(p.join(phone, 'New.md'));
      File(p.join(phone, 'Gone.md')).deleteSync();
      await repo.commitWorkTree('rename, delete', testAuthor);
      write(phone, 'New.md', 'v3\n');
      await repo.commitWorkTree('three', testAuthor);

      final versions = await repo.versions('New.md');
      expect([for (final v in versions) utf8.decode(await repo.blob(v.blob))], ['v3\n', 'v2\n', 'v1\n']);
      expect(versions.last.path, 'Old.md');
      final deleted = await repo.deletedFiles();
      expect(deleted.map((d) => d.path), ['Gone.md']);
      expect(utf8.decode(await repo.blob(deleted.single.blob)), 'last words\n');
      expect(deleted.single.deletedIn.summary, 'rename, delete');
    });

    test('committed content, attributes and samples', () async {
      box.macCommit({'.gitattributes': '*.bin -text\n', 'Big.md': 'x' * 300, 'Small.md': 's', 'Mid.md': 'm' * 20});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      write(phone, 'Small.md', 'edited, not committed');
      expect(utf8.decode((await repo.committedContent('Small.md'))!), 's');
      expect(await repo.committedContent('Nope.md'), isNull);
      expect(await repo.committedAttributes(), '*.bin -text\n');
      expect((await repo.storedSamples(limit: 2)).map(utf8.decode), ['s', 'm' * 20]);
    });
  });

  group('names', () {
    test('a decomposed name on disk is the composed one in git', () async {
      final phone = box.folder('phone');
      final repo = await box.phone('phone');
      write(phone, 'Café.md', 'coffee\n');
      await repo.commitWorkTree('decomposed', testAuthor);
      expect(await repo.status(), isEmpty);
      await repo.push();
      box.cloneMac();
      expect(box.macGit(['ls-files']), contains('Caf\\303\\251.md')); // NFC bytes
      box.macCommit({'Café.md': 'coffee, from the Mac\n'});
      await pull(repo);
      expect(read(phone, 'Café.md'), 'coffee, from the Mac\n');
      expect(await repo.status(), isEmpty);
    });

    test('symlinks and the vault itself stay as they are', () async {
      box.macCommit({'Note.md': 'note\n'});
      Link(p.join(box.mac, 'Shortcut.md')).createSync('Note.md');
      box.macCommit({}, message: 'link');
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      expect(File(p.join(phone, 'Shortcut.md')).existsSync(), isFalse); // never written here
      expect(await repo.status(), isEmpty);
      write(phone, 'Note.md', 'edited\n');
      await repo.commitWorkTree('edit', testAuthor);
      await repo.push();
      box.macPull();
      expect(Link(p.join(box.mac, 'Shortcut.md')).targetSync(), 'Note.md');
    });

    test('a file and a folder with the same name keep both', () async {
      box.macCommit({'Topic': 'a file\n'});
      final phone = box.folder('phone');
      final repo = await engine.clone(phone, url: box.url);
      box.macCommit({'Topic': null, 'Topic/Inside.md': 'inside\n'});
      File(p.join(phone, 'Topic')).writeAsStringSync('a file, edited\n');
      await repo.commitWorkTree('edit', testAuthor);
      await pull(repo);
      expect(read(phone, 'Topic/Inside.md'), 'inside\n');
      expect(read(phone, 'Topic (file)'), 'a file, edited\n');
    });
  });
}
