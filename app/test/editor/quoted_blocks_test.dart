// Everything a quote can hold renders as it does outside one (a callout inside a quote showed
// as quoted text): headings, lists, tasks, a divider, code, math, a table, an image, a nested
// quote and a callout, each under the quote's bar; a callout holds the same, and a callout
// inside a callout is a card on the card.
import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/callouts.dart';
import 'package:note_duo/editor/view/block_frame.dart';
import 'package:note_duo/editor/view/block_gutter.dart' show BulletDot;
import 'package:note_duo/editor/view/editor_styles.dart' show ThematicBreak;
import 'package:note_duo/editor/view/embed_view.dart';
import 'package:note_duo/editor/view/line_painters.dart' show CaretPainter;

import 'support.dart';

const quoted = r'''
> Quote with **bold** text
> # Heading in a quote
> - bullet item
> 1. ordered item
> - [ ] a task
>
> ---
>
> ```dart
> final x = 1;
> ```
>
> $$
> x^2
> $$
>
> | A | B |
> | - | - |
> | one | 2 |
>
> ![[Duo.png|120]]
>
> > [!tip] Callout in a quote
> > Callout body
>
> > Nested quote

> [!note] Everything in a callout
> - callout bullet
> ```js
> let y = 2;
> ```
> | C | D |
> | - | - |
> | three | 4 |
> > [!warning] Callout in a callout
> > Inner body
> > > Quote in the inner callout

After
''';

Finder rich(String text) => find.text(text, findRichText: true);

/// A callout's title: its line starts with the type's icon.
Finder title(String text) => find.textContaining(text, findRichText: true);

/// How many quote bars and callout cards hold [finder]'s widget, from the outside in.
List<Type> frames(WidgetTester t, Finder finder) => [
  for (final w in t.widgetList(
    find.ancestor(
      of: finder.first,
      matching: find.byWidgetPredicate((w) => w is QuoteBar || w is CalloutSlice),
    ),
  ))
    w.runtimeType,
].reversed.toList();

/// The card behind [text] at [level] (0 = the outermost card): its fill.
Color cardFill(WidgetTester t, Finder text, {int level = 0}) {
  final slices = t
      .widgetList<CalloutSlice>(find.ancestor(of: text.first, matching: find.byType(CalloutSlice)))
      .toList()
      .reversed
      .toList();
  final card = find.descendant(of: find.byWidget(slices[level]), matching: find.byType(DecoratedBox)).first;
  return (t.widget<DecoratedBox>(card).decoration as BoxDecoration).color!;
}

void main() {
  editorTest('each callout\'s card is tinted with its type\'s colour, faintly', quoted, links: FakeLinks(), (
    t,
    h,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(900, 3200);
    addTearDown(t.view.reset);
    await t.pump();
    await t.pump();
    final named = NamedColors(t.element(rich('After')).theme.colors.brightness);
    void tinted(Color fill, String type) {
      final color = calloutStyle(type, named).color;
      expect((fill.r, fill.g, fill.b), (color.r, color.g, color.b), reason: '$type\'s colour');
      expect(fill.a, inExclusiveRange(0, 0.3), reason: 'faint: the text stays readable');
    }

    tinted(cardFill(t, rich('Callout body')), 'tip');
    tinted(cardFill(t, rich('callout bullet')), 'note');
    tinted(cardFill(t, rich('Inner body')), 'note');
    tinted(cardFill(t, rich('Inner body'), level: 1), 'warning');
    expect(calloutStyle('tip', named).color, isNot(calloutStyle('warning', named).color));
  });

  editorTest('every element inside a quote renders, under the quote\'s bar', quoted, links: FakeLinks(), (
    t,
    h,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(900, 3200);
    addTearDown(t.view.reset);
    await t.pump();
    await t.pump();
    expect(
      find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is CaretPainter),
      findsNothing,
      reason: 'nothing is being edited',
    );

    expect(frames(t, rich('Quote with bold text')), [QuoteBar]);
    expect(
      t.getSize(rich('Heading in a quote')).height,
      greaterThan(t.getSize(rich('Quote with bold text')).height * 1.2),
      reason: 'a heading, bigger than the text',
    );
    expect(frames(t, rich('Heading in a quote')), [QuoteBar]);
    expect(frames(t, find.byType(BulletDot)), [QuoteBar]);
    expect(frames(t, find.text('1.')), [QuoteBar]);
    expect(frames(t, find.byType(FCheckbox)), [QuoteBar]);
    expect(frames(t, find.byType(ThematicBreak)), [QuoteBar], reason: 'a divider, not dashes');
    expect(rich('final x = 1;'), findsOneWidget, reason: 'code without its fences');
    expect(frames(t, rich('final x = 1;')), [QuoteBar]);
    expect(frames(t, find.byType(Math)), [QuoteBar]);
    expect(frames(t, find.byType(Table).first), [QuoteBar]);
    expect(rich('one'), findsOneWidget, reason: 'cells without their pipes');
    expect(frames(t, find.byType(EmbedView)), [QuoteBar]);
    expect(frames(t, rich('Nested quote')), [QuoteBar, QuoteBar]);

    // The callout in the quote: a card inside the quote's bar, its title without `[!tip]`.
    expect(title('Callout in a quote'), findsOneWidget);
    expect(find.textContaining('[!tip]', findRichText: true), findsNothing);
    expect(frames(t, title('Callout in a quote')), [QuoteBar, CalloutSlice]);
    expect(frames(t, rich('Callout body')), [QuoteBar, CalloutSlice]);

    // A callout holds the same; the one inside it is a card on its card.
    expect(frames(t, title('Everything in a callout')), [CalloutSlice]);
    expect(frames(t, rich('callout bullet')), [CalloutSlice]);
    expect(frames(t, rich('let y = 2;')), [CalloutSlice]);
    expect(frames(t, rich('three')), [CalloutSlice]);
    expect(find.textContaining('[!warning]', findRichText: true), findsNothing);
    expect(frames(t, title('Callout in a callout')), [CalloutSlice, CalloutSlice]);
    expect(frames(t, rich('Inner body')), [CalloutSlice, CalloutSlice]);
    expect(frames(t, rich('Quote in the inner callout')), [CalloutSlice, CalloutSlice, QuoteBar]);
    expect(frames(t, rich('After')), isEmpty);
    expect(h.editor.doc.text, quoted, reason: 'drawing changes nothing');
  });

  editorTest('the caret in a callout inside a quote shows its source there', quoted, links: FakeLinks(), (
    t,
    h,
  ) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(900, 3200);
    addTearDown(t.view.reset);
    await t.pump();
    await caretAt(t, h.editor, quoted.indexOf('Callout in a quote'));
    expect(rich('[!tip] Callout in a quote'), findsOneWidget);
    expect(frames(t, rich('[!tip] Callout in a quote')), [
      QuoteBar,
      CalloutSlice,
    ], reason: 'still on its card');
  });

  const inItem =
      '- An item\n  > A quote in the item\n- Next\n\n      code in Next\n\n> A quote at the margin\n\n    code at the margin\n';
  editorTest('a quote or code inside a list item sits under the item’s text, right of the bullet', inItem, (
    t,
    h,
  ) async {
    await t.pump();
    final bar = find.ancestor(of: rich('A quote in the item'), matching: find.byType(QuoteBar)).first;
    final margin = find.ancestor(of: rich('A quote at the margin'), matching: find.byType(QuoteBar)).first;
    expect(t.getTopLeft(bar).dx, greaterThan(t.getTopLeft(margin).dx));
    expect(t.getTopLeft(bar).dx, greaterThanOrEqualTo(t.getTopRight(find.byType(BulletDot).first).dx));
    expect(t.getTopLeft(rich('A quote in the item')).dx, greaterThan(t.getTopLeft(rich('An item')).dx - 1));
    final code = find.textContaining('code in Next', findRichText: true);
    expect(
      t.getTopLeft(code).dx,
      greaterThan(t.getTopLeft(find.textContaining('code at the margin', findRichText: true)).dx),
    );
    expect(t.getTopLeft(code).dx, greaterThanOrEqualTo(t.getTopRight(find.byType(BulletDot).last).dx));
  });
}
