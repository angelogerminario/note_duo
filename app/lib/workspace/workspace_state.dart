import 'destination.dart';
import 'editor_view_state.dart';
import 'workspace_pane.dart';
import 'workspace_tab.dart';

/// A closed tab, for reopening it (⇧⌘T) where it was with its history.
final class ClosedTab {
  const ClosedTab(this.history, this.forward, this.index);

  final List<HistoryEntry> history, forward;
  final int index;
}

/// The window's tabs: one side ([WorkspacePane]), or two side by side, each
/// with its tabs in strip order and the active one; the side in [focused] is the one the app acts
/// on (the sidebar, the shortcuts open pages there), and the recently closed tabs. Never without a
/// tab. Immutable: every operation returns a new workspace. Ids of tabs and pages come from
/// [nextId], unique within the workspace.
final class Workspace {
  Workspace._(List<WorkspacePane> panes, int focused, List<ClosedTab> closed, this.nextId, {this.split = 0.5})
    : assert(panes.isNotEmpty && panes.length <= maxPanes),
      panes = List.unmodifiable(panes),
      focused = focused.clamp(0, panes.length - 1),
      closed = List.unmodifiable(closed);

  /// One Home tab.
  factory Workspace() => Workspace._(
    [
      WorkspacePane(0, [
        WorkspaceTab(0, const [HistoryEntry(1, Destination.home)]),
      ], 0),
    ],
    0,
    const [],
    2,
  );

  /// The most recently closed tabs kept for reopening.
  static const closedTabLimit = 20;

  /// Sides at most: two, side by side.
  static const maxPanes = 2;

  /// The sides, left to right.
  final List<WorkspacePane> panes;

  /// The index in [panes] of the side the app acts on.
  final int focused;

  /// The left side's share of the width, while there are two.
  final double split;

  /// Recently closed tabs, the last closed LAST.
  final List<ClosedTab> closed;
  final int nextId;

  /// The focused side.
  WorkspacePane get pane => panes[focused];

  /// The focused side's tabs, its active one and where it is.
  List<WorkspaceTab> get tabs => pane.tabs;
  int get activeId => pane.activeId;
  int get activeIndex => pane.activeIndex;
  WorkspaceTab get activeTab => pane.activeTab;

  /// Every tab, on both sides.
  Iterable<WorkspaceTab> get allTabs => panes.expand((p) => p.tabs);

  bool get isSplit => panes.length > 1;

  /// The index of the side holding tab [tabId], or null.
  int? paneOf(int tabId) {
    final index = panes.indexWhere((p) => p.has(tabId));
    return index < 0 ? null : index;
  }

  /// What is on screen.
  Destination get current => activeTab.destination;
  bool get canReopenClosedTab => closed.isNotEmpty;

  Workspace _with({
    List<WorkspacePane>? panes,
    int? focused,
    List<ClosedTab>? closed,
    int? nextId,
    double? split,
  }) => Workspace._(
    panes ?? this.panes,
    focused ?? this.focused,
    closed ?? this.closed,
    nextId ?? this.nextId,
    split: split ?? this.split,
  );

  /// The focused side with [tabs] and [activeId].
  Workspace _copy({List<WorkspaceTab>? tabs, int? activeId, List<ClosedTab>? closed, int? nextId}) => _with(
    panes: tabs == null && activeId == null
        ? null
        : _replacingPane(focused, pane.withTabs(tabs ?? pane.tabs, activeId: activeId)),
    closed: closed,
    nextId: nextId,
  );

  List<WorkspacePane> _replacingPane(int index, WorkspacePane next) => [
    for (final (i, p) in panes.indexed) i == index ? next : p,
  ];

  Workspace _replaceTab(WorkspaceTab tab) => _with(panes: [for (final p in panes) p.replacing(tab)]);

  // Opening.

  /// Shows [destination] in the active tab (Obsidian's default for links and file lists).
  Workspace open(Destination destination, {Destination? from}) {
    final tab = activeTab.open(HistoryEntry(nextId, destination, EditorViewState.top, from));
    return identical(tab, activeTab) ? this : _replaceTab(tab)._copy(nextId: nextId + 1);
  }

  /// Shows [destination] in the active tab as a phone does ([WorkspaceTab.openStacked]).
  Workspace openStacked(Destination destination, {Destination? from}) {
    final tab = activeTab.openStacked(HistoryEntry(nextId, destination, EditorViewState.top, from));
    return identical(tab, activeTab) ? this : _replaceTab(tab)._copy(nextId: nextId + 1);
  }

  /// A new tab on [destination] right after the active one, and switches to it.
  Workspace openInNewTab([Destination destination = Destination.home, Destination? from]) {
    final tab = WorkspaceTab(nextId, [HistoryEntry(nextId + 1, destination, EditorViewState.top, from)]);
    return _copy(tabs: [...tabs]..insert(activeIndex + 1, tab), activeId: tab.id, nextId: nextId + 2);
  }

  /// Shows [destination] on the other side, this one still the focused one: in that side's open
  /// tab, whose ← goes back; with one side, in a tab of a new one on the right.
  Workspace openBeside(Destination destination, {Destination? from}) {
    if (isSplit) {
      final there = focusPane(1 - focused), next = there.open(destination, from: from);
      return identical(next, there) ? this : next.focusPane(focused);
    }
    final tab = WorkspaceTab(nextId, [HistoryEntry(nextId + 1, destination, EditorViewState.top, from)]);
    return _with(
      panes: [
        pane,
        WorkspacePane(1 - pane.id, [tab], tab.id),
      ],
      focused: 0,
      nextId: nextId + 2,
      split: 0.5,
    );
  }

  /// [steps] pages back in the active tab.
  Workspace goBack([int steps = 1]) => _replaceTab(activeTab.goBack(steps));

  /// [steps] pages forward in the active tab.
  Workspace goForward([int steps = 1]) => _replaceTab(activeTab.goForward(steps));

  /// A phone's ‹ (internal 1218): to the page the one shown was opened from, else Home. That
  /// page is the one before in the tab; or another tab's (one left from the unfolded Duo: it is
  /// shown); or, gone from both, it opens again in place of this one, with where it came from
  /// when a tab still knows.
  Workspace phoneBack() {
    final tab = activeTab, from = tab.current.from;
    if (from == null) return openStacked(Destination.home);
    if (tab.chainBack.isNotEmpty) return goBack();
    for (final other in allTabs) {
      if (other.id != tab.id && other.destination == from) return activate(other.id);
    }
    final known = [for (final t in allTabs) ...t.history].where((e) => e.destination == from).lastOrNull;
    final back = HistoryEntry(nextId, from, known?.view ?? EditorViewState.top, known?.from);
    final history = [...tab.history.sublist(0, tab.history.length - 1), back];
    return _replaceTab(WorkspaceTab(tab.id, history, lastStepWasBack: true))._copy(nextId: nextId + 1);
  }

  // Switching.

  /// Shows tab [id] and focuses its side.
  Workspace activate(int id) {
    final at = paneOf(id);
    if (at == null) return this;
    return _with(panes: _replacingPane(at, panes[at].activating(id)), focused: at);
  }

  /// ⌘1…⌘8 pick a tab by position; ⌘9 always picks the last one (like browsers).
  Workspace activateTab(int number) {
    if (number < 1) return this;
    final index = number >= 9 ? tabs.length - 1 : number - 1;
    return index < tabs.length ? _copy(activeId: tabs[index].id) : this;
  }

  /// The next ([offset] 1) or previous (-1) tab, wrapping around.
  Workspace activateAdjacentTab(int offset) => _copy(activeId: tabs[(activeIndex + offset) % tabs.length].id);

  // Closing.

  /// Closes tab [id]. Closing the active one shows the tab after it (before it, at the end);
  /// closing a side's last tab closes the side (the other takes the window, focused), and
  /// closing the window's last tab leaves a new Home tab.
  Workspace close(int id) {
    final at = paneOf(id);
    if (at == null) return this;
    final pane = panes[at];
    final index = pane.tabs.indexWhere((t) => t.id == id);
    final tab = pane.tabs[index];
    final closed = [...this.closed, ClosedTab(tab.history, tab.forward, index)];
    if (closed.length > closedTabLimit) closed.removeRange(0, closed.length - closedTabLimit);
    if (pane.tabs.length > 1) return _with(panes: _replacingPane(at, pane.without(id)), closed: closed);
    if (isSplit) return _with(panes: [...panes]..removeAt(at), focused: 0, closed: closed);
    final fresh = WorkspaceTab(nextId, [HistoryEntry(nextId + 1, Destination.home)]);
    return _with(
      panes: [
        WorkspacePane(pane.id, [fresh], fresh.id),
      ],
      closed: closed,
      nextId: nextId + 2,
    );
  }

  Workspace closeActiveTab() => close(activeId);

  /// Closes every tab on [id]'s side but it, or on both sides ([everywhere]: one strip shows
  /// them all), each can be reopened; activates it.
  Workspace closeOthers(int id, {bool everywhere = false}) {
    final at = paneOf(id);
    if (at == null) return this;
    var next = this;
    for (final t in (everywhere ? allTabs : panes[at].tabs).toList().reversed) {
      if (t.id != id) next = next.close(t.id);
    }
    return next.activate(id);
  }

  /// Brings back the last closed tab, with its history, where it was. A lone untouched Home
  /// tab (what closing the last tab leaves) gives way to it.
  Workspace reopenClosedTab() {
    if (closed.isEmpty) return this;
    final last = closed.last;
    final tab = WorkspaceTab(nextId, last.history, forward: last.forward);
    final rest = closed.sublist(0, closed.length - 1);
    final restored = tabs.length == 1 && tabs.single.isUntouchedHome
        ? [tab]
        : ([...tabs]..insert(last.index.clamp(0, tabs.length), tab));
    return _copy(tabs: restored, activeId: tab.id, closed: rest, nextId: nextId + 1);
  }

  // Order.

  /// Moves tab [id] to [index] in its side's strip (drag to reorder), clamped to the strip.
  Workspace moveTab(int id, int index) {
    final at = paneOf(id);
    if (at == null) return this;
    final tabs = panes[at].tabs;
    final from = tabs.indexWhere((t) => t.id == id);
    final target = index.clamp(0, tabs.length - 1);
    if (target == from) return this;
    final next = [...tabs];
    next.insert(target, next.removeAt(from));
    return _with(panes: _replacingPane(at, panes[at].withTabs(next)));
  }

  /// Moves tab [id] to [index] among [allTabs] counted without it (one strip shows both sides'
  /// tabs where the page has no room for two): it changes side past their meeting point and
  /// stays on its own side at the point itself.
  Workspace moveInAll(int id, int index) {
    final from = paneOf(id);
    if (from == null) return this;
    final left = panes[0].tabs.length - (from == 0 ? 1 : 0);
    final to = panes.length == 1 || (from == 0 ? index <= left : index < left) ? 0 : 1;
    final at = to == 0 ? index : index - left;
    return to == from ? moveTab(id, at) : moveToPane(id, to, index: at);
  }

  /// Puts the tabs of the side holding the first of [ids] in the order of [ids] (a reorder from
  /// its strip); ids it doesn't have are ignored and tabs it lacks keep their place at the end.
  Workspace reorder(List<int> ids) {
    final at = ids.map(paneOf).nonNulls.firstOrNull;
    if (at == null) return this;
    final tabs = panes[at].tabs;
    final byId = {for (final t in tabs) t.id: t};
    final ordered = [for (final id in ids) ?byId.remove(id)];
    final next = [...ordered, ...tabs.where((t) => byId.containsKey(t.id))];
    final same = Iterable<int>.generate(tabs.length).every((i) => next[i].id == tabs[i].id);
    return same ? this : _with(panes: _replacingPane(at, panes[at].withTabs(next)));
  }

  // View state.

  /// Records where page [entryId] was left (in whichever tab, open or closed, holds it).
  Workspace setView(int entryId, EditorViewState view) => _mapTabs((t) => t.withView(entryId, view));

  /// Page [entryId] shows [destination] from now on, no step in its tab's history.
  Workspace showIn(int entryId, Destination destination) =>
      _mapTabs((t) => t.showing(entryId, destination));

  /// Every tab on both sides through [change]; this workspace itself when none changed.
  Workspace _mapTabs(WorkspaceTab Function(WorkspaceTab tab) change) {
    final next = [for (final p in panes) p.mapTabs(change)];
    return Iterable<int>.generate(panes.length).every((i) => identical(next[i], panes[i]))
        ? this
        : _with(panes: next);
  }

  // Files moving.

  /// Follows a file or folder move in every tab and closed tab (a folder move moves the pages
  /// of the files inside it).
  Workspace applying(PathMove move) {
    final next = _mapTabs((t) => t.applying(move));
    bool moves(HistoryEntry e) => switch (e.destination.path) {
      final p? => move.destination(p) != null,
      null => false,
    };
    final closedMoved = closed.any((c) => c.history.any(moves) || c.forward.any(moves));
    if (!closedMoved) return next;
    return next._with(
      closed: [
        for (final c in closed)
          ClosedTab(
            [for (final e in c.history) e.applying(move)],
            [for (final e in c.forward) e.applying(move)],
            c.index,
          ),
      ],
    );
  }

  // Two sides.

  /// Moves tab [id] to a new side beside the window's one, on the right ([right]) or the left,
  /// and focuses it; the side it leaves without tabs gets a Home tab. Already two sides:
  /// [moveToPane].
  Workspace splitOff(int id, {bool right = true}) {
    final at = paneOf(id);
    if (at == null || isSplit) return this;
    final pane = panes[at];
    final tab = pane.tabs.firstWhere((t) => t.id == id);
    var next = nextId;
    final WorkspacePane rest;
    if (pane.tabs.length > 1) {
      rest = pane.without(id);
    } else {
      final fresh = WorkspaceTab(next, [HistoryEntry(next + 1, Destination.home)]);
      next += 2;
      rest = WorkspacePane(pane.id, [fresh], fresh.id);
    }
    final moved = WorkspacePane(1 - pane.id, [tab], id);
    return _with(
      panes: right ? [rest, moved] : [moved, rest],
      focused: right ? 1 : 0,
      nextId: next,
      split: 0.5,
    );
  }

  /// Moves tab [id] to side [to], at [index] in its strip (else after its active tab), shows it
  /// and focuses that side; a side it leaves without tabs closes.
  Workspace moveToPane(int id, int to, {int? index}) {
    final from = paneOf(id);
    if (from == null || from == to || to < 0 || to >= panes.length) return this;
    final tab = panes[from].tabs.firstWhere((t) => t.id == id);
    final target = panes[to];
    final landed = target.withTabs(
      [...target.tabs]..insert((index ?? target.activeIndex + 1).clamp(0, target.tabs.length), tab),
      activeId: id,
    );
    final left = panes[from].tabs.length > 1 ? panes[from].without(id) : null;
    final next = [
      for (final (i, p) in panes.indexed)
        if (i == to) landed else if (i == from) ?left else p,
    ];
    return _with(panes: next, focused: next.indexOf(landed));
  }

  /// Closes side [index]: its tabs join the other side's strip, left side's first as one strip
  /// of both shows them, the other side's open tab still open (the divider dragged to that
  /// edge, internal 1168). Nothing closes, so nothing goes to reopen.
  Workspace closePane(int index) {
    if (!isSplit || index < 0 || index >= panes.length) return this;
    final stay = panes[1 - index];
    final joined = WorkspacePane(stay.id, [...panes[0].tabs, ...panes[1].tabs], stay.activeId);
    return _with(panes: [joined], focused: 0);
  }

  /// Focuses side [index] (a tap in it).
  Workspace focusPane(int index) =>
      index == focused || index < 0 || index >= panes.length ? this : _with(focused: index);

  /// The left side's share of the width, kept between a tenth and nine tenths (the shell keeps
  /// each side at least as wide as it needs).
  Workspace resizeSplit(double share) {
    final next = share.clamp(0.1, 0.9);
    return next == split ? this : _with(split: next);
  }

  // Snapshot.

  /// The tabs (history and forward, with each page's view) and the active index, to restore
  /// at the next launch; with two sides, each side's, the focused one and the split (version
  /// 2; one side is still version 1). Closed tabs and ids aren't kept.
  Map<String, Object?> toJson() => isSplit
      ? {
          'version': 2,
          'panes': [for (final p in panes) p.toJson()],
          'focused': focused,
          'split': split,
        }
      : {'version': 1, ...pane.toJson()};

  /// A workspace from [toJson]'s output (either version). Tabs that come back empty (unknown
  /// pages) are dropped, and sides left without tabs; with none left, or JSON it can't read,
  /// it is a fresh workspace.
  static Workspace fromJson(Object? json) {
    final fresh = Workspace();
    if (json is! Map) return fresh;
    var id = 0;
    List<HistoryEntry> entries(Object? list) => [
      if (list is List)
        for (final item in list)
          if (item is Map)
            if (Destination.fromJson(item['page']) case final d?)
              HistoryEntry(
                id++,
                d,
                EditorViewState.fromJson(item['view']),
                Destination.fromJson(item['from']),
              ),
    ];
    WorkspacePane? side(Object? json, int paneId) {
      if (json is! Map || json['tabs'] is! List) return null;
      final tabs = <WorkspaceTab>[];
      for (final t in json['tabs'] as List) {
        if (t is! Map) continue;
        final tabId = id++;
        final history = entries(t['history']);
        if (history.isNotEmpty) tabs.add(WorkspaceTab(tabId, history, forward: entries(t['forward'])));
      }
      if (tabs.isEmpty) return null;
      final active = json['active'];
      return WorkspacePane(paneId, tabs, tabs[(active is int ? active : 0).clamp(0, tabs.length - 1)].id);
    }

    final saved = json['panes'];
    final panes = saved is List
        ? [for (final (i, p) in saved.take(maxPanes).indexed) ?side(p, i)]
        : [?side(json, 0)];
    if (panes.isEmpty) return fresh;
    final focused = json['focused'], split = json['split'];
    return Workspace._(
      [for (final (i, p) in panes.indexed) p.withId(i)],
      focused is int ? focused : 0,
      const [],
      id,
      split: split is num ? split.toDouble().clamp(0.1, 0.9) : 0.5,
    );
  }
}
