// The whole way: found, downloaded, checked, put in the app's place, against a server on this computer.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:self_update/self_update.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late Directory temp;
  late TestKey key;
  late Server server;
  late InstalledApp app;
  late File archive;
  late File helper;

  setUpAll(() {
    final folder = Directory.systemTemp.createTempSync('self_update_helper_');
    helper = compiled('bin/note_duo_update.dart', folder);
  });
  tearDownAll(() => helper.parent.deleteSync(recursive: true));

  setUp(() async {
    temp = tempFolder();
    key = await TestKey.make();
    server = await Server.start();
    app = makeApp('${temp.path}/here/note-duo', helper: helper);
    archive = tarOf(
      makeApp('${temp.path}/new/note-duo', build: newBuild, version: '0.2.0', helper: helper),
      '${temp.path}/new.tar.gz',
    );
    server.put('/app', archive.readAsBytesSync());
  });

  Future<void> publish(UpdateRelease release) async => server.put('/feed', await key.feed(release.toJson()));

  (SelfUpdater, List<UpdaterReport>) updater({
    InstalledApp? of,
    Duration soon = const Duration(hours: 1),
    Duration tick = const Duration(hours: 1),
    bool automatic = false,
  }) {
    final updater = SelfUpdater(
      app: of ?? app,
      feed: server.url('/feed'),
      publicKey: key.public,
      memory: File('${temp.path}/memory.json'),
      local: true,
      soon: soon,
      tick: tick,
    );
    final reports = <UpdaterReport>[];
    updater.reports.listen(reports.add);
    updater.start(automatic: automatic);
    addTearDown(() {
      // It waits for the end of this whole run, and Windows keeps its folder as long.
      if (updater.helperPid case final pid?) Process.killPid(pid);
      updater.close();
    });
    return (updater, reports);
  }

  String? installed() => PackageInfo.of(app.folder)?.build;

  /// Nothing of the update is left beside the app, which is as it was.
  void untouched() {
    expect(installed(), oldBuild);
    expect(app.strangers(), isEmpty);
    expect(namesIn(Directory('${temp.path}/here')), {'note-duo'});
  }

  List<UpdaterStage> stages(List<UpdaterReport> reports) => [
    for (final (i, report) in reports.indexed)
      if (i == 0 || reports[i - 1].stage != report.stage) report.stage,
  ];

  test('found, then downloaded with its progress, checked and ready; the app is still itself', () async {
    await publish(releaseOf(archive, server.url('/app')));
    final (updates, reports) = updater();
    await updates.check();
    await pumpEventQueue();
    expect(stages(reports), [UpdaterStage.checking, UpdaterStage.found]);
    expect(reports.last.release!.version, '0.2.0');
    expect(reports.last.byHand, isFalse);
    expect(reports.last.checked, isNotNull);
    reports.clear();
    await updates.install();
    await pumpEventQueue();
    expect(stages(reports), [UpdaterStage.loading, UpdaterStage.preparing, UpdaterStage.ready]);
    expect(reports.where((r) => r.stage == UpdaterStage.loading).last.received, archive.lengthSync());
    expect(installed(), oldBuild);
    expect(Staging.beside(app).download.existsSync(), isFalse, reason: 'unpacked, no longer needed');
    // Ready stays ready.
    reports.clear();
    await updates.check();
    await pumpEventQueue();
    expect(reports, isEmpty);
  });

  test('the helper was ended by somebody: said, thrown away, and downloaded again', () async {
    await publish(releaseOf(archive, server.url('/app')));
    final (updates, reports) = updater();
    await updates.install();
    await pumpEventQueue();
    // By its own path: no other program is it.
    Process.runSync('pkill', ['-f', '${Staging.beside(app).path}/note_duo_update']);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    // The first word may still fit in the pipe.
    if (await updates.restart()) await updates.restart();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.failed);
    untouched();
    await updates.install();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.ready);
  }, testOn: '!windows');

  test('the same or an older version is no update, whoever signed it', () async {
    for (final build in [oldBuild, '202501010000']) {
      await publish(releaseOf(archive, server.url('/app'), build: build));
      final (updates, reports) = updater();
      await updates.check();
      await pumpEventQueue();
      expect(reports.last.stage, UpdaterStage.current);
      await updates.install();
      await pumpEventQueue();
      expect(reports.last.stage, UpdaterStage.current);
      expect(server.asked, isNot(contains('/app')));
    }
    untouched();
  });

  group('refused, and nothing is left of it:', () {
    Future<void> refused(String words, {bool offline = false}) async {
      final (updates, reports) = updater();
      await updates.install();
      await pumpEventQueue();
      expect(reports.last.stage, UpdaterStage.failed);
      expect(reports.last.error, contains(words));
      expect(reports.last.offline, offline);
      untouched();
    }

    test('a feed another key signed: the archive isn’t even asked for', () async {
      final theirs = await TestKey.make();
      server.put('/feed', await theirs.feed(releaseOf(archive, server.url('/app')).toJson()));
      await refused('signature');
      expect(server.asked, ['/feed']);
    });

    test('another archive of the same size', () async {
      final bytes = archive.readAsBytesSync();
      server.put('/app', [...bytes]..[bytes.length ~/ 2] ^= 1);
      await publish(releaseOf(archive, server.url('/app')));
      await refused('not the one that was signed');
    });

    test('more bytes than signed, fewer, and a server that never stops', () async {
      await publish(releaseOf(archive, server.url('/app')));
      final bytes = archive.readAsBytesSync();
      server.put('/app', [...bytes, 0]);
      await refused('wrong size');
      server.put('/app', bytes.sublist(1));
      await refused('wrong size');
      var stopped = false, sent = 0;
      addTearDown(() => stopped = true);
      server.pages['/app'] = (response) async {
        // Until the other side hangs up; a turn of the event loop each time, as the client is in this isolate.
        while (!stopped) {
          response.add(bytes);
          await response.flush();
          await Future<void>.delayed(const Duration(milliseconds: 1));
          sent += bytes.length;
        }
      };
      await refused('wrong size');
      stopped = true;
      expect(sent, lessThan(bytes.length * 200), reason: 'hung up on, not listened to for long');
      server.pages['/app'] = (response) => response.add(bytes.sublist(1)); // too little
      await refused('wrong size');
    });

    test('an archive that leads out of its folder, though signed', () async {
      final out = hostileTar('${temp.path}/x.tar.gz', [entry('note-duo/a'), entry('note-duo/../../../out')]);
      server.put('/app', out.readAsBytesSync());
      await publish(releaseOf(out, server.url('/app')));
      await refused('a way out of its folder');
      expect(File('${temp.path}/out').existsSync(), isFalse);
    });

    test('an archive of an older version behind a feed that says newer', () async {
      final old = tarOf(
        makeApp('${temp.path}/old/note-duo', build: '202501010000'),
        '${temp.path}/old.tar.gz',
      );
      server.put('/app', old.readAsBytesSync());
      await publish(releaseOf(old, server.url('/app')));
      await refused('another version than its feed says');
    });

    test('a redirect to an address that isn’t secure', () async {
      server.pages['/app'] = (response) => response.redirect(Uri.parse('http://example.com/app'));
      await publish(releaseOf(archive, server.url('/app')));
      await refused('isn’t secure');
    });

    test('redirects in a circle, a page that isn’t there, a server in trouble', () async {
      await publish(releaseOf(archive, server.url('/app')));
      server.pages['/app'] = (response) => response.redirect(server.url('/app'));
      await refused('too many times');
      server.pages.remove('/app');
      await refused('404');
      server.pages['/app'] = (response) => response.statusCode = 503;
      await refused('503', offline: true);
    });
  });

  test('a redirect within what is allowed is followed', () async {
    server.put('/elsewhere', archive.readAsBytesSync());
    server.pages['/app'] = (response) => response.redirect(server.url('/elsewhere'));
    await publish(releaseOf(archive, server.url('/app')));
    final (updates, reports) = updater();
    await updates.install();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.ready);
  });

  test('cancelled halfway: found again, nothing left; then downloaded after all', () async {
    final bytes = archive.readAsBytesSync();
    final half = Completer<void>();
    server.pages['/app'] = (response) async {
      response.contentLength = bytes.length;
      response.add(bytes.sublist(0, bytes.length ~/ 2));
      await response.flush();
      await half.future;
    };
    await publish(releaseOf(archive, server.url('/app')));
    final (updates, reports) = updater();
    final loading = updates.reports.firstWhere((r) => r.received > 0);
    final done = updates.install();
    await loading;
    updates.cancel();
    await done;
    await pumpEventQueue();
    half.complete();
    expect(reports.last.stage, UpdaterStage.found);
    untouched();
    server.put('/app', bytes);
    await updates.install();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.ready);
  });

  test('a package’s app gets its version in the user’s own folder; the system’s stays as it was', () async {
    await publish(releaseOf(archive, server.url('/app')));
    final info = makeApp('${temp.path}/lib/note-duo', packaged: true, helper: helper).info;
    final package = InstalledApp('${temp.path}/lib/note-duo', info, place: '${temp.path}/own/note-duo');
    final (updates, reports) = updater(of: package);
    await updates.install();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.ready);
    expect(namesIn(Directory('${temp.path}/own')), {'.note-duo.update'});
    final plan = ReplacePlan.read(Staging.beside(package))!;
    expect((plan.folder, plan.first), (package.place, true));
    expect(plan.starter, '${temp.path}/lib/note-duo/note_duo');
    expect(namesIn(Directory('${temp.path}/lib')), {'note-duo'});
  }, testOn: '!windows');

  test('where it can’t replace itself the version is only told of', () async {
    await publish(releaseOf(archive, server.url('/app')));
    final info = makeApp('${temp.path}/lib/note-duo', packaged: true, helper: helper).info;
    // Its own folder has this version already, and yet the package's runs: that one can't start here.
    makeApp('${temp.path}/own/note-duo', build: newBuild, version: '0.2.0');
    final (updates, reports) = updater(
      of: InstalledApp('${temp.path}/lib/note-duo', info, place: '${temp.path}/own/note-duo'),
    );
    await updates.check();
    await pumpEventQueue();
    expect(reports.last.stage, UpdaterStage.found);
    expect(reports.last.byHand, isTrue);
    await updates.install();
    await pumpEventQueue();
    expect(reports.last.byHand, isTrue);
    expect(server.asked, isNot(contains('/app')));
  });

  group('by itself', () {
    const soon = Duration(milliseconds: 20);
    File memory() => File('${temp.path}/memory.json');
    void lookedAt(DateTime time) =>
        memory().writeAsStringSync(jsonEncode({'checked': time.millisecondsSinceEpoch}));
    Future<void> aMoment() => Future<void>.delayed(const Duration(milliseconds: 300));

    test('a day after the last look, and no sooner', () async {
      await publish(releaseOf(archive, server.url('/app')));
      final now = DateTime.now();
      lookedAt(now.subtract(const Duration(hours: 23)));
      updater(soon: soon, automatic: true);
      await aMoment();
      expect(server.asked, isEmpty);
      lookedAt(now.subtract(const Duration(hours: 25)));
      final (_, reports) = updater(soon: soon, automatic: true, tick: soon);
      await aMoment();
      expect(server.asked, ['/feed'], reason: 'once, however often it asks itself');
      expect(stages(reports), [UpdaterStage.found], reason: 'no word of the look itself');
    });

    test('not when switched off', () async {
      await publish(releaseOf(archive, server.url('/app')));
      updater(soon: soon);
      await aMoment();
      expect(server.asked, isEmpty);
    });

    test('a look that fails says nothing, and isn’t made again that day', () async {
      server.put('/feed', utf8.encode('nonsense'));
      final (_, reports) = updater(soon: soon, tick: soon, automatic: true);
      await aMoment();
      expect(reports, isEmpty);
      expect(server.asked, ['/feed']);
    });

    test('what the last swap left is cleared; why it failed is told once', () async {
      final staging = Staging.beside(app)..renew();
      staging.failed.writeAsStringSync('The disk was full');
      final (_, reports) = updater(soon: soon);
      await aMoment();
      expect(reports.single.error, 'The disk was full');
      untouched();
    });
  });

  group('with real programs', () {
    late File program;
    late Map<String, String> env;
    late File log;

    setUp(() async {
      program = compiled('test/fake_app.dart', temp);
      app = makeApp('${temp.path}/here/note-duo', program: program, helper: helper);
      archive = tarOf(
        makeApp(
          '${temp.path}/new/note-duo',
          build: newBuild,
          version: '0.2.0',
          program: program,
          helper: helper,
        ),
        '${temp.path}/new.tar.gz',
      );
      server.put('/app', archive.readAsBytesSync());
      await publish(releaseOf(archive, server.url('/app')));
      log = File('${temp.path}/log');
      env = {'LOG': log.path, 'FEED': '${server.url('/feed')}', 'KEY': key.public, 'OLD': oldBuild};
    });

    Future<void> until(bool Function() done) async {
      final end = DateTime.now().add(const Duration(seconds: 30));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Not in time. The log:\n${log.readAsStringSync()}');
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    test('the app updates itself, closes, and opens as the new version', () async {
      await Process.start(
        '${app.folder}/${app.info.program}',
        const [],
        environment: env,
        mode: ProcessStartMode.detached,
      );
      await until(() => log.existsSync() && log.readAsStringSync().contains('tidied'));
      expect(log.readAsLinesSync(), [oldBuild, 'closed', newBuild, 'tidied']);
      expect(installed(), newBuild);
      expect(namesIn(Directory('${temp.path}/here')), {'note-duo'});
    });

    test('a package’s app, opened by its start script, updates itself into the user’s folder', () async {
      final lib = '${temp.path}/lib/note-duo';
      makeApp(lib, packaged: true, program: program, helper: helper);
      final script = File('${temp.path}/note-duo')
        ..writeAsStringSync(
          File(
            '../../app/linux/runner/start.sh',
          ).readAsStringSync().replaceFirst('package=/usr/lib/note-duo', "package='$lib'"),
        );
      Process.runSync('chmod', ['755', script.path]);
      await Process.start(
        script.path,
        const [],
        environment: {...env, 'XDG_DATA_HOME': '${temp.path}/data'},
        mode: ProcessStartMode.detached,
      );
      await until(() => log.existsSync() && log.readAsStringSync().contains('tidied'));
      expect(log.readAsLinesSync(), [oldBuild, 'closed', newBuild, 'tidied']);
      final own = Directory('${temp.path}/data/note-duo-app');
      expect(PackageInfo.of('${own.path}/note-duo')!.build, newBuild);
      expect(namesIn(own), {'note-duo'});
      expect(PackageInfo.of(lib)!.build, oldBuild);
    }, testOn: '!windows');

    test('only quit: the new version is in its place and doesn’t open', () async {
      await Process.start(
        '${app.folder}/${app.info.program}',
        const [],
        environment: {...env, 'QUIT': '1'},
        mode: ProcessStartMode.detached,
      );
      await until(() => installed() == newBuild);
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(log.readAsLinesSync(), [oldBuild, 'closed']);
    });
  });
}
