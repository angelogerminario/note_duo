import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';


// A deck's records kept in its cards (internal 1381, FILE_FORMATS.md "A card's record").

/// [card]'s record, read from its record line (none: a new card).
CardRecord recordOf(Flashcard card) =>
    card.record.isEmpty ? const CardRecord() : CardRecord.fromFields(card.record);

/// The card that [card] (at [index] when it was read) is in [cards] now: the one at [index] while
/// it has the same front and back, else the first with the same front and back, else the first
/// with the same front; null when it is gone.
Flashcard? cardNow(List<Flashcard> cards, int index, Flashcard card) {
  bool same(Flashcard c) => c.front == card.front && c.back == card.back;
  if (index < cards.length && same(cards[index])) return cards[index];
  return cards.where(same).firstOrNull ?? cards.where((c) => c.front == card.front).firstOrNull;
}

/// The edit giving [card] of the note [text] the record [record], the fields it doesn't know kept.
TextEdit recordEdit(String text, Flashcard card, CardRecord record) =>
    setFlashcardRecord(text, card, record.writtenOver(card.record));

/// The edits writing [old] records (by front, `.noteduo/flashcards.json`'s) into the [cards] of
/// the note [text] that have none.
List<TextEdit> movedRecords(String text, List<Flashcard> cards, Map<String, CardRecord> old) => [
  for (final card in cards)
    if (card.record.isEmpty)
      if (old[StudyRecords.cardKey(card.front)] case final record? when !record.isFresh)
        recordEdit(text, card, record),
];

/// [edits] of [text] (none overlapping) as one replacement, from the first's start to the last's
/// end; null when there are none.
TextEdit? joinedEdits(String text, List<TextEdit> edits) {
  if (edits.isEmpty) return null;
  final sorted = [...edits]..sort((a, b) => a.range.start.compareTo(b.range.start));
  final out = StringBuffer();
  var at = sorted.first.range.start;
  for (final e in sorted) {
    out
      ..write(text.substring(at, e.range.start))
      ..write(e.replacement);
    at = e.range.end;
  }
  return TextEdit(SourceRange(sorted.first.range.start, at), out.toString());
}
