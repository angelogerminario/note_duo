import 'dart:convert';

import '../source_range.dart';
import 'flashcards.dart' show frontmatterEnd;
import 'frontmatter.dart';
import 'note_metadata.dart';

// Kanban boards (FILE_FORMATS.md "Kanban boards"): a note in Obsidian's Kanban plugin's
// Markdown, marked `kanban-plugin: board`; each `## ` heading a lane, its task items the cards,
// an archive (`***`, `## Archive`) and the plugin's settings comment at the end.

/// The property marking a board.
const kanbanKey = 'kanban-plugin';

/// [kanbanKey]'s values that make a note a board (`board`, the plugin's; the others its older
/// name and its other views).
const kanbanValues = ['board', 'basic', 'list', 'table'];

/// Whether the note [text] is a Kanban board. Reads the frontmatter only.
bool isKanbanBoard(String text) {
  final end = frontmatterEnd(text);
  if (end == null) return false;
  for (final p in parseFrontmatter(text.substring(0, end), 0)) {
    if (p.key.toLowerCase() != kanbanKey) continue;
    return switch (p.value) {
      TextValue(:final text) => kanbanValues.contains(text.trim().toLowerCase()),
      _ => false,
    };
  }
  return false;
}

/// A card: a task item of a lane, with its more lines.
final class KanbanCard {
  const KanbanCard({
    required this.range,
    required this.checkAt,
    required this.text,
    this.blockId,
    this.idLast = false,
  });

  /// Its lines, to the last one's line ending.
  final SourceRange range;

  /// Where its check mark is (the character between `[` and `]`).
  final int checkAt;

  /// Its text (Markdown): the more lines without their indent, `<br>` a line break, the block id
  /// left out.
  final String text;

  /// Its block id (`^id` at the end of its first or last line), or null.
  final String? blockId;

  /// Its [blockId] ends its last line, not its first (the plugin's way for a card over lines).
  final bool idLast;

  /// Its check mark in [note] (a space when open).
  String checkIn(String note) => note[checkAt];

  bool checkedIn(String note) => checkIn(note) != ' ';

  @override
  bool operator ==(Object other) =>
      other is KanbanCard &&
      other.range == range &&
      other.checkAt == checkAt &&
      other.text == text &&
      other.blockId == blockId &&
      other.idLast == idLast;

  @override
  int get hashCode => Object.hash(range, checkAt, text, blockId, idLast);

  @override
  String toString() => 'KanbanCard($range, "$text"${blockId == null ? '' : ' ^$blockId'})';
}

/// A lane: a `## ` heading and the cards under it.
final class KanbanLane {
  const KanbanLane({
    required this.range,
    required this.heading,
    required this.title,
    required this.maxItems,
    required this.complete,
    required this.cardsAt,
    required this.cards,
  });

  /// From its heading to the next lane (the archive, the settings, the note's end).
  final SourceRange range;

  /// Its heading's line, to its line ending.
  final SourceRange heading;

  /// Its title (`<br>` a line break; the ` (N)` of [maxItems] left out).
  final String title;

  /// The most cards it takes (` (N)` after its title), 0 for no limit.
  final int maxItems;

  /// A `**Complete**` line marks it: its cards are done.
  final bool complete;

  /// Where its first card goes: after its heading, the blank line under it and the
  /// `**Complete**` line.
  final int cardsAt;

  final List<KanbanCard> cards;

  @override
  String toString() => 'KanbanLane("$title", $range, ${cards.length} cards)';
}

/// A board: its lanes, the archive, the settings.
final class KanbanBoard {
  const KanbanBoard({
    required this.lanes,
    required this.lanesEnd,
    this.archive,
    this.settings,
    this.settingsJson = const {},
  });

  final List<KanbanLane> lanes;

  /// Where a new lane goes: before the archive and the settings.
  final int lanesEnd;

  /// The archive (`***` and `## Archive`, its cards), or null.
  final KanbanLane? archive;

  /// The settings comment (`%% kanban:settings` to the end), or null.
  final SourceRange? settings;

  /// The settings' JSON (empty without it or when it can't be read).
  final Map<String, Object?> settingsJson;

  /// A lane's width in points (`lane-width`, 272 when unset).
  double get laneWidth => switch (settingsJson['lane-width']) {
    final num w when w > 0 => w.toDouble(),
    _ => 272,
  };

  /// New cards go first in their lane (`new-card-insertion-method`: prepend, prepend-compact).
  bool get prepends => '${settingsJson['new-card-insertion-method'] ?? ''}'.startsWith('prepend');

  /// The cards show their check box (`show-checkboxes`).
  bool get showsCheckboxes => settingsJson['show-checkboxes'] == true;

  /// The lane holding [card], or null.
  KanbanLane? laneOf(KanbanCard card) {
    for (final lane in lanes) {
      if (lane.cards.contains(card)) return lane;
    }
    return null;
  }

  int get cardCount => lanes.fold(0, (n, l) => n + l.cards.length);
}

final _heading = RegExp(r'^##(?:[ \t]+(.*?))?[ \t]*$');
final _task = RegExp(r'^[-*+][ \t]\[(.)\](?:[ \t](.*))?$');
final _rule = RegExp(r'^ {0,3}(?:(?:\*[ \t]*){3,}|(?:-[ \t]*){3,}|(?:_[ \t]*){3,})$');
final _maxItems = RegExp(r'^(.*?)\s*\((\d+)\)$');
final _blockId = RegExp(r'\s+\^([a-zA-Z0-9-]+)$');
final _br = RegExp(r'<br\s*/?>', caseSensitive: false);

/// The board in the note [text] (whether it is one or not: [isKanbanBoard]).
KanbanBoard parseKanban(String text) {
  final lanes = <KanbanLane>[];
  _LaneBuilder? lane, archive;
  _CardBuilder? card;
  int? rule; // a `***` line's start, blank lines since
  int? settings;
  var start = frontmatterEnd(text) ?? 0;
  void endCard() {
    if (card != null) (archive ?? lane)?.cards.add(card!.build(text));
    card = null;
  }

  void endLane(int at) {
    endCard();
    if (lane != null && archive == null) lanes.add(lane!.build(at));
    lane = null;
  }

  while (start < text.length) {
    var nl = text.indexOf('\n', start);
    final next = nl < 0 ? text.length : nl + 1;
    if (nl < 0) nl = text.length;
    final end = nl > start && text.codeUnitAt(nl - 1) == 0x0D ? nl - 1 : nl;
    final line = text.substring(start, end);
    if (line.startsWith('%% kanban:settings')) {
      settings = start;
      break;
    }
    final current = card;
    if (current != null && (line.startsWith('    ') || line.startsWith('\t'))) {
      current.extend(next, line);
      start = next;
      continue;
    }
    endCard();
    final heading = _heading.firstMatch(line);
    final task = _task.firstMatch(line);
    final into = archive ?? lane;
    if (heading != null) {
      final title = heading.group(1) ?? '';
      if (rule != null && title.trim() == 'Archive' && archive == null) {
        endLane(rule);
        archive = _LaneBuilder(rule, start, next, title);
      } else if (archive == null) {
        endLane(start);
        lane = _LaneBuilder(start, start, next, title);
      }
      rule = null;
    } else if (_rule.hasMatch(line)) {
      rule = start;
    } else if (line.trim().isEmpty) {
      if (into != null && into.cards.isEmpty && into.cardsAt == start && !into.blankSeen) {
        into
          ..cardsAt = next
          ..blankSeen = true;
      }
    } else if (task != null && into != null) {
      card = _CardBuilder(start, next, start + line.indexOf('[') + 1, task.group(2) ?? '');
      rule = null;
    } else if (line.trim() == '**Complete**' && into != null && into.cards.isEmpty) {
      into
        ..complete = true
        ..cardsAt = next;
      rule = null;
    } else {
      rule = null;
    }
    start = next;
  }
  final last = settings ?? text.length;
  endLane(rule ?? last);
  final archived = archive?.build(last);
  final lanesEnd = archive?.start ?? lanes.lastOrNull?.range.end ?? rule ?? last;
  return KanbanBoard(
    lanes: lanes,
    lanesEnd: settings != null && archive == null ? settings : lanesEnd,
    archive: archived,
    settings: settings == null ? null : SourceRange(settings, text.length),
    settingsJson: settings == null ? const {} : _settingsOf(text.substring(settings)),
  );
}

/// The JSON between the fences of the settings comment [footer], or an empty map.
Map<String, Object?> _settingsOf(String footer) {
  final open = footer.indexOf('```');
  if (open < 0) return const {};
  final from = footer.indexOf('\n', open);
  final close = from < 0 ? -1 : footer.indexOf('```', from);
  if (close < 0) return const {};
  try {
    final json = jsonDecode(footer.substring(from + 1, close));
    return json is Map<String, Object?> ? json : const {};
  } on FormatException {
    return const {};
  }
}

final class _LaneBuilder {
  _LaneBuilder(this.start, int headingStart, this.cardsAt, String raw)
    : heading = SourceRange(headingStart, cardsAt),
      raw = raw.trim();

  final int start;
  final SourceRange heading;
  final String raw;
  int cardsAt;
  bool blankSeen = false;
  bool complete = false;
  final cards = <KanbanCard>[];

  KanbanLane build(int end) {
    final m = _maxItems.firstMatch(raw);
    final title = (m == null ? raw : m.group(1)!).replaceAll(_br, '\n');
    return KanbanLane(
      range: SourceRange(start, end),
      heading: heading,
      title: title,
      maxItems: m == null ? 0 : int.parse(m.group(2)!),
      complete: complete,
      cardsAt: cardsAt,
      cards: List.unmodifiable(cards),
    );
  }
}

final class _CardBuilder {
  _CardBuilder(this.start, this.end, this.checkAt, String first) : lines = [first];

  final int start, checkAt;
  int end;
  final List<String> lines;

  void extend(int next, String line) {
    end = next;
    lines.add(line.startsWith('\t') ? line.substring(1) : line.substring(4));
  }

  KanbanCard build(String text) {
    final body = [...lines];
    var at = body.length - 1;
    var id = _blockId.firstMatch(body[at]);
    if (id == null && at > 0) id = _blockId.firstMatch(body[at = 0]);
    if (id != null) body[at] = body[at].substring(0, id.start);
    return KanbanCard(
      range: SourceRange(start, end),
      checkAt: checkAt,
      text: body.join('\n').replaceAll(_br, '\n').trimRight(),
      blockId: id?.group(1),
      idLast: id != null && at > 0,
    );
  }
}
