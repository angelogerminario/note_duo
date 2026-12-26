import 'dart:convert';

import 'vault_path.dart';

/// A folder's look in the app: an icon and a colour (FILE_FORMATS.md, "Folder looks"), kept in
/// a hidden file in the folder ([fileName]) so it travels with it wherever it moves.
final class FolderLook {
  const FolderLook({this.icon, this.color, this.extra = const {}});

  /// The look file in each customized folder.
  static const fileName = '.noteduo-folder.json';

  static const version = 1;

  /// No icon, no colour: the plain folder.
  static const none = FolderLook();

  /// A Lucide icon's name as on lucide.dev (`book-open`); null: the folder icon.
  final String? icon;

  /// A named colour (`blue`) or `#RRGGBB`; null: the default colour.
  final String? color;

  /// Keys this app doesn't know (a newer one's), kept when the file is written again.
  final Map<String, Object?> extra;

  /// Nothing to keep: the file is deleted.
  bool get isEmpty => icon == null && color == null && extra.isEmpty;

  FolderLook withIcon(String? icon) => FolderLook(icon: icon, color: color, extra: extra);

  FolderLook withColor(String? color) => FolderLook(icon: icon, color: color, extra: extra);

  /// The look [text] spells; [none] for anything that isn't a JSON object.
  static FolderLook decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      return none;
    }
    if (json is! Map<String, Object?>) return none;
    String? text_(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;
    return FolderLook(
      icon: text_(json['icon']),
      color: text_(json['color']),
      extra: {
        for (final MapEntry(:key, :value) in json.entries)
          if (key != 'version' && key != 'icon' && key != 'color') key: value,
      },
    );
  }

  Map<String, Object?> toJson() => {'version': version, 'icon': ?icon, 'color': ?color, ...extra};

  /// Where [folder]'s look is kept.
  static VaultPath fileOf(VaultPath folder) =>
      VaultPath(folder.isRoot ? fileName : '${folder.value}/$fileName');

  /// Whether [path] is a folder's look file (in a folder that isn't hidden).
  static bool isFile(VaultPath path) {
    final parts = path.components;
    return parts.length > 1 &&
        parts.last == fileName &&
        !parts.take(parts.length - 1).any((c) => c.startsWith('.'));
  }

  @override
  bool operator ==(Object other) =>
      other is FolderLook &&
      other.icon == icon &&
      other.color == color &&
      jsonEncode(other.extra) == jsonEncode(extra);

  @override
  int get hashCode => Object.hash(icon, color, extra.length);

  @override
  String toString() => 'FolderLook(icon: $icon, color: $color)';
}
