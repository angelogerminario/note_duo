import 'dart:convert';

import 'vault_path.dart';
import 'vault_types.dart';
import 'writing_guide.dart';

/// `.noteduo/vault.json`: settings that travel with the vault (FILE_FORMATS.md).
final class VaultConfig {
  const VaultConfig({
    this.formatVersion = currentFormatVersion,
    this.attachmentFolder = './attachments',
    this.drawingFolder = 'attachments/drawings',
    this.newNoteFolder = '',
    this.dailyNoteFolder = 'Daily',
    this.dailyNoteFormat = 'YYYY-MM-DD',
    this.scratchpadPath = 'Scratchpad.md',
    this.writingGuide = true,
    this.extra = const {},
  });

  /// Bump when the on-disk layout changes; [migrateConfig] upgrades older vaults.
  static const currentFormatVersion = 1;
  static const fileName = 'vault';

  final int formatVersion;

  /// Where pasted images and files go: `./name` a folder next to each note (Obsidian's "In
  /// subfolder under current folder"; the default, `./attachments`), `./` the note's own
  /// folder, anything else a folder from the vault root ([attachmentFolderFor]).
  final String attachmentFolder;

  /// Where drawing files go.
  final String drawingFolder;

  /// Where new notes go by default (`''` = the root).
  final String newNoteFolder;
  final String dailyNoteFolder;

  /// Daily note file names: `YYYY`, `MM`, `DD`, `ddd` (Mon), `dddd` (Monday).
  final String dailyNoteFormat;

  /// The note pinned to Home as the scratchpad.
  final String scratchpadPath;

  /// Whether the app keeps its writing guide in the vault ([WritingGuide]). Written only when it is off.
  final bool writingGuide;

  /// Keys this version doesn't know (written by a later app or by hand): kept on save.
  final Map<String, Object?> extra;

  static const _known = {
    'formatVersion', 'attachmentFolder', 'drawingFolder', 'newNoteFolder', 'dailyNoteFolder',
    'dailyNoteFormat', 'scratchpadPath', 'writingGuide',
  };

  /// Missing keys take the defaults, so older and hand-edited files still load.
  factory VaultConfig.fromJson(Map<String, Object?> json) {
    const d = VaultConfig();
    String s(String key, String fallback) => json[key] is String ? json[key]! as String : fallback;
    // The settings come with the vault, from whoever wrote them: no new files in `.git` or `.noteduo`.
    String at(String key, String fallback) => switch (s(key, fallback)) {
      final path when _isHidden(path) => fallback,
      final path => path,
    };
    return VaultConfig(
      formatVersion: _version(json['formatVersion']),
      // The old default, one folder at the root, is now one next to each note (internal 1227).
      attachmentFolder: switch (at('attachmentFolder', d.attachmentFolder)) {
        'attachments' => d.attachmentFolder,
        final a => a,
      },
      drawingFolder: at('drawingFolder', d.drawingFolder),
      newNoteFolder: at('newNoteFolder', d.newNoteFolder),
      dailyNoteFolder: at('dailyNoteFolder', d.dailyNoteFolder),
      dailyNoteFormat: s('dailyNoteFormat', d.dailyNoteFormat),
      scratchpadPath: at('scratchpadPath', d.scratchpadPath),
      writingGuide: json['writingGuide'] != false,
      extra: {
        for (final e in json.entries)
          if (!_known.contains(e.key)) e.key: e.value,
      },
    );
  }

  static int _version(Object? value) => value is num && value.isFinite ? value.toInt() : 0;

  static bool _isHidden(String path) => switch (VaultPath.tryParse(path)) {
    // `git~1` is what Windows also calls `.git`.
    final p? => p.isHidden || p.components.any((c) => RegExp(r'^git~\d+$', caseSensitive: false).hasMatch(c)),
    null => false,
  };

  /// The config with the folders given changed (Settings → Folders), each made a path inside the
  /// vault as typed: `Notes/` is `Notes`, and one that leaves the vault (`../x`) or is blank is the
  /// root (`''`). The attachment folder keeps a leading `./` (next to each note: `./Assets/` is
  /// `./Assets`, `.` is `./`).
  VaultConfig withFolders({String? newNoteFolder, String? attachmentFolder, String? drawingFolder}) {
    String clean(String? typed, String current) =>
        typed == null || _isHidden(typed.trim()) ? current : VaultPath.tryParse(typed.trim())?.value ?? '';
    String cleanAttachments(String? typed) {
      final t = typed?.trim();
      if (t == null || _isHidden(t)) return this.attachmentFolder;
      if (t != '.' && !t.startsWith('./')) return clean(t, this.attachmentFolder);
      final rest = VaultPath.tryParse(t.substring(1));
      return rest == null ? './' : './${rest.value}';
    }

    return VaultConfig(
      formatVersion: formatVersion,
      attachmentFolder: cleanAttachments(attachmentFolder),
      drawingFolder: clean(drawingFolder, this.drawingFolder),
      newNoteFolder: clean(newNoteFolder, this.newNoteFolder),
      dailyNoteFolder: dailyNoteFolder,
      dailyNoteFormat: dailyNoteFormat,
      scratchpadPath: scratchpadPath,
      writingGuide: writingGuide,
      extra: extra,
    );
  }

  VaultConfig withWritingGuide({required bool on}) =>
      VaultConfig.fromJson({...toJson(), 'writingGuide': on});

  /// The folder a file pasted or dropped into [file] (a note, a canvas) goes to, by
  /// [attachmentFolder]: next to [file] for `./…` (the root's for no file), else from the root.
  VaultPath attachmentFolderFor(VaultPath? file) {
    final a = attachmentFolder;
    if (a != '.' && !a.startsWith('./')) return VaultPath.tryParse(a) ?? VaultPath.root;
    final beside = file?.parent ?? VaultPath.root;
    final rest = VaultPath.tryParse(a.substring(1));
    return rest == null || rest.isRoot ? beside : beside.child(rest.value) ?? beside;
  }

  /// The daily note of [day]: [dailyNoteFormat] in [dailyNoteFolder] (a `/` in the format makes
  /// folders, as in Obsidian).
  VaultPath dailyNoteOf(DateTime day) {
    String two(int v) => v.toString().padLeft(2, '0');
    final name = dailyNoteFormat.replaceAllMapped(
      RegExp('YYYY|MM|DD|dddd|ddd'),
      (m) => switch (m[0]!) {
        'YYYY' => day.year.toString().padLeft(4, '0'),
        'MM' => two(day.month),
        'DD' => two(day.day),
        'dddd' => _weekdays[day.weekday - 1],
        _ => _weekdays[day.weekday - 1].substring(0, 3),
      },
    );
    final folder = VaultPath.tryParse(dailyNoteFolder) ?? VaultPath.root;
    final note = VaultPath.tryParse(folder.isRoot ? '$name.md' : '${folder.value}/$name.md');
    return note == null || _isHidden(note.value)
        ? VaultPath('${day.year}-${two(day.month)}-${two(day.day)}.md')
        : note;
  }

  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  Map<String, Object?> toJson() => {
        ...extra,
        'attachmentFolder': attachmentFolder,
        'dailyNoteFolder': dailyNoteFolder,
        'dailyNoteFormat': dailyNoteFormat,
        'drawingFolder': drawingFolder,
        'formatVersion': formatVersion,
        'newNoteFolder': newNoteFolder,
        'scratchpadPath': scratchpadPath,
        if (!writingGuide) 'writingGuide': false,
      };

  @override
  bool operator ==(Object other) =>
      other is VaultConfig && jsonEncode(sortedJson(toJson())) == jsonEncode(sortedJson(other.toJson()));

  @override
  int get hashCode => jsonEncode(sortedJson(toJson())).hashCode;
}

/// `.noteduo/bookmarks.json`.
final class Bookmark {
  const Bookmark(this.id, this.path, {this.anchor, this.title});

  final String id;
  final VaultPath path;

  /// A heading or block anchor inside the note.
  final String? anchor;
  final String? title;

  static Bookmark? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], path = json['path'];
    if (id is! String || path is! String) return null;
    final p = VaultPath.tryParse(path);
    if (p == null) return null;
    return Bookmark(id, p, anchor: _text(json['anchor']), title: _text(json['title']));
  }

  static String? _text(Object? value) => value is String ? value : null;

  Map<String, Object?> toJson() =>
      {'anchor': ?anchor, 'id': id, 'path': path.value, 'title': ?title};
}

final class BookmarkList {
  const BookmarkList([this.items = const []]);

  static const fileName = 'bookmarks';
  final List<Bookmark> items;

  /// A missing or odd `items` gives an empty list; unreadable entries are skipped.
  factory BookmarkList.fromJson(Map<String, Object?> json) {
    final items = json['items'];
    return BookmarkList([
      if (items is List)
        for (final i in items) ?Bookmark.fromJson(i),
    ]);
  }

  Map<String, Object?> toJson() => {'items': [for (final b in items) b.toJson()]};

  /// Whether [path] itself is pinned (not an anchor inside it).
  bool isPinned(VaultPath path) => items.any((b) => b.path == path && b.anchor == null);

  /// Pins [path] at the end, as [id], or unpins it.
  BookmarkList toggled(VaultPath path, {required String id}) => isPinned(path)
      ? BookmarkList([for (final b in items) if (b.path != path || b.anchor != null) b])
      : BookmarkList([...items, Bookmark(id, path)]);

  BookmarkList without(String id) => BookmarkList([for (final b in items) if (b.id != id) b]);

  /// The item at [from] put at [to] (both indices in this list).
  BookmarkList reordered(int from, int to) {
    if (from == to || from < 0 || from >= items.length) return this;
    final list = [...items];
    list.insert(to.clamp(0, list.length - 1), list.removeAt(from));
    return BookmarkList(list);
  }

  /// After [from] was renamed or moved to [to] (a folder takes what's inside along); null
  /// when no pin is affected.
  BookmarkList? following(VaultPath from, VaultPath to) {
    if (from.isRoot || !items.any((b) => b.path.isWithin(from))) return null;
    return BookmarkList([
      for (final b in items)
        b.path.isWithin(from)
            ? Bookmark(b.id, _moved(b.path, from, to), anchor: b.anchor, title: b.title)
            : b,
    ]);
  }

  /// Pins to [path] and what's inside it dropped (it went to the trash); null when none.
  BookmarkList? dropping(VaultPath path) {
    final list = [for (final b in items) if (!b.path.isWithin(path)) b];
    return list.length == items.length ? null : BookmarkList(list);
  }

  /// The pins of [before] to [path] and what's inside it put back at their places (it came back from
  /// the trash, to [to]); null when there were none.
  BookmarkList? restoring(BookmarkList before, VaultPath path, VaultPath to) {
    final list = [...items];
    for (final (i, b) in before.items.indexed) {
      if (!b.path.isWithin(path) || list.any((x) => x.id == b.id)) continue;
      list.insert(
        i < list.length ? i : list.length,
        Bookmark(b.id, _moved(b.path, path, to), anchor: b.anchor, title: b.title),
      );
    }
    return list.length == items.length ? null : BookmarkList(list);
  }

  static VaultPath _moved(VaultPath path, VaultPath from, VaultPath to) =>
      path == from ? to : to.child(path.key.substring(from.key.length + 1)) ?? path;
}

/// The result of reading `vault.json` written by any version.
final class Migration {
  const Migration(this.config, {required this.migrated, required this.fromVersion});

  final VaultConfig config;

  /// Something changed: write the config back.
  final bool migrated;
  final int fromVersion;
}

/// Upgrades `vault.json` (and later the vault layout) to [VaultConfig.currentFormatVersion].
///
/// To change the format: bump `currentFormatVersion`, add the step N → N+1 to [_step], and a
/// test. A missing version is a pre-release vault, or an Obsidian vault opened the first time.
Migration migrateConfig(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException catch (e) {
    throw VaultIoError('vault.json is not valid JSON: ${e.message}');
  }
  if (decoded is! Map<String, Object?>) throw const VaultIoError('vault.json is not an object');
  final map = Map<String, Object?>.of(decoded);
  final original = VaultConfig._version(map['formatVersion']);
  if (original > VaultConfig.currentFormatVersion) throw VaultNewerFormat(original);
  var version = original;
  while (version < VaultConfig.currentFormatVersion) {
    _step(version, map);
    version++;
    map['formatVersion'] = version;
  }
  return Migration(VaultConfig.fromJson(map), migrated: version != original, fromVersion: original);
}

void _step(int from, Map<String, Object?> json) {
  switch (from) {
    case 0:
      // v0 → v1: no structural change; missing keys take defaults.
      break;
  }
}

/// [value] with map keys sorted at every level (stable, diff-friendly JSON).
Object? sortedJson(Object? value) => switch (value) {
      Map() => {
          for (final k in value.keys.map((k) => '$k').toList()..sort()) k: sortedJson(value[k]),
        },
      List() => [for (final v in value) sortedJson(v)],
      _ => value,
    };

/// JSON as `.noteduo/` files are written (the shape earlier versions wrote: sorted keys, slashes
/// unescaped, a final newline): `"key" : value`, empty arrays and objects with a blank line inside. The same settings are always the same bytes, so git
/// sees no churn.
String prettyJson(Object? value) {
  final out = StringBuffer();
  void write(Object? v, String indent) {
    final inner = '$indent  ';
    switch (v) {
      case Map():
        final keys = v.keys.map((k) => '$k').toList()..sort();
        if (keys.isEmpty) {
          out.write('{\n\n$indent}');
          return;
        }
        out.write('{\n');
        for (var i = 0; i < keys.length; i++) {
          out.write('$inner${jsonEncode(keys[i])} : ');
          write(v[keys[i]], inner);
          out.write(i < keys.length - 1 ? ',\n' : '\n');
        }
        out.write('$indent}');
      case List():
        if (v.isEmpty) {
          out.write('[\n\n$indent]');
          return;
        }
        out.write('[\n');
        for (var i = 0; i < v.length; i++) {
          out.write(inner);
          write(v[i], inner);
          out.write(i < v.length - 1 ? ',\n' : '\n');
        }
        out.write('$indent]');
      case double() when v.isFinite && v == v.truncateToDouble() && v.abs() < 1e15:
        out.write(v.toInt());
      default:
        out.write(jsonEncode(v));
    }
  }

  write(value, '');
  out.write('\n');
  return out.toString();
}
