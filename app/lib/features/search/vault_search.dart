import 'package:flutter/widgets.dart';
import 'package:planner/planner.dart' show eventNameOf;
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import '../../services/services.dart';

/// How many names a search lists, and full-text hits; the best names shown over the hits, the
/// rest under Names.
const _nameLimit = 50, _hitLimit = 50, _best = 5;

const _names = 'names', _texts = 'texts';

/// What a search of the vault's files can be narrowed to: where it was found, then the file's kind.
const vaultFilters = [
  CommandFilter(_names, 'Titles', cap: _nameLimit),
  CommandFilter(_texts, 'Contents', cap: _hitLimit),
  CommandFilter('note', 'Notes'),
  CommandFilter('canvas', 'Canvases'),
  CommandFilter('pdf', 'PDFs'),
  CommandFilter('image', 'Pictures'),
];

/// The filter of a file's kind; a kind without one is under All and Titles.
String _kindOf(VaultPath path) => switch (path.kind) {
  VaultItemKind.drawing => VaultItemKind.image.name,
  final kind => kind.name,
};

/// The vault's files as a command dialog's rows (the quick switcher's, a phone's Home's): the recent
/// notes for no query; else the names it matches (notes by title, alias and path as the index
/// ranks them, the other files by name), the best five first, then the notes and canvases with it
/// in their text, the line around it under each. The matched letters are bold.
class VaultSearch {
  VaultSearch(
    BuildContext context,
    this.session, {
    required this.items,
    required this.open,
    this.hidden = const [],
  }) : _kinds = NoteKinds.of(context, listen: false),
       _vault = session.record.name;

  final VaultSession session;

  /// Every file of the vault, for those the index has no names of.
  final Future<List<VaultItem>> Function() items;
  final void Function(VaultPath path) open;

  /// The notes and folders [recent] leaves out; a query finds them still.
  final List<String> hidden;
  final KindPaths _kinds;

  /// The vault's: where a file in no folder is.
  final String _vault;

  Future<List<CommandGroup>> recent() async => [
    (
      label: 'Recent',
      entries: [
        for (final n in await _orEmpty(session.index.recentNotes(_nameLimit, without: hidden)))
          _name((path: n.path, title: n.title), null),
      ],
    ),
  ];

  /// The files whose names match [query], best first.
  Future<List<({VaultPath path, String title})>> names(String query) async {
    final notes = await _orEmpty(session.index.quickSwitcher(query, limit: _nameLimit));
    final matcher = FuzzyMatcher(query);
    final others = [
      for (final item in await _orEmpty(items()))
        if (!item.isFolder && item.kind != VaultItemKind.note)
          if (itemTitle(item.path) case final title when matcher.matches(title).length == 1)
            (path: item.path, title: title, score: matcher.score(title)!),
    ]..sort((a, b) => b.score.compareTo(a.score));
    // The notes keep the index's order; a file goes before the first note whose title is a worse
    // match.
    final all = <({VaultPath path, String title})>[];
    var next = 0;
    for (final n in notes) {
      final score = matcher.score(n.title);
      while (score != null && next < others.length && others[next].score > score) {
        all.add((path: others[next].path, title: others[next].title));
        next++;
      }
      all.add((path: n.path, title: n.title));
    }
    for (final o in others.skip(next)) {
      all.add((path: o.path, title: o.title));
    }
    return all.take(_nameLimit).toList();
  }

  CommandGroup nameGroup(List<({VaultPath path, String title})> names, String query) {
    final matcher = FuzzyMatcher(query);
    return (
      label: 'Notes',
      entries: [for (final (i, n) in names.indexed) _name(n, matcher, more: i >= _best)],
    );
  }

  /// The notes and canvases with [query] in their text, those of the [names] shown left out.
  Future<CommandGroup> textGroup(
    String query,
    List<({VaultPath path, String title})> names, {
    bool Function(VaultPath path)? leaveOut,
  }) async {
    final shown = {for (final n in names.take(_best)) n.path};
    final hits = [
      for (final h in await _orEmpty(session.index.search(query, limit: _hitLimit + _best)))
        if (!shown.contains(h.path) && !(leaveOut?.call(h.path) ?? false)) h,
    ].take(_hitLimit);
    return (
      label: 'In notes',
      entries: [
        for (final h in hits)
          CommandEntry(
            key: ValueKey('quick-switcher-hit:${h.path.value}'),
            icon: pathIconAmong(_kinds, h.path),
            title: TitleAndFolder(
              title: MatchedText(
                _titleOf(h.path, h.title),
                matches: MatchedText.find(_titleOf(h.path, h.title), query),
              ),
              folder: _folderOf(h.path),
            ),
            subtitle: switch (snippetOf(h)) {
              (final line, final matches) => MatchedText(line, matches: matches, maxLines: 2),
            },
            filters: {_texts, _kindOf(h.path)},
            about: h.path,
            onPress: () => open(h.path),
          ),
      ],
    );
  }

  CommandEntry _name(({VaultPath path, String title}) file, FuzzyMatcher? matcher, {bool more = false}) {
    final title = _titleOf(file.path, file.title);
    return CommandEntry(
      key: ValueKey('quick-switcher:${file.path.value}'),
      icon: pathIconAmong(_kinds, file.path),
      title: TitleAndFolder(
        title: MatchedText(title, matches: matcher?.matches(title) ?? const []),
        folder: _folderOf(file.path),
      ),
      filters: {_names, _kindOf(file.path)},
      more: more,
      about: file.path,
      onPress: () => open(file.path),
    );
  }

  /// The folder [path] is in; the vault for one in none, as its note's page says.
  String _folderOf(VaultPath path) => switch (path.parent) {
    final folder? when !folder.isRoot => folder.value,
    _ => _vault,
  };
}

/// An index query that failed (a closed index while the vault switches, an odd FTS query)
/// lists nothing rather than an error.
Future<List<T>> _orEmpty<T>(Future<List<T>> query) async {
  try {
    return await query;
  } on Object {
    return const [];
  }
}

/// What a file is called in the rows: an event by its own name, not its note's.
String _titleOf(VaultPath path, String title) => eventNameOf(path.value) ?? title;
