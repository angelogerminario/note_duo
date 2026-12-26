import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A step back inside a page (a deck's study round back to its deck, internal 1384): set by the
/// page while it has one, taken by a phone's ‹, its left edge's swipe ([swipe]) and Android's
/// Back before they leave the page. It says when it comes and goes ([has]: ‹'s words).
class PageBack extends ChangeNotifier {
  bool _gone = false;

  Object? _owner;
  VoidCallback? _back;
  PageSwipe? _swipe;

  /// [owner]'s step back: [back] goes, [swipe] moves its page under the finger.
  void set(Object owner, {required VoidCallback back, PageSwipe? swipe}) {
    _owner = owner;
    final had = has;
    _back = back;
    _swipe = swipe;
    if (!had) _say();
  }

  /// [owner]'s step gone (it went back, or its page left); another's stays.
  void clear(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _back = null;
    _swipe = null;
    _say();
  }

  /// Whether there is a step back inside the page.
  bool get has => _back != null;

  /// Safe while the page builds or leaves: heard after the frame then.
  void _say() => outsideFrame(() {
    if (!_gone) notifyListeners();
  });

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }

  /// The swipe back inside the page, while it has a step back.
  PageSwipe? get swipe => _swipe;

  /// Goes back inside the page: false when it has no step back.
  bool back() {
    final back = _back;
    if (back == null) return false;
    back();
    return true;
  }
}

/// The step back inside a history entry's page (by its id), alive while the page shows it.
final pageBackProvider = Provider.autoDispose.family<PageBack, int>((ref, entryId) {
  final back = PageBack();
  ref.onDispose(back.dispose);
  return back;
});
