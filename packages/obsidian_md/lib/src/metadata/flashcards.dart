import '../blocks/quote.dart';
import '../blocks/source_block.dart';
import '../blocks/split.dart';
import '../edit/edit_result.dart';
import '../source_range.dart';
import 'frontmatter.dart';
import 'note_metadata.dart';

// Decks of flashcards (FILE_FORMATS.md "Flashcards"): a note whose `noteduo:` property is
// `flashcards`; each card a foldable callout at the note's top level, its title the front and
// its body the back. Obsidian shows the cards as callouts, the back folded away. What studying
// learns of a card is its record line, a comment among its lines (internal 1381).

/// The property naming what kind of Note Duo note a note is.
const noteKindKey = 'noteduo';

/// [noteKindKey]'s value on a deck of flashcards.
const flashcardsKind = 'flashcards';

/// The callout type new cards get.
const flashcardType = 'question';

/// The Note Duo kind of the note [text] (its `noteduo:` property, trimmed, lower case), or null.
/// Reads the frontmatter only.
String? noteKindOf(String text) {
  final end = frontmatterEnd(text);
  return end == null ? null : noteKindIn(parseFrontmatter(text.substring(0, end), 0));
}

/// The `noteduo:` property among [properties] (trimmed, lower case), or null.
String? noteKindIn(Iterable<Property> properties) {
  for (final p in properties) {
    if (p.key.toLowerCase() != noteKindKey) continue;
    return switch (p.value) {
      TextValue(:final text) => text.trim().toLowerCase(),
      _ => null,
    };
  }
  return null;
}

/// Whether the note [text] is a deck of flashcards.
bool isFlashcardDeck(String text) => noteKindOf(text) == flashcardsKind;

/// Where the note's frontmatter ends (after its closing line's line ending), or null when it
/// has none (the block splitter's rule: `---` on the first line, closed by `---` or `...`).
int? frontmatterEnd(String text) {
  var start = 0, index = 0;
  while (start < text.length) {
    var nl = text.indexOf('\n', start);
    final next = nl < 0 ? text.length : nl + 1;
    if (nl < 0) nl = text.length;
    final line = text.substring(start, nl).trimRight();
    if (index == 0 && line != '---') return null;
    if (index > 0 && (line == '---' || line == '...')) return next;
    start = next;
    index++;
  }
  return null;
}

/// A card of a deck: a foldable callout.
final class Flashcard {
  const Flashcard({
    required this.range,
    required this.type,
    required this.fold,
    required this.front,
    required this.back,
    this.section,
    this.record = const {},
    this.recordRange,
  });

  /// The callout's lines in the note, from its header's start to its last line's line ending.
  final SourceRange range;

  /// The callout's type, lower case (`question`).
  final String type;

  /// `-` (folded in Obsidian) or `+` (open).
  final String fold;

  /// The callout's title, as written (Markdown).
  final String front;

  /// The callout's body without one level of quote markers (Markdown), its blank lines at the
  /// end left out.
  final String back;

  /// The nearest heading above the card, as written, or null.
  final String? section;

  /// Its record line's fields (`<!--noteduo key=value …-->`, FILE_FORMATS.md "A card's record"),
  /// none when it has no record line; the line is not part of [back].
  final Map<String, String> record;

  /// The record line in the note, from its start to after its line ending, or null.
  final SourceRange? recordRange;

  @override
  bool operator ==(Object other) =>
      other is Flashcard &&
      other.range == range &&
      other.type == type &&
      other.fold == fold &&
      other.front == front &&
      other.back == back &&
      other.section == section &&
      other.recordRange == recordRange &&
      other.record.length == record.length &&
      record.entries.every((e) => other.record[e.key] == e.value);

  @override
  int get hashCode => Object.hash(range, type, fold, front, back, section, recordRange);

  @override
  String toString() =>
      'Flashcard($range, $type$fold "$front" / "$back"${section == null ? '' : ' in $section'})';
}

/// The cards of the note [text] (its [blocks] when they are at hand), in order. A card is a
/// callout header with a fold mark (`> [!type]- Title`, `+` too) at the top level (its `>` first
/// on the line, not in a list or a quote) and the quoted lines under it; a callout without one
/// isn't a card.
List<Flashcard> parseFlashcards(String text, {List<SourceBlock>? blocks}) {
  final all = blocks ?? splitBlocks(text);
  final cards = <Flashcard>[];
  String? section;
  var at = 0;
  for (var i = 0; i < all.length; i++) {
    final b = all[i];
    final start = at;
    at += b.source.length;
    if (b.kind == BlockKind.heading) {
      section = flashcardHeading(b);
      continue;
    }
    if (b.kind != BlockKind.calloutHeader || b.quoteLevel != 1 || !b.source.startsWith('>')) continue;
    final field = b.source.substring(b.prefixLength, b.contentEnd);
    final fold = calloutFoldOf(field);
    if (fold == null) continue;
    final bodyStart = at;
    while (i + 1 < all.length && _inBody(all[i + 1])) {
      at += all[++i].source.length;
    }
    final body = _unquoted(text, bodyStart, at);
    cards.add(
      Flashcard(
        range: SourceRange(start, at),
        type: b.calloutType ?? '',
        fold: fold,
        front: field.substring(calloutTitleStartOf(field)).trim(),
        back: body.back,
        section: section,
        record: body.record,
        recordRange: body.recordRange,
      ),
    );
  }
  return cards;
}

/// Whether [b] goes on the callout above it: a quoted line that doesn't start another
/// top-level callout.
bool _inBody(SourceBlock b) => b.quoteLevel >= 1 && !(b.kind == BlockKind.calloutHeader && b.quoteLevel == 1);

/// A heading's words, as a card's section has them ([Flashcard.section]).
String flashcardHeading(SourceBlock b) {
  var t = b.source.substring(b.prefixLength, b.contentEnd).trim();
  final closing = RegExp(r'\s+#+$').firstMatch(t);
  if (closing != null) t = t.substring(0, closing.start);
  return t;
}

/// A record line once its quote marker is off: `<!--noteduo …-->` alone on it.
final _recordLine = RegExp(r'^\s*<!--noteduo(?:\s+(.*?))?\s*-->\s*$');

/// The lines of `text[from, to)` without one level of quote markers, joined by `\n`, the blank
/// ones at the end left out; the record lines left out too, the last one read.
({String back, Map<String, String> record, SourceRange? recordRange}) _unquoted(
  String text,
  int from,
  int to,
) {
  final lines = <String>[];
  var record = const <String, String>{};
  SourceRange? recordRange;
  var start = from;
  while (start < to) {
    var nl = text.indexOf('\n', start);
    if (nl < 0 || nl > to) nl = to;
    final end = nl > start && text.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
    final (_, after) = readQuoteMarkers(text, start, end, maxLevels: 1);
    final line = text.substring(after, end);
    if (_recordLine.firstMatch(line) case final m?) {
      record = parseRecordFields(m.group(1) ?? '');
      recordRange = SourceRange(start, nl < to ? nl + 1 : to);
    } else {
      lines.add(line);
    }
    start = nl + 1;
  }
  while (lines.isNotEmpty && lines.last.trim().isEmpty) {
    lines.removeLast();
  }
  return (back: lines.join('\n'), record: record, recordRange: recordRange);
}

/// A record line's fields: `key=value` words (a word without `=` is skipped; a key twice: the
/// last).
Map<String, String> parseRecordFields(String inside) => {
  for (final word in inside.split(RegExp(r'\s+')))
    if (word.indexOf('=') case final eq when eq > 0) word.substring(0, eq): word.substring(eq + 1),
};

/// A card's record line for [fields] (quoted, no line ending): spaces in a value, and `--`, are
/// taken out so the line reads back the same.
String recordLineOf(Map<String, String> fields) {
  String clean(String s) => s.replaceAll(RegExp(r'\s+'), '').replaceAll('--', '-');
  final words = [
    for (final MapEntry(:key, :value) in fields.entries)
      if (clean(key).isNotEmpty && !key.contains('=')) '${clean(key)}=${clean(value)}',
  ];
  return '> <!--noteduo ${words.join(' ')}-->';
}

/// A callout header field's fold mark (`[!type]-`, `[!type]+`), or null when it can't fold.
String? calloutFoldOf(String field) {
  final close = field.indexOf(']');
  if (close < 0 || close + 1 >= field.length) return null;
  final c = field[close + 1];
  return c == '+' || c == '-' ? c : null;
}

/// Where a callout header field's title starts (`[!type]± ` skipped); the field's length when
/// it has none.
int calloutTitleStartOf(String field) {
  final close = field.indexOf(']');
  var at = close < 0 ? 0 : close + 1;
  if (at < field.length && (field[at] == '+' || field[at] == '-')) at++;
  while (at < field.length && field[at] == ' ') {
    at++;
  }
  return at;
}

/// A card's Markdown: a callout of [type] folded by [fold], titled [front] (on one line), its
/// body [back], each line quoted, then its [record] line when it has one; ends with a line
/// ending.
String flashcardMarkdown(
  String front,
  String back, {
  String type = flashcardType,
  String fold = '-',
  Map<String, String> record = const {},
}) {
  final title = front.trim().replaceAll(RegExp(r'\s*\r?\n\s*'), ' ');
  final head = '> [!$type]$fold${title.isEmpty ? '' : ' $title'}\n';
  final body = back.replaceAll('\r\n', '\n').trimRight();
  final tail = record.isEmpty ? '' : '${recordLineOf(record)}\n';
  if (body.trim().isEmpty) return head + tail;
  return head + [for (final l in body.split('\n')) l.isEmpty ? '>\n' : '> $l\n'].join() + tail;
}

/// The edit writing [card] of the note [text] as [front] and [back], its type, fold and record
/// kept (no line ending added where the note ended without one).
TextEdit editFlashcard(String text, Flashcard card, String front, String back) {
  var markdown = flashcardMarkdown(front, back, type: card.type, fold: card.fold, record: card.record);
  if (!card.range.of(text).endsWith('\n')) markdown = markdown.substring(0, markdown.length - 1);
  return TextEdit(card.range, markdown);
}

/// The edit removing [card] from the note [text], with the blank line after it (before it, at
/// the end of the note), so the cards around it keep one between them.
TextEdit deleteFlashcard(String text, Flashcard card) {
  var start = card.range.start, end = card.range.end;
  final next = _blankLineAt(text, end);
  if (next != null) {
    end = next;
  } else if (start > 0) {
    final before = _blankLineBefore(text, start);
    if (before != null) start = before;
  }
  return TextEdit(SourceRange(start, end), '');
}

/// The end of the blank line starting at [at] (after its line ending), or null.
int? _blankLineAt(String text, int at) {
  if (at >= text.length) return null;
  var nl = text.indexOf('\n', at);
  if (nl < 0) nl = text.length;
  if (text.substring(at, nl).trim().isNotEmpty) return null;
  return nl < text.length ? nl + 1 : nl;
}

/// The start of the blank line ending right before [at] (a line start), or null.
int? _blankLineBefore(String text, int at) {
  if (at < 1 || text.codeUnitAt(at - 1) != 0x0A) return null;
  final start = at >= 2 ? text.lastIndexOf('\n', at - 2) + 1 : 0;
  return text.substring(start, at - 1).trim().isEmpty ? start : null;
}

/// The edit giving [card] of the note [text] the record [fields]: its record line changed in
/// place, or added as its last line; none taken out (no edit when there was none).
TextEdit setFlashcardRecord(String text, Flashcard card, Map<String, String> fields) {
  final crlf = card.range.of(text).contains('\r\n');
  final ending = crlf ? '\r\n' : '\n';
  if (card.recordRange case final line?) {
    final old = line.of(text);
    final kept = old.endsWith('\r\n') ? '\r\n' : (old.endsWith('\n') ? '\n' : '');
    return TextEdit(line, fields.isEmpty ? '' : recordLineOf(fields) + kept);
  }
  if (fields.isEmpty) return TextEdit(SourceRange.at(card.range.end), '');
  final endsLine = card.range.of(text).endsWith('\n');
  return TextEdit(
    SourceRange.at(card.range.end),
    endsLine ? recordLineOf(fields) + ending : ending + recordLineOf(fields),
  );
}

/// The edit taking every record line of [cards] (the note [text]'s) out, as one replacement from
/// the first to the last; null when none has one.
TextEdit? forgetFlashcardRecords(String text, List<Flashcard> cards) {
  final lines = [for (final c in cards) ?c.recordRange]..sort((a, b) => a.start.compareTo(b.start));
  if (lines.isEmpty) return null;
  final from = lines.first.start, to = lines.last.end;
  final kept = StringBuffer();
  var at = from;
  for (final line in lines) {
    kept.write(text.substring(at, line.start));
    at = line.end;
  }
  return TextEdit(SourceRange(from, to), kept.toString());
}
