import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_index/vault_index.dart';

import '../../design/design.dart';
import 'recent_notes.dart';
import 'recent_tile.dart';

/// A phone's Recent: the last changed notes' cards ([RecentTile], the note itself in miniature) in one
/// row that scrolls sideways from edge to edge, [inset] in from the sides, so the files stay in view
/// under it.
class RecentRow extends ConsumerWidget {
  const RecentRow({super.key, required this.inset});

  final double inset;

  /// About square: under a title of two lines the note still has its half.
  static const _cardWidth = 156.0, _cardHeight = 160.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(recentNotesProvider(recentPage)).value;
    if (notes == null) return const SizedBox(height: _cardHeight);
    if (notes.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: inset),
        child: const NoRecentNotes(),
      );
    }
    return SizedBox(
      height: _cardHeight,
      child: ListView.separated(
        key: const Key('home-recent-row'),
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: inset),
        // A card's shadow and its lift aren't cut.
        clipBehavior: Clip.none,
        itemCount: notes.length,
        separatorBuilder: (context, _) => SizedBox(width: context.tokens.gap * 1.5),
        itemBuilder: (context, i) => _card(ref, notes[i]),
      ),
    );
  }

  Widget _card(WidgetRef ref, NoteSummary note) => SizedBox(
    key: ValueKey(note.path),
    width: _cardWidth,
    child: RecentMenu(
      key: ValueKey('home-file-${note.path.value}'),
      note: note,
      child: RecentTile(note, small: true, onPress: () => openRecent(ref, note)),
    ),
  );
}
