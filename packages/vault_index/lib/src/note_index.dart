import 'dart:io';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:vault/vault.dart';

import 'canvas_words.dart';
import 'fuzzy.dart';
import 'index_types.dart';
import 'schema.dart';
import 'search_query.dart';
import 'sql.dart';
import 'text_utils.dart';

part 'index_links.dart';
part 'index_notes.dart';
part 'index_rename.dart';
part 'index_resolve.dart';
part 'index_search.dart';
part 'index_tasks.dart';
part 'index_write.dart';

/// The queryable index of a vault: a disposable cache in the app's own folders (never in the
/// vault), rebuilt from the files whenever it's lost.
///
/// SQLite with FTS5, synchronous: it lives in one isolate (the index worker, see
/// `IsolateIndexRunner`), which serialises every call. Paths come back in NFC.
final class NoteIndex {
  NoteIndex._(this._db);

  /// Opens (or creates) the index at [path]; null → in memory (tests). Throws
  /// [IndexSchemaTooNew] for an index written by a newer app.
  factory NoteIndex.open([String? path]) {
    final db = Sql.open(path);
    try {
      db.migrate(schemaMigrations);
    } catch (_) {
      db.close();
      rethrow;
    }
    return NoteIndex._(db);
  }

  /// Like [NoteIndex.open], starting over with an empty index when the file is from a newer
  /// app or isn't a readable database.
  static NoteIndex openOrReset(String path) {
    try {
      return NoteIndex.open(path);
    } on IndexSchemaTooNew {
      // Rebuilt below.
    } on SqliteException catch (e) {
      const corrupt = 11, notADatabase = 26;
      if (e.resultCode != corrupt && e.resultCode != notADatabase) rethrow;
    }
    for (final suffix in const ['', '-wal', '-shm']) {
      final f = File('$path$suffix');
      if (f.existsSync()) f.deleteSync();
    }
    return NoteIndex.open(path);
  }

  final Sql _db;

  /// Goes up with every call that changes the index (runners tell listeners).
  int get writeCount => _writes;
  int _writes = 0;

  void close() => _db.close();

  // Updating.

  /// Inserts or replaces a note's entry. With [source] (the exact text [metadata] came
  /// from), link context lines and the raw link targets are stored too (backlink context,
  /// rename checks).
  void upsert(VaultPath path, DateTime modified, NoteMetadata metadata, {String? source}) =>
      _upsertNote(path, modified, metadata, source);

  /// Parses [text] and indexes it.
  void indexNote(VaultPath path, DateTime modified, String text) =>
      _upsertNote(path, modified, extractMetadata(text), text);

  /// [indexNote] for many notes in one transaction; a note that fails is skipped. The paths
  /// indexed.
  List<VaultPath> indexNotes(List<(VaultPath, DateTime, String)> notes) => _indexNotes(notes);

  /// Tracks a file that isn't a note (attachment, drawing, canvas) so links to it resolve; a
  /// canvas's [text] (its file) makes its words searchable. Notes and folders are ignored.
  void upsertFile(VaultPath path, VaultItemKind kind, DateTime modified, {String? text}) =>
      _upsertFile(path, kind, modified, text);

  /// Removes a note or file, or everything inside a folder.
  void remove(VaultPath path) => _remove(path);

  /// Moves a note or file, or everything inside a folder.
  void move(VaultPath from, VaultPath to) => _move(from, to);

  /// The modification date stored for [path], to skip unchanged files.
  DateTime? modifiedDate(VaultPath path) => _modifiedDate(path);

  /// Every indexed path with its modification date in microseconds since the epoch.
  Map<VaultPath, int> stamps() => _stamps();

  /// Every indexed note and file, sorted by code units.
  List<VaultPath> allIndexedPaths() => _indexedPaths();

  // Notes.

  NoteSummary? note(VaultPath path) => _summary(path);

  /// Newest first; none of the notes at, or in the folders at, [without].
  List<NoteSummary> recentNotes(int limit, {List<String> without = const []}) => _recent(limit, without);

  /// The notes right in [folder] (not in the folders inside it), by path.
  List<NoteSummary> notesIn(VaultPath folder) => _inFolder(folder);

  /// Obsidian link resolution: exact path → same folder → shortest path, by name, ignoring
  /// case; aliases last. [from] is the linking note (`''` resolves to it).
  VaultPath? resolve(String target, {VaultPath? from}) => _resolve(target, from);

  /// Fuzzy title/alias/path match for the quick switcher, best first; recents when empty.
  List<NoteSummary> quickSwitcher(String query, {int limit = 50}) => _switcher(query, limit);

  // Links.

  /// Links into [path] from other notes, sorted by source title.
  List<Backlink> backlinks(VaultPath path) => _backlinks(path);

  List<LinkInfo> outgoingLinks(VaultPath path) => _outgoing(path);

  /// Plain-text mentions of the note's title, file name or aliases in notes that don't link
  /// to it yet.
  List<UnlinkedMention> unlinkedMentions(VaultPath path) => _unlinkedMentions(path);

  /// Edits that keep every link to [from] pointing at it once it's moved to [to]: notes,
  /// attachments and folders. Edit paths are the linking files' paths *before* the move (a
  /// self-link is reported at [from]). Each carries `expectedText`. Sorted by path, then by
  /// range descending, so applying them in order keeps the earlier ranges valid.
  List<FileEdit> renamePlan(VaultPath from, VaultPath to) => _renamePlan(from, to);

  // Tags and tasks.

  /// Every tag with its number of notes; a parent counts notes using it or any tag under it
  /// (`area` counts `#area/sub`). Sorted by tag.
  List<TagCount> allTags() => _tagCounts();

  /// Notes with [tag] or a tag nested under it, newest first; `#` ignored.
  List<NoteSummary> notesWithTag(String tag) => _withTag(tag);

  /// Notes whose text property [key] is [value] (the key ignoring case, the value trimmed and
  /// ignoring ASCII case), by path: the decks of flashcards (`noteduo: flashcards`).
  List<VaultPath> notesWithProperty(String key, String value) => _withProperty(key, value);

  /// The canvases that are paper: they have pages.
  List<VaultPath> papers() => _papers();

  /// Ordered by due date (none last), priority (highest first), path, line.
  List<IndexedTask> tasks([TaskQuery query = const TaskQuery()]) => _tasks(query);

  // Search.

  /// Full-text search with operators ([ParsedSearch]), best first.
  List<SearchHit> search(String query, {int limit = 50}) => _search(query, limit);
}
