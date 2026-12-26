import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import 'library_operations.dart';

/// What can be made in [folder]: a note, canvas, paper, deck, board or folder. The same for the
/// Files header's + (the vault's root) and a folder's New.
List<MenuAction> newItems(BuildContext context, WidgetRef ref, VaultPath folder) {
  MenuAction make(String key, IconData icon, String title, VoidCallback onPress) => MenuAction(
    key: Key('menu-new-$key'),
    icon: icon,
    title: title,
    onPress: onPress,
  );
  return [
    make('note', AppIcons.note, 'Note', () => newNote(context, ref, folder: folder)),
    make('canvas', AppIcons.canvas, 'Canvas', () => newCanvas(context, ref, folder: folder)),
    make(
      'paper',
      AppIcons.paper,
      'Paper',
      () => newCanvas(context, ref, folder: folder, paper: true),
    ),
    for (final k in NoteKind.values)
      make(k.id, k.icon, k.label, () => newOfKind(context, ref, k, folder: folder)),
    make('folder', AppIcons.folder, 'Folder', () => newFolder(context, ref, folder)),
  ];
}
