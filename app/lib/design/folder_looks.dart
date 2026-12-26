import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:vault/vault.dart';

import 'app_icons.dart';
import 'lucide_names.g.dart';

// How a folder's look (FILE_FORMATS.md, "Folder looks") is drawn: its Lucide icon by name, its
// colour by name or hex.

/// The named colours a folder can take, in the order the picker shows them, with their labels.
const folderColors = [
  ('red', 'Red'),
  ('orange', 'Orange'),
  ('yellow', 'Yellow'),
  ('green', 'Green'),
  ('teal', 'Teal'),
  ('cyan', 'Cyan'),
  ('blue', 'Blue'),
  ('purple', 'Purple'),
  ('gray', 'Gray'),
];

/// What the icon picker offers first while nothing is searched: icons folders often want.
const suggestedFolderIcons = [
  'folder', 'folder-open', 'folder-heart', 'folder-code', 'folder-git-2', 'folder-lock', //
  'folder-archive', 'archive', 'inbox', 'book', 'book-open', 'notebook', 'notebook-pen', 'library',
  'graduation-cap', 'school', 'briefcase', 'building-2', 'house', 'user', 'users', 'heart', 'star',
  'bookmark', 'flag', 'calendar', 'clock', 'lightbulb', 'sparkles', 'rocket', 'target', 'trophy',
  'code', 'terminal', 'database', 'globe', 'map', 'plane', 'car', 'camera', 'image', 'music', 'film',
  'gamepad-2', 'palette', 'pen-tool', 'paperclip', 'file-text', 'list-todo', 'square-check-big',
  'shopping-cart', 'wallet', 'dumbbell', 'utensils', 'coffee', 'leaf', 'tree-pine', 'mountain', 'sun',
  'moon', 'cloud', 'brain', 'flask-conical', 'microscope', 'stethoscope', 'baby', 'dog', 'cat',
];

/// The icon [look] names, or the folder's; an unknown name is the folder's too.
IconData folderIcon(FolderLook? look) => lucideIcons[look?.icon] ?? AppIcons.folder;

/// The colour [look] names (in this brightness's shade), or its `#RRGGBB`; null: the row's own.
Color? folderColor(FolderLook? look, NamedColors named) => switch (look?.color) {
  null => null,
  final String c =>
    namedFolderColor(c, named) ??
        switch (parseHex(c)) {
          final int rgb => Color(0xFF000000 | rgb),
          null => null,
        },
};

/// One of [folderColors] by name.
Color? namedFolderColor(String name, NamedColors named) => switch (name.toLowerCase()) {
  'red' => named.red,
  'orange' => named.orange,
  'yellow' => named.yellow,
  'green' => named.green,
  'teal' => named.teal,
  'cyan' => named.cyan,
  'blue' => named.blue,
  'purple' => named.purple,
  'gray' || 'grey' => named.gray,
  _ => null,
};

/// Whether names [a] and [b] are the same icon (an old name and its new one are).
bool sameIcon(String? a, String? b) => a == b || (a != null && lucideIcons[a] == lucideIcons[b]);

/// The icons whose name (or an old name) has every word of [query], A–Z, the ones whose name
/// starts with it first.
List<String> searchIcons(String query) {
  final words = query.trim().toLowerCase().split(RegExp(r'[\s-]+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return lucideIconNames;
  bool has(String name) {
    final all = '$name ${lucideAliases[name] ?? ''}';
    return words.every(all.contains);
  }

  final found = lucideIconNames.where(has).toList();
  final first = words.first;
  return [...found.where((n) => n.startsWith(first)), ...found.where((n) => !n.startsWith(first))];
}
