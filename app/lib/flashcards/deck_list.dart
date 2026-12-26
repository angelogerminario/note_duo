import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import 'deck_cards.dart';
import 'deck_today.dart';

/// A deck's page when it isn't being studied (`DeckPage`): its name and what it holds, the counts and
/// Study ([DeckToday]), then the cards under their sections' headings, each section with a row at its
/// end that adds a card to it, and New Section under the last. The answers are covered until
/// [showAnswers] (the eye beside the first heading). A tap opens a card ([onOpen], [opened] are the
/// open ones): its own answer sharp, Edit and Delete under it. Add Card and the deck's ⋯ ([menu])
/// are beside the name in a wider window; a phone has the menu in its ⋯. Scrolls with [controller].
/// Keys: `deck-add`, `deck-add-to-<section>`, `deck-new-section`.
class DeckList extends StatelessWidget {
  const DeckList({
    super.key,
    required this.name,
    required this.cards,
    required this.records,
    required this.controller,
    required this.phone,
    required this.showAnswers,
    required this.opened,
    required this.menu,
    required this.onStudy,
    required this.onShowAnswers,
    required this.onOpen,
    this.onAdd,
    this.onNewSection,
    this.onEdit,
    this.onDelete,
  });

  final String name;
  final List<Flashcard> cards;
  final List<CardRecord> records;
  final ScrollController controller;
  final bool phone, showAnswers;
  final Set<int> opened;
  final List<FItemGroupMixin> Function() menu;
  final ValueChanged<StudyKind> onStudy;
  final VoidCallback onShowAnswers;
  final ValueChanged<int> onOpen;

  /// Adds to the section at a place in the deck, null: the last. All null when the note can't be
  /// edited.
  final void Function([int? section])? onAdd;
  final VoidCallback? onNewSection;
  final void Function(int index, Flashcard card)? onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    final gap = context.tokens.gap;
    final place = pageNamePlace(context);
    final groups = flashcardSections(cards);
    final sections = [for (final g in groups) ?g.name];
    final eye = toolbarTip(showAnswers ? 'Hide Answers' : 'Show Answers', FButton.icon(
      key: const Key('deck-hide-answers'),
      variant: .ghost,
      semanticsLabel: showAnswers ? 'Hide Answers' : 'Show Answers',
      onPress: onShowAnswers,
      child: Icon(showAnswers ? AppIcons.hide : AppIcons.show),
    ));
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: gap / 2,
            children: [
              Text(name, style: pageNameStyle(context)),
              Text(_holds(cards.length, sections), key: const Key('deck-count'), style: context.text.mutedSm),
            ],
          ),
        ),
        if (!phone) ...[
          if (onAdd case final add?)
            FButton(
              key: const Key('deck-add'),
              variant: .outline,
              mainAxisSize: .min,
              prefix: const Icon(AppIcons.add),
              onPress: add,
              child: const Text('Add Card'),
            ),
          Builder(
            builder: (context) => toolbarTip('Deck Menu', FButton.icon(
              key: const Key('deck-menu'),
              variant: .outline,
              semanticsLabel: 'Deck Menu',
              onPress: () => showMenuOverlay(context: context, menu: menu()),
              child: const Icon(AppIcons.more),
            )),
          ),
        ],
      ],
    );
    return CustomScrollView(
      key: const Key('deck-page'),
      controller: controller,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            place.side,
            place.top + MediaQuery.paddingOf(context).top,
            place.side,
            pad * 2 + MediaQuery.paddingOf(context).bottom,
          ),
          sliver: SliverToBoxAdapter(
            // Scrolling moves the rows as painted: a long deck isn't painted again each frame.
            child: RepaintBoundary(
              child: PageColumn(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final wide = box.maxWidth >= 560 * context.tokens.scaling;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: pad * 1.5,
                      children: [
                        header,
                        if (cards.isEmpty)
                          EmptyPage(
                            key: const Key('deck-empty'),
                            picture: const CatPicture(CatEyes.open),
                            title: 'No cards',
                            action: switch (onAdd) {
                              final add? => FButton(
                                key: const Key('deck-add-first'),
                                variant: .outline,
                                mainAxisSize: .min,
                                prefix: const Icon(AppIcons.add),
                                onPress: add,
                                child: const Text('Add Card'),
                              ),
                              null => null,
                            },
                          )
                        else
                          DeckToday(records: records, onStudy: onStudy),
                        for (final (g, (name: section, cards: group)) in groups.indexed)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: gap,
                            children: [
                              if (section != null || g == 0)
                                Row(
                                  children: [
                                    Expanded(child: _heading(context, section ?? 'Cards', group.length)),
                                    if (g == 0) eye,
                                  ],
                                ),
                              TileGroup(
                                children: [
                                  for (final i in group) _row(i, cards[i], wide: wide),
                                  if (onAdd case final add?) _addRow(context, g, section, add),
                                ],
                              ),
                            ],
                          ),
                        if (onNewSection case final add? when cards.isNotEmpty)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: FButton(
                              key: const Key('deck-new-section'),
                              variant: .ghost,
                              mainAxisSize: .min,
                              prefix: const Icon(AppIcons.folder),
                              onPress: add,
                              child: const Text('New Section'),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(BuildContext context, String text, int count) => Text.rich(
    TextSpan(
      text: text,
      children: [
        TextSpan(
          text: '  $count',
          style: context.text.mutedSm.copyWith(fontSize: context.text.heading.fontSize),
        ),
      ],
    ),
    style: context.text.heading,
  );

  /// The row at a section's end: a new card goes there.
  FTile _addRow(BuildContext context, int g, String? section, void Function([int?]) add) {
    final color = context.theme.colors.primary;
    return FTile(
      key: Key('deck-add-to-$g'),
      prefix: Icon(AppIcons.add, color: color),
      title: Text(
        section == null ? 'Add Card' : 'Add to $section',
        style: TextStyle(color: color, fontWeight: FontWeight.w500),
      ),
      onPress: () => add(g),
    );
  }

  CardRow _row(int i, Flashcard card, {required bool wide}) {
    final edit = onEdit, delete = onDelete;
    return CardRow(
      key: ValueKey('deck-card-$i'),
      card: card,
      record: records[i],
      wide: wide,
      hidden: !showAnswers && !opened.contains(i),
      open: opened.contains(i),
      onPress: () => onOpen(i),
      onEdit: edit == null ? null : () => edit(i, card),
      onDelete: delete == null ? null : () => delete(i, card),
    );
  }
}

/// What a deck holds, in words: "No cards yet", "6 cards in Spanish and Science", "12 cards in 4
/// sections".
String _holds(int cards, List<String> sections) {
  final count = switch (cards) {
    0 => 'No cards yet',
    1 => '1 card',
    final n => '$n cards',
  };
  return switch (sections) {
    _ when cards == 0 => count,
    [] => count,
    [final one] => '$count in $one',
    [final a, final b] => '$count in $a and $b',
    _ => '$count in ${sections.length} sections',
  };
}
