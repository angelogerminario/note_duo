part of 'note_index.dart';

// Full-text search (FTS5, bm25) with operator filters.

extension _Search on NoteIndex {
  List<SearchHit> _search(String query, int limit) {
    final parsed = ParsedSearch(query);
    if (parsed.isEmpty || limit <= 0) return const [];

    final conditions = <String>[];
    final args = <Object?>[];
    for (final filter in parsed.filters) {
      final c = _condition(filter);
      if (c == null) continue;
      conditions.add(filter.negated ? 'NOT (${c.$1})' : c.$1);
      args.addAll(c.$2);
    }
    if (parsed.exclusionExpression case final exclusion?) {
      conditions.add('n.id NOT IN (SELECT rowid FROM notes_fts WHERE notes_fts MATCH ?)');
      args.add(exclusion);
    }

    if (parsed.matchExpression case final match?) {
      final filters = conditions.map((c) => ' AND $c').join();
      final notes = [
        for (final r in _db.query('''
SELECT n.path, n.title, bm25(notes_fts, 10.0, 1.0, 5.0),
       snippet(notes_fts, 1, char(2), char(3), '…', 16), n.excerpt
FROM notes_fts JOIN notes n ON n.id = notes_fts.rowid
WHERE notes_fts MATCH ?$filters
ORDER BY 3, n.modified DESC
LIMIT ?''', [match, ...args, limit]))
          _hitOf(r),
      ];
      final canvases = _canvasHits(parsed, match, limit);
      if (canvases.isEmpty) return notes;
      // The best of both, notes first on a tie (stable sort).
      return ([...notes, ...canvases]..sort((a, b) => b.score.compareTo(a.score))).take(limit).toList();
    }

    // Filters only: newest first.
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    return [
      for (final r in _db.query(
          'SELECT n.path, n.title, n.excerpt FROM notes n $where ORDER BY n.modified DESC, n.path LIMIT ?',
          [...args, limit]))
        SearchHit(path: VaultPath(r.text(0)), title: r.text(1), snippet: r.text(2)),
    ];
  }
}

/// Canvases whose words (cards, labels, handwriting's text) match: a canvas has no tags and no
/// tasks, so a tag or task filter leaves them out (one negated keeps them all).
extension _CanvasSearch on NoteIndex {
  List<SearchHit> _canvasHits(ParsedSearch parsed, String match, int limit) {
    final conditions = <String>[];
    final args = <Object?>[];
    for (final filter in parsed.filters) {
      final value = filter.value.trim();
      if (filter.kind == FilterKind.tag || filter.kind == FilterKind.task) {
        if (filter.negated) continue;
        return const [];
      }
      if (value.isEmpty) continue;
      final c = filter.kind == FilterKind.path
          ? r"f.path_lower LIKE ? ESCAPE '\'"
          : r"f.name_lower LIKE ? ESCAPE '\'";
      conditions.add(filter.negated ? 'NOT ($c)' : c);
      args.add('%${likeEscaped(keyOf(value))}%');
    }
    if (parsed.exclusionExpression case final exclusion?) {
      conditions.add('files_fts.path NOT IN (SELECT path FROM files_fts WHERE files_fts MATCH ?)');
      args.add(exclusion);
    }
    final filters = conditions.map((c) => ' AND $c').join();
    return [
      for (final r in _db.query('''
SELECT files_fts.path, files_fts.title, bm25(files_fts, 0.0, 10.0, 1.0),
       snippet(files_fts, 2, char(2), char(3), '…', 16), substr(files_fts.body, 1, 200)
FROM files_fts JOIN files f ON f.path = files_fts.path
WHERE files_fts MATCH ?$filters
ORDER BY 3, f.modified DESC
LIMIT ?''', [match, ...args, limit]))
        _hitOf(r),
    ];
  }
}

SearchHit _hitOf(Row r) {
  var (snippet, ranges) = extractMatches(r.text(3));
  if (ranges.isEmpty && snippet.trim().isEmpty) snippet = r.text(4);
  return SearchHit(
      path: VaultPath(r.text(0)), title: r.text(1), snippet: snippet, matchRanges: ranges, score: -r.real(2));
}

(String, List<Object?>)? _condition(SearchFilter filter) {
  final value = filter.value.trim();
  switch (filter.kind) {
    case FilterKind.tag:
      final tag = _normalizedTag(value);
      if (tag.isEmpty) return null;
      return ('EXISTS (SELECT 1 FROM tags g WHERE g.path = n.path AND ${withinSql('g.tag_lower')})', withinArgs(tag));
    case FilterKind.path:
      if (value.isEmpty) return null;
      return (r"n.path_lower LIKE ? ESCAPE '\'", ['%${likeEscaped(keyOf(value))}%']);
    case FilterKind.file:
      if (value.isEmpty) return null;
      return (r"n.name_lower LIKE ? ESCAPE '\'", ['%${likeEscaped(keyOf(value))}%']);
    case FilterKind.task:
      if (value.isEmpty) return ('EXISTS (SELECT 1 FROM tasks t WHERE t.path = n.path AND t.is_open = 1)', const []);
      return (
        r"EXISTS (SELECT 1 FROM tasks t WHERE t.path = n.path AND t.text_lower LIKE ? ESCAPE '\')",
        ['%${likeEscaped(keyOf(value))}%'],
      );
  }
}

/// FTS5 snippet markers (U+0002, U+0003) stripped, with the UTF-16 ranges they marked.
(String, List<SourceRange>) extractMatches(String marked) {
  final out = StringBuffer();
  final ranges = <SourceRange>[];
  var length = 0;
  int? openAt;
  for (var i = 0; i < marked.length; i++) {
    final c = marked.codeUnitAt(i);
    if (c == 0x02) {
      openAt = length;
    } else if (c == 0x03) {
      if (openAt != null && length > openAt) ranges.add(SourceRange(openAt, length));
      openAt = null;
    } else {
      out.writeCharCode(c);
      length++;
    }
  }
  return (out.toString(), ranges);
}
