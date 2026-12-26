import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'report.dart';
import 'workspace.dart';

/// The Flutter tests: every test file compiled into one program, run by several engines at once,
/// each taking the next file nobody has.
class EngineRun {
  EngineRun(this.workspace, {required this.engines, this.name});

  final Workspace workspace;

  /// How many engines run at once.
  final int engines;

  /// Only tests with this in their name run.
  final String? name;

  /// An engine that says nothing for this long hangs: it is stopped and its test has failed.
  static const _patience = Duration(seconds: 90);

  String get _build => '${workspace.root}/build/test_runner';
  String get _app => '${workspace.root}/app';
  String get _program => '$_build/tests.dill';
  String get _assets => '$_app/build/unit_test_assets';

  /// Compiles [all] test files into one program: from nothing in about 14 s, after a change in 3,
  /// not at all when [code] (the stamp of what they use) is what the last program was made of.
  /// The compiler's words when the code has an error, else null.
  Future<String?> compile(List<String> all, String code) async {
    Directory(_build).createSync(recursive: true);
    final entry = File('$_build/all_tests.dart');
    final source = [
      '// Written by tool/test_runner.',
      "import '../../app/tool/test_worker.dart';",
      for (final (i, file) in all.indexed) "import '../../$file' as t$i;",
      'Future<void> main() => runTestFiles({',
      for (final (i, file) in all.indexed) "  '$file': t$i.main,",
      '});',
      '',
    ].join('\n');
    if (!entry.existsSync() || entry.readAsStringSync() != source) entry.writeAsStringSync(source);

    // The last program is a start only for the same Flutter and the same packages.
    final made = workspace.stamp(['.flutter-version', '.dart_tool/package_config.json']);
    final madeWith = File('$_build/tests.dill.made');
    final last = File(_program);
    final before = madeWith.existsSync() ? madeWith.readAsStringSync().split(' ') : const <String>[];
    final from = last.existsSync() && before.firstOrNull == made;
    if (from && before.length == 2 && before.last == code) return null;
    final cache = '${workspace.flutterRoot}/bin/cache';
    final next = '$_build/next.dill';
    final result = await Process.run('$cache/dart-sdk/bin/dartaotruntime', [
      '$cache/dart-sdk/bin/snapshots/frontend_server_aot.dart.snapshot',
      '--sdk-root',
      '$cache/artifacts/engine/common/flutter_patched_sdk/',
      '--target=flutter',
      '--incremental',
      if (from) ...['--initialize-from-dill', _program],
      '--output-dill',
      next,
      '--packages',
      '${workspace.root}/.dart_tool/package_config.json',
      '-Ddart.vm.profile=false',
      '-Ddart.vm.product=false',
      '--enable-asserts',
      '--track-creation-locations',
      '--verbosity=error',
      entry.path,
    ], workingDirectory: _app);
    if (result.exitCode != 0) {
      return [
        for (final line in LineSplitter.split('${result.stdout}\n${result.stderr}'))
          // Its answers to a tool ("result <id>", "+file:…") are not for people.
          if (!RegExp(r'^(result |[+-][a-z-]+:|[0-9a-f-]{36})').hasMatch(line)) line,
      ].join('\n').trim();
    }
    File(next).renameSync(_program);
    madeWith.writeAsStringSync('$made $code');
    return null;
  }

  /// The app's fonts, images and native libraries, which only the Flutter tool puts together: it
  /// does when one of them changed, by running the [smallest] test file.
  Future<String?> bundleAssets(String smallest) async {
    final stamp = workspace.stamp([
      ...Workspace.toolchain,
      'app/pubspec.yaml',
      for (final member in workspace.members.where((m) => m.isFlutter)) ...[
        '${member.folder}/pubspec.yaml',
        ...workspace.filesIn('${member.folder}/assets'),
      ],
    ]);
    final done = File('$_build/assets.made');
    if (Directory(_assets).existsSync() && done.existsSync() && done.readAsStringSync() == stamp) return null;
    final result = await Process.run('${workspace.flutterRoot}/bin/flutter', [
      'test',
      '--no-pub',
      smallest.substring('app/'.length),
    ], workingDirectory: _app);
    if (result.exitCode != 0) return '${result.stdout}\n${result.stderr}';
    done.writeAsStringSync(stamp);
    return null;
  }

  /// Runs [files], the first ones first.
  Future<Report> run(List<String> files) async {
    final report = Report();
    final scratch = Directory.systemTemp.createTempSync('test_runner');
    try {
      File(
        '${scratch.path}/files',
      ).writeAsStringSync([for (final file in files) loadsFonts(file) ? '$file\tlast' : file].join('\n'));
      Directory('${scratch.path}/claims').createSync();
      await Future.wait([
        for (var i = 0; i < engines && i < files.length; i++) _engine(scratch.path, i, files.length, report),
      ]);
      for (final file in files) {
        if (!report.files.containsKey(file) && !report.red.contains(file)) {
          report.fail(file, '(loading)', 'No engine ran it.');
        }
      }
    } finally {
      scratch.deleteSync(recursive: true);
    }
    return report;
  }

  /// One place for an engine: a new one starts when the last was full or broke, while files are left.
  Future<void> _engine(String scratch, int place, int count, Report report) async {
    for (var turn = 0; ; turn++) {
      if (turn > 0 && Directory('$scratch/claims').listSync().length >= count) return;
      final events = File('$scratch/events-$place-$turn')..createSync();
      report.engines++;
      final output = StringBuffer();
      final engine = await Process.start(
        '${workspace.flutterRoot}/bin/cache/artifacts/engine/${_engineFolder()}/flutter_tester',
        [
          '--disable-vm-service',
          '--enable-checked-mode',
          '--verify-entry-points',
          '--enable-software-rendering',
          '--skia-deterministic-rendering',
          '--non-interactive',
          '--use-test-fonts',
          '--disable-asset-fonts',
          '--packages=${workspace.root}/.dart_tool/package_config.json',
          '--flutter-assets-dir=$_assets',
          _program,
        ],
        workingDirectory: _app,
        environment: {
          'FLUTTER_TEST': 'true',
          'APP_NAME': 'note_duo',
          'UNIT_TEST_ASSETS': _assets,
          'TEST_ROOT': workspace.root,
          'TEST_CLAIMS': '$scratch/claims',
          'TEST_FILES': '$scratch/files',
          'TEST_EVENTS': events.path,
          'TEST_NAME': ?name,
        },
      );
      final reads = [
        for (final stream in [engine.stdout, engine.stderr])
          stream.transform(const Utf8Decoder(allowMalformed: true)).forEach(output.write),
      ];
      final log = EngineLog(report);
      var read = 0;
      final quiet = Stopwatch()..start();
      var hung = false;
      void follow() {
        final bytes = events.readAsBytesSync();
        // Up to the last whole line: a line cut short may end in half a letter.
        final end = bytes.lastIndexOf(10) + 1;
        if (end > read) {
          log.add(utf8.decode(bytes.sublist(read, end)));
          read = end;
          quiet.reset();
        } else if (quiet.elapsed > _patience && !hung) {
          hung = true;
          engine.kill(ProcessSignal.sigkill);
        }
      }

      final timer = Timer.periodic(const Duration(milliseconds: 250), (_) => follow());
      final code = await engine.exitCode;
      await Future.wait(reads);
      timer.cancel();
      follow();
      if (code == 0) return;
      if (code != _full) {
        final last = '$output'.trim().split('\n');
        final words = last.skip(last.length > 30 ? last.length - 30 : 0).join('\n');
        log.broke(
          hung ? 'It hung: no word for ${_patience.inSeconds} s.' : 'The engine ended ($code).\n$words',
        );
        if (turn > 0 && read == 0) return;
      }
    }
  }

  /// Whether [file] loads real fonts (`FontLoader`, the calendar's `loadFonts`): an engine can't
  /// unload them, and the files after it would measure text in them.
  bool loadsFonts(String file) =>
      RegExp(r'\b(loadFonts|FontLoader)\b').hasMatch(File('${workspace.root}/$file').readAsStringSync());

  /// An engine that had used enough memory and asks for a fresh one (`app/tool/test_worker.dart`).
  static const _full = 75;

  static String _engineFolder() => Platform.isMacOS
      ? 'darwin-x64'
      : Platform.isWindows
      ? 'windows-x64'
      : 'linux-x64';
}
