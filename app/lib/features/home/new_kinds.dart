import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'new_tile_sketch.dart';

export 'new_tile_sketch.dart' show NewKind;

/// What Home makes; the shell gives them (the library's operations) for a vault that can be
/// written.
typedef HomeActions = ({
  VoidCallback newNote,
  VoidCallback newCanvas,
  VoidCallback newPaper,
  void Function(NoteKind kind) newOfKind,
  VoidCallback newFolder,
});

/// What Home makes, in their order: Home's tiles with room, the + menu's rows on a phone.
List<({NewKind kind, IconData icon, String label, VoidCallback make})> newKinds(HomeActions a) => [
  (kind: NewKind.note, icon: AppIcons.note, label: 'Note', make: a.newNote),
  (kind: NewKind.canvas, icon: AppIcons.canvas, label: 'Canvas', make: a.newCanvas),
  (kind: NewKind.paper, icon: AppIcons.paper, label: 'Paper', make: a.newPaper),
  for (final k in NoteKind.values)
    (
      kind: switch (k) {
        NoteKind.deck => NewKind.flashcards,
        NoteKind.board => NewKind.board,
      },
      icon: k.icon,
      label: k.label,
      make: () => a.newOfKind(k),
    ),
  (kind: NewKind.folder, icon: AppIcons.folder, label: 'Folder', make: a.newFolder),
];
