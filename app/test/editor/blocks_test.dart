// Lists, tasks, quotes and rules in the editor: their input rules, the gutter (bullets,
// numbers, checkboxes with custom states and a finger-sized target), and the hardware keys
// (Tab, ⇧Tab, ⌘↩, ⌥⌘↑/↓).
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/view/block_gutter.dart';
import 'package:note_duo/editor/view/display_builder.dart';
import 'package:note_duo/editor/view/editor_page.dart';
import 'package:note_duo/editor/view/editor_styles.dart';
import 'package:note_duo/editor/view/task_box.dart';
import 'package:note_duo/editor/view/task_chips.dart';
import 'package:obsidian_md/obsidian_md.dart';

import 'support.dart';

List<BlockKind> kinds(EditorHarness h) => [for (final b in h.document.doc.blocks) b.kind];

Future<void> keys(
  WidgetTester t,
  LogicalKeyboardKey key, {
  bool meta = false,
  bool alt = false,
  bool shift = false,
}) async {
  final mods = [
    if (meta) LogicalKeyboardKey.metaLeft,
    if (alt) LogicalKeyboardKey.altLeft,
    if (shift) LogicalKeyboardKey.shiftLeft,
  ];
  for (final m in mods) {
    await t.sendKeyDownEvent(m);
  }
  await t.sendKeyEvent(key);
  for (final m in mods.reversed) {
    await t.sendKeyUpEvent(m);
  }
  await t.pump();
}

void main() {
  editorTest('a task’s box starts where the text above it does', 'Above\n- [ ] task\n', (t, h) async {
    final text = t.getTopLeft(find.textContaining('Above', findRichText: true)).dx;
    expect(t.getTopLeft(find.byType(FCheckbox)).dx, moreOrLessEquals(text, epsilon: 1));
  });

  group('input rules', () {
    editorTest('"- ", "1. ", "> " and "- [ ] " start a list item, a quote, a task', '\n', (t, h) async {
      final e = h.editor;
      await caretAt(t, e, 0);
      await typeKeys(t, e, '- a');
      expect(kinds(h).first, BlockKind.bullet);
      expect(find.byType(BulletDot), findsOneWidget);
      await send(t, e, insert(e, '\n'));
      expect(e.doc.text, '- a\n- \n', reason: 'Return continues the list');
      await send(t, e, insert(e, '\n'));
      expect(e.doc.text, '- a\n\n', reason: 'Return on an empty item ends it');
      await typeKeys(t, e, '1. b');
      expect(e.doc.blocks[1].kind, BlockKind.ordered);
      expect(find.text('1.'), findsOneWidget);
      await send(t, e, insert(e, '\n'));
      await typeKeys(t, e, 'c');
      expect(e.doc.text, '- a\n1. b\n2. c\n');
      await send(t, e, insert(e, '\n'));
      await send(t, e, insert(e, '\n'));
      await typeKeys(t, e, '> q');
      expect(e.doc.blocks[3].kind, BlockKind.quote);
      await send(t, e, insert(e, '\n'));
      await send(t, e, insert(e, '\n'));
      await typeKeys(t, e, '- [ ] task');
      expect(e.doc.text, '- a\n1. b\n2. c\n> q\n- [ ] task\n');
      expect(kinds(h)[4], BlockKind.task);
      expect(find.byType(FCheckbox), findsOneWidget);
      await h.document.flush();
      expect(await h.file(), e.doc.text);
    });

    editorTest('the third dash under text puts a blank line above: a divider, drawn when away', 'Text', (
      t,
      h,
    ) async {
      final e = h.editor;
      await caretAt(t, e, 4);
      await send(t, e, insert(e, '\n'));
      await typeKeys(t, e, '---');
      expect(e.doc.text, 'Text\n\n---');
      expect(kinds(h).last, BlockKind.rule);
      expect(find.byType(ThematicBreak), findsNothing, reason: 'the caret’s rule shows its dashes');
      await caretAt(t, e, 0);
      expect(find.byType(ThematicBreak), findsOneWidget);
    });

    editorTest('Backspace at a task’s start removes its prefix; at a quote’s, its >', '- [ ] task\n> q\n', (
      t,
      h,
    ) async {
      final e = h.editor;
      await caretAt(t, e, 6);
      await send(t, e, backspace(e));
      expect(e.doc.text, 'task\n> q\n');
      await caretAt(t, e, 7);
      await send(t, e, backspace(e));
      expect(e.doc.text, 'task\nq\n');
    });
  });

  group('checkboxes', () {
    editorTest('a tap toggles the box and the caret stays; undo brings it back', '- [ ] tap me\n\nbelow\n', (
      t,
      h,
    ) async {
      final e = h.editor;
      await caretAt(t, e, 15);
      await t.tap(find.byType(FCheckbox));
      await t.pump();
      expect(e.doc.text, '- [x] tap me\n\nbelow\n');
      expect(e.doc.selection.head, 15, reason: 'the caret stays');
      expect(find.byType(FCheckbox), findsOneWidget);
      expect(t.widget<FCheckbox>(find.byType(FCheckbox)).value, isTrue);
      await t.tap(find.byType(FCheckbox));
      await t.pump();
      expect(e.doc.text, '- [ ] tap me\n\nbelow\n');
      expect(h.document.undo(), isTrue);
      expect(e.doc.text, '- [x] tap me\n\nbelow\n');
    });

    editorTest(
      'the target is a finger high: a tap just under the box toggles it',
      '- [ ] tap me\n\nbelow\n',
      (t, h) async {
        final e = h.editor;
        await caretAt(t, e, 15);
        final box = t.getCenter(find.byType(FCheckbox));
        await t.tapAt(box + const Offset(0, 18));
        await t.pump();
        expect(e.doc.text, '- [x] tap me\n\nbelow\n');
        expect(e.doc.selection.head, 15);
        // Farther down, the tap is a tap on the text again.
        await t.tapAt(box + const Offset(0, 60));
        await t.pump();
        expect(e.doc.text, '- [x] tap me\n\nbelow\n');
      },
    );

    editorTest(
      'custom states: their icons, and a long press picks one',
      '- [>] later\n- [?] why\n- [-] no\n',
      (t, h) async {
        // The note's, not the toolbar's ✕.
        final cancelled = find.descendant(of: find.byType(EditorPage), matching: find.byIcon(FLucideIcons.x));
        expect(find.byIcon(FLucideIcons.arrowRight), findsOneWidget);
        expect(find.text('?'), findsOneWidget);
        expect(cancelled, findsOneWidget);
        await t.longPress(find.byIcon(FLucideIcons.arrowRight));
        await t.pump(const Duration(milliseconds: 500));
        expect(find.text('In Progress'), findsOneWidget);
        await t.tap(find.text('In Progress'));
        await t.pump(const Duration(milliseconds: 500));
        expect(h.editor.doc.text, '- [/] later\n- [?] why\n- [-] no\n');
        expect(find.byType(FCheckbox), findsOneWidget, reason: 'in progress is a checked box with a minus');
        // A tap on a cancelled task opens it again; on a question, gets it done.
        await t.tap(cancelled);
        await t.pump();
        await t.tap(find.text('?'));
        await t.pump(const Duration(milliseconds: 500));
        expect(h.editor.doc.text, '- [/] later\n- [x] why\n- [ ] no\n');
      },
    );

    editorTest('a read-only note shows its boxes but doesn’t toggle them', '- [ ] task\n', (t, h) async {
      await t.tap(find.byType(FCheckbox));
      await t.pump();
      expect(h.editor.doc.text, '- [ ] task\n');
      expect(toggledTaskState(' '), 'x');
      expect(toggledTaskState('-'), ' ');
    }, readOnly: true);
  });

  group('task fields', chipTests);

  group('hardware keys', () {
    editorTest('Tab and ⇧Tab indent and outdent a list item; Tab in text types a tab', '- a\n- b\ntext', (
      t,
      h,
    ) async {
      final e = h.editor;
      await caretAt(t, e, 7);
      await keys(t, LogicalKeyboardKey.tab);
      expect(e.doc.text, '- a\n\t- b\ntext', reason: 'a tab, Obsidian’s default unit');
      expect(e.doc.blocks[1].block.indent, 4);
      await keys(t, LogicalKeyboardKey.tab, shift: true);
      expect(e.doc.text, '- a\n- b\ntext');
      await caretAt(t, e, e.doc.text.length);
      await keys(t, LogicalKeyboardKey.tab);
      expect(e.doc.text, '- a\n- b\ntext\t');
    });

    editorTest('⌘↩ toggles a task; ⌥⌘↓ and ⌥⌘↑ move the block', '- [ ] one\n- two\n', (t, h) async {
      final e = h.editor;
      await caretAt(t, e, 9);
      await keys(t, LogicalKeyboardKey.enter, meta: true);
      expect(e.doc.text, '- [x] one\n- two\n');
      await keys(t, LogicalKeyboardKey.arrowDown, meta: true, alt: true);
      expect(e.doc.text, '- two\n- [x] one\n');
      expect(e.doc.text.substring(e.doc.selection.head - 3, e.doc.selection.head), 'one');
      await keys(t, LogicalKeyboardKey.arrowUp, meta: true, alt: true);
      expect(e.doc.text, '- [x] one\n- two\n');
    });
  });
}

void chipTests() {
  editorTest(
    'a task’s due date and priority are badges away from the caret, raw on its line',
    '- [ ] pay 📅 2020-01-02 ⏫\n- [x] paid 📅 2020-01-02\n\nend',
    (t, h) async {
      final e = h.editor;
      await caretAt(t, e, e.doc.text.length);
      expect(find.byType(TaskFieldChip), findsNWidgets(3));
      Finder badge(String label, FBadgeVariant variant) =>
          find.byWidgetPredicate((w) => w is IconBadge && w.label == label && w.variant == variant);
      expect(badge('2 Jan 2020', .destructive), findsOneWidget, reason: 'overdue');
      expect(badge('2 Jan 2020', .secondary), findsOneWidget, reason: 'done: not overdue');
      expect(badge('High', .secondary), findsOneWidget);
      await caretAt(t, e, 8);
      expect(find.byType(TaskFieldChip), findsOneWidget, reason: 'the caret’s line shows its source');
      expect(find.text('- [x] paid 📅 2020-01-02', findRichText: true), findsNothing);
    },
  );

  editorTest(
    'a done task strikes its words, not the spaces round its badges',
    '- [x] paid it 📅 2020-01-02 ⏫ now\n\nend',
    (t, h) async {
      await caretAt(t, h.editor, h.editor.doc.text.length);
      final p = t.renderObject<RenderParagraph>(
        find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().startsWith('paid it')),
      );
      final struck = <String>[], bare = <String>[];
      p.text.visitChildren((span) {
        if (span case TextSpan(text: final text?, :final style?)) {
          (style.decoration == TextDecoration.lineThrough ? struck : bare).add(text);
        }
        return true;
      });
      expect(struck, ['paid it', 'now']);
      expect(bare, everyElement(matches(RegExp(r'^\s+$'))));
      for (final chip in t.renderObjectList<RenderBox>(find.byType(TaskFieldChip))) {
        expect(chip.size.height, lessThan(p.size.height), reason: 'shorter than its line');
      }
    },
  );

  test('chip labels and the display map', () {
    const today = LocalDate(2026, 11, 23);
    expect(taskDateLabel(const LocalDate(2026, 11, 24), today), 'Tomorrow');
    expect(taskDateLabel(const LocalDate(2026, 11, 22), today), 'Yesterday');
    expect(taskDateLabel(const LocalDate(2026, 11, 30), today), '30 Nov');
    const text = 'a 📅 2026-11-30 b';
    final badges = taskFieldBadges(text, open: true, today: today);
    final d = (DisplayBuilder(
      text,
      const TextStyle(),
      replacements: badges,
    )..draw(0, text.length, const TextStyle())).build();
    final chipEnd = text.indexOf(' b');
    expect(
      [
        for (final f in [0, 2, chipEnd, chipEnd + 2]) d.toDisplay(f),
      ],
      [0, 2, 3, 5],
    );
    expect(
      [
        for (final x in [0, 2, 3, 5]) d.toField(x),
      ],
      [0, 2, chipEnd, chipEnd + 2],
    );
  });
}
