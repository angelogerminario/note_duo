import '../edit/edit_result.dart';
import '../source_range.dart';
import 'kanban.dart';

// Changes to a Kanban board (FILE_FORMATS.md "Kanban boards"), each a slice of the note's text
// laid out as the plugin writes it: a lane is its heading, a blank line, its cards and two blank
// lines; a card `- [ ] Text`, its more lines indented 4 spaces.

/// A new board: the plugin's mark and three lanes, the last one marking its cards done.
const newKanbanBoard =
    '---\n\nkanban-plugin: board\n\n---\n\n'
    '## To Do\n\n\n\n'
    '## Doing\n\n\n\n'
    '## Done\n\n**Complete**\n\n\n';

/// A card's Markdown, to its line ending: [prefix] (`- [ ]`) and [text], its more lines indented
/// by [indent] (blank ones too, so the card goes on), its block id after its first line (its
/// last one, [idLast]).
String kanbanCardMarkdown(
  String text, {
  String prefix = '- [ ]',
  String? blockId,
  bool idLast = false,
  String indent = '    ',
}) {
  final lines = [for (final l in text.replaceAll('\r\n', '\n').trim().split('\n')) l.trimRight()];
  if (blockId != null) {
    final at = idLast ? lines.length - 1 : 0;
    lines[at] = '${lines[at]} ^$blockId';
  }
  return '$prefix ${lines.first}\n${[for (final l in lines.skip(1)) '$indent$l\n'].join()}';
}

/// A lane's heading line (without its line ending): `## ` and [title], a line break `<br>`, its
/// [maxItems] after it.
String kanbanLaneHeading(String title, {int maxItems = 0}) {
  final name = title.trim().replaceAll(RegExp(r'\s*\r?\n\s*'), '<br>');
  return '## $name${maxItems > 0 ? ' ($maxItems)' : ''}';
}

/// The edit adding a card with [cardText] to [lane]: after its last card, or before the others when
/// [first] or when the board prepends ([KanbanBoard.prepends]).
TextEdit addKanbanCard(
  String text,
  KanbanBoard board,
  KanbanLane lane,
  String cardText, {
  bool first = false,
}) {
  final check = lane.complete ? '- [x]' : '- [ ]';
  final at = (first || board.prepends) && lane.cards.isNotEmpty
      ? lane.cards.first.range.start
      : _cardsEnd(lane, lane.cards);
  return TextEdit(SourceRange.at(at), _onNewLine(text, at) + kanbanCardMarkdown(cardText, prefix: check));
}

/// The edit writing [card] as [cardText]: its bullet, check mark, block id and indent kept.
TextEdit editKanbanCard(String text, KanbanCard card, String cardText) {
  final old = card.range.of(text);
  final second = old.indexOf('\n') + 1;
  final indent = second > 0 && second < old.length && old.startsWith('\t', second) ? '\t' : '    ';
  var markdown = kanbanCardMarkdown(
    cardText,
    prefix: text.substring(card.range.start, card.checkAt + 2),
    blockId: card.blockId,
    idLast: card.idLast,
    indent: indent,
  );
  if (!old.endsWith('\n')) markdown = markdown.substring(0, markdown.length - 1);
  return TextEdit(card.range, markdown);
}

/// The edit removing [card].
TextEdit deleteKanbanCard(KanbanCard card) => TextEdit(card.range, '');

/// The edit putting a deleted card back: its lines ([source]) in the lane titled [lane], the
/// [index]th there (the first lane when that one is gone). Null in a board without lanes.
TextEdit? restoreKanbanCard(String text, {required String lane, required int index, required String source}) {
  final lanes = parseKanban(text).lanes;
  if (lanes.isEmpty) return null;
  final to = lanes.where((l) => l.title == lane).firstOrNull ?? lanes.first;
  final at = index >= 0 && index < to.cards.length ? to.cards[index].range.start : _cardsEnd(to, to.cards);
  return TextEdit(SourceRange.at(at), '${_onNewLine(text, at)}$source${source.endsWith('\n') ? '' : '\n'}');
}

/// The edit checking [card] ([checked]) or making it open again.
TextEdit checkKanbanCard(KanbanCard card, bool checked) =>
    TextEdit(SourceRange(card.checkAt, card.checkAt + 1), checked ? 'x' : ' ');

/// The edits moving [card] to [to] at [index] (among [to]'s other cards), as one change: its
/// lines cut and put there. Into a lane marking its cards done it is checked, out of one made
/// open. Null when it stays where it is.
List<TextEdit>? moveKanbanCard(String text, KanbanBoard board, KanbanCard card, KanbanLane to, int index) {
  final from = board.laneOf(card);
  if (from == null) return null;
  final others = [
    for (final c in to.cards)
      if (c != card) c,
  ];
  final i = index.clamp(0, others.length);
  final at = i < others.length ? others[i].range.start : _cardsEnd(to, others);
  if (at == card.range.start || at == card.range.end) return null;
  var lines = card.range.of(text);
  if (!lines.endsWith('\n')) lines += '\n';
  final check = to.complete && !from.complete
      ? 'x'
      : from.complete && !to.complete
      ? ' '
      : null;
  if (check != null) {
    final c = card.checkAt - card.range.start;
    lines = lines.replaceRange(c, c + 1, check);
  }
  return [TextEdit(card.range, ''), TextEdit(SourceRange.at(at), _onNewLine(text, at) + lines)];
}

/// The edits moving [card] to the end of the board's archive (`***`, `## Archive` made after the
/// lanes when there is none).
List<TextEdit> archiveKanbanCard(String text, KanbanBoard board, KanbanCard card) {
  var lines = card.range.of(text);
  if (!lines.endsWith('\n')) lines += '\n';
  final archive = board.archive;
  if (archive != null) {
    final at = _cardsEnd(archive, archive.cards);
    return [TextEdit(card.range, ''), TextEdit(SourceRange.at(at), _onNewLine(text, at) + lines)];
  }
  final at = _lanesEnd(text, board);
  return [
    TextEdit(card.range, ''),
    TextEdit(SourceRange.at(at), '${_blankBefore(text, at)}***\n\n## Archive\n\n$lines'),
  ];
}

/// The edit adding a lane titled [title] after the others (before the archive and the settings).
TextEdit addKanbanLane(String text, KanbanBoard board, String title) {
  final at = _lanesEnd(text, board);
  return TextEdit(SourceRange.at(at), '${_blankBefore(text, at)}${kanbanLaneHeading(title)}\n\n\n\n');
}

/// The edit naming [lane] [title] (its most cards kept).
TextEdit renameKanbanLane(String text, KanbanLane lane, String title) {
  final line = lane.heading.of(text);
  final ending = line.endsWith('\r\n')
      ? '\r\n'
      : line.endsWith('\n')
      ? '\n'
      : '';
  return TextEdit(lane.heading, kanbanLaneHeading(title, maxItems: lane.maxItems) + ending);
}

/// The edit removing [lane] and its cards.
TextEdit deleteKanbanLane(KanbanLane lane) => TextEdit(lane.range, '');

/// The edits moving [lane] to [index] among the others, as one change. Null when it stays.
List<TextEdit>? moveKanbanLane(String text, KanbanBoard board, KanbanLane lane, int index) {
  final others = [
    for (final l in board.lanes)
      if (l.range != lane.range) l,
  ];
  if (others.length == board.lanes.length) return null;
  final i = index.clamp(0, others.length);
  final at = i < others.length
      ? others[i].range.start
      : others.isEmpty
      ? lane.range.start
      : _afterLane(text, others.last);
  if (at == lane.range.start || at == lane.range.end || board.lanes.indexOf(lane) == i) return null;
  var lines = lane.range.of(text);
  if (!lines.endsWith('\n\n')) lines = '${lines.replaceFirst(RegExp(r'[\r\n]*$'), '')}\n\n\n';
  return [TextEdit(lane.range, ''), TextEdit(SourceRange.at(at), _onNewLine(text, at) + lines)];
}

/// Where a card goes after [cards] (the lane's, maybe one left out): after the last, or where
/// the lane's cards start.
int _cardsEnd(KanbanLane lane, List<KanbanCard> cards) => cards.isEmpty ? lane.cardsAt : cards.last.range.end;

/// Where a lane or the archive goes after the lanes.
int _lanesEnd(String text, KanbanBoard board) =>
    board.lanes.isEmpty ? board.lanesEnd : _afterLane(text, board.lanes.last);

/// The end of [lane]'s last line that isn't blank (at least where its cards start), then up to
/// two blank lines, as the plugin leaves after a lane.
int _afterLane(String text, KanbanLane lane) {
  var p = lane.range.end;
  while (p > lane.cardsAt) {
    final s = text.lastIndexOf('\n', p - 2) + 1;
    if (text.substring(s, p).trim().isNotEmpty) break;
    p = s;
  }
  for (var n = 0; n < 2 && p < lane.range.end; n++) {
    var nl = text.indexOf('\n', p);
    if (nl < 0 || nl >= lane.range.end) nl = lane.range.end - 1;
    if (text.substring(p, nl + 1).trim().isNotEmpty) break;
    p = nl + 1;
  }
  return p;
}

/// A line break when [at] is not at a line's start.
String _onNewLine(String text, int at) => at > 0 && text.codeUnitAt(at - 1) != 0x0A ? '\n' : '';

/// The line breaks that put a blank line between what is before [at] and what goes there.
String _blankBefore(String text, int at) {
  if (at == 0) return '';
  if (text.codeUnitAt(at - 1) != 0x0A) return '\n\n';
  final before = text.substring(0, at), content = before.trimRight();
  if (content.isEmpty) return '';
  return '\n'.allMatches(before.substring(content.length)).length >= 2 ? '' : '\n';
}
