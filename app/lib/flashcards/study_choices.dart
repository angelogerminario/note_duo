import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/services.dart';

// How studying goes on this device (internal 1371, in place of the Options sheet): two switches
// in the deck's menu. Study itself picks the cards (spaced repetition), so there is no order to
// choose.

/// Whether a round goes in a random order: off, Study takes the most overdue first and All Cards
/// the deck's order.
const shuffleCardsPreference = Preference<bool>('flashcards.shuffle', Saved.flag);

/// Whether a card shows its answer first, its question being what is guessed.
const answerFirstPreference = Preference<bool>('flashcards.answerFirst', Saved.flag);

/// Whether a deck's list shows its answers (the eye; internal 1382): off, each is covered until its
/// card is opened, so they aren't seen before studying. A new key: `flashcards.hideAnswers` was
/// off unless set, and every deck starts hidden now.
const showAnswersPreference = Preference<bool>('flashcards.showAnswers', Saved.flag);

/// The deck's menu (internal 1371; cards are added from the list): the two switches, and Forget My Answers ([onForget], when the deck has answers to forget). A phone's ⋯
/// shows it under the note's modes; a wider window's deck has a ⋯ of its own.
List<FItemGroupMixin> deckMenu(WidgetRef ref, {VoidCallback? onForget}) {
  final preferences = ref.read(devicePreferencesProvider.notifier);
  final shuffle = ref.read(shuffleCardsPreference.provider);
  final answerFirst = ref.read(answerFirstPreference.provider);
  return [
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('deck-shuffle'),
          icon: FLucideIcons.shuffle,
          title: 'Shuffle',
          checked: shuffle,
          onPress: () => preferences.set(shuffleCardsPreference, !shuffle).ignore(),
        ),
        MenuAction(
          key: const Key('deck-answer-first'),
          icon: FLucideIcons.flipHorizontal,
          title: 'Answer First',
          checked: answerFirst,
          onPress: () => preferences.set(answerFirstPreference, !answerFirst).ignore(),
        ),
      ],
    ),
    if (onForget != null)
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('deck-forget'),
            icon: FLucideIcons.rotateCcw,
            title: 'Forget My Answers…',
            destructive: true,
            onPress: onForget,
          ),
        ],
      ),
  ];
}

/// Asks before the deck's answers are forgotten; true to forget them.
Future<bool> confirmForget(BuildContext context) => askConfirm(
  context,
  id: 'deck-forget',
  title: 'Forget your answers?',
  message: 'Clears your progress for every card in this deck.',
  action: 'Forget',
  destructive: true,
);
