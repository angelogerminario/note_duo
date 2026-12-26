import 'dart:io';

import 'package:test/test.dart';
import 'package:test_runner/test_runner.dart';

void main() {
  late Directory root;
  late ImportGraph graph;

  void write(String path, String text) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    root = Directory.systemTemp.createTempSync('reach');
    graph = ImportGraph(root.path, {'note_duo': 'app'});
    // The app: its root imports every feature, as the shell does.
    write(
      'app/lib/app.dart',
      "import 'features/calendar/cal.dart';\nimport 'features/home/home.dart';\n"
          "import 'features/pdf/pdf.dart';\nimport 'design/ui.dart';",
    );
    write('app/lib/features/calendar/cal.dart', "import '../../design/ui.dart';");
    write('app/lib/features/home/home.dart', '');
    write('app/lib/features/pdf/pdf.dart', '');
    write('app/lib/design/ui.dart', '');
    write('app/test/support.dart', "import 'package:note_duo/app.dart';");
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('the feature a file is in', () {
    expect(featureOf('app/lib/features/calendar/views/week.dart'), 'calendar');
    expect(featureOf('app/lib/shell/tabs.dart'), isNull);
    expect(featureOf('app/lib/features/readme.md'), isNull);
  });

  test('a test of one feature follows its own feature and the everyday ones, not the others', () {
    write('app/test/features/calendar/week_test.dart', "import '../../support.dart';");
    final reach = reachOfTest(graph, 'app/test/features/calendar/week_test.dart', everyday: {'home'});
    expect(
      reach,
      containsAll(['app/lib/app.dart', 'app/lib/features/calendar/cal.dart', 'app/lib/design/ui.dart']),
    );
    expect(reach, contains('app/lib/features/home/home.dart'));
    expect(reach, isNot(contains('app/lib/features/pdf/pdf.dart')));
  });

  test('a feature the test (or a helper of its own) imports is followed', () {
    write('app/test/canvas/board_test.dart', "import '../support.dart';\nimport 'helper.dart';");
    write('app/test/canvas/helper.dart', "import 'package:note_duo/features/pdf/pdf.dart';");
    final reach = reachOfTest(graph, 'app/test/canvas/board_test.dart');
    expect(reach, contains('app/lib/features/pdf/pdf.dart'));
    expect(reach, isNot(contains('app/lib/features/calendar/cal.dart')));
  });

  test('a folder\'s tests follow the features it opens', () {
    write('app/test/canvas/board_test.dart', "import '../support.dart';");
    final reach = reachOfTest(
      graph,
      'app/test/canvas/board_test.dart',
      alsoOpens: {
        'app/test/canvas/': {'pdf'},
      },
    );
    expect(reach, contains('app/lib/features/pdf/pdf.dart'));
    expect(reach, isNot(contains('app/lib/features/calendar/cal.dart')));
  });

  test("the shell's tests open every screen: they follow everything", () {
    write('app/test/shell/tabs_test.dart', "import '../support.dart';");
    expect(
      reachOfTest(graph, 'app/test/shell/tabs_test.dart'),
      containsAll(['app/lib/features/calendar/cal.dart', 'app/lib/features/pdf/pdf.dart']),
    );
  });
}
