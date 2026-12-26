// The runs a code block is coloured by: ranges of the code as it is written, so the editor's
// offsets stay true whatever the grammar does.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/renderers/code_highlighter.dart';

void main() {
  final highlighter = CodeHighlighter();

  /// The text of each run, with its scope.
  List<(String, String)> read(String code, String language) => [
    for (final r in highlighter.runs(code, language)!) (code.substring(r.from, r.to), r.scope),
  ];

  test('code too long to color while the page is drawn has no colors', () {
    final clock = Stopwatch()..start();
    expect(highlighter.runs('let a = "${'x(' * 200000}";', 'javascript'), isEmpty);
    expect(highlighter.runs('let a = 1;\n' * 20000, 'javascript'), isEmpty);
    expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
    expect(highlighter.runs('let a = 1;\n' * 2000, 'javascript'), isNotEmpty);
  });

  test('a keyword, a string and a comment have their scopes, over their own text', () {
    const code = "final name = 'Ana'; // her name\nreturn 42;";
    final runs = read(code, 'dart');
    expect(runs, contains(('final', 'keyword')));
    expect(runs, contains(('return', 'keyword')));
    expect(runs, contains(('42', 'number')));
    expect(runs.where((r) => r.$2 == 'string').map((r) => r.$1).join(), "'Ana'");
    expect(runs.where((r) => r.$2 == 'comment').map((r) => r.$1).join(), '// her name');
  });

  test('runs are in order, apart and inside the code, in UTF-16 offsets', () {
    const samples = {
      'dart': "/// Doc 😀\nclass A<T> { String get s => 'é\${f(1)}😀'; }\n",
      'python': 'def f(x):\n    """😀 doc"""\n    return f"{x!r}"  # é\n',
      'json': '{"k": [1, true, null], "é": "😀"}',
      'html': '<p class="a">x &amp; y</p><script>let a = 1;</script>',
      'bash': r'for f in *.md; do echo "$f"; done',
      'yaml': 'a: 1\nb: [x, "y"]\n',
      'swift': 'struct S: View { var body: some View { Text("\\(x)") } }',
    };
    for (final MapEntry(key: language, value: code) in samples.entries) {
      final runs = highlighter.runs(code, language)!;
      expect(runs, isNotEmpty, reason: language);
      var at = 0;
      for (final r in runs) {
        expect(r.from, greaterThanOrEqualTo(at), reason: '$language: $r');
        expect(r.to, greaterThan(r.from), reason: '$language: $r');
        at = r.to;
      }
      expect(at, lessThanOrEqualTo(code.length), reason: language);
    }
  });

  test('a run inside another takes the inner scope', () {
    final runs = read(r"final s = 'a ${b + 1} c';", 'dart');
    expect(runs, contains(('1', 'number')));
    expect(runs.where((r) => r.$2 == 'string').map((r) => r.$1).join(), isNot(contains('1')));
  });

  test('the language by its name or short name, in any case; an unknown or missing one: none', () {
    expect(highlighter.runs('let a = 1;', 'JavaScript'), isNotEmpty);
    expect(highlighter.runs('let a = 1;', 'js'), isNotEmpty);
    expect(highlighter.runs('let a = 1;', 'no-such-language'), isNull);
    expect(highlighter.runs('let a = 1;', ''), isNull);
    expect(highlighter.runs('let a = 1;', null), isNull);
  });

  test('broken and empty code don’t fail', () {
    expect(highlighter.runs('', 'dart'), isEmpty);
    expect(highlighter.runs('class { "never closed\n /* nor this', 'dart'), isNotNull);
    expect(highlighter.runs('{"k": [1, }', 'json'), isNotNull);
  });

  test('the same code again comes from the cache; changed code doesn’t', () {
    final first = highlighter.runs('var a = 1;', 'dart');
    expect(identical(highlighter.runs('var a = 1;', 'Dart'), first), isTrue);
    expect(read('var ab = 12;', 'dart'), contains(('12', 'number')));
    // More blocks than it keeps: still right.
    for (var i = 0; i < 300; i++) {
      expect(read('var a = $i;', 'dart'), contains(('$i', 'number')));
    }
    expect(highlighter.runs('var a = 1;', 'dart'), first);
  });
}
