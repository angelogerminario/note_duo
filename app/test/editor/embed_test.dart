// Embeds in the editor: away from the caret an image shows, a note is a card of its blocks, a
// PDF a card that opens it, a missing file a dimmed card; the caret's block shows the source,
// the card under it.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/model/keyboard_rules.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/drop_line.dart';
import 'package:note_duo/editor/view/embed_view.dart';
import 'package:note_duo/editor/view/note_editor.dart';

import '../platform/external_drop_test.dart' show dragAt, filesDrop, pngDrop, sendDrop;
import 'support.dart';

const note = 'Top\n\nPic ![[Duo.png|120]]\n\n![[Other]]\n\n![[Sample.pdf]]\n\n![[Gone]]\n';

void main() {
  final links = FakeLinks();

  editorTest('embeds render away from the caret', note, links: links, (t, h) async {
    await t.pump();
    final all = find.byType(EmbedView, skipOffstage: false);
    expect(all, findsNWidgets(4));
    final image = t.widget<Image>(
      find.descendant(of: all, matching: find.byType(Image), skipOffstage: false).first,
    );
    expect(image.width, 120, reason: '`|120` sizes the image');
    expect(find.text('Embedded text', findRichText: true, skipOffstage: false), findsOneWidget);
    expect(find.text('PDF', skipOffstage: false), findsOneWidget);
    final card = find.ancestor(
      of: find.text('Embedded text', findRichText: true),
      matching: find.byType(FCard),
    );
    final line = find.ancestor(of: card, matching: find.byType(RichText)).first;
    expect(
      t.getSize(line).height,
      greaterThanOrEqualTo(t.getSize(card).height),
      reason: 'the line holds the card',
    );
    expect(find.text('Not found', skipOffstage: false), findsOneWidget);

    await t.tap(find.byType(ChromeButton, skipOffstage: false).at(1));
    await t.pump();
    expect(links.opened.last.$1, isA<WikiLinkTarget>(), reason: 'the arrow opens the file');
    expect(h.editor.doc.text, note);

    await caretAt(t, h.editor, note.indexOf('Pic'));
    expect(all, findsNWidgets(4), reason: 'the caret’s block shows its source, its card under it');
    expect(find.text('Pic ![[Duo.png|120]]', findRichText: true, skipOffstage: false), findsOneWidget);
  });

  editorTest('a picture is decoded no larger than the window shows it', note, links: links, (t, h) async {
    await t.pump();
    final image = t.widget<Image>(find.byType(Image, skipOffstage: false).first);
    final window = t.view.physicalSize.width;
    final decoded = (image.image as CappedImage).width!;
    expect(decoded, greaterThanOrEqualTo(120 * t.view.devicePixelRatio));
    expect(decoded, lessThan(window + 512));
    final context = t.element(find.byType(NoteEditor));
    expect(pictureWidth(context, null), greaterThanOrEqualTo(window));
    expect(pictureWidth(context, 9000), pictureWidth(context, null), reason: 'no wider than the window');
  });

  final pasting = FakeLinks()..pasted = ['Pasted image 1.png', 'Scan.pdf'];
  // What isn't text is saved and embedded, one per line.
  editorTest(
    'a paste of images embeds them at the caret; text still pastes as text',
    'Hi there\n',
    (t, h) async {
      String? clip;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        return call.method == 'Clipboard.getData' && clip != null ? {'text': clip} : null;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      final e = h.editor;
      await caretAt(t, e, 2);
      await chord(t, LogicalKeyboardKey.keyV);
      await t.pump();
      expect(e.doc.text, 'Hi there\n\n![[Pasted image 1.png]]\n\n![[Scan.pdf]]\n\n');
      expect(e.doc.blocks.map((b) => b.block.source).join(), e.doc.text);
      clip = 'X';
      await chord(t, LogicalKeyboardKey.keyV);
      await t.pump();
      expect(e.doc.text, contains('![[Scan.pdf]]\n\nX'), reason: 'text wins over files');
      e.insertEmbeds(['Plan'], 0);
      expect(e.doc.text, startsWith('![[Plan]]\n\nHi there'), reason: 'a sidebar drop embeds at its line');
    },
    links: pasting,
    platform: TargetPlatform.macOS,
  );

  final dropping = FakeLinks();
  editorTest(
    'files dropped from another app embed at the drop’s line; text goes in as text',
    'One\n\nTwo\n',
    (t, h) async {
      await t.pump();
      await sendDrop(t, 'drop', pngDrop(t.getCenter(find.text('One', findRichText: true))));
      expect(dropping.attached.single.name, endsWith('.png'));
      expect(h.editor.doc.text, matches(RegExp(r'^One\n\n!\[\[Pasted image \d{14}\.png\]\]\n\nTwo\n$')));
      final start = t.getTopLeft(find.text('One', findRichText: true));
      await sendDrop(t, 'drop', {'x': 1, 'y': start.dy + 1, 'text': 'Hi '});
      expect(h.editor.doc.text, startsWith('Hi One'));
    },
    links: dropping,
  );

  editorTest(
    'a drag from another app marks the line it would land on, and says what it does',
    'One\n\nTwo\n',
    (t, h) async {
      await t.pump();
      final one = t.getRect(find.text('One', findRichText: true));
      expect(await sendDrop(t, 'over', dragAt(one.center, files: 2)), isTrue);
      expect(find.text('Add 2 files to this note'), findsOneWidget);
      final page = t.getRect(find.byType(DropLine));
      final mark = h.editor.dropLine.mark!.shift(page.topLeft);
      expect(mark.center.dy, greaterThan(one.center.dy), reason: 'under the line the pointer is on');
      expect(mark.center.dy, lessThan(t.getRect(find.text('Two', findRichText: true)).center.dy));
      expect(mark.width, greaterThan(100));
      await sendDrop(t, 'over', dragAt(one.center, text: true));
      expect(h.editor.dropLine.mark!.height, greaterThan(mark.height), reason: 'text: a caret');
      await sendDrop(t, 'exit');
      expect(h.editor.dropLine.mark, isNull);
      expect(await sendDrop(t, 'over', dragAt(one.center, files: 0, folders: 1)), isFalse);
    },
    links: FakeLinks(),
  );

  editorTest('several files go in order, one that can’t be shown as a link', 'One\n\nTwo\n', (t, h) async {
    await t.pump();
    final at = t.getCenter(find.text('One', findRichText: true));
    await sendDrop(t, 'drop', filesDrop(at, ['Cat.png', 'Data.zip']));
    await t.pump();
    expect(h.editor.doc.text, 'One\n\n![[Cat.png]]\n\n[[Data.zip]]\n\nTwo\n');
    await t.pump(const Duration(seconds: 6));
  }, links: FakeLinks());

  final slow = FakeLinks();
  editorTest('files that take a while land by their line, moved by typing meanwhile', 'One\n\nTwo\n', (
    t,
    h,
  ) async {
    await t.pump();
    final saved = Completer<void>();
    slow.attachWait = saved.future;
    await sendDrop(t, 'drop', filesDrop(t.getCenter(find.text('Two', findRichText: true)), ['Cat.png']));
    h.document.apply(const DocEdit(0, 0, 'Zero\n\n', TextSel.collapsed(0)));
    saved.complete();
    await t.pump();
    await t.pump();
    expect(h.editor.doc.text, startsWith('Zero\n\nOne\n\nTwo\n\n![[Cat.png]]'));
    await t.pump(const Duration(seconds: 6));
  }, links: slow);

  final closed = FakeLinks();
  editorTest(
    'a note that can’t be changed refuses a drop',
    'One\n',
    (t, h) async {
      await t.pump();
      final at = t.getCenter(find.text('One', findRichText: true));
      expect(await sendDrop(t, 'over', dragAt(at)), isFalse);
      expect(find.text('This vault is read-only'), findsOneWidget);
      await sendDrop(t, 'drop', pngDrop(at));
      expect(closed.attached, isEmpty);
      expect(h.editor.doc.text, 'One\n');
      await t.pump(const Duration(seconds: 6));
    },
    links: closed,
    readOnly: true,
  );

  editorTest('without a link host an embed stays a link', note, (t, h) async {
    expect(find.byType(EmbedView, skipOffstage: false), findsNothing);
  });
}
