import 'package:duo_ui/duo_ui.dart' show outsideFrame;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A few quiet words a page puts by its name: a PDF's "14 of 64", a picture's size. Set by the
/// page, shown small under a phone's title and after the path in a page's header.
class PageNote extends ChangeNotifier {
  Object? _owner;
  String? _text;
  bool _gone = false;

  /// The words now; null for none.
  String? get text => _text;

  /// [owner]'s words (one page's at a time: the latest to say something). Safe to call while
  /// the page builds: they show after the frame then.
  void say(Object owner, String? text) {
    if (_owner == owner && _text == text) return;
    _owner = owner;
    _text = text;
    outsideFrame(() {
      if (!_gone) notifyListeners();
    });
  }

  /// [owner]'s words gone (its page left); another's stay.
  void clear(Object owner) {
    if (_owner == owner) say(owner, null);
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The words by the name of a history entry's page (by its id), alive while the page shows it.
final pageNoteProvider = Provider.autoDispose.family<PageNote, int>((ref, entryId) {
  final note = PageNote();
  ref.onDispose(note.dispose);
  return note;
});
