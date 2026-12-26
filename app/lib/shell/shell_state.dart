import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Where the sidebar and the inspector are, for both layouts. The tabs are the same on every
/// width; only the sides' places change:
/// - compact: each lies under the page; shown, it covers the page, one at a time
///   ([compactSidebarShown], [compactInspectorShown]).
/// - regular: each is a column beside the page, open or folded away ([regularSidebarShown],
///   [regularInspectorShown]).
///
/// The inspector is the right side's panel: the note's outline (its backlinks next).
///
/// Folding or unfolding keeps the tabs and the page on screen; a fresh compact window opens on its page:
/// a phone's Home is the sidebar's page (internal 1089). A regular window without room for both columns
/// ([roomForBoth]) shows one at a time: opening one folds the other away.
@immutable
class ShellState {
  const ShellState({
    this.compact,
    this.compactSidebarShown = false,
    this.regularSidebarShown = true,
    this.compactInspectorShown = false,
    this.regularInspectorShown = false,
    this.roomForBoth = true,
  });

  /// The window's layout; null until it is first laid out.
  final bool? compact;

  /// Compact: the sidebar covers the page.
  final bool compactSidebarShown;

  /// Regular: the sidebar column is open.
  final bool regularSidebarShown;

  /// Compact: the inspector covers the page (then the sidebar doesn't).
  final bool compactInspectorShown;

  /// Regular: the inspector column is open.
  final bool regularInspectorShown;

  /// Regular: the window has room for both columns beside the page.
  final bool roomForBoth;

  /// Whether the sidebar is on screen in the current layout.
  bool get sidebarShown => compact == true ? compactSidebarShown : regularSidebarShown;

  /// Whether the inspector is on screen in the current layout.
  bool get inspectorShown => compact == true ? compactInspectorShown : regularInspectorShown;

  /// Whether the page is on screen (false only while a compact side covers it).
  bool get pageShown => compact != true || !(compactSidebarShown || compactInspectorShown);

  /// The state once the window is laid out [compact], with or without [roomForBoth] columns:
  /// the first layout only records it. Going compact (folding) shows the page that was open;
  /// going regular (unfolding) opens the column of the side that was on screen, so the user
  /// keeps seeing it. Without room for both, the inspector folds away (the side last on
  /// screen stays when unfolding).
  ShellState laidOut({required bool compact, bool roomForBoth = true}) {
    final was = this.compact;
    if (was == compact && this.roomForBoth == roomForBoth) return this;
    if (was == null || was == compact) {
      final both = compact != true && regularSidebarShown && regularInspectorShown;
      return _copy(
        compact: compact,
        roomForBoth: roomForBoth,
        regularInspectorShown: both && !roomForBoth ? false : null,
      );
    }
    if (compact) {
      return _copy(
        compact: true,
        roomForBoth: roomForBoth,
        compactSidebarShown: false,
        compactInspectorShown: false,
      );
    }
    final sidebar = regularSidebarShown || compactSidebarShown;
    final inspector = regularInspectorShown || compactInspectorShown;
    final both = sidebar && inspector && !roomForBoth;
    return _copy(
      compact: false,
      roomForBoth: roomForBoth,
      regularSidebarShown: both ? !compactInspectorShown : sidebar,
      regularInspectorShown: both ? compactInspectorShown : inspector,
    );
  }

  /// The page header's sidebar button and ⌃⌘S.
  ShellState toggled() => withSidebarShown(!sidebarShown);

  /// The page header's inspector button.
  ShellState inspectorToggled() => withInspectorShown(!inspectorShown);

  /// The same with the inspector off screen (a page without one).
  ShellState withoutInspector() => _copy(compactInspectorShown: false, regularInspectorShown: false);

  /// A page or tab was picked (or a heading in the outline): compact, the side covering the
  /// page slides away; regular, nothing moves.
  ShellState showingPage() =>
      compact == true && !pageShown ? _copy(compactSidebarShown: false, compactInspectorShown: false) : this;

  /// A swipe (compact) or a drag of the column's edge (regular) left the sidebar [shown];
  /// the inspector gives way where the two don't fit.
  ShellState withSidebarShown(bool shown) => compact == true
      ? _copy(compactSidebarShown: shown, compactInspectorShown: shown ? false : null)
      : _copy(regularSidebarShown: shown, regularInspectorShown: shown && !roomForBoth ? false : null);

  /// The same for the inspector.
  ShellState withInspectorShown(bool shown) => compact == true
      ? _copy(compactInspectorShown: shown, compactSidebarShown: shown ? false : null)
      : _copy(regularInspectorShown: shown, regularSidebarShown: shown && !roomForBoth ? false : null);

  ShellState _copy({
    bool? compact,
    bool? compactSidebarShown,
    bool? regularSidebarShown,
    bool? compactInspectorShown,
    bool? regularInspectorShown,
    bool? roomForBoth,
  }) => ShellState(
    compact: compact ?? this.compact,
    compactSidebarShown: compactSidebarShown ?? this.compactSidebarShown,
    regularSidebarShown: regularSidebarShown ?? this.regularSidebarShown,
    compactInspectorShown: compactInspectorShown ?? this.compactInspectorShown,
    regularInspectorShown: regularInspectorShown ?? this.regularInspectorShown,
    roomForBoth: roomForBoth ?? this.roomForBoth,
  );

  @override
  bool operator ==(Object other) =>
      other is ShellState &&
      other.compact == compact &&
      other.compactSidebarShown == compactSidebarShown &&
      other.regularSidebarShown == regularSidebarShown &&
      other.compactInspectorShown == compactInspectorShown &&
      other.regularInspectorShown == regularInspectorShown &&
      other.roomForBoth == roomForBoth;

  @override
  int get hashCode => Object.hash(
    compact,
    compactSidebarShown,
    regularSidebarShown,
    compactInspectorShown,
    regularInspectorShown,
    roomForBoth,
  );

  @override
  String toString() =>
      'ShellState(compact: $compact, compactSidebar: $compactSidebarShown, '
      'regularSidebar: $regularSidebarShown, compactInspector: $compactInspectorShown, '
      'regularInspector: $regularInspectorShown, roomForBoth: $roomForBoth)';
}

/// The window's [ShellState] (one window per app for now).
final shellProvider = NotifierProvider<ShellNotifier, ShellState>(ShellNotifier.new);

class ShellNotifier extends Notifier<ShellState> {
  @override
  ShellState build() => const ShellState();

  void laidOut({required bool compact, bool roomForBoth = true}) =>
      state = state.laidOut(compact: compact, roomForBoth: roomForBoth);

  void toggleSidebar() => state = state.toggled();

  void showPage() => state = state.showingPage();

  void setSidebarShown(bool shown) => state = state.withSidebarShown(shown);

  void toggleInspector() => state = state.inspectorToggled();

  void setInspectorShown(bool shown) => state = state.withInspectorShown(shown);
}
