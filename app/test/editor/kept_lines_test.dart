import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/note_mode.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/block_sliver.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:note_duo/workspace/page_find.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../features/calendar/support.dart' show loadFonts;
import 'support.dart';

// Lines that look the same are not built again (`BlockLine.sameAs`): whatever happens to the note,
// building them all again must change nothing on the screen.

const _pieces = [
  '# Heading\n', '## Heading ##\n', 'Plain *text* and **bold**, [[Gone]] and [[Here|a name]].\n', //
  '- one\n', '- two\n  - three\n', '9. nine\n10. ten\n', '1. one\n2. two\n', '- [ ] a task 📅 2020-01-01\n',
  '- [x] done\n', '> quote\n', '> [!tip]- A tip\n> its body\n> more\n\n', '> [!note] Note\n> body\n\n',
  '```dart\nfinal a = 1;\n```\n', '| a | b |\n| --- | --- |\n| one[^b] | 2 |\n\n', '---\n', '\n', '\n\n',
  'See [^a] and ^[an inline one] and [^b].\n', '[^a]: The first.\n', '[^b]: The second.\n    goes on\n',
  'A [link][ref] and [other].\n',
  '[ref]: https://example.com\n',
  '[other]: https://example.org\n"A title"\n\n',
  '%% a comment %%\n', '    indented\n', 'x', ' ', '#', '`', '```\n', '> ', '- ', '[^a]', '|', '\n', '*',
];

final class _Setting {
  final find = PageFind(), scale = ValueNotifier(1.0), dark = ValueNotifier(false);
  final mode = ValueNotifier(NoteMode.livePreview), width = ValueNotifier(600.0);
  final links = FakeLinks()..gone = {'Gone'};

  Widget around(Widget editor) => ListenableBuilder(
    listenable: Listenable.merge([scale, dark, mode, width]),
    builder: (context, _) => FTheme(
      data: dark.value ? _dark : _light,
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale.value)),
        child: Align(
          child: SizedBox(
            width: width.value,
            child: RepaintBoundary(
              key: _picture,
              child: NoteEditor(
                document: (editor as NoteEditor).document,
                controller: editor.controller,
                links: links,
                find: find,
                mode: mode.value,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  // The same objects each time: a new theme alone builds every line.
  static final _light = appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.macOS);
  static final _dark = appTheme(const ThemeOptions(), Brightness.dark, TargetPlatform.macOS);

  static final _picture = GlobalKey();

  static Future<Uint8List> pixels(WidgetTester t) async {
    final boundary = _picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await t.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      return data!.buffer.asUint8List();
    });
    return bytes!;
  }
}

void main() {
  setUpAll(loadFonts);

  for (final seed in [1, 2, 3, 4]) {
    final random = Random(seed), setting = _Setting();
    T one<T>(List<T> of) => of[random.nextInt(of.length)];
    final text = '---\ntags: [a]\n---\n${[for (var i = 0; i < 25; i++) one(_pieces)].join()}';

    editorTest('lines kept are lines built again would be ($seed)', text, wrap: setting.around, (t, h) async {
      final editor = h.editor..focus();
      await t.pump();
      editor.restartBlink();
      // Never inside an emoji.
      int whole(int at) {
        final text = h.document.doc.text;
        return at > 0 && at < text.length && text.codeUnitAt(at) & 0xFC00 == 0xDC00 ? at - 1 : at;
      }

      int place() => whole(random.nextInt(h.document.doc.text.length + 1));
      for (var step = 0; step < 150; step++) {
        final doc = h.document.doc;
        final String did;
        switch (random.nextInt(20)) {
          case < 6:
            did = 'a caret';
            editor.select(TextSel.collapsed(place()));
          case < 8:
            did = 'a selection';
            editor.select(TextSel(place(), place()));
          case < 14:
            final piece = one(_pieces);
            did = 'typed "$piece"';
            editor.select(TextSel.collapsed(place()));
            editor.commands.replaceSelection(piece);
          case < 16:
            did = 'cut';
            final at = place();
            editor.select(TextSel(at, whole(min(at + random.nextInt(12), doc.text.length))));
            editor.commands.replaceSelection('');
          case 16:
            did = 'undone';
            h.document.undo();
          case 17:
            did = 'folded';
            final foldable = [
              for (final b in doc.blocks)
                if (b.kind == BlockKind.calloutHeader || b.kind == BlockKind.frontmatter) b.id,
            ];
            if (foldable.isNotEmpty) editor.toggleFold(one(foldable));
          case 18:
            did = 'looked for';
            setting.find
              ..show()
              ..search(one(['', 'a', 'he', 'one']))
              ..next();
          default:
            did = 'the page changed';
            switch (random.nextInt(5)) {
              case 0:
                setting.scale.value = one([1.0, 1.3]);
              case 1:
                setting.dark.value = !setting.dark.value;
              case 2:
                setting.mode.value = one(NoteMode.values);
              case 3:
                setting.width.value = one([400.0, 600.0]);
              case 4:
                setting.links
                  ..gone = one([
                    {'Gone'},
                    {'Here'},
                    const <String>{},
                  ])
                  ..change();
            }
        }
        // Everything that follows a change has run: the reveal, the find, the links asked for.
        for (final ms in [0, 16, 350, 200, 16]) {
          await t.pump(Duration(milliseconds: ms));
        }
        editor.restartBlink();
        await t.pump();
        final kept = await _Setting.pixels(t);
        t.state<BlockSliverState>(find.byType(BlockSliver)).rebuildAll();
        await t.pump();
        final again = await _Setting.pixels(t);
        var same = kept.length == again.length;
        for (var i = 0; same && i < kept.length; i++) {
          same = kept[i] == again[i];
        }
        expect(same, isTrue, reason: 'step $step, $did, in:\n${h.document.doc.text}');
        for (final view in editor.lineViews) {
          final now = h.document.doc.blocks[h.document.doc.indexOf(view.block.id)];
          expect((view.block.start, view.block.block), (now.start, now.block), reason: 'step $step, $did');
        }
        final error = t.takeException();
        expect(error == null || '$error'.contains('overflowed'), isTrue, reason: '$error');
      }
    });
  }
}
