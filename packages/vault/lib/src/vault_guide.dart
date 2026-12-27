part of 'vault.dart';

// The app's writing guide in the vault (WritingGuide).

extension VaultGuide on Vault {
  /// With [on], writes the app's writing guide where it is missing or an earlier version of it lies there. Without, takes
  /// it away again. A file somebody changed or made, and a newer app's, stays as it is either way. Whether
  /// anything changed.
  ///
  /// The folder may have come with a repository: nothing is written or deleted through a link.
  Future<bool> settleWritingGuide({required bool on}) => _serial(() async {
    final path = WritingGuide.path;
    final folders = [for (var p = path.parent!; !p.isRoot; p = p.parent!) p];
    for (final folder in folders) {
      if (await fs.isLink(folder.value)) return false;
      final s = await fs.stat(folder.value);
      if (s != null && !s.isFolder) return false;
    }
    if (await fs.isLink(path.value)) return false;
    final s = await fs.stat(path.value);
    if (s == null && !on) return false;
    if (s != null) {
      if (s.isFolder || s.size > _longestGuide) return false;
      final version = WritingGuide.versionOf(await _read(path));
      if (version == null || (on && version == WritingGuide.version)) return false;
    }
    if (on) {
      await _write(path, WritingGuide.bytes, mustNotExist: false, validate: false);
      return true;
    }
    await Vault._guard(path, () => fs.delete(path.value));
    await _recordOwn(VaultDeleted(path), removed: path);
    for (final folder in folders) {
      await Vault._guard(folder, () => fs.deleteEmptyFolder(folder.value));
    }
    return true;
  });

  /// More bytes than any version of the guide had: somebody else's file, not worth reading.
  static const _longestGuide = 64 * 1024;
}
