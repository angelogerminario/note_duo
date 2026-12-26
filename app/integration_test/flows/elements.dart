// A callout's, code's, a formula's ⋯ and tasks under one another, on the device (with
// `--dart-define=SHOTS=true`, a picture of each step). A note in memory (mock text only).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../../test/editor/support.dart';
import '../support.dart';

const _note =
    '- [ ] Buy the tickets\n- [x] Water the plants\n- [ ] Call the plumber\n\n'
    '> [!tip]- Folded tip\n> Hidden\n\n'
    '> [!warning] A callout whose title is long enough to go on to a second line\n> Its text.\n'
    '> > [!note] Inside\n> > More.\n\n'
    '```dart\nfinal answer = compute(everything, together: true);\n```\n\n'
    '\$\$\nx^2\n\$\$\n\nEnd\n';

Finder get _more => find.byKey(const ValueKey('element-more'));

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  editorTest('elements come out of the note by their ⋯', _note, (t, h) async {
    await _settle(t);
    expect(_more, findsNWidgets(4));
    await shot(t, 'elements-note');
    await t.tap(_more.at(1));
    await _settle(t);
    await shot(t, 'elements-menu');
    await t.tap(find.byKey(const Key('element-unwrap')));
    await _settle(t);
    expect(h.editor.doc.text, contains('\nIts text.\n> [!note] Inside\n> More.\n'));
    await caretAt(t, h.editor, h.editor.doc.text.indexOf('x^2'));
    await _settle(t);
    await shot(t, 'elements-formula');
    await t.tap(_more.last);
    await _settle(t);
    await t.tap(find.byKey(const Key('element-delete')));
    await _settle(t);
    expect(h.editor.doc.text, isNot(contains('x^2')));
    await shot(t, 'elements-after');
  });
}
