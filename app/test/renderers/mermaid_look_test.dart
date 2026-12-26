// A diagram's colours are the theme's: its boxes, lines and slices as Mermaid's variables, others
// in dark mode, the same picture for the same colours. Mock data only.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/renderers/mermaid_look.dart';

import '../editor/support.dart';

Map<String, Object?> variables(MermaidLook look) => jsonDecode(look.config) as Map<String, Object?>;

String hex(Color c) => '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';

void main() {
  editorTest('a diagram has the theme’s colours, a pie the charts’', 'Text\n', (t, h) async {
    final context = h.editor.context;
    final look = MermaidLook.of(context), v = variables(look);
    final colors = context.theme.colors;
    expect(v['background'], hex(colors.background));
    expect(v['actorBkg'], hex(Color.alphaBlend(colors.muted, colors.background)));
    expect(v['lineColor'], hex(Color.alphaBlend(colors.mutedForeground, colors.background)));
    expect(v['pie1'], hex(context.tokens.chartColors.first));
    expect(v['pie1'], isNot(v['pie2']));
    expect(MermaidLook.of(context), look, reason: 'the same colours: the same picture');
  });

  test('every colour is a whole one (Mermaid computes with them), and dark isn’t light', () {
    MermaidLook look(bool dark) => MermaidLook.from(
      dark: dark,
      page: dark ? const Color(0xff0a0a0a) : const Color(0xffffffff),
      text: dark ? const Color(0xffffffff) : const Color(0xff000000),
      box: const Color(0x20808080),
      line: const Color(0xff808080),
      border: const Color(0x1affffff),
      accent: const Color(0xff2563eb),
      wrong: const Color(0xffdc2626),
      charts: const [Color(0xff2563eb), Color(0xff60a5fa)],
      onChart: (_) => const Color(0xffffffff),
    );
    expect(look(true), isNot(look(false)));
    for (final MapEntry(:key, :value) in variables(look(true)).entries) {
      if (value is String && !key.endsWith('Width') && !key.endsWith('Size') && key != 'pieOpacity') {
        expect(value, matches(r'^#[0-9a-f]{6}$'), reason: key);
      }
    }
  });
}
