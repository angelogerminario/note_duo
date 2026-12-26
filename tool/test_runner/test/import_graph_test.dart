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
    root = Directory.systemTemp.createTempSync('import_graph');
    graph = ImportGraph(root.path, {'vault': 'packages/vault', 'note_duo': 'app'});
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('imports, exports, parts and every branch of a conditional import; not part of', () {
    expect(
      directiveUris('''
import 'dart:io';
import "a.dart" show A;
export 'b.dart';
part 'c.g.dart';
part of 'whole.dart';
import 'stub.dart'
    if (dart.library.io) 'io.dart'
    if (dart.library.js_interop) 'web.dart';
'''),
      ['dart:io', 'a.dart', 'b.dart', 'c.g.dart', 'stub.dart', 'io.dart', 'web.dart'],
    );
  });

  test('a package of the workspace is its folder; the SDK and pub.dev packages are left out', () {
    expect(
      graph.resolve('app/test/a_test.dart', 'package:vault/vault.dart'),
      'packages/vault/lib/vault.dart',
    );
    expect(graph.resolve('app/test/a_test.dart', 'package:note_duo/x/y.dart'), 'app/lib/x/y.dart');
    expect(graph.resolve('app/test/a_test.dart', 'package:forui/forui.dart'), isNull);
    expect(graph.resolve('app/test/a_test.dart', 'dart:io'), isNull);
    expect(graph.resolve('app/test/sub/a_test.dart', '../support.dart'), 'app/test/support.dart');
  });

  test('what a test reaches, through packages and cycles; a step can be refused', () {
    write('app/test/a_test.dart', "import 'support.dart';\nimport 'package:note_duo/one.dart';");
    write('app/test/support.dart', "import 'package:vault/vault.dart';");
    write('app/lib/one.dart', "import 'two.dart';");
    write('app/lib/two.dart', "import 'one.dart';\nimport 'gone.dart';");
    write('packages/vault/lib/vault.dart', "export 'src/files.dart';");
    write('packages/vault/lib/src/files.dart', '');
    expect(graph.reach('app/test/a_test.dart'), {
      'app/test/a_test.dart',
      'app/test/support.dart',
      'app/lib/one.dart',
      'app/lib/two.dart',
      'app/lib/gone.dart',
      'packages/vault/lib/vault.dart',
      'packages/vault/lib/src/files.dart',
    });
    expect(graph.reach('app/test/a_test.dart', follow: (_, to) => !to.startsWith('packages/')), {
      'app/test/a_test.dart',
      'app/test/support.dart',
      'app/lib/one.dart',
      'app/lib/two.dart',
      'app/lib/gone.dart',
    });
  });
}
