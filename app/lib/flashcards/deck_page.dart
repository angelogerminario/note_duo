import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import '../services/services.dart';
import '../workspace/workspace.dart' show PageBack, PageMenu;
import 'card_sheet.dart';
import 'deck_list.dart';
import 'deck_records.dart';
import 'deck_today.dart';
import 'study_choices.dart';
import 'study_records.dart';
import 'study_view.dart';

/// What a round started with: its cards, where each was in the deck, and their records then.
typedef _Study = ({
  List<Flashcard> cards,
  List<int> places,
  List<CardRecord> records,
  StudyOrder order,
  bool answerFirst,
});

/// A deck of flashcards on its page, in place of the editor (internal 1313, 1371): the deck
/// ([DeckList]) and, over it, a round being studied ([StudyView]), which slides in as a page of its
/// own and goes back to the deck with a phone's ‹, a swipe from its left edge or Android's Back
/// ([back], internal 1384). The deck's menu ([deckMenu]: Shuffle, Answer First, Forget My Answers)
/// is a phone's ⋯ ([menu]) or a ⋯ beside Add Card in a wider window. The cards are the note's
/// callouts and each one's record is its record line (FILE_FORMATS.md "Flashcards", internal 1381):
/// an answer rewrites its card's line outside undo ([TextBuffer.applyAside]); adding, editing,
/// deleting and forgetting are edits of the note's open [document], one undo step each, saved as
/// typing is. Records still in `.noteduo/flashcards.json` move into the cards when the deck opens.
/// A note that can't be written keeps its answers while the page shows. Scrolls with [controller],
/// the tab's.
class DeckPage extends ConsumerStatefulWidget {
  const DeckPage({super.key, required this.document, required this.controller, this.menu, this.back});

  final NoteDocument document;
  final ScrollController controller;

  /// The page's additions to a phone's ⋯ menu (`pageMenuProvider`).
  final PageMenu? menu;

  /// The page's step back (`pageBackProvider`): from a round to the deck.
  final PageBack? back;

  @override
  ConsumerState<DeckPage> createState() => _DeckPageState();
}

class _DeckPageState extends ConsumerState<DeckPage> {
  _Study? _studying;

  /// Takes the last deletion's notice away: it would lie over a round's buttons.
  VoidCallback? _dismissDeleted;

  /// How the deck or the round came in.
  PageMove _move = PageMove.none;

  /// A swipe from the left edge back from the round, driving its [PagePush].
  final _swipe = PageSwipe();

  /// The cards open in the list, by place.
  final _opened = <int>{};

  /// Answers to cards of a note that can't be written, by card place.
  final _unsaved = <int, CardRecord>{};

  NoteDocument get _document => widget.document;

  @override
  void initState() {
    super.initState();
    // After the frame: the note changes, and every view of it with it.
    ref.listenManual(
      oldStudyRecordsProvider,
      (_, _) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_moveOldRecords());
      }),
      fireImmediately: true,
    );
  }

  @override
  void dispose() {
    widget.menu?.clear(this);
    widget.back?.clear(this);
    super.dispose();
  }

  List<Flashcard> _cards() {
    final doc = _document.doc;
    return parseFlashcards(doc.text, blocks: [for (final b in doc.blocks) b.block]);
  }

  /// The records of [cards]: their record lines, or what this page keeps for a note that can't
  /// be written (with what the old file has).
  List<CardRecord> _recordsOf(List<Flashcard> cards) {
    if (_document.canEdit) return [for (final c in cards) recordOf(c)];
    final old = ref.read(oldStudyRecordsProvider).value ?? const StudyRecords();
    return [
      for (final (i, c) in cards.indexed)
        _unsaved[i] ?? (c.record.isEmpty ? old.of(_document.path.value, c.front) : recordOf(c)),
    ];
  }

  /// This deck's records in `.noteduo/flashcards.json` (internal 1381) written into its cards that
  /// have none, as one change outside undo; they leave the file once the note has them.
  Future<void> _moveOldRecords() async {
    final old = ref.read(oldStudyRecordsProvider).value;
    if (old == null || !_document.canEdit || !old.decks.containsKey(_document.path.value)) return;
    final document = _document, records = old.decks[document.path.value]!;
    final text = document.doc.text;
    if (joinedEdits(text, movedRecords(text, _cards(), records)) case final edit?) {
      document.applyAside(edit);
    }
    if (document.unsaved) await document.flush();
    if (!mounted || document.unsaved || !document.canEdit) return; // the next time the deck opens
    ref.read(oldStudyRecordsProvider.notifier).takeDeck(document.path);
  }

  void _apply(TextEdit edit) {
    final end = edit.range.start + edit.replacement.length;
    _document.apply(DocEdit(edit.range.start, edit.range.end, edit.replacement, TextSel.collapsed(end)));
  }

  /// A new card's sheet, the section at [place] in the deck picked (none: the last), or a new
  /// section called [newSection].
  void _add([int? place, String? newSection]) {
    final sections = [for (final s in flashcardSections(_cards())) s.name];
    if (sections.isEmpty) sections.add(null);
    openNewCard(
      context,
      sections: sections,
      picked: place ?? sections.length - 1,
      newSection: newSection,
      onSave: _addWritten,
    ).ignore();
  }

  void _addWritten(WrittenCard card) {
    if (!mounted) return;
    final before = _cards();
    _apply(addFlashcardTo(_document.doc.text, card.section, card.front, card.back, place: card.place));
    final now = _cards();
    // The cards after it are one further down.
    var at = 0;
    while (at < before.length && before[at].front == now[at].front && before[at].back == now[at].back) {
      at++;
    }
    _moveOpened((i) => i >= at ? i + 1 : i);
  }

  void _moveOpened(int? Function(int place) to) => setState(() {
    final moved = [for (final i in _opened) ?to(i)];
    _opened
      ..clear()
      ..addAll(moved);
  });

  Future<void> _newSection() async {
    final name = await askName(context, title: 'New Section');
    if (name != null && mounted) _add(null, name);
  }

  /// Edits the card at [index], if it is still the card it was (its record stays with it).
  void _edit(int index, Flashcard card) => openCard(
    context,
    card,
    onSave: (written) {
      if (!mounted) return;
      final now = _cards();
      if (index < now.length && now[index] == card) {
        _apply(editFlashcard(_document.doc.text, card, written.front, written.back));
      }
    },
  ).ignore();

  /// Deletes the card at [index] with its record; a notice puts it back.
  void _delete(int index, Flashcard card) {
    final now = _cards();
    if (index >= now.length || now[index] != card) return;
    final document = _document, source = card.range.of(document.doc.text);
    _moveOpened((i) => i == index ? null : (i > index ? i - 1 : i));
    _apply(deleteFlashcard(document.doc.text, card));
    _dismissDeleted = offerPutBack(
      Notices.of(context),
      document,
      message: 'Card deleted',
      key: const Key('deck-card-deleted'),
      putBack: (text) => restoreFlashcard(text, card.section, source),
      onUndo: () {
        if (mounted) setState(_opened.clear);
      },
    );
  }

  /// [card] of the round answered: its [record] goes to its record line (the session's, so the
  /// day saved is the one shown).
  void _answered(_Study study, Flashcard card, CardRecord record) {
    final place = study.places[study.cards.indexOf(card)];
    if (!_document.canEdit) {
      _unsaved[place] = record;
      return;
    }
    final text = _document.doc.text;
    final now = cardNow(_cards(), place, card);
    if (now != null) _document.applyAside(recordEdit(text, now, record));
  }

  /// A round of [kind]'s cards, shuffled when Shuffle is on: as a queue, the weak ones
  /// weakest first and back by their misses ([StudyOrder.weakFirst]). It slides in over the deck.
  void _study(StudyKind kind) {
    final cards = _cards();
    final records = _recordsOf(cards);
    final picks = studyPicks(kind, records, DateTime.now());
    if (picks.isEmpty) return;
    final shuffle = ref.read(shuffleCardsPreference.provider);
    _dismissDeleted?.call();
    setState(() {
      _move = PageMove.push;
      _studying = (
        cards: [for (final i in picks) cards[i]],
        places: picks,
        records: [for (final i in picks) records[i]],
        order: switch (kind) {
          StudyKind.weak => StudyOrder.weakFirst,
          _ when shuffle => StudyOrder.shuffled,
          _ => StudyOrder.due,
        },
        answerFirst: ref.read(answerFirstPreference.provider),
      );
    });
  }

  /// Back to the deck: it slides back in ([swiped]: it is already there, under the finger).
  void _stop({bool swiped = false}) {
    if (_studying == null) return;
    widget.back?.clear(this);
    setState(() {
      _move = swiped ? PageMove.none : PageMove.pop;
      _studying = null;
    });
  }

  /// How many of the deck's cards are still due today.
  int _dueLeft() {
    final cards = _cards();
    return studyPicks(StudyKind.today, _recordsOf(cards), DateTime.now()).length;
  }

  Future<void> _forget() async {
    if (!await confirmForget(context) || !mounted) return;
    setState(_unsaved.clear);
    if (forgetFlashcardRecords(_document.doc.text, _cards()) case final edit?) _apply(edit);
  }

  List<FItemGroupMixin> _menu() =>
      deckMenu(ref, onForget: _recordsOf(_cards()).any((r) => !r.isFresh) ? _forget : null);

  @override
  Widget build(BuildContext context) {
    final show = ref.watch(showAnswersPreference.provider);
    ref.watch(oldStudyRecordsProvider); // a note that can't be written shows the old file's
    final phone = PageToolbar.shows(context);
    final studying = _studying;
    // A phone's deck menu is its ⋯ (internal 1371), not while studying; a wider window's is beside
    // Add Card. A round's step back is the page's (internal 1384).
    if (phone && studying == null) {
      widget.menu?.set(this, (_) => _menu());
    } else {
      widget.menu?.clear(this);
    }
    if (studying != null) {
      widget.back?.set(this, back: _stop, swipe: _swipe);
    } else {
      widget.back?.clear(this);
    }
    return ListenableBuilder(
      listenable: _document,
      builder: (context, _) {
        Widget deck() {
          final cards = _cards();
          return DeckList(
            name: _document.path.stem,
            cards: cards,
            records: _recordsOf(cards),
            controller: widget.controller,
            phone: phone,
            showAnswers: show,
            opened: _opened,
            menu: _menu,
            onStudy: _study,
            onShowAnswers: () {
              setState(_opened.clear);
              ref.read(devicePreferencesProvider.notifier).set(showAnswersPreference, !show).ignore();
            },
            onOpen: (i) => setState(() => _opened.contains(i) ? _opened.remove(i) : _opened.add(i)),
            onAdd: _document.canEdit ? _add : null,
            onNewSection: _document.canEdit ? _newSection : null,
            onEdit: _document.canEdit ? _edit : null,
            onDelete: _document.canEdit ? _delete : null,
          );
        }

        return PagePush(
          id: studying == null ? 'deck' : 'study',
          move: context.isTouch ? _move : PageMove.none,
          color: context.theme.colors.background,
          swipe: _swipe,
          under: () => _studying == null ? null : (id: 'deck', child: deck()),
          onSwiped: () => _stop(swiped: true),
          child: studying == null
              ? deck()
              // A long card scrolls inside itself: not the page (the phone's bars follow that).
              : NotificationListener<ScrollNotification>(
                  onNotification: (_) => true,
                  child: StudyView(
                    key: const Key('deck-study'),
                    cards: studying.cards,
                    records: studying.records,
                    order: studying.order,
                    answerFirst: studying.answerFirst,
                    dueLeft: _dueLeft,
                    onAnswer: (card, record) => _answered(studying, card, record),
                    onExit: _stop,
                  ),
                ),
        );
      },
    );
  }
}
