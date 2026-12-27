// Whether a folder picked in Files or Finder can be edited (internal 1288): always, unless the
// system itself doesn't let the app write there; what its files' deletion may not take along; and
// whether two paths are one folder.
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
  final a = _plain(root), b = _plain(path);
  return a == b || b.startsWith('$a/');
}

/// Whether [a] and [b] are one folder: in other upper and lower case where the disk ignores it, or
/// through a link too.
Future<bool> sameFolder(String a, String b) async {
  if (_unprefixed(a) == _unprefixed(b)) return true;
  try {
    return await FileSystemEntity.identical(
      await Directory(a).resolveSymbolicLinks(),
      await Directory(b).resolveSymbolicLinks(),
    );
  } on FileSystemException {
    return false; // one is gone, or iOS doesn't let it be read before it is opened
  }
}

String _plain(String path) => path.replaceAll(r'\', '/').replaceFirst(RegExp(r'/+$'), '');

/// Apple's systems write `/private/var/…` as `/var/…` too.
String _unprefixed(String path) => Platform.isIOS || Platform.isMacOS
    ? _plain(path).replaceFirst(RegExp('^/private(?=/(var|tmp|etc)/)'), '')
    : _plain(path);
