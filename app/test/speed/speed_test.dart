// What small events build: the widgets are counted, not timed, and the bounds are wide; they
// catch a return of "everything is built again", not a widget more.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/features/library/library.dart';
import 'package:note_duo/shell/app_screen.dart';
import 'package:note_duo/shell/shell_inspector.dart';
import 'package:note_duo/shell/shell_state.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../editor/support.dart' show typeKeys;
import 'support.dart';

void main() {
  speedTest('a folded inspector builds nothing; an open one only the rows in view', desktop, (t) async {
    int rows(Builds b) => b['_OutlineRow'] + b['_OutgoingRow'] + b['_SourceCard'];
    await openNote(t, 'AA/Long.md');
    final editor = editorOf(t)..focus();
    editor.select(TextSel.collapsed(editor.doc.blocks[editor.doc.blocks.length ~/ 2].contentStart));
    await still(t);
    for (final panel in [InspectorTab.outline, InspectorTab.links]) {
      containerOf(t).read(inspectorTabProvider.notifier).choose(panel);
      await still(t);
      final typed = await builds('${panel.name} folded: a key', () async {
        await typeKeys(t, editor, 'x');
        await still(t);
      });
      expect(rows(typed), 0);
      final opened = await builds('${panel.name} opens', () async {
        containerOf(t).read(shellProvider.notifier).toggleInspector();
        await still(t);
      });
      expect(rows(opened), inInclusiveRange(1, 120));
      final key = await builds('${panel.name} open: a key', () async {
        await typeKeys(t, editor, 'x');
        await t.pump();
      });
      expect(rows(key), 0, reason: 'no heading or link changed');
      containerOf(t).read(shellProvider.notifier).toggleInspector();
      await still(t);
    }
  });

  for (final (name, size) in [('a computer', desktop), ('a phone', phone)]) {
    speedTest('on $name a folder of 400 notes opens and closes with the rows seen only', size, (t) async {
      final folders = containerOf(t).read(expandedFoldersProvider.notifier);
      for (final open in [true, false]) {
        final moved = await builds('the folder ${open ? 'opens' : 'closes'}', () async {
          folders.setExpanded(VaultPath('Big'), open);
          await still(t);
        });
        expect(moved.rows, inInclusiveRange(1, 130));
      }
    });
  }

  speedTest('a note saved builds no block, no file and no panel', desktop, (t) async {
    await openNote(t, 'AA/Mid.md');
    containerOf(t).read(expandedFoldersProvider.notifier).setExpanded(VaultPath('AA'), true);
    final editor = editorOf(t)..focus();
    editor.select(const TextSel.collapsed(30));
    await still(t);
    await typeKeys(t, editor, 'x');
    await t.pump();
    final saved = await builds('the save after a key', () => still(t));
    expect((editor.document as NoteDocument).isDirty, isFalse);
    expect(saved.blocks, 0);
    expect(saved.rows, lessThan(5));
  });

  for (final (name, size) in [('a computer', desktop), ('a phone', phone)]) {
    speedTest('on $name a scroll let go builds almost nothing', size, (t) async {
      await openNote(t, 'AA/Mid.md');
      final pointer = await t.startGesture(t.getCenter(find.byType(NoteEditor)));
      for (var i = 0; i < 8; i++) {
        await pointer.moveBy(const Offset(0, -30));
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pump(const Duration(milliseconds: 300)); // Held: no fling after it.
      final letGo = await builds('$name: a scroll let go', () async {
        await pointer.up();
        await t.pump();
        await t.pump();
      });
      expect(letGo.blocks, lessThan(5));
      expect(letGo.rows, lessThan(5));
    });
  }

  speedTest('another screen picked builds no block and no file', desktop, (t) async {
    await openNote(t, 'AA/Mid.md');
    final screens = containerOf(t).read(appScreenProvider.notifier);
    for (final screen in [AppScreen.todo, AppScreen.notes]) {
      final went = await builds('to ${screen.name}', () async {
        screens.go(screen);
        await still(t);
      });
      expect(went.blocks, lessThan(5));
      expect(went.rows, lessThan(5));
    }
  });

  for (final (name, size) in [('a computer', desktop), ('a phone', phone)]) {
    speedTest('on $name a caret move and a key build the blocks they change only', size, (t) async {
      await openNote(t, 'AA/Long.md');
      final editor = editorOf(t)..focus();
      final view = editor.lineViews.toList()[editor.lineViews.length ~/ 2].block;
      editor.select(TextSel.collapsed(view.contentStart));
      await still(t);
      final moved = await builds('$name: the caret moves', () async {
        editor.select(TextSel.collapsed(editor.doc.selection.head + 1));
        await t.pump();
      });
      expect(moved.blocks, inInclusiveRange(1, 4));
      expect(moved.total, lessThan(700));
      final typed = await builds('$name: a key', () async {
        await typeKeys(t, editor, 'x');
        await t.pump();
      });
      expect(typed.blocks, inInclusiveRange(1, 8));
      await still(t);
    });
  }

  speedTest('the keyboard’s rise builds no block at each of its frames', phone, (t) async {
    await openNote(t, 'AA/Mid.md');
    editorOf(t).focus();
    await still(t);
    for (final up in [true, false]) {
      final moved = await builds('the keyboard ${up ? 'rises' : 'falls'}', () async {
        for (var i = 1; i <= 20; i++) {
          t.view.viewInsets = FakeViewPadding(bottom: 50.0 * (up ? i : 20 - i));
          await t.pump(const Duration(milliseconds: 16));
        }
      });
      expect(moved.blocks, lessThan(100), reason: 'twenty frames');
    }
    await still(t);
  });

  speedTest('another note saved leaves Home’s cards as they are', phone, (t) async {
    await still(t);
    final vault = sessionOf(t).vault;
    for (final (what, path) in [('a new note', 'New.md'), ('it again', 'New.md')]) {
      final saved = await builds('$what saved under Home', () async {
        vault.writeText(VaultPath(path), 'Words of $what\n').ignore();
        await still(t);
      });
      expect(saved['NotePreview'], lessThan(6));
    }
  });

  speedTest('another tab leaves the files as they are', desktop, (t) async {
    await openNote(t, 'AA/Mid.md');
    await openNote(t, 'AA/Long.md', newTab: true);
    final ids = [for (final tab in containerOf(t).read(workspaceProvider).value!.tabs) tab.id];
    for (final id in ids) {
      final went = await builds('another tab', () async {
        tabsOf(t).activate(id);
        await still(t);
      });
      expect(went.rows, lessThan(12));
    }
  });
}
