part of 'note_index.dart';

// The Tasks tab's queries.

extension _Tasks on NoteIndex {
  List<IndexedTask> _tasks(TaskQuery query) {
    final conditions = <String>[];
    final args = <Object?>[];
    if (!query.includeCompleted) conditions.add('t.is_open = 1');
    final path = query.path;
    if (path != null && !path.isRoot) {
      conditions.add(withinSql('t.path'));
      args.addAll(withinArgs(path.key));
    }
    if (query.dueOnOrBefore case final due?) {
      conditions.add('t.due IS NOT NULL AND t.due <= ?');
      args.add(due.iso);
    }
    final tag = query.tag == null ? '' : _normalizedTag(query.tag!);
    if (tag.isNotEmpty) {
      // On the task line or on the note, nested-aware.
      conditions.add('(EXISTS (SELECT 1 FROM task_tags tt WHERE tt.task_id = t.id AND ${withinSql('tt.tag_lower')})'
          ' OR EXISTS (SELECT 1 FROM tags g WHERE g.path = t.path AND ${withinSql('g.tag_lower')}))');
      args
        ..addAll(withinArgs(tag))
        ..addAll(withinArgs(tag));
    }
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    return [
      for (final r in _db.query('''
SELECT t.path, n.title, t.line, t.state, t.text, t.checkbox_start, t.checkbox_end, t.range_start, t.range_end,
       t.due, t.scheduled, t.start, t.completed, t.priority, t.tags, t.heading_path, t.depth
FROM tasks t JOIN notes n ON n.path = t.path
$where
ORDER BY t.due IS NULL, t.due, t.priority DESC, t.path, t.line''', args))
        _taskOf(r),
    ];
  }
}

LocalDate? _date(String? iso) => iso == null ? null : LocalDate.tryParse(iso);

IndexedTask _taskOf(Row r) => IndexedTask(
      path: VaultPath(r.text(0)),
      noteTitle: r.text(1),
      task: TaskInfo(
        state: r.text(3),
        text: r.text(4),
        line: r.integer(2),
        checkboxRange: SourceRange(r.integer(5), r.integer(6)),
        range: SourceRange(r.integer(7), r.integer(8)),
        due: _date(r.optionalText(9)),
        scheduled: _date(r.optionalText(10)),
        start: _date(r.optionalText(11)),
        completed: _date(r.optionalText(12)),
        priority: TaskPriority.values.elementAtOrNull(r.integer(13)) ?? TaskPriority.normal,
        tags: unpackList(r.text(14)),
        headingPath: unpackList(r.text(15)),
        depth: r.integer(16),
      ),
    );
