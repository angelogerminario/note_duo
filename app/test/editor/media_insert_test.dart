// Images and canvases from the slash menu and the toolbar (internal PARITY B1, B8): each clears
// the `/query`, then embeds what the vault made or the user picked at the caret.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/link_host.dart';
import 'package:note_duo/editor/view/suggestion_menu.dart';
import 'package:vault/vault.dart';

import 'support.dart';

const note = 'Intro\n\n';

Finder get menu => find.byType(SuggestionMenu);

Finder row(String title) => find.descendant(of: menu, matching: find.text(title));

Future<void> slash(WidgetTester t, EditorHarness h, String query) async {
  await caretAt(t, h.editor, note.length);
  await typeKeys(t, h.editor, '/$query');
  await t.pump();
  await t.pump();
}

/// Lets the host's answers (futures) land, then the frames they cause.
Future<void> landed(WidgetTester t) async {
  for (var i = 0; i < 4; i++) {
    await t.pump();
  }
}

void main() {
  editorTest('Image: the picked images embedded where /image was', note, links: FakeLinks(), (t, h) async {
    final links = h.editor.widget.links! as FakeLinks..picked = ['IMG_1.jpeg', 'IMG_2.png'];
    await slash(t, h, 'image');
    expect(row('Picture'), findsOneWidget);
    await t.tap(row('Picture'));
    await landed(t);
    expect(links.picks, 1);
    expect(h.editor.doc.text, isNot(contains('/image')));
    final text = h.editor.doc.text;
    expect(text, contains('![[IMG_1.jpeg]]'));
    expect(
      text.indexOf('![[IMG_1.jpeg]]'),
      lessThan(text.indexOf('![[IMG_2.png]]')),
      reason: 'in the order picked',
    );
    expect(text, startsWith('Intro\n\n![[IMG_1.jpeg]]'));
  });

  editorTest('Camera: the photo embedded where /camera was', note, links: FakeLinks()..camera = true, (
    t,
    h,
  ) async {
    final links = h.editor.widget.links! as FakeLinks..photo = ['Photo 20261211120000.jpg'];
    await slash(t, h, 'camera');
    await t.tap(row('Camera'));
    await landed(t);
    expect(links.photos, 1);
    expect(h.editor.doc.text, 'Intro\n\n![[Photo 20261211120000.jpg]]\n\n', reason: 'as an image goes in');
  });

  editorTest('no camera (a computer): no Camera in the menu or the toolbar', note, links: FakeLinks(), (
    t,
    h,
  ) async {
    await slash(t, h, 'camera');
    expect(row('Camera'), findsNothing);
    await slash(t, h, 'photo');
    expect(row('Picture'), findsOneWidget, reason: 'the library still');
    await t.tap(find.byKey(const ValueKey('toolbar Insert')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('toolbar Table')), findsOneWidget);
    expect(find.byKey(const ValueKey('toolbar Camera')), findsNothing);
  });

  editorTest('without a vault to write to: no Camera, even with a camera', note, (t, h) async {
    await slash(t, h, 'camera');
    expect(row('Camera'), findsNothing);
  });

  editorTest(
    'the toolbar\'s camera (Insert › Take photo) embeds at the caret',
    'Intro word\n\nNext\n',
    links: FakeLinks()..camera = true,
    (t, h) async {
      final links = h.editor.widget.links! as FakeLinks..photo = ['Photo 1.jpg'];
      await caretAt(t, h.editor, 'Intro word\n\n'.length);
      await t.tap(find.byKey(const ValueKey('toolbar Insert')));
      await t.pumpAndSettle(); // the Insert panel rises
      await t.tap(find.byKey(const ValueKey('toolbar Camera')));
      await landed(t);
      expect(links.photos, 1);
      expect(h.editor.doc.text, 'Intro word\n\n![[Photo 1.jpg]]\n\nNext\n');
    },
  );

  editorTest('Image cancelled: the /query is gone, nothing else changes', note, links: FakeLinks(), (
    t,
    h,
  ) async {
    await slash(t, h, 'image');
    await t.tap(row('Picture'));
    await landed(t);
    expect(h.editor.doc.text, note);
  });

  editorTest('New canvas: made, embedded, then opened', note, links: FakeLinks(), (t, h) async {
    final links = h.editor.widget.links! as FakeLinks;
    await slash(t, h, 'canvas');
    expect(row('New Canvas'), findsOneWidget);
    expect(row('Pick Canvas'), findsOneWidget);
    await t.tap(row('New Canvas'));
    await landed(t);
    expect(links.made, [VaultPath('Canvas.canvas')]);
    expect(h.editor.doc.text, startsWith('Intro\n\n![[Canvas.canvas]]'));
    expect(links.openedPaths, [VaultPath('Canvas.canvas')], reason: 'after the embed went in');
  });

  editorTest(
    'Pick canvas: the dialog lists the vault\'s canvases; one picked goes in',
    note,
    links: FakeLinks(),
    (t, h) async {
      (h.editor.widget.links! as FakeLinks).canvases = const [
        LinkSuggestion('Board', 'Board.canvas', detail: 'Plans'),
        LinkSuggestion('Map', 'Map.canvas'),
      ];
      await slash(t, h, 'canvas');
      await t.tap(row('Pick Canvas'));
      await t.pumpAndSettle();
      expect(find.text('Board'), findsOneWidget);
      expect(find.text('Plans'), findsOneWidget, reason: 'its folder');
      expect(find.text('Map'), findsOneWidget);
      await t.tap(find.text('Map'));
      await t.pumpAndSettle();
      expect(find.text('Board'), findsNothing, reason: 'the dialog closed');
      expect(h.editor.doc.text, startsWith('Intro\n\n![[Map.canvas]]'));
    },
  );

  editorTest('Pick canvas closed: nothing goes in', note, links: FakeLinks(), (t, h) async {
    (h.editor.widget.links! as FakeLinks).canvases = const [LinkSuggestion('Board', 'Board.canvas')];
    await slash(t, h, 'canvas');
    await t.tap(row('Pick Canvas'));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Board'), findsNothing);
    expect(h.editor.doc.text, note);
  });

  editorTest('without a vault to write to: no Image, no canvases; never a Drawing', note, (t, h) async {
    await slash(t, h, 'image');
    expect(row('Picture'), findsNothing);
    for (final query in ['canvas', 'draw']) {
      await slash(t, h, query);
      expect(row('New Canvas'), findsNothing);
      expect(row('Pick Canvas'), findsNothing);
      expect(row('Drawing'), findsNothing);
    }
  });

  editorTest('Drawing stays out of the menu (no drawings in the app)', note, links: FakeLinks(), (
    t,
    h,
  ) async {
    await slash(t, h, 'draw');
    expect(row('Drawing'), findsNothing);
    expect(row('New Canvas'), findsOneWidget, reason: 'its keywords say draw too');
  });

  editorTest(
    'the toolbar\'s image button (Insert › Image) embeds at the caret',
    'Intro word\n\nNext\n',
    links: FakeLinks(),
    (t, h) async {
      final links = h.editor.widget.links! as FakeLinks..picked = ['Photo.jpeg'];
      await caretAt(t, h.editor, 'Intro word\n\n'.length);
      await t.tap(find.byKey(const ValueKey('toolbar Insert')));
      await t.pumpAndSettle(); // the Insert panel rises
      await t.tap(find.byKey(const ValueKey('toolbar Picture')));
      await landed(t);
      expect(links.picks, 1);
      expect(h.editor.doc.text, 'Intro word\n\n![[Photo.jpeg]]\n\nNext\n');
    },
  );

  editorTest('without a vault to write to the image button is off', 'Intro\n', (t, h) async {
    await caretAt(t, h.editor, 3);
    await t.tap(find.byKey(const ValueKey('toolbar Insert')));
    await t.pumpAndSettle(); // the Insert panel rises
    await t.tap(find.byKey(const ValueKey('toolbar Picture')));
    await landed(t);
    expect(h.editor.doc.text, 'Intro\n');
  });
}
