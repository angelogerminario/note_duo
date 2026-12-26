import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import '../services/services.dart' show NoteKind;
import 'app_icons.dart';

/// The icon of a vault item of [kind] (internal DESIGN §5): rows, tabs, menus.
IconData itemIcon(VaultItemKind kind) => switch (kind) {
  VaultItemKind.folder => AppIcons.folder,
  VaultItemKind.note => AppIcons.note,
  VaultItemKind.canvas => AppIcons.canvas,
  VaultItemKind.drawing => AppIcons.drawing,
  VaultItemKind.image => AppIcons.picture,
  VaultItemKind.pdf => AppIcons.pdf,
  VaultItemKind.audio => AppIcons.audio,
  VaultItemKind.video => AppIcons.video,
  VaultItemKind.other => AppIcons.file,
};

/// What a vault item of [kind] is, in a word (a file row's line where a note has its first
/// lines).
String kindLabel(VaultItemKind kind) => switch (kind) {
  VaultItemKind.folder => 'Folder',
  VaultItemKind.note => 'Note',
  VaultItemKind.canvas => 'Canvas',
  VaultItemKind.drawing => 'Drawing',
  VaultItemKind.image => 'Picture',
  VaultItemKind.pdf => 'PDF',
  VaultItemKind.audio => 'Audio',
  VaultItemKind.video => 'Video',
  VaultItemKind.other => 'File',
};

/// How a kind of note looks.
extension NoteKindLook on NoteKind {
  IconData get icon => switch (this) {
    NoteKind.deck => AppIcons.flashcards,
    NoteKind.board => AppIcons.kanban,
  };

  /// Its colour among Home's recent notes.
  Color color(BuildContext context) => switch (this) {
    NoteKind.deck => context.tokens.named.orange,
    NoteKind.board => context.tokens.named.teal,
  };
}

/// What the vault's files are beyond their extension: the [notes] of a kind of their own and the
/// canvases that are [papers].
@immutable
class KindPaths {
  const KindPaths({this.notes = const {}, this.papers = const {}});

  final Map<VaultPath, NoteKind> notes;
  final Set<VaultPath> papers;

  NoteKind? operator [](VaultPath path) => notes[path];

  @override
  bool operator ==(Object other) =>
      other is KindPaths && mapEquals(notes, other.notes) && setEquals(papers, other.papers);

  @override
  int get hashCode => Object.hash(notes.length, papers.length);
}

/// The icon of the vault item at [path]: its kind's, or its own as paper or a kind of note ([NoteKinds]).
IconData pathIcon(BuildContext context, VaultPath path) => pathIconAmong(NoteKinds.of(context), path);

/// [pathIcon] with the vault's [kinds] at hand.
IconData pathIconAmong(KindPaths kinds, VaultPath path) =>
    kinds.papers.contains(path) ? AppIcons.paper : kinds[path]?.icon ?? itemIcon(path.kind);

/// The vault's files of a kind of their own, for their icons ([pathIcon]). The shell puts one over the open vault's pages.
class NoteKinds extends InheritedWidget {
  const NoteKinds({super.key, required this.kinds, required super.child});

  final KindPaths kinds;

  /// The vault's files of a kind (none outside a [NoteKinds]); without [listen], [context]
  /// isn't rebuilt when they change (a list made once, after an await).
  static KindPaths of(BuildContext context, {bool listen = true}) =>
      (listen
              ? context.dependOnInheritedWidgetOfExactType<NoteKinds>()
              : context.getInheritedWidgetOfExactType<NoteKinds>())
          ?.kinds ??
      const KindPaths();

  @override
  bool updateShouldNotify(NoteKinds oldWidget) => kinds != oldWidget.kinds;
}

/// How a vault item is named in lists and tabs: notes and canvases without their extension,
/// other files with it.
String itemTitle(VaultPath path) => switch (path.kind) {
  VaultItemKind.note || VaultItemKind.canvas => path.stem,
  _ => path.name,
};
