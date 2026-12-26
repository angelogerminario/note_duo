// The workspace's tests, fast: see scripts/test.sh for how to use it.
import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:test_runner/test_runner.dart';

Future<void> main(List<String> args) async {
  if (args.contains('--help')) return stdout.writeln(_usage);
  final options = _Options.parse(args);
  if (options == null) {
    stderr.writeln(_usage);
    exit(64);
  }
  exit(await _Run(options).go() ? 0 : 1);
}

const _usage = '''
scripts/test.sh [options] [word…]
  (nothing)        what changed since it last passed: analyzer, layers, packages, app
  word…            only test files with a word in their path, and packages of that name; they run
                   whether they changed or not
  --all            everything, changed or not
  --only-packages  everything but the app's own tests (duo_ui's are in)
  --only-app       the app's own tests and nothing else
  --name TEXT      only tests with TEXT in their name
  --engines N      how many test engines run at once
  --slow           the slowest tests too
  --dry            what would run, without running it''';

class _Options {
  _Options(this.flags, this.values, this.words);

  static _Options? parse(List<String> args) {
    const flags = {'--all', '--only-packages', '--only-app', '--slow', '--dry'};
    const values = {'--name', '--engines'};
    final options = _Options({}, {}, []);
    for (var i = 0; i < args.length; i++) {
      if (flags.contains(args[i])) {
        options.flags.add(args[i]);
      } else if (values.contains(args[i]) && i + 1 < args.length) {
        options.values[args[i]] = args[++i];
      } else if (args[i].startsWith('-')) {
        return null;
      } else {
        options.words.add(args[i]);
      }
    }
    return options;
  }

  final Set<String> flags;
  final Map<String, String> values;
  final List<String> words;

  String? get name => values['--name'];

  /// Run what was asked for, green or not.
  bool get always => flags.contains('--all') || words.isNotEmpty || name != null;

  /// Eight engines keep a ten-core Mac busy and its memory free; a small CI runner gets three.
  int get engines =>
      int.tryParse(values['--engines'] ?? '') ?? max(1, min(8, Platform.numberOfProcessors - 1));
}

class _Run {
  _Run(this.options) : workspace = Workspace(Directory.current.path);

  final _Options options;
  final Workspace workspace;
  final Stopwatch watch = Stopwatch()..start();
  late final green = GreenList(File('${workspace.root}/build/test_runner/green.json'));
  bool failed = false;

  String get _elapsed => '${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s';

  Future<bool> go() async {
    final work = [if (!options.flags.contains('--only-app')) _checks(), _app()];
    await Future.wait(work);
    if (!options.flags.contains('--dry')) green.save();
    stdout.writeln(failed ? 'FAILED in $_elapsed' : 'all green in $_elapsed');
    return !failed;
  }

  /// The analyzer, the layer check and the pure packages, three at a time.
  Future<void> _checks() async {
    final code = [
      ...Workspace.toolchain,
      'analysis_options.yaml',
      'app/analysis_options.yaml',
      for (final member in workspace.members)
        ...workspace.filesIn(
          member.folder,
          where: (path) => path.endsWith('.dart') || path.endsWith('pubspec.yaml'),
        ),
    ];
    final checks = [
      if (options.words.isEmpty && options.name == null) ...[
        Check('analyzer', '.', ['dart', 'analyze', '--fatal-infos'], code.toSet()),
        Check('layers', '.', ['dart', 'run', 'tool/layer_check/bin/layer_check.dart', '.'], code.toSet()),
      ],
      for (final member in workspace.members)
        if (!member.isFlutter && workspace.testsOf(member).isNotEmpty)
          if (options.words.isEmpty || options.words.contains(member.name))
            Check.package(workspace, member, named: options.name),
    ];
    final stamps = {for (final check in checks) check: workspace.stamp(check.inputs)};
    final due = [
      for (final check in checks)
        if (options.always || !green.isGreen(check.name, stamps[check]!)) check,
    ]..sort((a, b) => (green.timeOf(b.name) ?? 1 << 30).compareTo(green.timeOf(a.name) ?? 1 << 30));
    final unchanged = checks.length - due.length;
    if (unchanged > 0) stdout.writeln('– $unchanged checks and packages unchanged');
    if (options.flags.contains('--dry')) {
      return stdout.writeln([for (final check in due) '  ${check.name}'].join('\n'));
    }
    final queue = [...due];
    Future<void> lane() async {
      while (queue.isNotEmpty) {
        final check = queue.removeAt(0);
        final result = await check.run(workspace);
        if (result.failure case final failure?) {
          // With --name, a package without such a test is not a failure.
          if (options.name != null && failure.contains('No tests match')) continue;
          failed = true;
          green.failed(check.name, result.ms);
          stdout.writeln('$failure\n✗ ${check.name}');
        } else {
          if (options.name == null) green.passed(check.name, stamps[check]!, result.ms);
          stdout.writeln('✓ ${check.name} (${(result.ms / 1000).toStringAsFixed(1)} s): ${result.last}');
        }
      }
    }

    await Future.wait([lane(), lane(), lane()]);
  }

  /// The Flutter tests: the app's and the Flutter packages'.
  Future<void> _app() async {
    final graph = workspace.graph;
    final flutter = workspace.members.where((member) => member.isFlutter);
    final all = [for (final member in flutter) ...workspace.testsOf(member)];
    final shared = {
      ...Workspace.toolchain,
      'app/tool/test_worker.dart',
      for (final member in flutter) ...[
        '${member.folder}/pubspec.yaml',
        ...workspace.filesIn('${member.folder}/assets'),
        ...workspace.filesIn('${member.folder}/test', where: (path) => !path.endsWith('.dart')),
      ],
    };
    final onlyApp = options.flags.contains('--only-app'), noApp = options.flags.contains('--only-packages');
    final wanted = [
      for (final file in all)
        if (file.startsWith('app/') ? !noApp : !onlyApp)
          if (options.words.isEmpty || options.words.any((word) => _matches(file, word))) file,
    ];
    final stamps = <String, String>{};
    for (final file in wanted) {
      final reach = reachOfTest(graph, file, everyday: everydayFeatures, alsoOpens: alsoOpens);
      // A test that reads the source folder depends on all of it.
      if (File('${workspace.root}/$file').readAsStringSync().contains("Directory('lib")) {
        reach.addAll(workspace.filesIn(file.replaceFirst(RegExp('/test/.*'), '/lib')));
      }
      stamps[file] = workspace.stamp({...shared, ...reach});
    }
    final due = [
      for (final file in wanted)
        if (options.always || !green.isGreen(file, stamps[file]!)) file,
    ]..sort((a, b) => (green.timeOf(b) ?? 1 << 30).compareTo(green.timeOf(a) ?? 1 << 30));
    final unchanged = wanted.length - due.length;
    if (unchanged > 0) stdout.writeln('– $unchanged Flutter test files unchanged');
    if (options.flags.contains('--dry')) {
      return stdout.writeln([for (final file in due) '  $file'].join('\n'));
    }
    if (due.isEmpty) return;

    // An engine takes seconds to warm up: one for each 4 s of tests (by their last times) is enough.
    final work = due.fold(0, (sum, file) => sum + (green.timeOf(file) ?? 4000));
    final engines = (work / 4000).ceil().clamp(1, options.engines);
    final run = EngineRun(workspace, engines: engines, name: options.name);
    final smallest = [
      for (final file in all)
        if (file.startsWith('app/')) file,
    ]..sort((a, b) => graph.reach(a).length.compareTo(graph.reach(b).length));
    final code = workspace.stamp({...shared, for (final file in all) ...graph.reach(file)});
    final trouble = await run.compile(all, code) ?? await run.bundleAssets(smallest.first);
    if (trouble != null) {
      failed = true;
      return stdout.writeln('$trouble\n✗ app: the tests do not build');
    }
    final built = _elapsed;
    final report = await run.run(due);
    for (final file in due) {
      final ms = report.files[file] ?? 0;
      if (report.red.contains(file)) {
        green.failed(file, ms);
      } else if (options.name == null) {
        green.passed(file, stamps[file]!, ms);
      }
    }
    for (final failure in report.failures) {
      stdout.writeln('\n✗ ${failure.file}\n  ${failure.test}\n${failure.error.trimRight()}');
    }
    if (report.red.isNotEmpty) {
      stdout.writeln('\nAgain: scripts/test.sh ${report.red.join(' ')}');
    }
    if (options.flags.contains('--slow')) {
      for (final (:file, :test, :ms) in (report.times..sort((a, b) => b.ms - a.ms)).take(40)) {
        stdout.writeln('${'$ms'.padLeft(6)} ms  $file: $test');
      }
    }
    failed |= report.failures.isNotEmpty;
    stdout.writeln(
      '${report.failures.isEmpty ? '✓' : '✗'} Flutter: ${report.tests} tests in ${due.length} files'
      '${report.skipped == 0 ? '' : ', ${report.skipped} skipped'}'
      '${report.failures.isEmpty ? '' : ', ${report.failures.length} FAILED'} (built at $built, done at $_elapsed; '
      '${report.engines} engines)',
    );
  }

  static bool _matches(String file, String word) =>
      file.contains(word) || RegExp('^(packages/)?$word/').hasMatch(file);
}
