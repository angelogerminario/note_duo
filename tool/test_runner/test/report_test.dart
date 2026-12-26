import 'package:test/test.dart';
import 'package:test_runner/test_runner.dart';

void main() {
  test("an engine's lines, even cut in the middle, make the report", () {
    final report = Report();
    final log = EngineLog(report);
    const lines = [
      '{"file":"app/test/a_test.dart"}',
      '{"start":"one"}',
      '{"test":"one","ok":true,"ms":5}',
      '{"skip":"later"}',
      '{"start":"two"}',
      '{"test":"two","ok":false,"ms":7,"error":"Expected: 1"}',
      '{"done":"app/test/a_test.dart","ms":20,"mb":300}',
      '{"file":"app/test/b_test.dart"}',
      '{"start":"three"}',
    ];
    final text = '${lines.join('\n')}\n';
    log
      ..add(text.substring(0, 40))
      ..add(text.substring(40));
    expect((report.tests, report.skipped), (2, 1));
    expect(report.files, {'app/test/a_test.dart': 20});
    expect(report.failures.single, (file: 'app/test/a_test.dart', test: 'two', error: 'Expected: 1'));
    log.broke('The engine ended (1).');
    expect(report.red, {'app/test/a_test.dart', 'app/test/b_test.dart'});
    expect(report.failures.last.test, 'three', reason: 'the test it was in when it broke');
  });
}
