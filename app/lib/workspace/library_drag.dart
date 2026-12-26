import 'package:vault/vault.dart';

/// What a tree row carries when dragged: a drop on a folder moves it, a drop in a note embeds
/// it (internal PARITY M40).
final class LibraryDrag {
  const LibraryDrag(this.path);

  final VaultPath path;
}
