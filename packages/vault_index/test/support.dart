import 'package:obsidian_md/obsidian_md.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

/// A note given by hand (title, tags, aliases, tasks), except that its links come from the
/// real parser (`extractMetadata`) over [body], so ranges and targets are exactly what the
/// app indexes. The body is its plain text too.
final class Note {
  Note(String path,
      {this.title, this.body = '', this.tags = const [], this.aliases = const [], this.tasks = const [], int modified = 1000})
      : path = VaultPath(path),
        modified = DateTime.fromMillisecondsSinceEpoch(modified * 1000);

  final VaultPath path;
  final String? title;
  final String body;
  final List<String> tags, aliases;
  final List<TaskInfo> tasks;
  final DateTime modified;

  NoteMetadata get metadata => NoteMetadata(
        title: title,
        tags: tags,
        aliases: aliases,
        links: extractMetadata(body).links,
        tasks: tasks,
        plainText: body,
        wordCount: body.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length,
      );
}

NoteIndex makeIndex(List<Note> notes, {List<String> files = const []}) {
  final index = NoteIndex.open();
  for (final n in notes) {
    index.upsert(n.path, n.modified, n.metadata, source: n.body);
  }
  for (final f in files) {
    final path = VaultPath(f);
    index.upsertFile(path, path.kind, DateTime.fromMillisecondsSinceEpoch(1000000));
  }
  return index;
}

TaskInfo task(String text,
        {String state = ' ',
        int line = 0,
        String? due,
        TaskPriority priority = TaskPriority.normal,
        List<String> tags = const [],
        List<String> headingPath = const [],
        int depth = 0}) =>
    TaskInfo(
      state: state,
      text: text,
      line: line,
      checkboxRange: const SourceRange(3, 4),
      range: SourceRange(0, text.length + 6),
      due: due == null ? null : LocalDate.tryParse(due),
      priority: priority,
      tags: tags,
      headingPath: headingPath,
      depth: depth,
    );

VaultPath p(String s) => VaultPath(s);

List<String> paths(Iterable<VaultPath> ps) => [for (final x in ps) x.value];
