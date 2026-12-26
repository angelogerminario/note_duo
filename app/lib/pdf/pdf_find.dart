import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:pdf_ink/pdf_ink.dart' show PdfFound;

import '../workspace/workspace.dart' show PageFind;
import 'pdf_document.dart';

/// A match of the find bar's text in a PDF: its page and its boxes there (`left, top, right,
/// bottom` in the page's points, one a line).
typedef PdfMatch = ({int page, Float64List boxes});

/// The PDF's side of find in this page: the pages looked through one after the other on the PDF
/// worker (the drawing goes on between them), the matches counted as they come; the first one
/// from the page in view on is shown, then each the bar steps to.
class PdfFind extends ChangeNotifier {
  PdfFind({required this.document, required this.pageNow, required this.onShow});

  final PdfDocument document;

  /// The page in view.
  final int Function() pageNow;

  /// Brings a match into view.
  final ValueChanged<PdfMatch> onShow;

  static const typingPause = Duration(milliseconds: 200);

  PageFind? _find;
  String _query = '';
  int _moves = 0, _search = 0, _current = -1;
  Timer? _pause;
  bool _gone = false;
  final _matches = <PdfMatch>[];
  final _onPage = <int, List<int>>{};

  /// Every match so far, in the PDF's order, and the one shown (−1: none).
  List<PdfMatch> get matches => _matches;
  int get current => _current;

  /// The matches on [page], by their place in [matches].
  List<int> on(int page) => _onPage[page] ?? const [];

  void attach(PageFind? find) {
    if (find == _find) return;
    _find?.removeListener(_changed);
    _find = find;
    _moves = find?.moves ?? 0;
    find?.addListener(_changed);
    _changed();
  }

  void _changed() {
    final find = _find;
    final query = find != null && find.isOpen ? find.query : '';
    if (query != _query) {
      _query = query;
      _pause?.cancel();
      _clear();
      if (query.trim().isEmpty) {
        find?.found(query, 0);
      } else {
        _pause = Timer(typingPause, () => unawaited(_look(query)));
      }
      return;
    }
    if (find == null) return;
    final moved = find.moves != _moves;
    _moves = find.moves;
    final current = find.current < _matches.length ? find.current : -1;
    if (current != _current) {
      _current = current;
      notifyListeners();
    }
    if (moved && current >= 0) onShow(_matches[current]);
  }

  /// The PDF was read again (it changed elsewhere): looked through again.
  void again() {
    if (_query.trim().isEmpty) return;
    _clear();
    unawaited(_look(_query));
  }

  void _clear() {
    _search++;
    _matches.clear();
    _onPage.clear();
    _current = -1;
    notifyListeners();
  }

  Future<void> _look(String query) async {
    final search = ++_search, from = pageNow();
    var shown = false;
    for (var page = 0; page < document.pageCount; page++) {
      final List<PdfFound> found;
      try {
        found = await document.source.find(page, query.trim());
      } on Object {
        continue; // a page that can't be read has none
      }
      if (_gone || search != _search) return;
      if (found.isEmpty) continue;
      final first = _matches.length;
      for (final match in found) {
        (_onPage[page] ??= []).add(_matches.length);
        _matches.add((page: page, boxes: match.boxes));
      }
      final reveal = !shown && page >= from;
      _find?.found(query, _matches.length, current: reveal ? first : math.max(0, _current), reveal: reveal);
      shown = shown || reveal;
      notifyListeners();
    }
    if (shown) return;
    _find?.found(query, _matches.length);
  }

  @override
  void dispose() {
    _gone = true;
    _pause?.cancel();
    _find?.removeListener(_changed);
    super.dispose();
  }
}
