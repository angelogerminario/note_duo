import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart' show SlashItem;

import '../editor/editor.dart';

/// Which of the editor's names can be pressed now, in the note being typed in (a bit each): what the
/// Format menu is made of, so typing builds it only when one of them turns grey.
int formatsNow(EditorBar? bar) {
  final look = bar?.look.value;
  if (look == null || !look.focused) return 0;
  return EditorName.values.fold(0, (bits, name) => look.can(name) ? bits | 1 << name.index : bits);
}

/// The menu bar's Format: the toolbar's groups, words and order, on [bar]'s note; grey what can't be
/// pressed ([formatsNow]).
List<PlatformMenuItem> formatMenu(EditorBar? bar, int now) {
  bool can(EditorName name) => now & 1 << name.index != 0;
  PlatformMenuItem item(EditorName name) => PlatformMenuItem(
    label: name.label,
    shortcut: _menuKeys(name),
    onSelected: can(name) ? () => bar?.press(name) : null,
  );
  PlatformMenuItem insert(EditorName name) {
    final kinds = switch (name) {
      EditorName.date || EditorName.callout when bar != null && can(name) => bar.offered(name),
      _ => const <SlashItem>[],
    };
    if (kinds.isEmpty) return item(name);
    return PlatformMenu(
      label: name.label,
      menus: [
        for (final kind in kinds)
          PlatformMenuItem(label: calloutName(kind), onSelected: () => bar?.insert(kind)),
      ],
    );
  }

  PlatformMenuItemGroup group(Iterable<EditorName> names, [PlatformMenuItem Function(EditorName)? make]) =>
      PlatformMenuItemGroup(members: [for (final name in names) (make ?? item)(name)]);

  return [
    PlatformMenu(label: 'Heading', menus: [group(EditorName.headings)]),
    PlatformMenu(label: 'List', menus: [group(EditorName.lists.take(4)), group(EditorName.lists.skip(4))]),
    group(EditorName.styles),
    PlatformMenu(
      label: 'Insert',
      menus: [
        for (final (_, names) in insertGroups)
          group(
            bar == null ? names.where((name) => name != EditorName.camera) : insertsOf(bar, names),
            insert,
          ),
      ],
    ),
  ];
}

/// The keys shown beside [name]: not a bare Tab, which a menu would take from every field.
SingleActivator? _menuKeys(EditorName name) => switch (name.keys) {
  final keys? when keys.meta || keys.control => keys,
  _ => null,
};
