import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';

/// The icon of a page in tabs and history menus (internal DESIGN §5); flashcards, a Kanban board and
/// paper have their own.
IconData destinationIcon(BuildContext context, Destination destination) => switch (destination) {
  HomeDestination() => AppIcons.home,
  TagDestination() => AppIcons.tag,
  TrashDestination() => AppIcons.trash,
  NoteDestination(:final path) || CanvasDestination(:final path) => pathIcon(context, path),
  FileDestination(:final path) => itemIcon(path.kind),
};
