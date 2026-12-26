import 'dart:io';

import 'package:test/test.dart';
import 'package:test_runner/test_runner.dart';

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('green'));
  tearDown(() => folder.deleteSync(recursive: true));

  test('green on the same stamp only; a failure forgets the stamp, keeps the time; kept on disk', () {
    final file = File('${folder.path}/sub/green.json');
    final list = GreenList(file)
      ..passed('a_test.dart', 'one', 1200)
      ..passed('b_test.dart', 'two', 300)
      ..failed('b_test.dart', 400);
    expect(list.isGreen('a_test.dart', 'one'), isTrue);
    expect(list.isGreen('a_test.dart', 'other'), isFalse);
    expect(list.isGreen('b_test.dart', 'two'), isFalse);
    list.save();
    final again = GreenList(file);
    expect(again.isGreen('a_test.dart', 'one'), isTrue);
    expect((again.timeOf('a_test.dart'), again.timeOf('b_test.dart'), again.timeOf('c')), (1200, 400, null));
  });

  test('a file it cannot read is an empty list', () {
    final file = File('${folder.path}/green.json')..writeAsStringSync('{"a": 3');
    expect(GreenList(file).timeOf('a'), isNull);
  });
}
