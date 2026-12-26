part of 'note_index.dart';

// Note summaries, recents, tags, quick switcher.

/// Columns read by [_summaryOf]; the notes table must be aliased `n`.
const _summaryColumns = '''
n.path, n.title, n.modified, n.excerpt,
(SELECT group_concat(tag, char(31)) FROM (SELECT tag FROM tags WHERE path = n.path ORDER BY ord)),
(SELECT group_concat(alias, char(31)) FROM (SELECT alias FROM aliases WHERE path = n.path ORDER BY ord))''';

NoteSummary _summaryOf(Row r) => NoteSummary(
      path: VaultPath(r.text(0)),
      title: r.text(1),
      modified: DateTime.fromMicrosecondsSinceEpoch(r.integer(2)),
      excerpt: r.text(3),
      tags: unpackList(r.optionalText(4)),
      aliases: unpackList(r.optionalText(5)),
    );

/// A tag as a lookup key: no `#`, no trailing `/`, NFC, lowercased.
String _normalizedTag(String tag) {
  var t = tag.trim();
  while (t.startsWith('#')) {
    t = t.substring(1);
  }
  while (t.endsWith('/')) {
    t = t.substring(0, t.length - 1);
  }
  return keyOf(t);
}

extension _Notes on NoteIndex {
  NoteSummary? _summary(VaultPath path) {
    final r = _db.first('SELECT $_summaryColumns FROM notes n WHERE n.path = ?', [path.key]);
    return r == null ? null : _summaryOf(r);
  }

  List<NoteSummary> _recent(int limit, [List<String> without = const []]) => [
        for (final r in _db.query(
            'SELECT $_summaryColumns FROM notes n WHERE 1'
            '${' AND n.path <> ? AND substr(n.path, 1, length(?)) <> ?' * without.length}'
            ' ORDER BY n.modified DESC, n.path LIMIT ?',
            [
              for (final path in without) ...[path, '$path/', '$path/'],
              limit < 0 ? 0 : limit,
            ]))
          _summaryOf(r),
      ];

  /// Matched on the folder's lowercased key (`folder_lower`), then exactly: `F` and `f` are
  /// two folders on a case-sensitive disk.
  List<NoteSummary> _inFolder(VaultPath folder) => [
        for (final r in _db.query(
            'SELECT $_summaryColumns FROM notes n WHERE n.folder_lower = ? ORDER BY n.path', [folder.key.toLowerCase()]))
          if (VaultPath(r.text(0)).parent == folder) _summaryOf(r),
      ];

  List<TagCount> _tagCounts() {
    final notesByTag = <String, Set<String>>{};
    final display = <String, String>{};
    for (final r in _db.query('SELECT path, tag FROM tags ORDER BY path, ord')) {
      final parts = r.text(1).split('/').where((p) => p.isNotEmpty).toList();
      for (var depth = 1; depth <= parts.length; depth++) {
        final name = parts.take(depth).join('/');
        final key = keyOf(name);
        (notesByTag[key] ??= {}).add(r.text(0));
        display[key] ??= name;
      }
    }
    return [for (final key in notesByTag.keys.toList()..sort()) TagCount(display[key]!, notesByTag[key]!.length)];
  }

  List<VaultPath> _withProperty(String key, String value) => [
        for (final r in _db.query('''
SELECT DISTINCT path FROM properties
WHERE key_lower = ? AND type = 'text' AND lower(trim(value)) = ?
ORDER BY path''', [keyOf(key), value.trim().toLowerCase()]))
          VaultPath(r.text(0)),
      ];

  List<VaultPath> _papers() => [
        for (final r in _db.query('SELECT path FROM files WHERE paper = 1 ORDER BY path')) VaultPath(r.text(0)),
      ];

  List<NoteSummary> _withTag(String tag) {
    final key = _normalizedTag(tag);
    if (key.isEmpty) return const [];
    return [
      for (final r in _db.query('''
SELECT $_summaryColumns FROM notes n
WHERE EXISTS (SELECT 1 FROM tags t WHERE t.path = n.path AND ${withinSql('t.tag_lower')})
ORDER BY n.modified DESC, n.path''', withinArgs(key)))
        _summaryOf(r),
    ];
  }

  List<NoteSummary> _switcher(String query, int limit) {
    final q = query.trim();
    if (q.isEmpty) return _recent(limit);
    final matcher = FuzzyMatcher(q);
    final scored = <(String, double, int)>[];
    for (final r in _db.query('''
SELECT n.path, n.title, n.modified, (SELECT group_concat(alias, char(31)) FROM aliases WHERE path = n.path)
FROM notes n''')) {
      final path = r.text(0);
      final withoutExtension = path.toLowerCase().endsWith('.md') ? path.substring(0, path.length - 3) : path;
      var best = matcher.score(r.text(1)) ?? double.negativeInfinity;
      for (final alias in unpackList(r.optionalText(3))) {
        final s = matcher.score(alias);
        if (s != null && s * 0.95 > best) best = s * 0.95;
      }
      final s = matcher.score(withoutExtension);
      if (s != null && s * 0.8 > best) best = s * 0.8;
      if (best > double.negativeInfinity) scored.add((path, best, r.integer(2)));
    }
    scored.sort((a, b) => a.$2 != b.$2
        ? b.$2.compareTo(a.$2)
        : a.$3 != b.$3
            ? b.$3.compareTo(a.$3)
            : a.$1.compareTo(b.$1));
    return [
      for (final (path, _, _) in FuzzyMatcher.withoutNoise(scored, (n) => n.$2).take(limit < 0 ? 0 : limit))
        ?_summary(VaultPath(path)),
    ];
  }
}
