import 'dart:convert';

/// A test that failed: the file it is in, its name and what it said.
typedef Failure = ({String file, String test, String error});

/// What the engines told, put together.
class Report {
  final failures = <Failure>[];

  /// File → how long it took, for the ones that ended.
  final files = <String, int>{};
  final times = <({String file, String test, int ms})>[];
  int tests = 0;
  int skipped = 0;

  /// Engines started: more than ran at once when some filled up or loaded fonts.
  int engines = 0;

  /// Files with a failure in them.
  final red = <String>{};

  void fail(String file, String test, String error) {
    failures.add((file: file, test: test, error: error));
    red.add(file);
  }
}

/// What one engine is doing, read from the lines of JSON it writes (`app/tool/test_worker.dart`).
class EngineLog {
  EngineLog(this.report);

  final Report report;

  /// The file and the test it is in now.
  String? file;
  String? test;
  var _rest = '';

  /// More of the engine's text, which may end in the middle of a line.
  void add(String text) {
    final lines = (_rest + text).split('\n');
    _rest = lines.removeLast();
    for (final line in lines) {
      _event(jsonDecode(line) as Map<String, Object?>);
    }
  }

  void _event(Map<String, Object?> event) {
    if (event['file'] case final String started) file = started;
    if (event['start'] case final String started) test = started;
    if (event['skip'] != null) report.skipped++;
    if (event['test'] case final String name) {
      report.tests++;
      test = null;
      report.times.add((file: file!, test: name, ms: event['ms']! as int));
      if (event['ok'] != true) report.fail(file!, name, event['error']! as String);
    }
    if (event['done'] case final String done) {
      report.files[done] = event['ms']! as int;
      file = null;
      test = null;
    }
  }

  /// The engine stopped in the middle of a file: that is a failure too.
  void broke(String why) {
    if (file case final broken?) report.fail(broken, test ?? '(loading)', why);
    file = null;
  }
}
