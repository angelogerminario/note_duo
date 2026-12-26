import 'dart:typed_data';

import 'package:vault/vault.dart';

import 'index_queries.dart';
import 'index_runner.dart';
import 'index_types.dart';
import 'vault_indexer.dart';

/// [edits] applied to [text] back to front. An edit is skipped when its range is outside the
/// text, overlaps one applied after it, or no longer holds its `expectedText` (the file
/// changed since it was indexed). The new text and the number of edits applied.
(String, int) applyFileEdits(String text, Iterable<FileEdit> edits) {
  final sorted = [...edits]..sort((a, b) => b.range.start - a.range.start);
  var applied = 0;
  var limit = text.length;
  for (final edit in sorted) {
    final r = edit.range;
    if (r.start < 0 || r.end > limit) continue;
    if (edit.expectedText case final expected? when text.substring(r.start, r.end) != expected) continue;
    text = text.replaceRange(r.start, r.end, edit.replacement);
    limit = r.start;
    applied++;
  }
  return (text, applied);
}

/// File operations that keep links whole: renames and moves rewrite the links to what moved, new
/// files get clean, unique names.
///
/// The index follows the vault's change events itself ([VaultIndexer]), so nothing here
/// writes to it.
final class NoteService {
  NoteService(this.vault, this.index, {this.indexer});

  final Vault vault;
  final IndexRunner index;

  /// Waited on before a rename plan, so it sees the latest links.
  final VaultIndexer? indexer;

  /// Moves or renames a note, file or folder to [to] and rewrites the links to it, or to
  /// anything inside a folder, across the vault: the index's rename plan, then the move, then
  /// each affected file read and written once. Edits that no longer match the file are skipped.
  /// The number of links updated.
  ///
  /// A folder moves in one step: its files keep their dates and no copy is ever half made.
  Future<int> rename(VaultPath from, VaultPath to) async {
    if (from.value == to.value) return 0;
    await indexer?.settled();
    final plan = await index.renamePlan(from, to);
    await vault.move(from, to);
    final byFile = <VaultPath, List<FileEdit>>{};
    for (final edit in plan) {
      byFile.putIfAbsent(movedPath(edit.path, from, to), () => []).add(edit);
    }
    var updated = 0;
    for (final MapEntry(key: path, value: edits) in byFile.entries) {
      final String text;
      try {
        text = await vault.readText(path);
      } on VaultNotFound {
        continue;
      }
      final (edited, applied) = applyFileEdits(text, edits);
      if (applied == 0) continue;
      await vault.writeText(path, edited);
      updated += applied;
    }
    return updated;
  }

  /// A new note `<title>.md` in [folder] (a number added when the name is taken), with
  /// [body]. [VaultInvalidName] when nothing of [title] is usable.
  Future<VaultPath> createNote(VaultPath folder, {String title = 'Untitled', String body = ''}) =>
      createFile(folder, title, 'md', encodeText(body));

  /// A new file `<name>.<extension>` in [folder] (a number added when the name is taken).
  /// [VaultInvalidName] when nothing of [name] is usable.
  Future<VaultPath> createFile(VaultPath folder, String name, String extension, Uint8List bytes) async {
    final clean = cleanFileName(name);
    final desired = clean.isEmpty ? null : folder.child(extension.isEmpty ? clean : '$clean.$extension');
    if (desired == null) throw VaultInvalidName(name);
    final path = await vault.uniquePath(desired);
    await vault.create(path, bytes);
    return path;
  }

  /// A new folder [name] in [parent] (a number added when the name is taken).
  Future<VaultPath> createFolder(VaultPath parent, String name) async {
    final clean = cleanFileName(name);
    final desired = clean.isEmpty ? null : parent.child(clean);
    if (desired == null) throw VaultInvalidName(name);
    final path = await vault.uniquePath(desired);
    await vault.createFolder(path);
    return path;
  }

  /// A copy of the file at [path] next to it, as `<name> copy.<ext>`.
  Future<VaultPath> duplicate(VaultPath path) async {
    final bytes = await vault.readBytes(path);
    // The extension as spelled (`.MD`).
    final name = '${path.stem} copy${path.name.substring(path.stem.length)}';
    final desired = (path.parent ?? VaultPath.root).child(name);
    if (desired == null) throw VaultInvalidName(name);
    final target = await vault.uniquePath(desired);
    await vault.create(target, bytes);
    return target;
  }
}

/// Where [path] is after [from] moved to [to]: itself when it isn't [from] or inside it.
VaultPath movedPath(VaultPath path, VaultPath from, VaultPath to) {
  if (from.isRoot || !path.isWithin(from)) return path;
  if (path == from) return to;
  return to.child(path.key.substring(from.key.length + 1)) ?? path;
}
