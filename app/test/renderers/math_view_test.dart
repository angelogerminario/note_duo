// A formula drawn, or its source when it can't be: never an error box, never an overflow of red.
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/renderers/math_view.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    String tex, {
    bool display = false,
    bool live = false,
    TextScaler scaler = TextScaler.noScaling,
    double room = 800,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: scaler),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: room),
            child: MathView(
              tex: tex,
              style: const TextStyle(fontSize: 16, color: Color(0xFF000000)),
              fallback: const TextStyle(fontSize: 14, color: Color(0xFF888888)),
              display: display,
              live: live,
            ),
          ),
        ),
      ),
    ),
  );

  Size size(WidgetTester tester) => tester.getSize(find.byType(MathView));

  testWidgets('a formula is drawn, not its source', (tester) async {
    for (final tex in const [
      r'\frac{a}{b}',
      r'\sum_{i=1}^{n} i^2',
      r'\begin{pmatrix}1&2\\3&4\end{pmatrix}',
    ]) {
      await pump(tester, tex);
      expect(find.text('\$$tex\$'), findsNothing);
      expect(find.byType(Math), findsOneWidget);
      expect(size(tester).isEmpty, isFalse);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('a block is in display style: taller than the same formula in a line', (tester) async {
    await pump(tester, r'\sum_{i=1}^{n} \frac{i}{2}');
    final inline = size(tester);
    await pump(tester, r'\sum_{i=1}^{n} \frac{i}{2}', display: true);
    expect(size(tester).height, greaterThan(inline.height));
  });

  testWidgets('it grows with the system’s text size', (tester) async {
    await pump(tester, 'x^2');
    final usual = size(tester);
    await pump(tester, 'x^2', scaler: const TextScaler.linear(2));
    expect(size(tester).height, greaterThan(usual.height * 1.5));
  });

  testWidgets('in a line, one wider than its place shrinks to it', (tester) async {
    const long = r'a_1 + a_2 + a_3 + a_4 + a_5 + a_6 + a_7 + a_8';
    await pump(tester, long);
    expect(size(tester).width, greaterThan(120));
    await pump(tester, long, room: 120);
    expect(tester.takeException(), isNull);
    expect(size(tester).width, lessThanOrEqualTo(120));
  });

  testWidgets('a formula it can’t read shows as it is written', (tester) async {
    const broken = r'\frac{a}{';
    await pump(tester, broken);
    expect(find.text('\$$broken\$'), findsOneWidget, reason: 'in a line, with its dollars');
    await pump(tester, broken, display: true);
    expect(find.text(broken), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('while edited, the parser’s message: the source is right above', (tester) async {
    const broken = r'\frac{a}{';
    await pump(tester, broken, display: true, live: true);
    expect(find.text(broken), findsNothing);
    final words = tester.widget<Text>(find.byType(Text)).data;
    expect(words, isNotEmpty);
  });

  test('blockTex: the formula between the dollars; none when empty or not closed', () {
    expect(blockTex('\$\$\nx^2\n\$\$'), 'x^2');
    expect(blockTex(r'$$x^2$$'), 'x^2');
    expect(blockTex('\$\$\na\n\n  b\n\$\$\n'), 'a\n\n  b');
    expect(blockTex('\$\$\n\n\$\$'), isNull);
    expect(blockTex(r'$$$$'), isNull);
    expect(blockTex('\$\$\nx^2'), isNull);
    expect(blockTex('x^2'), isNull);
  });
}
