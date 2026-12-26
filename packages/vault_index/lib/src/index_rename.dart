part of 'note_index.dart';

// Rename plans: rewrite link targets so links keep pointing at a moved note, file or folder.
// The style is kept:
// - only the target part changes, so `#heading`, `#^block` and `|alias` stay as written
// - a written `.md` stays; links without one stay without
// - links that named a folder path get the new full path; bare names stay bare when the new
//   name is unique in the vault (after the move), else they get the full path
// - Markdown links keep relative (`./`, `../`) or vault-absolute style and `%20` encoding
// - links that resolved through an alias are left alone (the alias still works)

extension _Rename on NoteIndex {
  List<FileEdit> _renamePlan(VaultPath from, VaultPath to) {
    if (from == to) return const [];
    final oldNotes = {for (final p in _affectedNotes(from)) VaultPath(p)};
    final mapping = <VaultPath, VaultPath>{
      for (final old in [...oldNotes, for (final f in _affectedFiles(from)) VaultPath(f)])
        old: ?_mapped(old, from, to),
    };
    final edits = <FileEdit>[];
    final seen = <String>{};
    for (final MapEntry(key: old, value: moved) in mapping.entries) {
      final isNote = oldNotes.contains(old);
      for (final link in _linksResolvingTo(old)) {
        if (link.info.targetRange.isEmpty) continue;
        final dedupe = '${link.source.key}#${link.info.targetRange.start}';
        if (seen.contains(dedupe)) continue;
        final written = link.rawTarget ?? link.info.target.target;
        final replacement = _replacement(link, written, old, moved, isNote, mapping);
        if (replacement == null || replacement == written) continue;
        seen.add(dedupe);
        edits.add(FileEdit(
            path: link.source, range: link.info.targetRange, replacement: replacement, expectedText: written));
      }
    }
    return edits
      ..sort((a, b) {
        final c = a.path.compareTo(b.path);
        return c != 0 ? c : b.range.start - a.range.start;
      });
  }

  String? _replacement(_StoredLink link, String written, VaultPath old, VaultPath moved, bool isNote,
      Map<VaultPath, VaultPath> mapping) {
    final decoded = LinkText.decoded(written);
    final key = LinkText.key(written);
    // Resolved through an alias: leave it.
    if (key != keyOf(old.stem) && key != keyOf(old.name)) return null;

    final wroteExtension = !isNote || decoded.toLowerCase().endsWith('.md');
    final fullPath = wroteExtension ? moved.key : (moved.withExtension('')?.key ?? moved.key);

    switch (link.info.kind) {
      case LinkKind.markdown:
        var path = fullPath;
        if (decoded.startsWith('./') || decoded.startsWith('../')) {
          final sourceAfter = mapping[link.source] ?? link.source;
          path = LinkText.relative(sourceAfter.parent ?? VaultPath.root, moved);
          if (!wroteExtension && path.toLowerCase().endsWith('.md')) path = path.substring(0, path.length - 3);
          if (decoded.startsWith('./') && !path.startsWith('../')) path = './$path';
        } else if (decoded.startsWith('/')) {
          path = '/$fullPath';
        }
        final encodeSpaces = written.contains('%20') || (path.contains(' ') && !written.contains(' '));
        return encodeSpaces ? path.replaceAll(' ', '%20') : path;
      case LinkKind.wikiLink || LinkKind.embed:
        if (decoded.contains('/')) return fullPath;
        final short = isNote ? (wroteExtension ? moved.composed.name : moved.composed.stem) : moved.composed.name;
        return _isUniqueName(moved, isNote, mapping) ? short : fullPath;
    }
  }

  /// Whether [moved]'s stem (notes) or name (files) is unique in the vault after the move.
  bool _isUniqueName(VaultPath moved, bool isNote, Map<VaultPath, VaultPath> mapping) {
    final key = keyOf(isNote ? moved.stem : moved.name);
    final existing = _db.query(
        isNote ? 'SELECT path FROM notes WHERE stem_lower = ?' : 'SELECT path FROM files WHERE name_lower = ?',
        [key]);
    final staying = existing.where((r) => !mapping.containsKey(VaultPath(r.text(0))));
    final landing = {
      for (final p in mapping.values)
        if (p == moved || (isNote ? keyOf(p.stem) == key && p.kind == VaultItemKind.note : keyOf(p.name) == key))
          p,
    };
    return staying.isEmpty && landing.length <= 1;
  }
}
