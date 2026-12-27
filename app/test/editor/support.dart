import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart' show FScaffold;
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:note_duo/editor/model/editor_link.dart';
import 'package:note_duo/editor/model/text_sel.dart';
import 'package:note_duo/editor/view/link_host.dart';
import 'package:note_duo/editor/view/note_editor.dart';
import 'package:vault/vault.dart';

/// A note's editor on a vault in memory, in the app's theme.
final class EditorHarness {
  EditorHarness(this.tester, this.vault, this.fs, this.document);

  final WidgetTester tester;
  final Vault vault;
  final MemoryFileSystem fs;
  final NoteDocument document;
  final scroll = ScrollController();

  static final path = VaultPath('Note.md');

  NoteEditorState get editor => tester.state<NoteEditorState>(find.byType(NoteEditor));

  /// What the file holds now.
  Future<String> file() async => utf8.decode(await fs.read(path.toString()));

  /// Takes the editor down and stops the vault's watcher (fake time must end with no timer).
  Future<void> end() async {
    await tester.pumpWidget(const SizedBox());
    document.dispose();
    // forui's tappables hold their pressed look 100 ms after a tap (a timer).
    await tester.pump(const Duration(milliseconds: 300));
    vault.stopWatching();
    scroll.dispose();
  }
}

/// A widget test with an editor on [text]; the harness is taken down after [body].
void editorTest(
  String description,
  String text,
  Future<void> Function(WidgetTester t, EditorHarness h) body, {
  bool readOnly = false,
  TargetPlatform? platform,
  LinkHost? links,
  List<Override> overrides = const [],
  Widget Function(Widget editor)? wrap,
}) {
  testWidgets(description, (t) async {
    if (platform != null) debugDefaultTargetPlatformOverride = platform;
    final fs = MemoryFileSystem();
    await fs.write(EditorHarness.path.toString(), utf8.encode(text));
    final vault = Vault(fs, pollInterval: const Duration(days: 1));
    final document = NoteDocument(
      vault: vault,
      path: EditorHarness.path,
      text: await vault.readText(EditorHarness.path),
      readOnly: readOnly,
    );
    final h = EditorHarness(t, vault, fs, document);
    await t.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: NoteDuoApp(
          // As in the app, the page runs under the keyboard (the editor makes its own room).
          home: FScaffold(
            childPad: false,
            resizeToAvoidBottomInset: false,
            child: (wrap ?? (e) => e)(NoteEditor(document: document, controller: h.scroll, links: links)),
          ),
        ),
      ),
    );
    await t.pump();
    try {
      await body(t, h);
    } finally {
      await h.end();
      debugDefaultTargetPlatformOverride = null;
    }
  });
}

Future<void> tapText(WidgetTester t, String text) async {
  await t.tap(find.text(text, findRichText: true));
  await t.pump();
}

/// Focuses the editor (by tapping it) and puts the caret at [offset].
Future<void> caretAt(WidgetTester t, NoteEditorState e, int offset) async {
  if (!e.ime.attached) {
    await t.tap(find.byType(NoteEditor));
    await t.pump();
  }
  e.select(TextSel.collapsed(offset));
  await t.pump();
}

/// What the keyboard holds now.
TextEditingValue keyboard(NoteEditorState e) => e.ime.currentTextEditingValue!;

Future<void> send(WidgetTester t, NoteEditorState e, TextEditingDelta delta) async {
  e.ime.updateEditingValueWithDeltas([delta]);
  await t.pump();
}

TextEditingDeltaInsertion insert(NoteEditorState e, String text) {
  final v = keyboard(e);
  final at = v.selection.baseOffset;
  return TextEditingDeltaInsertion(
    oldText: v.text,
    textInserted: text,
    insertionOffset: at,
    selection: TextSelection.collapsed(offset: at + text.length),
    composing: TextRange.empty,
  );
}

TextEditingDeltaDeletion backspace(NoteEditorState e) {
  final v = keyboard(e);
  final at = v.selection.baseOffset;
  return TextEditingDeltaDeletion(
    oldText: v.text,
    deletedRange: TextRange(start: at - 1, end: at),
    selection: TextSelection.collapsed(offset: at - 1),
    composing: TextRange.empty,
  );
}

/// ⌘[key] (⇧⌘ with [shift]).
Future<void> chord(WidgetTester t, LogicalKeyboardKey key, {bool shift = false}) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
  if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await t.sendKeyEvent(key);
  if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
  await t.pump();
}

/// Types [text] one keystroke at a time.
Future<void> typeKeys(WidgetTester t, NoteEditorState e, String text) async {
  for (final ch in text.split('')) {
    await send(t, e, insert(e, ch));
  }
}

/// Links that open nothing (recorded) and preview or embed made-up notes and files.
base class FakeLinks implements LinkHost {
  final opened = <(LinkTarget, bool)>[];

  /// What [pasteFiles] saves: the pasteboard's images and files, as link texts.
  List<String> pasted = const [];

  @override
  Future<bool> canPasteFiles() async => pasted.isNotEmpty;

  @override
  Future<List<String>> pasteFiles() async => pasted;

  /// What [attach] got: files dropped from another app.
  final attached = <OutsideFile>[];

  @override
  Future<ImportResult> attach(List<OutsideFile> files) async {
    attached.addAll(files);
    await attachWait;
    return (added: [for (final f in files) VaultPath(f.name)], failed: const <String>[], error: null, skipped: 0);
  }

  /// How long saving takes.
  Future<void>? attachWait;

  /// What [pickImages] picks, as link texts; how many times it was asked.
  List<String> picked = const [];
  int picks = 0;

  @override
  Future<List<String>> pickImages() async {
    picks++;
    return picked;
  }

  /// Whether the device has a camera; what [takePhoto] takes, as link texts, and how often.
  bool camera = false;
  List<String> photo = const [];
  int photos = 0;

  @override
  bool get hasCamera => camera;

  @override
  Future<List<String>> takePhoto() async {
    photos++;
    return photo;
  }

  /// The canvases [newCanvas] made, and those [suggestCanvases] lists.
  final made = <VaultPath>[];
  List<LinkSuggestion> canvases = const [];

  @override
  Future<VaultPath?> newCanvas() async {
    final path = VaultPath(made.isEmpty ? 'Canvas.canvas' : 'Canvas ${made.length}.canvas');
    made.add(path);
    return path;
  }

  @override
  Future<List<LinkSuggestion>> suggestCanvases(String query) async => [
    for (final c in canvases)
      if (c.title.toLowerCase().contains(query.toLowerCase())) c,
  ];

  /// The files [openPath] opened.
  final openedPaths = <VaultPath>[];

  @override
  Future<void> openPath(VaultPath path) async => openedPaths.add(path);

  /// What `[[` and `#` suggest.
  List<LinkSuggestion> notes = const [];
  List<LinkSuggestion> tags = const [];

  @override
  Future<List<LinkSuggestion>> suggestLinks(String query) async => [
    for (final n in notes)
      if (n.title.toLowerCase().contains(query.toLowerCase())) n,
  ];

  @override
  Future<List<LinkSuggestion>> suggestTags(String query) async => [
    for (final t in tags)
      if (t.insert.contains(query)) t,
  ];

  @override
  Future<String> linkTextOf(VaultPath path) async => path.kind == VaultItemKind.note ? path.stem : path.name;

  @override
  Future<void> open(
    LinkTarget target, {
    LinkPlace place = LinkPlace.here,
    Rect? Function()? link,
  }) async {
    opened.add((target, place == LinkPlace.newTab));
    places.add(place);
  }

  /// Where each of [opened] was to open; whether the page has room for two sides.
  final places = <LinkPlace>[];
  bool room = false;

  @override
  bool get hasRoomBeside => room;

  /// The targets no note answers to, and each question asked.
  Set<String> gone = const {};
  final asked = <Set<String>>[];

  /// The vault's files changed, to who listens.
  void Function() change = () {};

  @override
  Future<Set<String>> missing(Set<String> targets) async {
    asked.add(targets);
    return targets.intersection(gone);
  }

  @override
  Stream<void> get changes => Stream.multi((to) => change = () => to.add(null));

  @override
  Future<LinkPreview> preview(LinkTarget target) async =>
      const LinkPreview('Other', text: '# Other\n\nIts **first** line\n');

  @override
  Future<EmbedContent> embed(LinkTarget target) async => switch (target) {
    WikiLinkTarget(:final target) when target.target.endsWith('.png') => ImageEmbed(
      target.target,
      bytes: png,
    ),
    WikiLinkTarget(:final target) when target.target.endsWith('.pdf') => FileEmbed(
      target.target,
      FileEmbedKind.pdf,
    ),
    WikiLinkTarget(:final target) when target.target == 'Other' => const NoteEmbed(
      'Other',
      '# Other\n\nEmbedded **text**\n',
    ),
    _ => const MissingEmbed('Nothing'),
  };
}

/// A 1×1 PNG.
final png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);
