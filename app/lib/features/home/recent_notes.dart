import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import '../../planner_data/planner_data.dart' show hiddenNotesProvider, isPlannerPath;
import '../../services/services.dart';
import '../../workspace/workspace.dart';
import 'recent_tile.dart';

/// How Home shows its recent notes (picked in Recent's title row and kept on this device, [preference]).
enum RecentLayout {
  /// Rows: the kind, the title, the folder, when it changed.
  list('List', FLucideIcons.list),

  /// Cards in columns, each as tall as its note in miniature.
  masonry('Masonry', FLucideIcons.layoutPanelLeft),

  /// Cards of one size in rows.
  grid('Grid', FLucideIcons.layoutGrid);

  const RecentLayout(this.label, this.icon);

  final String label;
  final IconData icon;

  /// The layout named [name]; the masonry when none is chosen.
  static RecentLayout of(String? name) => values.asNameMap()[name] ?? masonry;

  static const preference = Preference<RecentLayout>('home.recentLayout', _saved, encode: Saved.name);

  static RecentLayout _saved(Object? name) => of(Saved.text(name));
}

/// How many recent notes Home shows first, and how many more each Show more brings.
const recentPage = 12;

/// The open vault's most recently changed notes, as many as asked, asked again as the index changes;
/// without those the Files list hides ([hiddenNotesProvider]).
final recentNotesProvider = StreamProvider.autoDispose.family<List<NoteSummary>, int>((ref, limit) {
  final session = ref.watch(openVaultProvider.select((s) => s.value));
  if (session == null) return Stream.value(const []);
  final hidden = ref.watch(hiddenNotesProvider);
  return watchIndex(ref, session.index, (index) => index.recentNotes(limit, without: hidden), const []);
});

/// Whether the open vault holds no note at all (nor a board or a deck, which are notes): it is new.
final hasNoNotesProvider = Provider.autoDispose<bool>((ref) {
  final items = ref.watch(vaultItemsProvider).value;
  return items != null && !items.any((i) => i.kind == VaultItemKind.note && !isPlannerPath(i.path));
});

/// Home of a new vault, in Recent's place: the cat, and the button for the first note where one can be
/// made ([onNew]).
class NoNotesYet extends StatelessWidget {
  const NoNotesYet({super.key, this.onNew});

  final VoidCallback? onNew;

  @override
  Widget build(BuildContext context) => EmptyPage(
    picture: const CatPicture(CatEyes.open),
    title: 'No notes yet',
    action: onNew == null
        ? null
        : FButton(
            key: const Key('home-first-note'),
            mainAxisSize: .min,
            onPress: onNew,
            child: const Text('New Note'),
          ),
  );
}

/// Recent's title and the layout buttons at its end (forui's ghost icon buttons, the chosen
/// one selected).
class RecentTitle extends ConsumerWidget {
  const RecentTitle({super.key, required this.title});

  /// The section's title, as Home draws its titles.
  final Widget title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(RecentLayout.preference.provider);
    return Row(
      children: [
        Expanded(child: title),
        for (final option in RecentLayout.values)
          toolbarTip(option.label, FButton.icon(
            key: ValueKey('home-layout-${option.name}'),
            variant: .ghost,
            size: .sm,
            selected: option == layout,
            semanticsLabel: option.label,
            onPress: () => ref.read(devicePreferencesProvider.notifier).set(RecentLayout.preference, option),
            child: Icon(option.icon),
          )),
      ],
    );
  }
}

/// The recently changed notes in the device's [RecentLayout]: forui items in the list, cards with
/// the title and the note in miniature ([RecentTile], internal 1282) in the masonry and the grid
/// ([ReflowGrid]). [recentPage] of them, then Show more for as many more. Tap one to open it in this
/// tab; its menu (long press, right click) is the files list's. A phone's are a row of the same cards: `RecentRow`.
class RecentNotes extends ConsumerStatefulWidget {
  const RecentNotes({super.key});

  @override
  ConsumerState<RecentNotes> createState() => _RecentNotesState();
}

class _RecentNotesState extends ConsumerState<RecentNotes> {
  int _limit = recentPage;

  /// The last answer: kept while a longer one is asked for.
  List<NoteSummary>? _notes;

  @override
  Widget build(BuildContext context) {
    // One more than shown: whether there are more.
    if (ref.watch(recentNotesProvider(_limit + 1)).value case final notes?) _notes = notes;
    final notes = _notes;
    final layout = ref.watch(RecentLayout.preference.provider);
    final gap = context.tokens.gap;
    if (notes == null) return const SizedBox.shrink();
    if (notes.isEmpty) return const NoRecentNotes();
    final shown = notes.take(_limit).toList();
    final more = FButton(
      key: const Key('home-show-more'),
      variant: .outline,
      size: .sm,
      mainAxisSize: .min,
      onPress: () => setState(() => _limit += recentPage),
      child: const Text('Show More'),
    );
    final grid = layout == RecentLayout.grid;
    final body = switch (layout) {
      RecentLayout.list => ItemGroup(
        key: const Key('home-recent'),
        divider: .full,
        children: [for (final n in shown) _RecentRow(n)],
      ),
      RecentLayout.masonry || RecentLayout.grid => ReflowGrid(
        key: const Key('home-recent-cards'),
        mode: grid ? ReflowMode.grid : ReflowMode.masonry,
        minColumnWidth: _minCardWidth,
        gap: gap * 1.5,
        children: [
          for (final n in shown)
            KeyedSubtree(
              key: ValueKey(n.path),
              child: grid
                  ? AspectRatio(aspectRatio: RecentTile.ratio, child: _card(n))
                  : _card(n, fits: true),
            ),
        ],
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        body,
        if (notes.length > _limit) Align(alignment: AlignmentDirectional.centerStart, child: more),
      ],
    );
  }

  Widget _card(NoteSummary note, {bool fits = false}) => RecentMenu(
    key: ValueKey('home-file-${note.path.value}'),
    note: note,
    child: RecentTile(note, fits: fits, onPress: () => openRecent(ref, note)),
  );
}

/// A card column's least width, in points (not scaled with the text): three beside an iPad's
/// sidebar, four across the page.
const _minCardWidth = 140.0;

/// In place of the notes while there are none.
class NoRecentNotes extends StatelessWidget {
  const NoRecentNotes({super.key});

  @override
  Widget build(BuildContext context) => Text('No recent notes', style: context.text.mutedSm);
}

void openRecent(WidgetRef ref, NoteSummary note) =>
    ref.read(workspaceProvider.notifier).open(NoteDestination(note.path));

/// [child] with a recent note's menu, the files list's.
class RecentMenu extends StatelessWidget {
  const RecentMenu({super.key, required this.note, required this.child});

  final NoteSummary note;
  final Widget child;

  @override
  Widget build(BuildContext context) => RowMenu(path: note.path, title: note.title, child: child);
}

/// A recent note in the list: its kind, title, folder (none at the root) and when it changed.
class _RecentRow extends ConsumerWidget with FItemMixin {
  const _RecentRow(this.note);

  final NoteSummary note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folder = note.path.parent;
    return RecentMenu(
      note: note,
      child: FItem(
        key: ValueKey('home-file-${note.path.value}'),
        prefix: Icon(pathIcon(context, note.path)),
        title: Text(note.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: folder == null || folder.isRoot
            ? null
            : Text(folder.value, maxLines: 1, overflow: TextOverflow.ellipsis),
        details: Text(relativeTime(note.modified, DateTime.now()), maxLines: 1),
        onPress: () => openRecent(ref, note),
      ),
    );
  }
}
