import '../blocks/source_block.dart';
import '../blocks/split.dart';
import '../edit/edit_result.dart';
import '../source_range.dart';
import 'flashcards.dart';

// A deck's sections (FILE_FORMATS.md "Flashcards": the nearest heading above a card is its
// section) and where a new card goes in the note.

/// A section of a deck: its heading (null: the cards above any heading) and its cards' places.
typedef FlashcardSection = ({String? name, List<int> cards});

/// The sections of [cards], in the note's order: cards in a row under the same heading. A heading
/// without cards is only text, not a section.
List<FlashcardSection> flashcardSections(List<Flashcard> cards) {
  final sections = <FlashcardSection>[];
  for (final (i, card) in cards.indexed) {
    if (sections.isEmpty || sections.last.name != card.section) {
      sections.add((name: card.section, cards: []));
    }
    sections.last.cards.add(i);
  }
  return sections;
}

/// The edit adding a card ([front], [back]) at the end of the note [text], a blank line
/// between it and what is above.
TextEdit addFlashcard(String text, String front, String back) =>
    _insertBlock(text, text.length, flashcardMarkdown(front, back));

/// The edit adding a card ([front], [back]) to [section] of the deck [text], right after the
/// section's last card: the one at [place] among its sections while that has the name, else the
/// last with it. A [section] that has no cards yet is its heading in the text, the card at the end
/// of what is under it; one the note doesn't have is made at the note's end, its heading as deep
/// as the last card's. Without a [section] and with no cards above the headings: the note's end.
TextEdit addFlashcardTo(String text, String? section, String front, String back, {int? place}) =>
    _addTo(text, section, flashcardMarkdown(front, back), place);

/// The edit putting a deleted card back into [section] of the deck [text], as [addFlashcardTo] adds
/// one: [source] is the card as it was written, its record line included.
TextEdit restoreFlashcard(String text, String? section, String source) {
  final lines = source.replaceAll('\r\n', '\n');
  return _addTo(text, section, lines.endsWith('\n') ? lines : '$lines\n', null);
}

TextEdit _addTo(String text, String? section, String markdown, int? place) {
  final blocks = splitBlocks(text);
  final cards = parseFlashcards(text, blocks: blocks);
  final sections = flashcardSections(cards);
  final at = place != null && place >= 0 && place < sections.length && sections[place].name == section
      ? place
      : sections.lastIndexWhere((s) => s.name == section);
  if (at >= 0) return _insertBlock(text, cards[sections[at].cards.last].range.end, markdown);
  final name = section == null ? '' : _oneLine(section);
  if (name.isEmpty) return _insertBlock(text, text.length, markdown);

  var level = 1, offset = 0;
  int? end; // of what is under the heading named so
  var under = false;
  for (final block in blocks) {
    if (block.kind == BlockKind.heading) {
      if (under) end = offset;
      under = flashcardHeading(block) == name;
      if (cards.isEmpty || offset < cards.last.range.start) level = block.headingLevel;
    }
    offset += block.source.length;
  }
  if (under) end = text.length;
  if (end != null) return _insertBlock(text, end, markdown);
  return _insertBlock(text, text.length, '${'#' * level} $name\n\n$markdown');
}

String _oneLine(String name) => name.trim().replaceAll(RegExp(r'\s*[\r\n]+\s*'), ' ');

/// The edit putting [markdown] (whole lines) into [text] at [at], a line's start or the end, a blank
/// line between it and what is above and under it, with the note's line endings.
TextEdit _insertBlock(String text, int at, String markdown) {
  final newline = text.indexOf('\n');
  final ending = newline > 0 && text[newline - 1] == '\r' ? '\r\n' : '\n';
  final above = text.substring(0, at);
  final gap = above.isEmpty || above.endsWith('$ending$ending')
      ? ''
      : above.endsWith('\n')
      ? '\n'
      : '\n\n';
  var lineEnd = text.indexOf('\n', at);
  if (lineEnd < 0) lineEnd = text.length;
  final under = text.substring(at, lineEnd).trim().isEmpty ? '' : '\n';
  return TextEdit(SourceRange.at(at), '$gap$markdown$under'.replaceAll('\n', ending));
}
