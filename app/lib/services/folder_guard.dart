// Whether a folder picked in Files or Finder can be edited (internal 1288): always, unless the
// system itself doesn't let the app write there; and what its files' deletion may not take along.
import 'dart:io';
import 'dart:math';

/// Whether a file can be made in [root] (not on a read-only disk, nor in a folder of someone
/// else's): makes an empty hidden one and takes it away.
Future<bool> folderCanBeEdited(String root) async {
  final probe = File('$root/.noteduo-tmp-${Random().nextInt(1 << 32).toRadixString(36)}');
  try {
    await probe.create(exclusive: true);
    await probe.delete();
    return true;
  } on FileSystemException {
    return false;
  }
}

/// Whether the folder [root] is [path] or has it somewhere inside.
bool holdsFolder(String root, String path) {
  String plain(String p) => p.replaceAll(r'\', '/').replaceFirst(RegExp(r'/+$'), '');
  final a = plain(root), b = plain(path);
  return a == b || b.startsWith('$a/');
}
