import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import '../../services/services.dart';
import '../../workspace/workspace.dart';

/// The notes carrying a tag or one nested in it, newest first, asked again as the index
/// changes.
final tagNotesProvider = StreamProvider.autoDispose.family<List<NoteSummary>, String>((ref, tag) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const []);
  return watchIndex(ref, session.index, (index) => index.notesWithTag(tag), const []);
});

/// A tag's page: `#tag` large, as a note's name, then its notes as forui items (as Home's recent
/// notes), each with the start of its text and its folder at the row's end, as in a search. Tap
/// one to open it in this tab; its menu opens it in a new one. Scrolls with [controller], which
/// the tab owns.
class TagPage extends ConsumerWidget {
  const TagPage({super.key, required this.tag, required this.controller});

  final String tag;
  final ScrollController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pad = context.tokens.padding;
    final place = pageNamePlace(context), row = place.side - pad / 2;
    final notes = ref.watch(tagNotesProvider(tag)).value;
    return CustomScrollView(
      key: const Key('tag-page'),
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            place.side,
            place.top + MediaQuery.paddingOf(context).top,
            place.side,
            0,
          ),
          sliver: SliverToBoxAdapter(
            child: PageColumn(
              child: Text('#$tag', key: const Key('tag-title'), style: pageNameStyle(context)),
            ),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(row, pad, row, pad + MediaQuery.paddingOf(context).bottom),
          sliver: switch (notes) {
            null => const SliverToBoxAdapter(child: SizedBox.shrink()),
            [] => EmptySliver(
              EmptyPage(
                key: const Key('tag-empty'),
                picture: const CatPicture(CatEyes.open),
                title: 'No notes with #$tag',
              ),
            ),
            _ => SliverList.builder(
              itemCount: notes.length,
              itemBuilder: (context, i) => PageColumn(child: _NoteRow(notes[i], tag: tag)),
            ),
          },
        ),
      ],
    );
  }
}

class _NoteRow extends ConsumerWidget {
  const _NoteRow(this.note, {required this.tag});

  final NoteSummary note;

  /// The page's tag: where a phone's ‹ comes back to (internal 1218).
  final String tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folder = note.path.parent;
    void open() => ref
        .read(workspaceProvider.notifier)
        .open(NoteDestination(note.path), from: TagDestination(tag));
    return RowMenu(
      path: note.path,
      title: note.title,
      child: FItem(
        key: ValueKey('tag-note-${note.path.value}'),
        prefix: Icon(pathIcon(context, note.path)),
        title: TitleAndFolder(
          title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          folder: folder == null || folder.isRoot ? '' : folder.value,
        ),
        subtitle: note.excerpt.isEmpty
            ? null
            : Text(
                note.excerpt,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(height: 1.4),
              ),
        onPress: open,
      ),
    );
  }
}
