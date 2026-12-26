part of 'note_index.dart';

// Writing: upsert, remove, move.

extension _Write on NoteIndex {
  void _upsertNote(VaultPath path, DateTime modified, NoteMetadata metadata, String? source) {
    final p = path.key;
    final keys = PathKeys(path);
    final explicitTitle = (metadata.title?.isEmpty ?? true) ? null : metadata.title;
    final title = explicitTitle ?? path.composed.stem;
    _db.transaction(() {
      _deleteNote(p);
      _deleteFile(p);
      _db.run('''
INSERT INTO notes (path, path_lower, folder_lower, name_lower, stem_lower, title, title_explicit,
                   modified, excerpt, word_count)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', [
        p, keys.pathLower, keys.folderLower, keys.nameLower, keys.stemLower, title,
        explicitTitle == null ? 0 : 1, modified.microsecondsSinceEpoch,
        TextSnippets.excerpt(metadata.plainText, explicitTitle), metadata.wordCount,
      ]);
      final noteId = _db.lastInsertRowId;
      for (final (i, alias) in metadata.aliases.indexed) {
        _db.run('INSERT INTO aliases (path, ord, alias, alias_lower) VALUES (?, ?, ?, ?)',
            [p, i, alias, keyOf(alias)]);
      }
      final tags = _dedupedTags(metadata.tags);
      for (final (i, tag) in tags.indexed) {
        _db.run('INSERT INTO tags (path, ord, tag, tag_lower) VALUES (?, ?, ?, ?)', [p, i, tag, keyOf(tag)]);
      }
      for (final (i, property) in metadata.properties.indexed) {
        final (type, value) = _encode(property.value);
        _db.run('INSERT INTO properties (path, ord, key, key_lower, type, value) VALUES (?, ?, ?, ?, ?, ?)',
            [p, i, property.key, keyOf(property.key), type, value]);
      }
      for (final (i, link) in metadata.links.indexed) {
        _insertLink(link, i, p, source);
      }
      for (final (i, h) in metadata.headings.indexed) {
        _db.run('INSERT INTO headings (path, ord, level, text, range_start, range_end) VALUES (?, ?, ?, ?, ?, ?)',
            [p, i, h.level, h.text, h.range.start, h.range.end]);
      }
      for (final id in metadata.blockIds) {
        _db.run('INSERT INTO block_ids (path, block_id) VALUES (?, ?)', [p, id]);
      }
      for (final (i, task) in metadata.tasks.indexed) {
        _insertTask(task, i, p);
      }
      _db.run('INSERT INTO notes_fts (rowid, title, body, tags) VALUES (?, ?, ?, ?)',
          [noteId, title, metadata.plainText, tags.join(' ')]);
    });
    _writes++;
  }

  List<VaultPath> _indexNotes(List<(VaultPath, DateTime, String)> notes) {
    final done = <VaultPath>[];
    _db.transaction(() {
      for (final (path, modified, text) in notes) {
        try {
          _upsertNote(path, modified, extractMetadata(text), text);
          done.add(path);
        } on Object {
          // One bad note never stops the batch; it's retried on its next change or scan.
        }
      }
    });
    return done;
  }

  void _upsertFile(VaultPath path, VaultItemKind kind, DateTime modified, String? text) {
    if (kind == VaultItemKind.note || kind == VaultItemKind.folder) return;
    final keys = PathKeys(path);
    final (:words, :paper) = kind == VaultItemKind.canvas && text != null
        ? readCanvas(text)
        : (words: '', paper: false);
    _db.transaction(() {
      _db.run('''
INSERT OR REPLACE INTO files (path, path_lower, folder_lower, name_lower, stem_lower, kind, modified, paper)
VALUES (?, ?, ?, ?, ?, ?, ?, ?)''', [
        path.key, keys.pathLower, keys.folderLower, keys.nameLower, keys.stemLower, kind.name,
        modified.microsecondsSinceEpoch, paper ? 1 : 0,
      ]);
      _db.run('DELETE FROM files_fts WHERE path = ?', [path.key]);
      if (words.isNotEmpty) {
        _db.run('INSERT INTO files_fts (path, title, body) VALUES (?, ?, ?)', [path.key, path.composed.stem, words]);
      }
    });
    _writes++;
  }

  void _remove(VaultPath path) {
    _db.transaction(() {
      _affectedNotes(path).forEach(_deleteNote);
      _affectedFiles(path).forEach(_deleteFile);
    });
    _writes++;
  }

  void _move(VaultPath from, VaultPath to) {
    if (from == to) return;
    _db.transaction(() {
      for (final old in _affectedNotes(from)) {
        final moved = _mapped(VaultPath(old), from, to);
        if (moved == null) continue;
        final n = moved.key, keys = PathKeys(moved);
        _deleteNote(n); // a stale entry at the destination would break UNIQUE
        // ON UPDATE CASCADE carries aliases, tags, links, tasks… along.
        _db.run('''
UPDATE notes SET path = ?, path_lower = ?, folder_lower = ?, name_lower = ?, stem_lower = ?,
    title = CASE WHEN title_explicit = 1 THEN title ELSE ? END
WHERE path = ?''', [n, keys.pathLower, keys.folderLower, keys.nameLower, keys.stemLower, moved.stem, old]);
        _db.run('''
UPDATE notes_fts SET title = (SELECT title FROM notes WHERE path = ?)
WHERE rowid = (SELECT id FROM notes WHERE path = ?)''', [n, n]);
      }
      for (final old in _affectedFiles(from)) {
        final moved = _mapped(VaultPath(old), from, to);
        if (moved == null) continue;
        final keys = PathKeys(moved);
        _deleteFile(moved.key);
        _db.run(
            'UPDATE files SET path = ?, path_lower = ?, folder_lower = ?, name_lower = ?, stem_lower = ? '
            'WHERE path = ?',
            [moved.key, keys.pathLower, keys.folderLower, keys.nameLower, keys.stemLower, old]);
        _db.run('UPDATE files_fts SET path = ?, title = ? WHERE path = ?', [moved.key, moved.composed.stem, old]);
      }
    });
    _writes++;
  }

  DateTime? _modifiedDate(VaultPath path) {
    final row = _db.first('SELECT modified FROM notes WHERE path = ?', [path.key]) ??
        _db.first('SELECT modified FROM files WHERE path = ?', [path.key]);
    return row == null ? null : DateTime.fromMicrosecondsSinceEpoch(row.integer(0));
  }

  Map<VaultPath, int> _stamps() => {
        for (final r in _db.query('SELECT path, modified FROM notes UNION ALL SELECT path, modified FROM files'))
          VaultPath(r.text(0)): r.integer(1),
      };

  List<VaultPath> _indexedPaths() => [
        for (final r in _db.query('SELECT path FROM notes UNION SELECT path FROM files ORDER BY 1'))
          VaultPath(r.text(0)),
      ];

  // Helpers.

  /// Stored note paths equal to [path] or inside it.
  List<String> _affectedNotes(VaultPath path) => [
        for (final r in path.isRoot
            ? _db.query('SELECT path FROM notes')
            : _db.query('SELECT path FROM notes WHERE ${withinSql('path')}', withinArgs(path.key)))
          r.text(0),
      ];

  List<String> _affectedFiles(VaultPath path) => [
        for (final r in path.isRoot
            ? _db.query('SELECT path FROM files')
            : _db.query('SELECT path FROM files WHERE ${withinSql('path')}', withinArgs(path.key)))
          r.text(0),
      ];

  void _deleteFile(String path) {
    _db.run('DELETE FROM files WHERE path = ?', [path]);
    _db.run('DELETE FROM files_fts WHERE path = ?', [path]);
  }

  void _deleteNote(String path) {
    final row = _db.first('SELECT id FROM notes WHERE path = ?', [path]);
    if (row == null) return;
    _db.run('DELETE FROM notes_fts WHERE rowid = ?', [row.integer(0)]);
    _db.run('DELETE FROM notes WHERE id = ?', [row.integer(0)]);
  }

  void _insertLink(LinkInfo link, int ord, String source, String? text) {
    String? raw;
    var context = '';
    if (text != null) {
      final r = link.targetRange;
      if (r.start >= 0 && r.end <= text.length) raw = r.of(text);
      context = TextSnippets.line(text, link.range.start);
    }
    final t = link.target;
    _db.run('''
INSERT INTO links (source, ord, kind, target, target_key, heading, block_id, alias,
                   range_start, range_end, target_start, target_end, raw_target, context)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', [
      source, ord, link.kind.index, t.target, LinkText.key(t.target), t.heading, t.blockId, t.alias,
      link.range.start, link.range.end, link.targetRange.start, link.targetRange.end, raw, context,
    ]);
  }

  void _insertTask(TaskInfo task, int ord, String path) {
    _db.run('''
INSERT INTO tasks (path, ord, line, state, is_open, text, text_lower, checkbox_start, checkbox_end,
                   range_start, range_end, due, scheduled, start, completed, priority, tags,
                   heading_path, depth)
VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)''', [
      path, ord, task.line, task.state, task.status.isOpen ? 1 : 0, task.text, keyOf(task.text),
      task.checkboxRange.start, task.checkboxRange.end, task.range.start, task.range.end,
      task.due?.iso, task.scheduled?.iso, task.start?.iso, task.completed?.iso, task.priority.index,
      packList(task.tags), packList(task.headingPath), task.depth,
    ]);
    final taskId = _db.lastInsertRowId;
    for (final tag in {for (final t in task.tags) keyOf(_stripHash(t))}) {
      _db.run('INSERT INTO task_tags (task_id, tag_lower) VALUES (?, ?)', [taskId, tag]);
    }
  }
}

/// [old] relocated from under [from] to under [to]; null when it isn't under [from].
VaultPath? _mapped(VaultPath old, VaultPath from, VaultPath to) {
  if (old == from) return to;
  if (!old.isWithin(from)) return null;
  final suffix = from.isRoot ? old.key : old.key.substring(from.key.length + 1);
  return to.isRoot ? VaultPath(suffix) : to.composed.child(suffix);
}

String _stripHash(String tag) => tag.startsWith('#') ? tag.substring(1) : tag;

List<String> _dedupedTags(List<String> tags) {
  final seen = <String>{};
  return [
    for (final raw in tags)
      if (_stripHash(raw) case final tag when tag.isNotEmpty && seen.add(keyOf(tag))) tag,
  ];
}

(String, String?) _encode(PropertyValue value) => switch (value) {
      TextValue(:final text) => ('text', text),
      ListValue(:final items) => ('list', packList(items)),
      NumberValue(value: final n) => ('number', '$n'),
      CheckboxValue(value: final b) => ('checkbox', '$b'),
      DateValue(:final date) => ('date', date.iso),
      DateTimeValue(:final text) => ('datetime', text),
      NullValue() => ('null', null),
    };
