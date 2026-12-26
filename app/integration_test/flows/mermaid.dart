// The real Mermaid engine (a web view with the bundled mermaid.min.js), which widget tests fake:
// a diagram comes back as a PNG, a broken one as Mermaid's message.
import 'package:flutter/widgets.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/renderers/mermaid_look.dart';
import 'package:note_duo/renderers/mermaid_renderer.dart';

final light = MermaidLook.from(
  dark: false,
  page: const Color(0xffffffff),
  text: const Color(0xff0a0a0a),
  box: const Color(0xfff5f5f5),
  line: const Color(0xff737373),
  border: const Color(0xffe5e5e5),
  accent: const Color(0xff2563eb),
  wrong: const Color(0xffdc2626),
  charts: const [Color(0xff2563eb), Color(0xff60a5fa)],
  onChart: (_) => const Color(0xffffffff),
);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Mermaid draws a diagram offscreen and reports a broken one', (t) async {
    final renderer = WebMermaidRenderer();
    final image = await renderer.render('graph TD\n  A[Start] --> B{Ok?}', look: light, scale: 2);
    expect(image.png.length, greaterThan(500));
    expect(image.width, greaterThan(20));
    expect(image.scale, 2);
    expect(renderer.cached('graph TD\n  A[Start] --> B{Ok?}', look: light, scale: 2), same(image));
    await expectLater(
      renderer.render('graph TD\n  A -->', look: light, scale: 2),
      throwsA(isA<MermaidError>().having((e) => e.message, 'message', isNotEmpty)),
    );
  });
}
