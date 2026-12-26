// A two-column table made a chart (internal 1119; FILE_FORMATS.md, "Charts from tables"): the
// table bar's button writes Obsidian Charts' block id and fence, the chart is drawn in
// the table's place, a tap on it edits the table, its menu changes the fence line by line.
// Mock notes only.
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/model/text_sel.dart';

import 'support.dart';

const table = '| Month | Sales |\n| --- | --- |\n| Jan | 12 |\n| Feb | 30 |\n';
const note = 'Top\n\n$table\nEnd\n';
const fence = '```chart\ntype: bar\nid: sales\nlayout: columns\nbeginAtZero: true\n```\n';
const charted = 'Top\n\n$table\n^sales\n\n$fence\nEnd\n';

final chartButton = find.byKey(const ValueKey('table-tool Chart'));
final options = find.byKey(const Key('chart-options'));

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
}

Future<void> pick(WidgetTester t, String key) async {
  await t.tap(options);
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
  await t.tap(find.byKey(Key(key)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 600));
  await settle(t);
}

void main() {
  editorTest('the chart button makes a two-column table a bar chart in its place', note, (t, h) async {
    expect(chartButton, findsNothing, reason: 'only with the caret in the table');
    await caretAt(t, h.editor, note.indexOf('12') + 2);
    await settle(t);
    await t.pump(const Duration(milliseconds: 500));
    expect(chartButton, findsOneWidget);
    await t.tap(chartButton);
    await settle(t);
    final text = h.editor.doc.text;
    final id = RegExp(r'\n\^([a-z0-9]{6})\n').firstMatch(text)?.group(1);
    expect(id, isNotNull);
    expect(
      text,
      'Top\n\n$table\n^$id\n\n```chart\ntype: bar\nid: $id\nlayout: columns\nbeginAtZero: true\n```\n\nEnd\n',
    );
    expect(find.byType(BarChart), findsOneWidget);
    expect(find.byType(Table), findsNothing, reason: 'the chart in the table’s place');
    expect(find.textContaining('type: bar', findRichText: true), findsNothing, reason: 'its fence hidden');
    expect(find.textContaining('^$id', findRichText: true), findsNothing);
    expect(h.editor.hasFocus, isFalse, reason: 'the caret out of the table');
    expect(find.text('Sales'), findsOneWidget, reason: 'the series named over it');
  }, platform: TargetPlatform.iOS);

  editorTest(
    'a table of three columns has no chart button',
    'Top\n\n| A | B | C |\n| - | - | - |\n| 1 | 2 | 3 |\n',
    (t, h) async {
      await caretAt(t, h.editor, h.editor.doc.text.indexOf('2') + 1);
      await settle(t);
      expect(find.byKey(const ValueKey('table-add-row')), findsOneWidget);
      expect(chartButton, findsNothing);
    },
    platform: TargetPlatform.iOS,
  );

  editorTest('a tap on the chart edits its table, the chart under it; the button draws it again', charted, (
    t,
    h,
  ) async {
    expect(find.byType(Table), findsNothing);
    await t.tap(find.byType(BarChart));
    await settle(t);
    expect(h.editor.hasFocus, isTrue);
    expect(h.editor.doc.selection, TextSel.collapsed(charted.indexOf('12') + 2), reason: 'its first value');
    expect(find.byType(Table), findsOneWidget);
    expect(find.byType(BarChart), findsOneWidget, reason: 'drawn under the grid while it is edited');
    expect(find.textContaining('type: bar', findRichText: true), findsNothing);
    await typeKeys(t, h.editor, '0');
    expect(h.editor.doc.text, charted.replaceFirst('| 12 |', '| 120 |'));
    await t.tap(chartButton);
    await settle(t);
    expect(h.editor.hasFocus, isFalse);
    expect(find.byType(Table), findsNothing);
    expect(find.byType(BarChart), findsOneWidget);
  }, platform: TargetPlatform.iOS);

  editorTest(
    'the menu changes the look one line at a time; Remove Chart leaves the table and its id',
    charted,
    (t, h) async {
      await pick(t, 'chart-look-line');
      expect(h.editor.doc.text, charted.replaceFirst('type: bar', 'type: line'));
      expect(find.byType(LineChart), findsOneWidget);
      await pick(t, 'chart-smooth');
      expect(h.editor.doc.text, contains('beginAtZero: true\ntension: 0.4\n```'));
      await pick(t, 'chart-look-pie');
      expect(h.editor.doc.text, contains('type: pie\n'));
      expect(h.editor.doc.text, contains('labelColors: true\n```'));
      expect(find.byType(PieChart), findsOneWidget);
      expect(find.text('Jan'), findsOneWidget, reason: 'a pie’s legend names its labels');
      await pick(t, 'chart-remove');
      expect(h.editor.doc.text, 'Top\n\n$table\n^sales\n\nEnd\n');
      expect(find.byType(PieChart), findsNothing);
      expect(find.byType(Table), findsOneWidget);
    },
    platform: TargetPlatform.iOS,
  );

  editorTest('the menu’s Edit Table puts the caret in the table', charted, (t, h) async {
    await pick(t, 'chart-edit');
    expect(h.editor.doc.selection, TextSel.collapsed(charted.indexOf('12') + 2));
    expect(find.byType(Table), findsOneWidget);
  }, platform: TargetPlatform.iOS);

  editorTest('the caret in the fence shows it as Markdown', charted, (t, h) async {
    await caretAt(t, h.editor, charted.indexOf('id: sales'));
    await settle(t);
    expect(find.textContaining('type: bar', findRichText: true), findsOneWidget);
    expect(find.textContaining('^sales', findRichText: true), findsOneWidget);
  }, platform: TargetPlatform.iOS);

  editorTest('a note that can’t be changed draws the chart without its options', charted, (t, h) async {
    expect(find.byType(BarChart), findsOneWidget);
    expect(options, findsNothing);
  }, readOnly: true);

  editorTest(
    'a chart whose table holds no numbers says so',
    'Top\n\n| A | B |\n| - | - |\n| x | y |\n\n^t\n\n```chart\ntype: bar\nid: t\n```\n',
    (t, h) async {
      expect(find.byKey(const Key('chart-empty')), findsOneWidget);
    },
  );
}
