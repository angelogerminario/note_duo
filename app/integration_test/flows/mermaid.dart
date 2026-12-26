// The real Mermaid engine (a web view with the bundled mermaid.min.js), which widget tests fake:
// a diagram comes back as a PNG, a broken one as Mermaid's message.
import 'dart:async';

import 'package:flutter/widgets.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/renderers/mermaid_look.dart';
import 'package:note_duo/renderers/mermaid_renderer.dart';
import 'package:webview_flutter/webview_flutter.dart';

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

  testWidgets('markup in a diagram draws as a diagram and runs nothing', (t) async {
    final renderer = WebMermaidRenderer();
    const bad = '<img src=x onerror="NoteDuo.postMessage(1)">';
    for (final source in [
      'sequenceDiagram\n  participant A as Alice\n  A->>B: \$\$x\$\$ $bad',
      'graph TD\n  A["$bad"] --> B',
      'architecture-beta\n  service a(cloud)[Name]',
    ]) {
      final image = await renderer.render(source, look: light, scale: 1);
      expect(image.png, isNotEmpty);
    }
  });

  testWidgets('the diagrams’ page runs only its own scripts and reaches no address', (t) async {
    final said = <String>[], loaded = Completer<void>();
    final web = WebViewController();
    await web.setJavaScriptMode(JavaScriptMode.unrestricted);
    await web.addJavaScriptChannel('NoteDuo', onMessageReceived: (m) => said.add(m.message));
    await web.setNavigationDelegate(NavigationDelegate(onPageFinished: (_) => loaded.complete()));
    await web.loadFlutterAsset('assets/mermaid/mermaid-host.html');
    await loaded.future;
    expect(
      '${await web.runJavaScriptReturningResult('window.noteDuoMermaidReady === true')}',
      anyOf('true', '1'),
    );
    await web.runJavaScript('''
      document.addEventListener('securitypolicyviolation', e => NoteDuo.postMessage('stopped ' + e.effectiveDirective));
      document.getElementById('host').innerHTML = '<img src="data:," onerror="NoteDuo.postMessage(\\'ran\\')">';
      fetch('https://example.com/').then(() => NoteDuo.postMessage('reached'), () => NoteDuo.postMessage('refused'));
    ''');
    final until = DateTime.now().add(const Duration(seconds: 10));
    while (!(said.contains('refused') && said.any((s) => s.startsWith('stopped script'))) &&
        DateTime.now().isBefore(until)) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(said, contains('refused'));
    expect(said, contains(startsWith('stopped script')));
    expect(said, isNot(contains('ran')));
    expect(said, isNot(contains('reached')));
  });
}
