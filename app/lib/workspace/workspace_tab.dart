import 'destination.dart';
import 'editor_view_state.dart';

/// A page in a tab's history: where it went and where it was left. [id] is unique in the
/// workspace, so a page's view can report its place after the tab has moved on.
final class HistoryEntry {
  const HistoryEntry(this.id, this.destination, [this.view = EditorViewState.top, this.from]);

  final int id;
  final Destination destination;

  /// Where it was left when the tabs last changed (`WorkspaceNotifier.viewOf`: since then too).
  final EditorViewState view;

  /// The page it was opened from: a link, an embed, a backlink, a canvas's file card, a tag's
  /// page (internal 1218); null when picked another way (Home, the sidebar, search). A phone's
  /// ‹ goes there, or Home without one, whatever the tab did before.
  final Destination? from;

  HistoryEntry withView(EditorViewState view) => HistoryEntry(id, destination, view, from);

  HistoryEntry applying(PathMove move) {
    final moved = destination.applying(move), movedFrom = from?.applying(move);
    return identical(moved, destination) && identical(movedFrom, from)
        ? this
        : HistoryEntry(id, moved, view, movedFrom);
  }

  @override
  String toString() => 'HistoryEntry($id, $destination)';
}

/// One tab, as Obsidian's: a page with its own back and forward history. The history is never
/// empty; a new tab starts on Home. Immutable: every change returns a new tab.
final class WorkspaceTab {
  WorkspaceTab(
    this.id,
    List<HistoryEntry> history, {
    List<HistoryEntry> forward = const [],
    this.lastStepWasBack = false,
  }) : assert(history.isNotEmpty),
       history = List.unmodifiable(history),
       forward = List.unmodifiable(forward);

  final int id;

  /// Back history, oldest first; the current page is the last one.
  final List<HistoryEntry> history;

  /// Pages after the current one, the next page LAST.
  final List<HistoryEntry> forward;

  /// Whether the last page change went back (the shell slides pages the matching way).
  final bool lastStepWasBack;

  HistoryEntry get current => history.last;
  Destination get destination => current.destination;
  bool get canGoBack => history.length > 1;
  bool get canGoForward => forward.isNotEmpty;

  /// Pages back from here, the nearest first (the back button's history menu).
  List<HistoryEntry> get backList => history.reversed.skip(1).toList();

  /// Pages forward from here, the nearest first.
  List<HistoryEntry> get forwardList => forward.reversed.toList();

  /// A tab as it was opened: only Home, nothing forward (closing the last tab leaves one).
  bool get isUntouchedHome => history.length == 1 && destination is HomeDestination && forward.isEmpty;

  /// Shows [entry]'s destination here; the current page goes into the back history and the
  /// forward pages are dropped. Nothing happens when it is already the current page.
  WorkspaceTab open(HistoryEntry entry) {
    if (entry.destination == destination) return this;
    return WorkspaceTab(id, [...history, entry]);
  }

  /// A phone's open (internal 1178): from Home the history becomes Home → [entry], from a page
  /// [entry] stacks on it, and Home itself is gone back to ([goRoot]). Nothing forward.
  WorkspaceTab openStacked(HistoryEntry entry) {
    if (entry.destination == destination) return this;
    if (entry.destination is HomeDestination) return goRoot(entry);
    if (destination is HomeDestination) return WorkspaceTab(id, [current, entry]);
    return WorkspaceTab(id, [...history, entry]);
  }

  /// The pages a phone's ‹ goes back through in this tab, nearest first: each page opened from
  /// the one before it ([HistoryEntry.from]), as far as that goes.
  List<HistoryEntry> get chainBack => [
    for (var i = history.length - 1; i > 0 && history[i].from == history[i - 1].destination; i--)
      history[i - 1],
  ];

  /// Back to Home, the stack's root: the history's first Home alone, or [home] where it has
  /// none (a tab left from before, internal 1183).
  WorkspaceTab goRoot(HistoryEntry home) {
    final root = history.where((e) => e.destination is HomeDestination).firstOrNull ?? home;
    return WorkspaceTab(id, [root], lastStepWasBack: true);
  }

  /// [steps] pages back (1 = the previous page), as far as the history goes.
  WorkspaceTab goBack([int steps = 1]) {
    final n = steps.clamp(0, history.length - 1);
    if (n == 0) return this;
    final keep = history.length - n;
    return WorkspaceTab(
      id,
      history.sublist(0, keep),
      forward: [...forward, ...history.sublist(keep).reversed],
      lastStepWasBack: true,
    );
  }

  /// [steps] pages forward (1 = the next page), as far as there are pages.
  WorkspaceTab goForward([int steps = 1]) {
    final n = steps.clamp(0, forward.length);
    if (n == 0) return this;
    final keep = forward.length - n;
    return WorkspaceTab(id, [
      ...history,
      ...forward.sublist(keep).reversed,
    ], forward: forward.sublist(0, keep));
  }

  /// The same tab with the files [move] touches followed (rename, folder move).
  WorkspaceTab applying(PathMove move) {
    final h = [for (final e in history) e.applying(move)];
    final f = [for (final e in forward) e.applying(move)];
    bool same(List<HistoryEntry> a, List<HistoryEntry> b) =>
        Iterable<int>.generate(a.length).every((i) => identical(a[i], b[i]));
    if (same(h, history) && same(f, forward)) return this;
    return WorkspaceTab(id, h, forward: f, lastStepWasBack: lastStepWasBack);
  }

  /// The same tab with page [entryId]'s view replaced; itself when the page isn't here.
  WorkspaceTab withView(int entryId, EditorViewState view) {
    HistoryEntry set(HistoryEntry e) => e.id == entryId ? e.withView(view) : e;
    if (!history.any((e) => e.id == entryId) && !forward.any((e) => e.id == entryId)) {
      return this;
    }
    return WorkspaceTab(
      id,
      history.map(set).toList(),
      forward: forward.map(set).toList(),
      lastStepWasBack: lastStepWasBack,
    );
  }

  /// The same tab with page [entryId] showing [destination] in the same place of the history (the
  /// next picture of a folder); itself when the page isn't here.
  WorkspaceTab showing(int entryId, Destination destination) {
    if (!history.any((e) => e.id == entryId && e.destination != destination)) return this;
    return WorkspaceTab(
      id,
      [
        for (final e in history)
          e.id == entryId ? HistoryEntry(e.id, destination, EditorViewState.top, e.from) : e,
      ],
      forward: forward,
      lastStepWasBack: lastStepWasBack,
    );
  }

  /// The history and forward pages (no ids), for the snapshot.
  Map<String, Object?> toJson() => {
    'history': [for (final e in history) _entryJson(e)],
    if (forward.isNotEmpty) 'forward': [for (final e in forward) _entryJson(e)],
  };

  static Map<String, Object?> _entryJson(HistoryEntry e) {
    final view = e.view.toJson();
    return {
      'page': e.destination.toJson(),
      if (view.isNotEmpty) 'view': view,
      if (e.from case final from?) 'from': from.toJson(),
    };
  }

  @override
  String toString() => 'WorkspaceTab($id, $history, forward: $forward)';
}
