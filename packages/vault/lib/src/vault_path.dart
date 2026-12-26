import 'dart:io' show Platform;

import 'package:unorm_dart/unorm_dart.dart' as unorm;

import 'windows_names.dart';

/// A normalized, vault-relative POSIX path (`Projects/Duo.md`): never absolute, never `..`.
/// The vault root is [VaultPath.root] (empty).
///
/// [value] keeps the spelling it was made with (a name read from disk stays as the disk has it),
/// but equality, hashing and ordering use its NFC form, so `Café` typed composed and `Café` from
/// a decomposed file system are the same path. New names the app makes go through [nfc] first
/// (FILE_FORMATS.md: paths are committed in NFC).
final class VaultPath implements Comparable<VaultPath> {
  VaultPath._(this.value) : key = nfc(value);

  static final root = VaultPath._('');

  /// Normalizes separators (`\` → `/`), drops `.` and empty segments; null for paths that
  /// leave the vault (`..`) or contain NUL.
  static VaultPath? tryParse(String s) {
    if (s.contains('\x00')) return null;
    final parts = <String>[];
    for (final part in s.replaceAll(r'\', '/').split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') return null;
      parts.add(part);
    }
    return VaultPath._(parts.join('/'));
  }

  /// Like [tryParse], throwing [ArgumentError] for a path outside the vault.
  factory VaultPath(String s) =>
      tryParse(s) ?? (throw ArgumentError.value(s, 'path', 'not inside the vault'));

  /// The path as spelled (on disk, or as given).
  final String value;

  /// NFC form: identity of the path.
  final String key;

  bool get isRoot => value.isEmpty;
  List<String> get components => value.isEmpty ? const [] : value.split('/');

  /// Last component with its extension (`Duo.md`).
  String get name => isRoot ? '' : value.substring(value.lastIndexOf('/') + 1);

  /// Last component without its extension (`Duo`); a leading dot is not an extension.
  String get stem {
    final n = name;
    final dot = n.lastIndexOf('.');
    return dot <= 0 ? n : n.substring(0, dot);
  }

  /// Lower-case extension without the dot (`md`), or empty.
  String get extension {
    final n = name;
    final dot = n.lastIndexOf('.');
    return dot <= 0 ? '' : n.substring(dot + 1).toLowerCase();
  }

  VaultPath? get parent {
    if (isRoot) return null;
    final slash = value.lastIndexOf('/');
    return slash < 0 ? root : VaultPath._(value.substring(0, slash));
  }

  /// This path with [component] (one name, or a relative path) appended; null if it leaves
  /// the vault.
  VaultPath? child(String component) => tryParse(isRoot ? component : '$value/$component');

  VaultPath? withExtension(String ext) {
    final base = parent == null || parent!.isRoot ? '' : '${parent!.value}/';
    return tryParse('$base$stem${ext.isEmpty ? '' : '.$ext'}');
  }

  /// Whether this is [other] or inside it.
  bool isWithin(VaultPath other) =>
      other.isRoot || key == other.key || key.startsWith('${other.key}/');

  /// Any component starting with `.` (`.noteduo/`, `.obsidian/`, `.trash/`, `.git/`).
  bool get isHidden => components.any((c) => c.startsWith('.'));

  VaultItemKind get kind => VaultItemKind.ofExtension(extension);

  /// The same path with every component in NFC.
  VaultPath get composed => key == value ? this : VaultPath._(key);

  @override
  bool operator ==(Object other) => other is VaultPath && other.key == key;

  @override
  int get hashCode => key.hashCode;

  /// Finder's order: case-insensitive, numbers by value (`Note 2` before `Note 10`), then
  /// by code units so the order is total.
  @override
  int compareTo(VaultPath other) {
    final c = naturalCompare(key.toLowerCase(), other.key.toLowerCase());
    return c != 0 ? c : key.compareTo(other.key);
  }

  @override
  String toString() => isRoot ? '/' : value;
}

/// NFC form of [s] (new names, lookup keys). Text below U+0300 (ASCII, Latin-1, Latin
/// Extended) is NFC already: those characters are all starters that never compose, so
/// the common case skips the normalizer.
String nfc(String s) {
  for (var i = 0; i < s.length; i++) {
    if (s.codeUnitAt(i) >= 0x300) return unorm.nfc(s);
  }
  return s;
}

enum VaultItemKind {
  folder,
  note, // .md
  canvas, // .canvas (JSON Canvas)
  drawing, // .svg (old Note Duo drawings; plain SVGs show as images)
  image,
  pdf,
  audio,
  video,
  other;

  static VaultItemKind ofExtension(String ext) => switch (ext) {
        'md' || 'markdown' => note,
        'canvas' => canvas,
        'svg' => drawing,
        'png' || 'jpg' || 'jpeg' || 'gif' || 'webp' || 'heic' || 'bmp' || 'avif' => image,
        'pdf' => pdf,
        // .webm is audio, as in Obsidian, whose recorder writes it (a WebM video plays as sound).
        'mp3' || 'm4a' || 'wav' || 'ogg' || 'aac' || 'flac' || 'webm' => audio,
        'mp4' || 'mov' || 'm4v' => video,
        _ => other,
      };
}

/// Characters not allowed in new names: separators, `:` (iCloud, macOS), what Windows and
/// Android sync can't store (`* " < > ?`), and what breaks wikilinks (`[ ] # ^ |`).
const forbiddenNameCharacters = {'/', r'\', ':', '*', '"', '<', '>', '?', '|', '[', ']', '#', '^'};

final _control = RegExp(r'\p{Cc}', unicode: true);
final _space = RegExp(r'\s', unicode: true);

/// Why [name] can't be used for a new file or folder, for the user; null when it's fine. On
/// [windows] (this device, unless told) the names of its devices too (`CON`): elsewhere an
/// Italian "Con.md" is a name like any other.
/// Existing files with such names (from another app) can still be read, written, moved.
String? fileNameProblem(String name, {bool? windows}) {
  if (name.trim().isEmpty) return "Name can't be empty.";
  if (name == '.' || name == '..') return "Name can't be “$name”.";
  if (name.startsWith('.')) return "Name can't start with a dot.";
  final dot = name.lastIndexOf('.');
  final stem = dot < 0 ? name : name.substring(0, dot);
  bool spaceAt(String s, int i) => s.isNotEmpty && _space.hasMatch(s[i]);
  if (spaceAt(name, 0) || spaceAt(name, name.length - 1) || spaceAt(stem, stem.length - 1)) {
    return "Name can't start or end with a space.";
  }
  if (name.endsWith('.')) return "Name can't end with a dot.";
  if (_utf8Length(name) > 255) return 'Name is too long.';
  if ((windows ?? Platform.isWindows) && isWindowsDeviceName(name)) {
    return "Windows doesn't allow the name “$name”.";
  }
  if (_control.hasMatch(name)) return "Name can't contain control characters.";
  for (final rune in name.runes) {
    final c = String.fromCharCode(rune);
    if (forbiddenNameCharacters.contains(c)) return "Name can't contain “$c”.";
  }
  return null;
}

bool isValidFileName(String name) => fileNameProblem(name) == null;

int _utf8Length(String s) {
  var n = 0;
  for (final r in s.runes) {
    n += r < 0x80 ? 1 : r < 0x800 ? 2 : r < 0x10000 ? 3 : 4;
  }
  return n;
}

/// Compares runs of ASCII digits by value, everything else by code unit.
int naturalCompare(String a, String b) {
  var i = 0, j = 0;
  bool digit(int c) => c >= 0x30 && c <= 0x39;
  while (i < a.length && j < b.length) {
    final ca = a.codeUnitAt(i), cb = b.codeUnitAt(j);
    if (digit(ca) && digit(cb)) {
      var ei = i, ej = j;
      while (ei < a.length && digit(a.codeUnitAt(ei))) {
        ei++;
      }
      while (ej < b.length && digit(b.codeUnitAt(ej))) {
        ej++;
      }
      final na = a.substring(i, ei).replaceFirst(RegExp('^0+(?=.)'), '');
      final nb = b.substring(j, ej).replaceFirst(RegExp('^0+(?=.)'), '');
      final c = na.length != nb.length ? na.length - nb.length : na.compareTo(nb);
      if (c != 0) return c;
      i = ei;
      j = ej;
      continue;
    }
    if (ca != cb) return ca - cb;
    i++;
    j++;
  }
  return (a.length - i) - (b.length - j);
}
