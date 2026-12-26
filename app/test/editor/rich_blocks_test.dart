// Rich blocks in the editor: code and properties drawn without their fences and highlighted,
// tables as grids, callouts with their icon and a fold that lasts the session; the caret's
// block shows its source.
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FCheckbox;
import 'package:note_duo/editor/view/callout_view.dart';
import 'package:note_duo/editor/view/properties_view.dart';
import 'package:note_duo/renderers/mermaid_look.dart';
import 'package:note_duo/renderers/mermaid_renderer.dart';

import 'support.dart';

const note =
    'Intro\n\n```dart\nfinal x = 1;\n```\n\n| A | B |\n| - | -: |\n| **one** | 2 |\n\n'
    '> [!tip]- Hidden things\n> Secret body\n\nAfter\n';

Finder richText(String text) => find.text(text, findRichText: true);

/// Draws a diagram as a 1×1 picture, or fails on `bad`.
final class FakeMermaid implements MermaidRenderer {
  @override
  MermaidImage? cached(String source, {required MermaidLook look, required double scale}) => null;

  @override
  Future<MermaidImage> render(String source, {required MermaidLook look, required double scale}) async =>
      source.contains('bad') ? throw const MermaidError('Parse error') : MermaidImage(png, 120, 80, 1);
}

void main() {
  editorTest('code hides its fences and is highlighted away from the caret', note, (t, h) async {
    expect(richText('final x = 1;'), findsOneWidget);
    expect(find.text('dart'), findsOneWidget, reason: 'the language label');
    final rich = t.widget<RichText>(
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == 'final x = 1;'),
    );
    final colors = <Color?>{};
    rich.text.visitChildren((s) {
      colors.add(s.style?.color);
      return true;
    });
    expect(colors.length, greaterThan(1), reason: 'the keyword and the number are colored');

    await caretAt(t, h.editor, note.indexOf('x ='));
    expect(richText('```dart\nfinal x = 1;\n```'), findsOneWidget);
    expect(h.editor.doc.selection.head, note.indexOf('x ='));
  });

  const indented = 'Intro\n\n    let a = 1;\n      b\n\nText\n\n  ```\n  x\n    y\n  ```\n';
  editorTest('code shows without the indent that isn’t its own (CommonMark §4.4–4.5)', indented, (
    t,
    h,
  ) async {
    expect(richText('let a = 1;\n  b'), findsOneWidget, reason: 'indented code: 4 columns go');
    expect(richText('x\n  y'), findsOneWidget, reason: 'a fence’s lines: its own indent goes');
    await caretAt(t, h.editor, indented.indexOf('let'));
    expect(richText('    let a = 1;\n      b'), findsOneWidget, reason: 'the caret’s block: its source');
  });

  editorTest('a tap on rendered code lands on the character under it', note, (t, h) async {
    final p = t.renderObject<RenderParagraph>(richText('final x = 1;'));
    final box = p.getBoxesForSelection(const TextSelection(baseOffset: 6, extentOffset: 7)).first;
    await t.tapAt(p.localToGlobal(box.toRect().centerLeft + const Offset(1, 0)));
    await t.pump(const Duration(milliseconds: 400));
    expect(h.editor.doc.selection.head, note.indexOf('x ='));
  });

  editorTest('a table stays a grid with the caret in it (internal 392)', note, (t, h) async {
    expect(find.byType(Table), findsOneWidget);
    expect(richText('one'), findsOneWidget, reason: 'cells hide their markers');
    await caretAt(t, h.editor, note.indexOf('| A'));
    await t.pump();
    expect(find.byType(Table), findsOneWidget);
    expect(richText('| A | B |\n| - | -: |\n| **one** | 2 |'), findsNothing);
  });

  editorTest('a folded callout shows its title; its chevron unfolds it', note, (t, h) async {
    expect(
      find.textContaining('Hidden things', findRichText: true),
      findsOneWidget,
      reason: '[!tip]- becomes an icon',
    );
    expect(richText('Secret body'), findsNothing, reason: '`-` starts folded');
    await t.tap(find.byType(FoldChevron));
    await t.pump();
    expect(richText('Secret body'), findsOneWidget);
    expect(h.editor.doc.text, note, reason: 'folding never writes the note');
    await t.tap(find.byType(FoldChevron));
    await t.pump();
    expect(richText('Secret body'), findsNothing);
  });

  const maths = 'Euler \$e^{i\\pi}\$ said\n\n\$\$\n\\frac{a}{b}\n\$\$\n';
  editorTest('math renders away from the caret, inline and as a block', maths, (t, h) async {
    final math = find.byType(Math, skipOffstage: false); // caretAt's tap pins a block: it may scroll
    expect(math, findsNWidgets(2));
    await caretAt(t, h.editor, maths.indexOf('frac'));
    expect(math, findsNWidgets(2), reason: 'the caret’s block shows its source, its formula under it');
    expect(find.text('\$\$\n\\frac{a}{b}\n\$\$', findRichText: true, skipOffstage: false), findsOneWidget);
    await caretAt(t, h.editor, maths.indexOf('said'));
    expect(find.text(r'Euler $e^{i\pi}$ said', findRichText: true, skipOffstage: false), findsOneWidget);
    expect(math, findsOneWidget, reason: 'the block renders again');
  });

  const props = '---\ntags: [a, b]\ndone: false\ncount: 3\nlink: "[[Code|the code]]"\n---\nBody\n';
  editorTest('properties are a form; a checkbox sets its value in the YAML', props, (t, h) async {
    await caretAt(t, h.editor, props.indexOf('Body'));
    expect(find.byType(PropertiesView), findsNothing, reason: 'folded into one row (internal 1225)');
    await t.tap(find.byKey(const Key('properties-fold')));
    await t.pumpAndSettle();
    expect(find.byType(PropertiesView), findsOneWidget);
    expect(find.text('#a'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('the code'), findsOneWidget);
    await t.tap(find.byType(FCheckbox));
    await t.pump();
    expect(h.editor.doc.text, props.replaceFirst('done: false', 'done: true'));
    expect(h.editor.doc.selection.head, props.indexOf('Body') - 1, reason: 'the caret moves with the text');
    await caretAt(t, h.editor, 3);
    expect(find.byType(PropertiesView), findsNothing, reason: 'the caret’s block shows its YAML');
  });

  const diagrams = 'Top\n\n```mermaid\ngraph TD\n  A --> B\n```\n\n```mermaid\nbad\n```\n';
  editorTest(
    'a mermaid block is its picture away from the caret; Mermaid\'s message when it can\'t be drawn',
    diagrams,
    overrides: [mermaidRendererProvider.overrideWithValue(FakeMermaid())],
    (t, h) async {
      await t.pump();
      final picture = find.byType(Image, skipOffstage: false);
      expect(picture, findsOneWidget);
      expect(t.getSize(picture), const Size(120, 80));
      expect(find.text('mermaid', skipOffstage: false), findsNothing, reason: 'no language label');
      expect(find.text('Parse error', skipOffstage: false), findsOneWidget);
      expect(find.text('bad', skipOffstage: false), findsOneWidget, reason: 'the source, dimmed');
      await caretAt(t, h.editor, diagrams.indexOf('A -->'));
      await t.pump();
      expect(
        find.text('```mermaid\ngraph TD\n  A --> B\n```', findRichText: true, skipOffstage: false),
        findsOneWidget,
        reason: 'the caret’s block shows its source',
      );
      expect(picture, findsOneWidget, reason: 'its picture under it (internal EDITOR §6)');
    },
  );
}
