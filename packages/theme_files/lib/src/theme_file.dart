import 'dart:convert';

import 'theme_doc.dart';

// Theme files (Export Theme…, Import Theme…) and the themes a vault keeps
// (`.noteduo/themes.json`): FILE_FORMATS.md "Themes".

const themeFormat = 'noteduo-theme';
const themeFormatVersion = 1;

/// [doc] as a theme file's JSON: the format, its version, then what it sets.
Map<String, Object?> themeFileJson(ThemeDoc doc) => {
  'format': themeFormat,
  'version': themeFormatVersion,
  ...doc.toJson(),
};

/// [doc] as a theme file's text: pretty-printed, keys sorted, as `.noteduo/*.json`.
String themeFileText(ThemeDoc doc) =>
    '${const JsonEncoder.withIndent('  ').convert(_sorted(themeFileJson(doc)))}\n';

Object? _sorted(Object? json) => switch (json) {
  final Map<String, Object?> map => {for (final key in map.keys.toList()..sort()) key: _sorted(map[key])},
  final List<Object?> list => [for (final v in list) _sorted(v)],
  _ => json,
};

/// The theme a file holds. [name] when the file has none (the file's name or the link's); [source]
/// where it came from, when the file doesn't say. A [FormatException] saying what is wrong otherwise.
ThemeDoc readThemeFile(String text, {String? name, String? source}) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('{')) throw const FormatException('This isn’t a Note Duo theme.');
  final Object? json;
  try {
    json = jsonDecode(trimmed);
  } on FormatException {
    throw const FormatException('This file isn’t valid JSON.');
  }
  if (json is! Map || (json['format'] != themeFormat && json['light'] is! Map)) {
    throw const FormatException('This isn’t a Note Duo theme.');
  }
  final doc = ThemeDoc.fromJson(json);
  if (doc.light.isEmpty && doc.dark.isEmpty) throw const FormatException('This theme has no colors.');
  return doc.copyWith(name: doc.name ?? name, source: doc.source ?? source);
}

/// An id for a theme named [name]: lowercase letters, digits and `-`, not one of [taken]
/// (`-2`, `-3` … after it).
String themeId(String name, Iterable<String> taken) {
  final base = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  final stem = base.isEmpty ? 'theme' : base;
  final used = taken.toSet();
  var id = stem;
  for (var n = 2; used.contains(id); n++) {
    id = '$stem-$n';
  }
  return id;
}

/// A file name for [doc]'s export: its name and `.theme.json`.
String themeFileName(ThemeDoc doc) {
  final name = (doc.name ?? 'Theme').replaceAll(RegExp(r'[/\\:*?"<>|\s]+'), ' ').trim();
  return '${name.isEmpty ? 'Theme' : name}.theme.json';
}

/// The themes imported into a vault (`.noteduo/themes.json`), by id.
final class VaultThemes {
  const VaultThemes([this.themes = const {}]);

  final Map<String, ThemeDoc> themes;

  /// This with [doc] kept as [id] (in place of one by that id).
  VaultThemes withTheme(String id, ThemeDoc doc) => VaultThemes({...themes, id: doc});

  VaultThemes without(String id) => VaultThemes({...themes}..remove(id));

  Map<String, Object?> toJson() => {
    'themes': {for (final e in themes.entries) e.key: themeFileJson(e.value)},
    'version': 1,
  };

  /// Read leniently: a theme that isn't an object, or has no colours, is left out.
  factory VaultThemes.fromJson(Object? json) {
    final themes = json is Map ? json['themes'] : null;
    return VaultThemes({
      if (themes is Map)
        for (final e in themes.entries)
          if (e.key is String && e.value is Map)
            if (ThemeDoc.fromJson(e.value) case final doc when doc.light.isNotEmpty || doc.dark.isNotEmpty)
              e.key as String: doc,
    });
  }
}
