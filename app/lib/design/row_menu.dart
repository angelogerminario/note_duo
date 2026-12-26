import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import 'item_icons.dart';

/// Makes the menu of the vault's file at a path; [context] is the row's.
typedef VaultRowMenu = List<FItemGroupMixin> Function(BuildContext context, VaultPath path);

/// The files list's menu for the rows of other pages (Home's recent notes, a tag's page), which
/// belong to features of their own. The app puts one over its pages.
class RowMenus extends InheritedWidget {
  const RowMenus({super.key, required this.menu, required super.child});

  final VaultRowMenu menu;

  @override
  bool updateShouldNotify(RowMenus oldWidget) => false;
}

/// [child], the note at [path], with the files list's menu.
class RowMenu extends StatelessWidget {
  const RowMenu({super.key, required this.path, required this.title, required this.child});

  final VaultPath path;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final menus = context.getInheritedWidgetOfExactType<RowMenus>();
    if (menus == null) return child;
    final folder = path.parent;
    return AppContextMenu(
      menuOf: () => menus.menu(context, path),
      subject: MenuSubject(
        icon: IconTheme.merge(
          data: IconThemeData(size: 22 * context.tokens.scaling),
          child: Icon(pathIcon(context, path)),
        ),
        title: title,
        about: () => folder == null || folder.isRoot ? 'Vault root' : folder.value,
      ),
      child: child,
    );
  }
}
