// Find in this page on the simulator (with `--dart-define=SHOTS=true`, a picture of each step:
// `SHOT:<name>`): a phone's bar or, with room, the box over it, on a note, its words painted, the last match
// scrolled to; on a canvas, the rings and the glide to a far card. Mock files in memory, in the widget tests'
// harness.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../test/shell/support.dart' hide openFind;
import '../support.dart';

Future<void> _tap(WidgetTester t, String key) async {
  await t.tap(find.byKey(Key(key)));
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _next(WidgetTester t) => _tap(t, 'page-find-next');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final filler = [for (var i = 0; i < 40; i++) 'Line $i of the long middle, with some words.'].join('\n\n');
  Map<String, Object> text(String id, String text, int x, int y) => {
    'id': id,
    'type': 'text',
    'text': text,
    'x': x,
    'y': y,
    'width': 220,
    'height': 90,
  };
  final files = {
    'Fruit.md':
        '# Fruit\n\nAn apple a day keeps the doctor away. **Apple** pie.\n\n'
        '- [ ] Buy apples\n- [ ] Bake\n\n$filler\n\nThe last APPLE.',
    'Board.canvas': jsonEncode({
      'nodes': [
        {'id': 'g', 'type': 'group', 'label': 'Apple crate', 'x': -40, 'y': -60, 'width': 620, 'height': 420},
        text('a', 'An apple', 0, 0),
        text('b', 'A banana', 320, 0),
        {'id': 'n', 'type': 'file', 'file': 'Fruit.md', 'x': 0, 'y': 160, 'width': 260, 'height': 160},
        text('far', 'Apple far away', 3000, 2400),
      ],
      'edges': [
        {'id': 'e', 'fromNode': 'a', 'fromSide': 'right', 'toNode': 'b', 'toSide': 'left', 'label': 'apples'},
      ],
    }),
  };

  testWidgets('find in a note and on a canvas', (t) async {
    await pumpNoteDuo(t, await hostWith(files), alphaOpen());
    t.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
    tabsOf(t).open(note('Fruit.md'));
    await t.pumpAndSettle();
    await openFind(t);
    await t.enterText(find.byKey(const Key('page-find-field')), 'apple');
    await t.pumpAndSettle();
    await shot(t, 'find-note');
    await _next(t);
    await _next(t);
    await _next(t);
    await shot(t, 'find-note-last');
    await _tap(t, 'page-find-done');

    tabsOf(t).open(CanvasDestination(VaultPath('Board.canvas')));
    await t.pumpAndSettle();
    await openFind(t);
    await t.enterText(find.byKey(const Key('page-find-field')), 'apple');
    await t.pump(const Duration(milliseconds: 200));
    await t.pumpAndSettle();
    await shot(t, 'find-canvas');
    for (var i = 0; i < 4; i++) {
      await _next(t);
    }
    await t.pumpAndSettle();
    await shot(t, 'find-canvas-far');
  });
}
