import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What a page adds to a phone's ⋯ menu while it shows (a canvas's settings, whose ⚙ left the
/// toolbar there: internal 1201): set by the page, read when ⋯ opens. A plain holder, not a
/// listenable: the menu is built each time it opens.
class PageMenu {
  Object? _owner;
  List<FItemGroupMixin> Function(BuildContext context)? _items;

  /// [owner]'s groups for the menu (one page's at a time: the latest to set them).
  void set(Object owner, List<FItemGroupMixin> Function(BuildContext context) items) {
    _owner = owner;
    _items = items;
  }

  /// [owner]'s groups gone (its page left); another's stay.
  void clear(Object owner) {
    if (_owner != owner) return;
    _owner = null;
    _items = null;
  }

  /// The groups the page adds, built in [context] (the menu's).
  List<FItemGroupMixin> itemsFor(BuildContext context) => _items?.call(context) ?? const [];
}

/// The menu additions of a history entry's page (by its id), alive while the page shows it.
final pageMenuProvider = Provider.autoDispose.family<PageMenu, int>((ref, entryId) => PageMenu());
