part of 'note_index.dart';

// Backlinks, outgoing links, unlinked mentions.

/// A link row as stored.
typedef _StoredLink = ({VaultPath source, String sourceTitle, LinkInfo info, String? rawTarget, String context});

const _linkColumns = '''
l.source, n.title, l.kind, l.target, l.heading, l.block_id, l.alias,
l.range_start, l.range_end, l.target_start, l.target_end, l.raw_target, l.context''';

_StoredLink _linkOf(Row r) => (
      source: VaultPath(r.text(0)),
      sourceTitle: r.text(1),
      info: LinkInfo(
        LinkKind.values.elementAtOrNull(r.integer(2)) ?? LinkKind.wikiLink,
        WikiTarget(r.text(3), heading: r.optionalText(4), blockId: r.optionalText(5), alias: r.optionalText(6)),
        SourceRange(r.integer(7), r.integer(8)),
        SourceRange(r.integer(9), r.integer(10)),
      ),
      rawTarget: r.optionalText(11),
      context: r.text(12),
    );

extension _Links on NoteIndex {
  List<LinkInfo> _outgoing(VaultPath path) => [
        for (final r in _db.query(
            'SELECT $_linkColumns FROM links l JOIN notes n ON n.path = l.source WHERE l.source = ? ORDER BY l.ord',
            [path.key]))
          _linkOf(r).info,
      ];

  /// Every stored link with a target that resolves to [path].
  List<_StoredLink> _linksResolvingTo(VaultPath path) {
    final keys = {
      keyOf(path.stem),
      keyOf(path.name),
      for (final r in _db.query('SELECT alias_lower FROM aliases WHERE path = ?', [path.key])) r.text(0),
    }.toList();
    final rows = _db.query('''
SELECT $_linkColumns FROM links l JOIN notes n ON n.path = l.source
WHERE l.target_key IN (${List.filled(keys.length, '?').join(', ')}) AND l.target != ''
ORDER BY n.title COLLATE NOCASE, l.source, l.ord''', keys);
    // Resolve each written target from its source, once per (folder, target).
    final cache = <String, VaultPath?>{};
    return [
      for (final r in rows)
        if (_linkOf(r) case final link
            when cache.putIfAbsent('${link.source.parent?.key ?? ''}\x00${link.info.target.target}',
                    () => _resolve(link.info.target.target, link.source)) ==
                path)
          link,
    ];
  }

  List<Backlink> _backlinks(VaultPath path) => [
        for (final l in _linksResolvingTo(path))
          Backlink(source: l.source, sourceTitle: l.sourceTitle, link: l.info, context: l.context),
      ];

  List<UnlinkedMention> _unlinkedMentions(VaultPath path) {
    final title = _db.first('SELECT title FROM notes WHERE path = ?', [path.key])?.text(0);
    if (title == null) return const [];
    final seen = <String>{};
    final terms = [
      for (final term in [
        title,
        path.composed.stem,
        for (final r in _db.query('SELECT alias FROM aliases WHERE path = ? ORDER BY ord', [path.key])) r.text(0),
      ])
        if (term.trim() case final t when t.length >= 2 && hasSearchableCharacters(t) && seen.add(keyOf(t))) t,
    ];
    if (terms.isEmpty) return const [];

    final excluded = {for (final l in _linksResolvingTo(path)) l.source, path};
    final mentions = <VaultPath, List<UnlinkedMention>>{};
    for (final term in terms) {
      final rows = _db.query('''
SELECT n.path, notes_fts.body FROM notes_fts JOIN notes n ON n.id = notes_fts.rowid
WHERE notes_fts MATCH ? LIMIT 500''', ['body : ${ftsQuoted(term)}']);
      for (final r in rows) {
        final source = VaultPath(r.text(0));
        if (excluded.contains(source)) continue;
        final body = r.text(1);
        final list = mentions[source] ??= [];
        for (final (start, end) in FoldedText(body).wordOccurrences(term)) {
          final range = SourceRange(start, end);
          if (list.any((m) => m.range.intersects(range))) continue;
          list.add(UnlinkedMention(source: source, range: range, context: TextSnippets.context(body, start, end)));
        }
      }
    }
    final sources = mentions.keys.toList()..sort();
    return [
      for (final s in sources) ...mentions[s]!..sort((a, b) => a.range.start - b.range.start),
    ];
  }
}
