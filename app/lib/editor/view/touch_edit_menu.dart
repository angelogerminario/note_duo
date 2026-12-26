import 'package:duo_ui/duo_ui.dart';

import '../../design/app_icons.dart';

/// The edit menu where the system has none for the app to show (Android, internal 1353): the
/// app's own menu with the iPhone's items. On the caret: Select, Select All, Paste and the
/// block's (or the table's) actions; on a selection: Cut, Copy, Paste and Select All.
List<FItemGroupMixin> touchEditMenu({
  required bool collapsed,
  required bool inTable,
  required void Function() select,
  required void Function() selectAll,
  required void Function() cut,
  required void Function() copy,
  required void Function() paste,
  required void Function() blockActions,
}) => [
  FItemGroup(
    children: [
      if (collapsed) ...[
        MenuAction(icon: FLucideIcons.textCursor, title: 'Select', onPress: select),
        MenuAction(icon: FLucideIcons.textSelect, title: 'Select All', onPress: selectAll),
        MenuAction(icon: AppIcons.paste, title: 'Paste', onPress: paste),
        MenuAction(
          icon: inTable ? FLucideIcons.table : FLucideIcons.squareDashed,
          title: inTable ? 'Table…' : 'Block…',
          onPress: blockActions,
        ),
      ] else ...[
        MenuAction(icon: AppIcons.cut, title: 'Cut', onPress: cut),
        MenuAction(icon: AppIcons.copy, title: 'Copy', onPress: copy),
        MenuAction(icon: AppIcons.paste, title: 'Paste', onPress: paste),
        MenuAction(icon: FLucideIcons.textSelect, title: 'Select All', onPress: selectAll),
      ],
    ],
  ),
];
