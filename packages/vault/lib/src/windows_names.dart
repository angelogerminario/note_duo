// What Windows' file system refuses in a name. Pure text rules, so they are tested on any system.

final _reserved = RegExp(r'^(con|prn|aux|nul|com[1-9¹²³]|lpt[1-9¹²³])$', caseSensitive: false);
final _refused = RegExp(r'[<>:"/\\|?*\x00-\x1f]');

/// Whether [name] is one of Windows' devices (`CON`, `nul.txt`), with any extension.
bool isWindowsDeviceName(String name) => _reserved.hasMatch(name.split('.').first.trimRight());

/// Whether Windows can't hold a file or folder called [name]: a device's name, a character it
/// keeps for itself, a dot or a space at the end (which it drops without a word).
bool windowsRefusesName(String name) =>
    _refused.hasMatch(name) || name.endsWith('.') || name.endsWith(' ') || isWindowsDeviceName(name);

/// Whether any part of [path] (with `/`) is a name Windows refuses.
bool windowsRefusesPath(String path) => path.split('/').any(windowsRefusesName);

/// [path] with `/` between its parts, as the app keeps paths everywhere (Windows takes both).
/// Elsewhere a `\` is a character of a name: nothing changes.
String withSlashes(String path, {required bool windows}) => windows ? path.replaceAll(r'\', '/') : path;

/// The last part of [path], a path a directory listing gave: Windows ends it with `\name`.
String listedName(String path, {required bool windows}) {
  final p = withSlashes(path, windows: windows);
  return p.substring(p.lastIndexOf('/') + 1);
}

/// [path] as the system writes it, for what leaves the app (Explorer, Copy Full Path, a shell):
/// `C:\Users\me\Notes` on Windows.
String nativePath(String path, {required bool windows}) => windows ? path.replaceAll('/', r'\') : path;
