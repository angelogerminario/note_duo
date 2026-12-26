// One of the test engines of `scripts/test.sh` (tool/test_runner, internal 1297). The program
// holds every Flutter test file; each engine takes the next file nobody has, runs its tests as
// `flutter test` would, and writes what happened as lines of JSON for the runner.
// ignore_for_file: implementation_imports, depend_on_referenced_packages
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stack_trace/stack_trace.dart';
import 'package:test_api/src/backend/declarer.dart';
import 'package:test_api/src/backend/group.dart';
import 'package:test_api/src/backend/group_entry.dart';
import 'package:test_api/src/backend/invoker.dart';
import 'package:test_api/src/backend/runtime.dart';
import 'package:test_api/src/backend/suite.dart';
import 'package:test_api/src/backend/suite_platform.dart';
import 'package:test_api/src/backend/test.dart';

/// Test file (relative to the workspace) → its `main`.
typedef TestMains = Map<String, Function>;

/// An engine this full stops after its file; the runner starts a fresh one in its place (also
/// after a file that loads real fonts).
const _fullAt = 1500 << 20;

/// The exit code of an engine that stopped because it was full.
const _full = 75;

Future<void> runTestFiles(TestMains mains) async {
  final env = Platform.environment;
  final worker = _Worker(
    root: env['TEST_ROOT']!,
    claims: env['TEST_CLAIMS']!,
    events: File(env['TEST_EVENTS']!).openSync(mode: FileMode.append),
    name: env['TEST_NAME'],
  );
  // A file marked "last" loads real fonts, which no engine can unload: its engine stops after it.
  final wanted = [for (final line in File(env['TEST_FILES']!).readAsLinesSync()) line.split('\t')];
  _WorkerBinding();
  for (var i = 0; i < wanted.length; i++) {
    if (!worker.claim(i)) continue;
    await worker.run(wanted[i].first, mains[wanted[i].first]!);
    if (wanted[i].length > 1 || ProcessInfo.currentRss > _fullAt) exit(_full);
  }
  exit(0);
}

/// The test binding, with HTTP answered by a mock only while a widget test runs: in `flutter test`
/// every file has its own process, and one without widget tests talks to its local servers.
class _WorkerBinding extends AutomatedTestWidgetsFlutterBinding {
  _WorkerBinding() {
    _mockHttp = HttpOverrides.current;
    HttpOverrides.global = null;
  }

  late final HttpOverrides? _mockHttp;

  @override
  Future<void> runTest(
    Future<void> Function() testBody,
    VoidCallback invariantTester, {
    String description = '',
  }) async {
    HttpOverrides.global = _mockHttp;
    try {
      await super.runTest(testBody, invariantTester, description: description);
    } finally {
      HttpOverrides.global = null;
    }
  }
}

class _Worker {
  _Worker({required this.root, required this.claims, required this.events, required this.name});

  final String root;
  final String claims;
  final RandomAccessFile events;

  /// Only tests with this in their name run.
  final String? name;

  bool claim(int index) {
    try {
      File('$claims/$index').createSync(exclusive: true);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  void _tell(Map<String, Object?> event) => events.writeStringSync('${jsonEncode(event)}\n');

  Future<void> run(String file, Function main) async {
    final watch = Stopwatch()..start();
    _tell({'file': file});
    Directory.current = '$root/${file.substring(0, file.indexOf('/test/'))}';
    final declarer = Declarer();
    try {
      final declared = declarer.declare<Object?>(() => Function.apply(main, const []));
      if (declared is Future) await declared;
      final group = declarer.build();
      final suite = Suite(group, SuitePlatform(Runtime.vm), path: file);
      await Invoker.guard(() => _group(suite, group, []));
    } on Object catch (error, stack) {
      _tell({'test': '(loading)', 'ok': false, 'ms': 0, 'error': '$error\n${Trace.from(stack).terse}'});
    }
    debugDefaultTargetPlatformOverride = null;
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    _tell({'done': file, 'ms': watch.elapsedMilliseconds, 'mb': ProcessInfo.currentRss >> 20});
  }

  Future<void> _group(Suite suite, Group group, List<Group> parents) async {
    final groups = [...parents, group];
    if (group.metadata.skip) return _tell({'skip': group.name});
    final before = group.setUpAll;
    if (before == null ||
        name != null && !_wanted(group) ||
        await _test(suite, before, groups, counts: false)) {
      for (final entry in group.entries) {
        switch (entry) {
          case final Group inner:
            await _group(suite, inner, groups);
          case final Test test when !_wanted(test):
            break;
          case final Test test when test.metadata.skip:
            _tell({'skip': test.name});
          case final Test test:
            await _test(suite, test, groups);
          default:
            break;
        }
      }
    }
    if (group.tearDownAll case final after? when name == null || _wanted(group)) {
      await _test(suite, after, groups, counts: false);
    }
  }

  /// Whether [entry] is a test with [name] in it, or a group that has one.
  bool _wanted(GroupEntry entry) => switch (entry) {
    _ when name == null => true,
    final Group group => group.entries.any(_wanted),
    _ => entry.name.contains(name!),
  };

  /// Runs [test], again as often as its `retry` says; [counts] is false for setUpAll and tearDownAll.
  Future<bool> _test(Suite suite, Test test, List<Group> groups, {bool counts = true}) async {
    final watch = Stopwatch()..start();
    _tell({'start': test.name});
    final live = test.load(suite, groups: groups);
    final said = <String>[];
    final messages = live.onMessage.listen((message) => said.add(message.text));
    // As `flutter test` starts one: after a microtask, then a turn of the event loop.
    await Future<void>.microtask(live.run);
    await Future<void>.delayed(Duration.zero);
    await messages.cancel();
    final ok = live.state.result.isPassing;
    if (counts || !ok) {
      _tell({
        'test': test.name,
        'ok': ok,
        'ms': watch.elapsedMilliseconds,
        if (!ok)
          'error': [
            ...said,
            for (final error in live.errors) '${error.error}\n${Trace.from(error.stackTrace).terse}',
          ].join('\n'),
      });
    }
    return ok;
  }
}
