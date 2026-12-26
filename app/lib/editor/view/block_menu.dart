import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart' show IconData, SingleActivator;
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/app_icons.dart';
import 'editor_actions.dart' show moveBlockDownKey, moveBlockUpKey;
import 'editor_names.dart';

/// The block actions (internal PARITY B3, part) on the block at the caret: select it, turn it into
/// another kind, move, duplicate or delete it. Each runs through `EditEngine`.
List<FItemGroupMixin> blockMenu(void Function(EditCommand command) run) {
  MenuAction item(String label, IconData icon, EditCommand command, {SingleActivator? keys}) =>
      MenuAction(icon: icon, title: label, shortcut: keys == null ? null : shortcutLabel(keys), onPress: () => run(command));
  return [
    FItemGroup(
      children: [
        item('Select Block', FLucideIcons.textSelect, const SelectBlock()),
        MenuSubmenu(
          icon: FLucideIcons.repeat2,
          title: 'Turn Into',
          submenu: [
            FItemGroup(
              children: [
                for (final kind in EditorName.kinds) item(kind.label, kind.icon, TurnInto(kind.block!)),
              ],
            ),
          ],
        ),
      ],
    ),
    FItemGroup(
      children: [
        item('Move Up', FLucideIcons.arrowUp, const MoveBlockUp(), keys: moveBlockUpKey),
        item('Move Down', FLucideIcons.arrowDown, const MoveBlockDown(), keys: moveBlockDownKey),
        item('Duplicate', AppIcons.duplicate, const DuplicateBlock()),
      ],
    ),
    FItemGroup(
      children: [
        MenuAction(
          icon: AppIcons.delete,
          title: 'Delete',
          destructive: true,
          onPress: () => run(const DeleteBlock()),
        ),
      ],
    ),
  ];
}
