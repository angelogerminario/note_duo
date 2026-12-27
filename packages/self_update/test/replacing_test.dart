// The swap: whatever goes wrong, there is a whole app in its place. Windows' way (two moves) is tried
// here with folders too; only Windows' own habits (files in use) are not.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:self_update/self_update.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late InstalledApp app;
  late Staging staging;

  setUp(() {
    app = makeApp('${tempFolder().path}/note-duo');
    staging = Staging.beside(app)..renew();
    makeApp(staging.app.path, build: newBuild, version: '0.2.0');
    ReplacePlan(folder: app.folder, build: newBuild).write(staging);
  });

  String? installed() => PackageInfo.of(app.folder)?.build;

  Future<List<String>> help({
    List<String> words = const [restartWord],
    bool windows = false,
    Future<void> Function({required bool on})? atNextSignIn,
    Duration patience = Duration.zero,
  }) async {
    final opened = <String>[];
    await runHelper(
      staging,
      fromApp: Stream.fromIterable([for (final word in words) utf8.encode('$word\n')]),
      open: (program, folder) async => opened.add(program),
      atNextSignIn: atNextSignIn,
      settle: Duration.zero,
      patience: patience,
      windows: windows,
    );
    return opened;
  }

  for (final windows in [false, true]) {
    group(windows ? 'as on Windows' : 'as on Linux', testOn: windows ? null : '!windows', () {
      test('the new version is in the app’s place and opens; the one before is out of the way', () async {
        expect(await help(windows: windows), ['${app.folder}/${app.info.program}']);
        expect(installed(), newBuild);
        expect(PackageInfo.of(windows ? staging.old.path : staging.app.path)!.build, oldBuild);
        expect(staging.failure(), isNull);
        staging.clear();
        expect(namesIn(Directory(app.folder).parent), {'note-duo'});
      });

      test('only quit, or stayed after all: replaced and not opened', () async {
        expect(await help(windows: windows, words: []), isEmpty);
        expect(installed(), newBuild);
      });

      test('a word taken back', () async {
        expect(await help(windows: windows, words: [restartWord, stayWord]), isEmpty);
      });

      test('left alone: another’s files inside, no new version, half of one, an older one', () async {
        final mine = File('${app.folder}/My notes/Idea.md')
          ..parent.createSync()
          ..writeAsStringSync('mine');
        expect(await help(windows: windows), [
          '${app.folder}/${app.info.program}',
        ], reason: 'the old one opens again');
        expect(installed(), oldBuild);
        expect(mine.readAsStringSync(), 'mine');
        expect(staging.failure(), contains('My notes'));
        mine.parent.deleteSync(recursive: true);

        File('${staging.app.path}/${PackageInfo.path}').deleteSync();
        await help(windows: windows);
        expect(installed(), oldBuild);

        staging.app.deleteSync(recursive: true);
        makeApp(staging.app.path, build: '202501010000');
        ReplacePlan(folder: app.folder, build: '202501010000').write(staging);
        await help(windows: windows);
        expect(installed(), oldBuild);
        expect(staging.failure(), contains('older'));

        staging.app.deleteSync(recursive: true);
        expect(await help(windows: windows), ['${app.folder}/${app.info.program}']);
        expect(installed(), oldBuild);
      });
    });
  }

  test('a package’s first own version goes where there is none, and its start script opens it', () async {
    Directory(app.folder).deleteSync(recursive: true);
    await help();
    expect(Directory(app.folder).existsSync(), isFalse, reason: 'not planned as the first');
    expect(staging.failure(), contains('not in its folder'));
    ReplacePlan(
      folder: app.folder,
      build: newBuild,
      first: true,
      starter: '/usr/bin/note-duo',
    ).write(staging);
    expect(await help(), ['/usr/bin/note-duo']);
    expect(installed(), newBuild);
  });

  test('removed: its own files and empty folders go, somebody’s stay', () {
    File('${app.folder}/data/mine.md').writeAsStringSync('mine');
    app.remove();
    final left = Directory(app.folder).listSync(recursive: true).whereType<File>();
    expect(left.single.path, endsWith('mine.md'));
    final other = makeApp('${tempFolder().path}/note-duo')..remove();
    expect(Directory(other.folder).existsSync(), isFalse);
  });

  test('without a plan nothing is touched', () async {
    staging.plan.writeAsStringSync('{"folder": ');
    expect(await help(), isEmpty);
    expect(installed(), oldBuild);
  });

  test('Windows: the second move fails: the app from before is put back', () {
    staging.app.deleteSync(recursive: true);
    expect(() => replaceApp(app.folder, staging, windows: true), throwsA(isA<FileSystemException>()));
    expect(installed(), oldBuild);
    expect(staging.old.existsSync(), isFalse);
  });

  test('Windows: a folder in use is tried again until it is free', () async {
    // In the way of the first move, as a file still in use would be.
    File('${staging.old.path}/x')
      ..parent.createSync()
      ..writeAsStringSync('');
    Timer(const Duration(milliseconds: 400), () => staging.old.deleteSync(recursive: true));
    await help(windows: true, patience: const Duration(seconds: 5));
    expect(installed(), newBuild);
  });

  test('Windows: stopped between the two moves: the next sign-in ends it', () async {
    final asked = <bool>[];
    await help(windows: true, atNextSignIn: ({required on}) async => asked.add(on));
    expect(asked, [true, false], reason: 'asked for before the first move, taken back after the second');

    // Again, stopped after the first move.
    Directory(app.folder).renameSync(staging.app.path);
    expect(Directory(app.folder).existsSync(), isFalse);
    expect(recover(app.folder, staging), isTrue);
    expect(installed(), newBuild);
    expect(recover(app.folder, staging), isFalse, reason: 'nothing left to mend');
  });

  test('Windows: stopped there with no whole new version: the one before comes back', () {
    Directory(app.folder).renameSync(staging.old.path);
    File('${staging.app.path}/${PackageInfo.path}').deleteSync();
    expect(recover(app.folder, staging), isTrue);
    expect(installed(), oldBuild);
  });

  test('cleared while a helper still works: it finds nothing, and the app stays', () async {
    staging.clear();
    expect(await help(), isEmpty);
    expect(() => replaceApp(app.folder, staging), throwsA(isA<FileSystemException>()));
    expect(installed(), oldBuild);
  });

  test('a link in the staging folder’s place goes, not what it leads to', testOn: '!windows', () {
    staging.clear();
    final theirs = Directory('${Directory(app.folder).parent.path}/theirs')..createSync();
    File('${theirs.path}/note.md').writeAsStringSync('mine');
    Link(staging.path).createSync(theirs.path);
    staging.renew();
    expect(FileSystemEntity.isLinkSync(staging.path), isFalse);
    expect(File('${theirs.path}/note.md').existsSync(), isTrue);
  });

  group('whether the app can replace itself', () {
    test('its own folder: yes, and trying leaves nothing', () {
      staging.clear();
      File('${app.folder}/.directory').writeAsStringSync('a file manager’s');
      expect(app.replaceable(), isTrue);
      expect(Directory(app.folder).parent.listSync(), hasLength(1));
    });

    test('a package’s, or with somebody’s files or folders inside: no', () {
      Directory('${app.folder}/Vault').createSync();
      expect(app.strangers(), ['Vault/']);
      expect(app.replaceable(), isFalse);
    });

    test('a package’s: into the user’s own folder, there or not, with nobody’s files in it', () {
      final home = tempFolder().path;
      final info = makeApp('${tempFolder().path}/lib', packaged: true).info;
      final own = InstalledApp('/usr/lib/note-duo', info, place: '$home/data/note-duo');
      expect(own.replaceable(), isTrue);
      expect(namesIn(Directory('$home/data')), isEmpty);
      makeApp(own.place);
      expect(own.replaceable(), isTrue);
      File('${own.place}/mine.txt').writeAsStringSync('mine');
      expect(own.replaceable(), isFalse);
      expect(InstalledApp('/usr/lib/note-duo', info).replaceable(), isFalse, reason: 'no home');
    });

    test('where the user’s own folder is: in XDG_DATA_HOME when that is absolute, else in the home', () {
      String? place(Map<String, String> env) => InstalledApp.userPlace(env);
      expect(place({'HOME': '/home/a'}), '/home/a/.local/share/note-duo-app/note-duo');
      expect(place({'HOME': '/home/a', 'XDG_DATA_HOME': '/data'}), '/data/note-duo-app/note-duo');
      expect(place({'HOME': '/home/a', 'XDG_DATA_HOME': 'x'}), '/home/a/.local/share/note-duo-app/note-duo');
      expect(place({}), isNull);
    });

    test('where this user can’t write: no', () {
      final parent = Directory(app.folder).parent.path;
      Process.runSync('chmod', ['555', parent]);
      expect(app.replaceable(), isFalse);
      Process.runSync('chmod', ['755', parent]);
      Process.runSync('chmod', ['555', app.folder]);
      expect(app.replaceable(), isFalse);
      Process.runSync('chmod', ['755', app.folder]);
    }, skip: Platform.environment['USER'] == 'root' ? 'root writes anywhere' : false);
  }, testOn: '!windows');
}
