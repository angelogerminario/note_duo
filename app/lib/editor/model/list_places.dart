import 'package:flutter/foundation.dart';
import 'package:obsidian_md/obsidian_md.dart';

import 'editor_doc.dart';

/// Where a block of a list starts, in gutters: a list's items have one gutter (their bullets,
/// boxes or numbers), as wide as its widest number, and whatever is in an item starts at the
/// item's text, whatever spaces it was typed with. A gutter is given by the digits it has room
/// for: 0 for a bullet's or a box's.
@immutable
class ListPlace {
  const ListPlace({this.outer = const [], this.inside = const [], this.digits = 0, this.extra = 0});

  /// A block outside any list.
  static const none = ListPlace();

  /// The items a quote or a whole block (code, a table) is in: their gutters come before its
  /// quote bars.
  final List<int> outer;

  /// The items a line is in, inside its quotes.
  final List<int> inside;

  /// The digits its own gutter has room for (a numbered item's).
  final int digits;

  /// Columns typed before it that no item accounts for (an item indented further than its
  /// sibling, not enough to be its child).
  final int extra;

  @override
  bool operator ==(Object other) =>
      other is ListPlace &&
      listEquals(other.outer, outer) &&
      listEquals(other.inside, inside) &&
      other.digits == digits &&
      other.extra == extra;

  @override
  int get hashCode => Object.hash(Object.hashAll(outer), Object.hashAll(inside), digits, extra);

  @override
  String toString() => 'ListPlace(outer $outer, inside $inside, digits $digits, extra $extra)';
}

/// The last version's blocks and their places, kept with the note.
final _places = Expando<({List<EditorBlock> of, List<SourceBlock> blocks, List<ListPlace> places})>(
  'list places',
);

extension DocListPlaces on EditorDoc {
  /// Each block's place, by index: found once per version of the blocks, and again only around what
  /// changed since the last one.
  List<ListPlace> get listPlaces {
    final last = _places[this];
    if (last != null && identical(last.of, blocks)) return last.places;
    final now = [for (final b in blocks) b.block];
    final places = last == null ? listPlacesOf(now) : listPlacesAgain(now, last.blocks, last.places);
    _places[this] = (of: blocks, blocks: now, places: places);
    return places;
  }
}

/// [listPlacesOf] [blocks], which were [old] with [places]: a block that [startsAfresh] is in no list
/// and ends those before it, so only what is between two such around the change is looked at.
List<ListPlace> listPlacesAgain(List<SourceBlock> blocks, List<SourceBlock> old, List<ListPlace> places) {
  final least = blocks.length < old.length ? blocks.length : old.length;
  var from = 0;
  while (from < least && identical(blocks[from], old[from])) {
    from++;
  }
  var left = 0; // the blocks after the change
  while (left < least - from && identical(blocks[blocks.length - 1 - left], old[old.length - 1 - left])) {
    left++;
  }
  // Both ends afresh in the old note too: a list may have reached into what changed.
  while (from > 0 && (from >= least || !startsAfresh(blocks, from) || !startsAfresh(old, from))) {
    from--;
  }
  while (left > 0 && !(startsAfresh(blocks, blocks.length - left) && startsAfresh(old, old.length - left))) {
    left--;
  }
  return [
    ...places.getRange(0, from),
    ...listPlacesOf(blocks.sublist(from, blocks.length - left)),
    ...places.getRange(places.length - left, places.length),
  ];
}

/// A list: its items' digits, the most of them.
class _List {
  int digits = 0;
}

/// An item still open: what comes under it at [column] or further is in it.
class _Item {
  _Item(this.indent, this.column, this.list, {required this.numbered});

  /// The first of its siblings' indent.
  final int indent;
  final int column;
  final _List list;
  final bool numbered;
}

/// The places of [blocks], one pass over the note.
List<ListPlace> listPlacesOf(List<SourceBlock> blocks) {
  // The open items by quote level, outermost first.
  final open = <int, List<_Item>>{};
  final found = <({List<_List> outer, List<_List> inside, _List? own, int extra})?>[];
  SourceBlock? above;
  for (final b in blocks) {
    if (b.kind == BlockKind.blank) {
      found.add(null);
      above = b;
      continue;
    }
    final level = b.quoteLevel;
    var outer = const <_List>[];
    if (b.outerIndent > 0) {
      final around = open[0] ?? [];
      while (around.isNotEmpty && around.last.column > b.outerIndent) {
        around.removeLast();
      }
      outer = [for (final item in around) item.list];
      open.removeWhere((l, _) => l > level || (l > 0 && level == 0));
    } else {
      open.removeWhere((l, _) => l != level);
    }
    final items = open[level] ??= [];
    var inside = const <_List>[];
    _List? own;
    var extra = 0;
    switch (b.kind) {
      case BlockKind.bullet || BlockKind.ordered || BlockKind.task:
        _Item? sibling;
        while (items.isNotEmpty && items.last.column > b.indent) {
          sibling = items.removeLast();
        }
        inside = [for (final item in items) item.list];
        final numbered = b.kind == BlockKind.ordered;
        own = sibling != null && sibling.numbered == numbered ? sibling.list : _List();
        final start = sibling?.indent ?? b.indent;
        if (b.indent - start >= 2) extra = b.indent - start;
        if (numbered) {
          final digits = (b.marker?.length ?? 2) - 1;
          if (digits > own.digits) own.digits = digits;
        }
        items.add(_Item(start, b.itemColumn, own, numbered: numbered));
      case BlockKind.paragraph || BlockKind.quote:
        final under = above != null && above.kind != BlockKind.blank;
        if (!under) {
          while (items.isNotEmpty && items.last.column > b.indent) {
            items.removeLast();
          }
        }
        // At the margin right under an item: the item's to CommonMark, but drawn where it is typed.
        if (b.indent > 0 && items.isNotEmpty) {
          final reached = [
            for (final item in items)
              if (item.column <= b.indent) item.list,
          ];
          inside = reached.isEmpty ? [items.first.list] : reached;
        } else {
          extra = b.indent;
        }
      default:
        if (b.outerIndent == 0) items.clear();
        extra = b.kind == BlockKind.heading ? 0 : b.indent;
    }
    found.add((outer: outer, inside: inside, own: own, extra: extra));
    above = b;
  }
  List<int> digits(List<_List> lists) => [for (final l in lists) l.digits];
  return [
    for (final f in found)
      if (f == null || (f.outer.isEmpty && f.inside.isEmpty && (f.own?.digits ?? 0) == 0 && f.extra == 0))
        ListPlace.none
      else
        ListPlace(
          outer: digits(f.outer),
          inside: digits(f.inside),
          digits: f.own?.digits ?? 0,
          extra: f.extra,
        ),
  ];
}
