// A note's properties at a glance: its tags and first values as chips and how many more there are;
// a tap unfolds the rows, another folds them; a tap on a row opens the YAML. Mock files.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/properties_fold.dart';
import 'package:note_duo/editor/view/properties_view.dart';
import 'package:obsidian_md/obsidian_md.dart' show parseFrontmatter;

import '../layout_rules.dart';
import '../shell/support.dart';

Finder _key(String key) => find.byKey(Key(key));

const _note = '---\nstatus: draft\ntags: [work]\ndone: false\n---\nFirst step.\n';

Finder _header() => _key('properties-fold');

void main() {
  testWidgets('a phone: one row, a tap unfolds and folds it; a row’s tap opens the YAML', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': _note}), alphaOpen(), size: const Size(390, 844));
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    expect(_key('properties-box'), findsOneWidget);
    expect(find.descendant(of: _key('properties-box'), matching: find.text('#work')), findsOneWidget);
    expect(find.text('draft'), findsOneWidget, reason: 'a short text is a chip');
    expect(find.text('1 more'), findsOneWidget, reason: 'the unticked box');
    expect(find.text('Properties'), findsNothing, reason: 'no title over them');
    expect(find.byType(PropertiesView), findsNothing, reason: 'folded at first');
    expect(find.text('done'), findsNothing);
    expectHittable(tester, _header());

    await tester.tap(_header());
    await tester.pumpAndSettle();
    expect(find.text('draft'), findsOneWidget);
    expect(find.text('#work'), findsOneWidget);
    expect(
      tester.getRect(find.text('draft')).bottom,
      lessThanOrEqualTo(tester.getRect(find.textContaining('First step.')).top),
    );

    await tester.tap(_header());
    await tester.pumpAndSettle();
    expect(find.byType(PropertiesView), findsNothing);

    await tester.tap(_header());
    await tester.pumpAndSettle();
    await tester.tap(find.text('draft'));
    await tester.pumpAndSettle();
    expect(_key('properties-box'), findsNothing, reason: 'the caret’s block shows its YAML');
    expect(find.textContaining('status: draft'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a computer: the same row, folded at first; a tap unfolds it', (tester) async {
    await pumpNoteDuo(tester, await hostWith({'Plan.md': _note}), alphaOpen(), size: const Size(1100, 900));
    tabsOf(tester).open(note('Plan.md'));
    await tester.pumpAndSettle();
    expect(_key('properties-box'), findsOneWidget);
    expect(find.byType(PropertiesView), findsNothing, reason: 'folded at first');
    expectHittable(tester, _header());
    await tester.tap(_header());
    await tester.pumpAndSettle();
    expect(find.byType(PropertiesView), findsOneWidget);
    await closeApp(tester);
  });

  test('the chips: tags first, one date, one ticked box, one number, short texts while there’s room', () {
    List<String> chips(String yaml, {required int more}) {
      final glance = propertiesAtAGlance(parseFrontmatter('---\n$yaml---\n', 0));
      expect(glance.more, more);
      return [for (final c in glance.chips) c.text];
    }

    expect(
      chips(
        'title: Trip\ncreated: 2026-11-23\nrating: 4.5\ncount: 12\ndone: false\npublished: true\n'
        'related: "[[Code]]"\ntags: [a, b]\nstatus: draft\n',
        more: 5,
      ),
      ['#a', '#b', '23 Nov 2026', '4.5', 'published'],
    );
    expect(chips('tags: [a, b, c, d, e]\n', more: 2), ['#a', '#b', '#c']);
    expect(chips('aliases: [One]\n', more: 1), isEmpty);
    expect(chips('status: draft\n', more: 0), ['draft']);
  });
}
