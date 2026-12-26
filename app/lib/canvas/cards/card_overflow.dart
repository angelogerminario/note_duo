import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:json_canvas/json_canvas.dart';

/// The text cards of a board with more text than room, and which of them show all of it for now
/// (More, `MoreLayer`; CANVAS.md §3). Only how this board shows them: the file keeps their size.
class CardOverflow extends ChangeNotifier {
  /// How tall each would be to show all its text, in canvas points; the cards tell it as they are
  /// laid out.
  final _heights = <String, double>{};
  final _open = <String>{}, _closing = <String>{};
  var _telling = false, _disposed = false;

  bool has(String id) => _heights.containsKey(id);
  bool get isEmpty => _heights.isEmpty;

  /// Whether card [id] shows all its text.
  bool isOpen(String id) => _open.contains(id) && has(id);

  /// The cards that show all their text.
  Iterable<String> get open => _open.where(has);

  /// Whether card [id] is drawn over the others: open, or still on its way back.
  bool isInFront(String id) => isOpen(id) || _closing.contains(id);

  /// How much taller than its frame [node] is shown.
  double extraOf(CanvasNode node) => isOpen(node.id) ? _heights[node.id]! - node.frame.height : 0;

  /// [node]'s place as the board shows it: its frame, down to the end of its text while it is open.
  CanvasRect frameOf(CanvasNode node) {
    final f = node.frame, extra = extraOf(node);
    return extra == 0 ? f : CanvasRect(f.left, f.top, f.width, f.height + extra);
  }

  /// More, or Less.
  void toggle(String id) {
    if (!has(id)) return;
    if (_open.remove(id)) {
      _closing.add(id);
    } else {
      _closing.remove(id);
      _open.add(id);
    }
    notifyListeners();
  }

  /// Card [id] is back at its own size.
  void closed(String id) {
    if (_closing.remove(id)) _tellLater();
  }

  /// Card [id] needs [height]; null: all its text fits. Called during layout: the listeners
  /// hear of it after the frame.
  void tell(String id, double? height) {
    if (_heights[id] == height) return;
    if (height == null) {
      _heights.remove(id);
      _open.remove(id);
    } else {
      _heights[id] = height;
    }
    _tellLater();
  }

  void _tellLater() {
    if (_telling) return;
    _telling = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _telling = false;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
