import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';

import 'index_runner.dart';
import 'index_types.dart';

/// `NoteIndex`'s calls through a runner. Each body captures only its arguments, so it can
/// cross to the worker isolate.
extension IndexQueries on IndexRunner {
  Future<void> indexNote(VaultPath path, DateTime modified, String text) =>
      run((i) => i.indexNote(path, modified, text));
  Future<List<VaultPath>> indexNotes(List<(VaultPath, DateTime, String)> notes) =>
      run((i) => i.indexNotes(notes));
  Future<void> upsertFile(VaultPath path, VaultItemKind kind, DateTime modified, {String? text}) =>
      run((i) => i.upsertFile(path, kind, modified, text: text));
  Future<void> remove(VaultPath path) => run((i) => i.remove(path));
  Future<void> move(VaultPath from, VaultPath to) => run((i) => i.move(from, to));
  Future<DateTime?> modifiedDate(VaultPath path) => run((i) => i.modifiedDate(path));
  Future<Map<VaultPath, int>> stamps() => run((i) => i.stamps());
  Future<List<VaultPath>> allIndexedPaths() => run((i) => i.allIndexedPaths());

  Future<NoteSummary?> note(VaultPath path) => run((i) => i.note(path));
  Future<List<NoteSummary>> recentNotes(int limit, {List<String> without = const []}) =>
      run((i) => i.recentNotes(limit, without: without));
  Future<List<NoteSummary>> notesIn(VaultPath folder) => run((i) => i.notesIn(folder));
  Future<VaultPath?> resolve(String target, {VaultPath? from}) => run((i) => i.resolve(target, from: from));

  /// Those of [targets] (links as written in [from]) that lead nowhere: one call for a whole note.
  Future<Set<String>> unresolved(Set<String> targets, {VaultPath? from}) => run(
        (i) => {
          for (final t in targets)
            if (i.resolve(t, from: from) == null) t,
        },
      );
  Future<List<NoteSummary>> quickSwitcher(String query, {int limit = 50}) =>
      run((i) => i.quickSwitcher(query, limit: limit));

  Future<List<Backlink>> backlinks(VaultPath path) => run((i) => i.backlinks(path));
  Future<List<LinkInfo>> outgoingLinks(VaultPath path) => run((i) => i.outgoingLinks(path));
  Future<List<UnlinkedMention>> unlinkedMentions(VaultPath path) => run((i) => i.unlinkedMentions(path));
  Future<List<FileEdit>> renamePlan(VaultPath from, VaultPath to) => run((i) => i.renamePlan(from, to));

  Future<List<TagCount>> allTags() => run((i) => i.allTags());
  Future<List<NoteSummary>> notesWithTag(String tag) => run((i) => i.notesWithTag(tag));
  Future<List<VaultPath>> notesWithProperty(String key, String value) =>
      run((i) => i.notesWithProperty(key, value));
  Future<List<VaultPath>> papers() => run((i) => i.papers());
  Future<List<IndexedTask>> tasks([TaskQuery query = const TaskQuery()]) => run((i) => i.tasks(query));
  Future<List<SearchHit>> search(String query, {int limit = 50}) => run((i) => i.search(query, limit: limit));
}
