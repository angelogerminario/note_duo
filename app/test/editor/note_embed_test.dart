// An embedded note's card: drawn as a note, a long one cut short, folded to two lines and back by
// its chevron, the fold kept on this device and never in the note. Mock notes only.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/view/link_host.dart';
import 'package:note_duo/editor/view/note_blocks_view.dart';
import 'package:note_duo/editor/view/table_view.dart';
import 'package:note_duo/renderers/formula_block.dart';
import 'package:note_duo/services/device_preferences.dart';

import '../layout_rules.dart';
import 'support.dart';

/// Embeds [notes] by their name.
final class NoteLinks extends FakeLinks {
  NoteLinks(this.notesByName);

  final Map<String, String> notesByName;

  @override
  Future<EmbedContent> embed(LinkTarget target) async => switch (target) {
    WikiLinkTarget(:final target) when notesByName.containsKey(target.target) => NoteEmbed(
      target.target,
      notesByName[target.target]!,
    ),
    _ => const MissingEmbed('Nothing'),
  };
}

final long = [for (var i = 1; i <= 30; i++) 'Line number $i\n'].join('\n');
const mixed = '---\na: 1\n---\n%% hidden words %%\n\n\$\$\nx = 1\n\$\$\n\n| A | B |\n| - | - |\n| 1 | 2 |\n';
final links = NoteLinks({'A long name of a note that says it all': long, 'Mixed': mixed});
const note = 'Top\n\n![[A long name of a note that says it all]]\n\nBelow\n';

final more = find.byKey(const ValueKey('embed-more'));
final fold = find.byKey(const ValueKey('embed-fold'));
Finder text(String s) => find.text(s, findRichText: true);

void main() {
  editorTest('a long note is cut short; Show All shows it, Show Less cuts it again', note, links: links, (
    t,
    h,
  ) async {
    await t.pumpAndSettle();
    final card = find.byType(NoteBlocksView);
    expect(text('Line number 1'), findsOneWidget);
    final below = t.getTopLeft(text('Below')).dy;
    expect(below, lessThan(t.getRect(card).bottom), reason: 'cut');
    expectHittable(t, more);
    await t.tap(more);
    await t.pumpAndSettle();
    expect(text('Show Less'), findsOneWidget);
    expect(h.editor.hasFocus, isFalse);
    h.scroll.jumpTo(h.scroll.position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(t.getTopLeft(text('Below')).dy, greaterThan(t.getRect(card).bottom), reason: 'whole');
    await t.tap(more);
    await t.pumpAndSettle();
    expect(text('Show All'), findsOneWidget);
    expect(h.editor.doc.text, note);
  });

  final store = MemoryPreferencesStore();
  editorTest(
    'the chevron folds it to its first words and opens it; kept on the device, not in the note',
    note,
    links: links,
    platform: TargetPlatform.iOS,
    overrides: [preferencesStoreProvider.overrideWith((ref) async => store)],
    (t, h) async {
      await t.pumpAndSettle();
      expectHittable(t, fold);
      await t.tap(fold);
      await t.pumpAndSettle();
      expect(find.byType(NoteBlocksView), findsNothing);
      expect(find.textContaining('Line number 1 Line number 2'), findsOneWidget);
      expect(store.saved!['embeds.folded'], hasLength(1));
      expect('${store.saved}', isNot(contains('long name')), reason: 'the device’s file names no note');
      expect(h.editor.doc.text, note);
      await t.tap(fold);
      await t.pumpAndSettle();
      expect(find.byType(NoteBlocksView), findsOneWidget);
      expect(store.saved!['embeds.folded'], isEmpty);
      expect(h.editor.hasFocus, isFalse);
    },
  );

  editorTest(
    'formulas and tables are drawn, comments and properties left out',
    '![[Mixed]]\n\nEnd\n',
    (t, h) async {
      await t.pumpAndSettle();
      expect(find.byType(FormulaBlock), findsOneWidget);
      expect(find.byType(TableView), findsOneWidget);
      expect(find.textContaining('hidden words', findRichText: true), findsNothing);
      expect(more.hitTestable(), findsNothing, reason: 'it all fits');
      await t.tap(fold);
      await t.pumpAndSettle();
      expect(find.text('1 formula, 1 table'), findsOneWidget, reason: 'no words: what it holds');
    },
    links: links,
    overrides: [preferencesStoreProvider.overrideWith((ref) async => MemoryPreferencesStore())],
  );
}
