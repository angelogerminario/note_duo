import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../design/design.dart' show MotionContext;
import '../../workspace/found_pop.dart';
import '../../workspace/page_find.dart';
import '../model/editor_doc.dart';
import '../model/find_matches.dart';
import 'block_display.dart';

/// The note's side of find in this page: where [pageFind]'s text is in the note, its properties left
/// out, in any case. A new text starts from the first match on the screen; stepping to a match brings
/// it to the middle ([revealFound]); the lines paint them ([blockFound]). An edit looks again, the
/// shown match staying the nearest one.
mixin EditorFind<T extends StatefulWidget> on State<T>, TickerProvider {
  PageFind? get pageFind;
  EditorDoc get doc;

  /// The first block on the screen, where a new search starts.
  int? get firstVisibleBlock;

  /// Brings the match from [start] to [end] (note offsets) to the middle of the page.
  void revealFound(int start, int end);

  List<(int, int)> _found = const [];
  int _current = -1, _moves = 0;
  String _query = '';
  String? _searched;
  bool? _drawn;

  late final _pop = FoundPop(this);

  /// Starts following [pageFind] (in place of [old]).
  void attachFind(PageFind? old) {
    old?.removeListener(_findChanged);
    _query = '';
    _found = const [];
    _current = -1;
    _moves = pageFind?.moves ?? 0;
    pageFind?.addListener(_findChanged);
    _findChanged();
  }

  void detachFind() {
    pageFind?.removeListener(_findChanged);
    _pop.dispose();
  }

  void _findChanged() {
    final find = pageFind;
    if (find == null || !mounted) return;
    final query = find.isOpen ? find.query.trim() : '';
    if (query != _query) {
      _query = query;
      _found = _search(query);
      final top = firstVisibleBlock;
      final from = top == null || top >= doc.blocks.length ? 0 : doc.blocks[top].start;
      final first = _found.indexWhere((m) => m.$2 > from);
      // It calls back here with the match to show.
      find.found(find.query, _found.length, current: math.max(0, first));
      if (_found.isEmpty) setState(() => _current = -1);
      return;
    }
    final current = _found.isEmpty ? -1 : find.current.clamp(-1, _found.length - 1);
    final moved = find.moves != _moves;
    _moves = find.moves;
    if (current != _current || moved) setState(() => _current = current);
    if (moved && current >= 0) {
      _pop.play(still: context.reduceMotion);
      revealFound(_found[current].$1, _found[current].$2);
    }
  }

  /// The note or its mode changed: the matches are looked for again, the shown one the nearest.
  void findDocumentChanged() {
    final find = pageFind;
    if (find == null || _query.isEmpty || (identical(_searched, doc.text) && _drawn == doc.gridTables)) {
      return;
    }
    final was = _current >= 0 && _current < _found.length ? _found[_current].$1 : 0;
    _found = _search(_query);
    final near = _found.indexWhere((m) => m.$1 >= was);
    find.found(find.query, _found.length, current: near < 0 ? _found.length - 1 : near, reveal: false);
  }

  List<(int, int)> _search(String query) {
    _searched = doc.text;
    _drawn = doc.gridTables;
    if (query.isEmpty) return const [];
    return findInNote(doc, query);
  }

  /// The matches in block [b], for its line to paint; null when it has none.
  BlockFound? blockFound(EditorBlock b) {
    if (_found.isEmpty) return null;
    var lo = 0, hi = _found.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (_found[mid].$2 <= b.contentStart) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    final ranges = <FieldRange>[];
    var current = -1;
    for (var i = lo; i < _found.length && _found[i].$1 < b.contentEnd; i++) {
      final r = fieldRangeIn(b, _found[i].$1, math.min(_found[i].$2, b.contentEnd));
      if (r == null || r.to <= r.from) continue;
      if (i == _current) current = ranges.length;
      ranges.add(r);
    }
    return ranges.isEmpty ? null : (ranges: ranges, current: current, pop: _pop.value);
  }
}
