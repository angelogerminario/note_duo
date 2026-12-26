import 'package:vault/vault.dart';

import '../workspace/workspace.dart';

/// What a tab can show, and what the shell asks about it (internal 1735). Its page, header buttons and
/// menu rows are `switch`es over the destination where they are drawn.
enum PageKind {
  home,

  /// A note, a deck of flashcards or a board.
  note(finds: true, namesItself: true),
  canvas(finds: true, drawsFromEdge: true),
  pdf(finds: true, drawsFromEdge: true),

  /// An image or an SVG.
  picture,

  /// Any other file.
  file,
  tag(namesItself: true),
  trash(namesItself: true);

  const PageKind({this.finds = false, this.namesItself = false, this.drawsFromEdge = false});

  /// It has find in this page.
  final bool finds;

  /// It shows its name large: a phone's title waits for it to scroll away, a computer's path leaves it out.
  final bool namesItself;

  /// It draws from the screen's left edge: no `BackEdge` there.
  final bool drawsFromEdge;

  static PageKind of(Destination destination) => switch (destination) {
    HomeDestination() => home,
    NoteDestination() => note,
    CanvasDestination() => canvas,
    FileDestination(:final path) => switch (path.kind) {
      VaultItemKind.pdf => pdf,
      VaultItemKind.image || VaultItemKind.drawing => picture,
      _ => file,
    },
    TagDestination() => tag,
    TrashDestination() => trash,
  };
}
