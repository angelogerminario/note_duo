import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Find in this page: what the find's field (a phone's bar, a wide page's box) and the page itself (a note's
/// text, a canvas's cards) share. The field opens it ([show]), types the text ([search]) and steps through
/// the matches ([next], [previous], [goTo]); the page looks for the text, says how many it found ([found])
/// and shows the current one each time [moves] changes.
class PageFind extends ChangeNotifier {
  /// What a wide page's box takes of the page's top right.
  static const boxRoom = 76.0;

  bool _open = false;
  String _query = '';
  int _count = 0, _current = -1, _moves = 0;
  bool _wantsFocus = false;

  bool get isOpen => _open;

  /// The text looked for ('' while none is typed).
  String get query => _query;

  /// The matches the page found, and the one shown (−1: none).
  int get count => _count;
  int get current => _current;

  /// Whether find was asked for (⌘F, while open too) since the last look: its field takes the
  /// focus once each time, not when it is only shown again.
  bool takeFocusRequest() {
    final asked = _wantsFocus;
    _wantsFocus = false;
    return asked;
  }

  /// Counts the times the page should bring the current match into view.
  int get moves => _moves;

  void show() {
    _open = true;
    _wantsFocus = true;
    notifyListeners();
  }

  /// Closes the bar; the page's highlights go.
  void close() {
    if (!_open) return;
    _open = false;
    _wantsFocus = false;
    _query = '';
    _count = 0;
    _current = -1;
    notifyListeners();
  }

  void search(String query) {
    if (query == _query) return;
    _query = query;
    notifyListeners();
  }

  /// The page found [count] matches for [query] and shows [current]; [reveal]: it moves to it
  /// ([moves]). An answer for text no longer typed is dropped.
  void found(String query, int count, {int current = 0, bool reveal = true}) {
    if (query != _query) return;
    _count = count;
    _current = count == 0 ? -1 : current.clamp(0, count - 1);
    if (reveal && count > 0) _moves++;
    notifyListeners();
  }

  void next() => _step(1);

  void previous() => _step(-1);

  void _step(int by) {
    if (_count > 0) goTo((_current + by) % _count);
  }

  /// Shows the match [index].
  void goTo(int index) {
    if (index < 0 || index >= _count) return;
    _current = index;
    _moves++;
    notifyListeners();
  }
}

/// The find of a history entry's page (by its id): another page starts closed, and so does
/// this one once nothing shows it.
final pageFindProvider = Provider.autoDispose.family<PageFind, int>((ref, entryId) {
  final find = PageFind();
  ref.onDispose(find.dispose);
  return find;
});

/// Where [query] is in [text], in any case, from [from] on: (start, end) pairs in order.
List<(int, int)> findAll(String text, String query, {int from = 0}) {
  final q = query.trim();
  if (q.isEmpty) return const [];
  return [
    for (final m in RegExp(RegExp.escape(q), caseSensitive: false, unicode: true).allMatches(text, from))
      if (m.end > m.start) (m.start, m.end),
  ];
}
