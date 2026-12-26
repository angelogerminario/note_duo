// The error log on a real temporary folder: entries, repeats, the size cap, clearing, reopening.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';

void main() {
  late Directory dir;
  var now = DateTime.utc(2026, 11, 24, 10);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('error_log');
    addTearDown(() => dir.delete(recursive: true));
  });

  String path() => '${dir.path}/support/errors.log';

  Future<ErrorLog> log({int maxLength = ErrorLog.defaultMaxLength}) =>
      ErrorLog.open(path(), maxLength: maxLength, build: () => '1.0 (1)', clock: () => now);

  test('an entry has the time, the build, the error and its stack; a repeat is left out', () async {
    final errors = await log();
    expect(errors.text.value, isEmpty);
    await errors.record(StateError('bad'), StackTrace.fromString('#0 main (a.dart:1)\n#1 run (b.dart:2)'));
    await errors.record(StateError('bad'), StackTrace.current);
    now = now.add(const Duration(minutes: 1));
    await errors.record(const FormatException('odd'), null, context: 'while building Note');
    final text = errors.text.value;
    expect(ErrorLog.count(text), 2);
    expect(
      text,
      '=== 2026-11-24T10:00:00.000Z · 1.0 (1)\nBad state: bad\n#0 main (a.dart:1)\n#1 run (b.dart:2)\n'
      '=== 2026-11-24T10:01:00.000Z · 1.0 (1)\nwhile building Note: FormatException: odd\n',
    );
    expect(File(path()).readAsStringSync(), text, reason: 'saved');
    expect((await log()).text.value, text, reason: 'read again when the app opens');
  });

  test('the text changes after record returns, never during it', () async {
    final errors = ErrorLog.memory(build: () => '1.0 (1)', clock: () => now);
    final done = errors.record(StateError('bad'), null);
    expect(errors.text.value, isEmpty);
    await done;
    expect(ErrorLog.count(errors.text.value), 1);
  });

  test('past its length the oldest entries go, whole; clear empties it', () async {
    final errors = await log(maxLength: 400);
    for (var i = 0; i < 20; i++) {
      await errors.record(StateError('error $i ${'x' * 30}'), null);
    }
    final text = errors.text.value;
    expect(text.length, lessThanOrEqualTo(400));
    expect(text, startsWith(ErrorLog.marker));
    expect(text, contains('error 19'));
    expect(text, isNot(contains('error 0 ')));
    await errors.clear();
    expect(errors.text.value, isEmpty);
    expect(File(path()).existsSync(), isFalse);
    expect(ErrorLog.count(''), 0);
    await errors.record(StateError('error 19 ${'x' * 30}'), null);
    expect(ErrorLog.count(errors.text.value), 1, reason: 'after clearing, the same error is new');
  });
}
