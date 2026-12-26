import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';

// What the index answers. Plain immutable values: they cross isolates.

bool _same<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

final class NoteSummary {
  const NoteSummary({
    required this.path,
    required this.title,
    required this.modified,
    this.tags = const [],
    this.aliases = const [],
    this.excerpt = '',
  });

  final VaultPath path;

  /// The first H1, else the file stem.
  final String title;
  final DateTime modified;
  final List<String> tags, aliases;

  /// About the first 200 characters of plain text, the title left out.
  final String excerpt;

  @override
  bool operator ==(Object other) =>
      other is NoteSummary &&
      other.path == path &&
      other.title == title &&
      other.modified == modified &&
      other.excerpt == excerpt &&
      _same(other.tags, tags) &&
      _same(other.aliases, aliases);

  @override
  int get hashCode => Object.hash(path, title, modified, excerpt, Object.hashAll(tags));

  @override
  String toString() => 'NoteSummary($path, "$title")';
}

final class Backlink {
  const Backlink({required this.source, required this.sourceTitle, required this.link, required this.context});

  final VaultPath source;
  final String sourceTitle;
  final LinkInfo link;

  /// The line holding the link, for display.
  final String context;

  @override
  bool operator ==(Object other) =>
      other is Backlink &&
      other.source == source &&
      other.sourceTitle == sourceTitle &&
      other.link == link &&
      other.context == context;

  @override
  int get hashCode => Object.hash(source, link, context);

  @override
  String toString() => 'Backlink($source → ${link.target})';
}

/// A plain-text mention of a note's title, file name or alias that isn't a link yet.
final class UnlinkedMention {
  const UnlinkedMention({required this.source, required this.range, required this.context});

  final VaultPath source;

  /// Into the mentioning note's *plain text* (`NoteMetadata.plainText`), not its source.
  final SourceRange range;

  /// The surrounding plain-text line.
  final String context;

  @override
  bool operator ==(Object other) =>
      other is UnlinkedMention && other.source == source && other.range == range && other.context == context;

  @override
  int get hashCode => Object.hash(source, range, context);

  @override
  String toString() => 'UnlinkedMention($source $range)';
}

final class IndexedTask {
  const IndexedTask({required this.path, required this.noteTitle, required this.task});

  final VaultPath path;
  final String noteTitle;
  final TaskInfo task;

  String get id => '${path.key}#L${task.line}';

  @override
  String toString() => 'IndexedTask($id "${task.text}")';
}

final class TaskQuery {
  const TaskQuery({this.includeCompleted = false, this.tag, this.path, this.dueOnOrBefore});

  /// Done and cancelled tasks too.
  final bool includeCompleted;

  /// On the task line or on its note, nested-aware (`area` matches `area/sub`); `#` ignored.
  final String? tag;

  /// A note, or a folder for everything inside it.
  final VaultPath? path;
  final LocalDate? dueOnOrBefore;
}

final class SearchHit {
  const SearchHit({
    required this.path,
    required this.title,
    required this.snippet,
    this.matchRanges = const [],
    this.score = 0,
  });

  final VaultPath path;
  final String title;

  /// Text around the matches; [matchRanges] index into it (UTF-16).
  final String snippet;
  final List<SourceRange> matchRanges;

  /// Higher is better; 0 for filter-only queries.
  final double score;

  @override
  bool operator ==(Object other) =>
      other is SearchHit &&
      other.path == path &&
      other.title == title &&
      other.snippet == snippet &&
      other.score == score &&
      _same(other.matchRanges, matchRanges);

  @override
  int get hashCode => Object.hash(path, title, snippet, score);

  @override
  String toString() => 'SearchHit($path, $score)';
}

final class TagCount {
  const TagCount(this.tag, this.count);
  final String tag;

  /// Notes using the tag or one nested under it.
  final int count;

  @override
  bool operator ==(Object other) => other is TagCount && other.tag == tag && other.count == count;

  @override
  int get hashCode => Object.hash(tag, count);

  @override
  String toString() => '#$tag ($count)';
}

/// A text edit to one file, in its text *as it was indexed*: the file may have changed since,
/// so callers check that the text at [range] still equals [expectedText] and skip it if not.
final class FileEdit {
  const FileEdit({required this.path, required this.range, required this.replacement, this.expectedText});

  final VaultPath path;
  final SourceRange range;
  final String replacement;

  /// What was at [range] when the file was indexed (the old link target).
  final String? expectedText;

  @override
  bool operator ==(Object other) =>
      other is FileEdit &&
      other.path == path &&
      other.range == range &&
      other.replacement == replacement &&
      other.expectedText == expectedText;

  @override
  int get hashCode => Object.hash(path, range, replacement, expectedText);

  @override
  String toString() => 'FileEdit($path $range → "$replacement")';
}

/// Where a scan is: [idle], or [done] of [total] files indexed.
final class IndexProgress {
  const IndexProgress(this.done, this.total);

  static const idle = IndexProgress(0, 0);

  final int done, total;

  bool get isIdle => total == 0;

  @override
  bool operator ==(Object other) => other is IndexProgress && other.done == done && other.total == total;

  @override
  int get hashCode => Object.hash(done, total);

  @override
  String toString() => isIdle ? 'idle' : 'indexing($done/$total)';
}
