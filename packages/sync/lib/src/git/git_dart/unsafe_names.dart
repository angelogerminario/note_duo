// Names a repository may hold that must never reach the disk: git itself refuses them. A tree is
// what someone else wrote: `..` leads out of the vault, `.git` into the repository's own files.

/// Characters the Mac's file system skips when it compares names (`.g<U+200C>it` is `.git`).
final _skippedByMac = RegExp('[\u200c-\u200f\u202a-\u202e\u206a-\u206f\ufeff]');

/// Whether [name] is `.git` on some disk: any capitals, the Mac's skipped characters, Windows'
/// short name (`git~1`), stream (`.git::$INDEX_ALLOCATION`) and dropped dots and spaces at the end.
/// Refused on every system, as git does: the vault is synced with the others.
bool isDotGit(String name) {
  final plain = name
      .replaceAll(_skippedByMac, '')
      .toLowerCase()
      .split(RegExp(r'[:\\]'))
      .first
      .replaceFirst(RegExp(r'[. ]+$'), '');
  return plain == '.git' || plain == 'git~1';
}

/// Whether [path] (with `/`) could lead out of the folder or into a `.git`.
bool isUnsafePath(String path) =>
    path.split('/').any((name) => name.isEmpty || name == '.' || name == '..' || isDotGit(name));
