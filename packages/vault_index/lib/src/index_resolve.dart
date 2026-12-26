part of 'note_index.dart';

// Link resolution with Obsidian's semantics. For a written target (`Duo`, `Projects/Duo`,
// `Duo.md`, `photo.png`, `../Ideas`):
//  1. empty → the linking note itself (`[[#Heading]]`)
//  2. `./` and `../` (Markdown links) → against the source's folder
//  3. candidates = notes whose stem (or files whose name) is the last component, in a folder
//     ending with the written folder part (ignoring case)
//  4. pick: exact path from the vault root → the source's folder → the shortest path
//  5. no file → notes with that alias (targets without a folder part only)

typedef _Candidate = ({VaultPath path, List<String> folder});

_Candidate _candidateOf(Row r) {
  final folder = r.text(1);
  return (path: VaultPath(r.text(0)), folder: folder.isEmpty ? const [] : folder.split('/'));
}

bool _endsWith(List<String> list, List<String> suffix) {
  if (suffix.length > list.length) return false;
  for (var i = 0; i < suffix.length; i++) {
    if (list[list.length - suffix.length + i] != suffix[i]) return false;
  }
  return true;
}

bool _equal(List<String> a, List<String> b) => a.length == b.length && _endsWith(a, b);

/// A file name's extension, lowercased; a leading dot isn't one.
String _extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  return dot <= 0 ? '' : name.substring(dot + 1).toLowerCase();
}

VaultPath? _pick(List<_Candidate> candidates, List<String> folderPart, List<String> sourceFolder) {
  final matching = [for (final c in candidates) if (_endsWith(c.folder, folderPart)) c];
  if (matching.isEmpty) return null;
  for (final c in matching) {
    if (_equal(c.folder, folderPart)) return c.path;
  }
  final local = [...sourceFolder, ...folderPart];
  for (final c in matching) {
    if (_equal(c.folder, local)) return c.path;
  }
  matching.sort((a, b) {
    final depth = a.path.components.length - b.path.components.length;
    if (depth != 0) return depth;
    final length = a.path.key.length - b.path.key.length;
    if (length != 0) return length;
    return a.path.key.toLowerCase().compareTo(b.path.key.toLowerCase());
  });
  return matching.first.path;
}

extension _Resolve on NoteIndex {
  VaultPath? _resolve(String written, VaultPath? from) {
    var target = LinkText.decoded(written);
    if (target.isEmpty) return from;

    if (target.startsWith('./') || target.startsWith('../')) {
      final joined = LinkText.join(from?.parent ?? VaultPath.root, target);
      if (joined == null) return null;
      final hit = _exactMatch(joined);
      if (hit != null) return hit;
      target = joined.key;
    }
    while (target.startsWith('/')) {
      target = target.substring(1);
    }
    if (target.isEmpty) return null;

    final lowered = keyOf(target);
    final components = lowered.split('/').where((c) => c.isNotEmpty).toList();
    if (components.isEmpty) return null;
    final last = components.removeLast();
    final folderPart = components;

    final ext = _extensionOf(last);
    final isMarkdown = ext == 'md' || ext == 'markdown';
    final noteStem = isMarkdown ? last.substring(0, last.length - ext.length - 1) : last;
    final looksLikeAttachment = !isMarkdown && VaultItemKind.ofExtension(ext) != VaultItemKind.other;

    List<_Candidate> notes() => [
          for (final r in _db.query('SELECT path, folder_lower FROM notes WHERE stem_lower = ?', [noteStem]))
            _candidateOf(r),
        ];
    List<_Candidate> files() => [
          for (final r in _db.query('SELECT path, folder_lower FROM files WHERE name_lower = ?', [last]))
            _candidateOf(r),
        ];

    final source = keyOf(from?.parent?.key ?? '');
    final sourceFolder = source.isEmpty ? const <String>[] : source.split('/');
    for (final group in looksLikeAttachment ? [files, notes] : [notes, files]) {
      final hit = _pick(group(), folderPart, sourceFolder);
      if (hit != null) return hit;
    }

    if (folderPart.isNotEmpty) return null;
    final aliased = [
      for (final r in _db.query(
          'SELECT n.path, n.folder_lower FROM aliases a JOIN notes n ON n.path = a.path WHERE a.alias_lower = ?',
          [lowered]))
        _candidateOf(r),
    ];
    return _pick(aliased, const [], sourceFolder);
  }

  /// A note or file at exactly [path] (notes with or without `.md`).
  VaultPath? _exactMatch(VaultPath path) {
    final lower = keyOf(path.key);
    final withMd = lower.endsWith('.md') ? lower : '$lower.md';
    final r = _db.first('SELECT path FROM notes WHERE path_lower = ? OR path_lower = ?', [lower, withMd]) ??
        _db.first('SELECT path FROM files WHERE path_lower = ?', [lower]);
    return r == null ? null : VaultPath(r.text(0));
  }
}
