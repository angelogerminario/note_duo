import 'workspace_tab.dart';

/// One side of the window (two notes side by side): its tabs in strip
/// order and the active one. Never without a tab. Immutable. [id] tells the two sides apart
/// while the window keeps them (0 or 1): a side keeps its id when the other one comes or goes.
final class WorkspacePane {
  WorkspacePane(this.id, List<WorkspaceTab> tabs, this.activeId)
    : assert(tabs.isNotEmpty),
      tabs = List.unmodifiable(tabs);

  final int id;
  final List<WorkspaceTab> tabs;
  final int activeId;

  int get activeIndex => tabs.indexWhere((t) => t.id == activeId).clamp(0, tabs.length - 1);
  WorkspaceTab get activeTab => tabs[activeIndex];

  bool has(int tabId) => tabs.any((t) => t.id == tabId);

  WorkspacePane withTabs(List<WorkspaceTab> tabs, {int? activeId}) =>
      WorkspacePane(id, tabs, activeId ?? this.activeId);

  WorkspacePane withId(int id) => id == this.id ? this : WorkspacePane(id, tabs, activeId);

  WorkspacePane activating(int tabId) => has(tabId) ? WorkspacePane(id, tabs, tabId) : this;

  /// Tab [tab] in place of the one with its id; this pane itself when it hasn't it.
  WorkspacePane replacing(WorkspaceTab tab) =>
      has(tab.id) ? withTabs([for (final t in tabs) t.id == tab.id ? tab : t]) : this;

  /// Without tab [tabId] (it must not be the only one): closing the active tab shows the one
  /// after it (before it, at the end).
  WorkspacePane without(int tabId) {
    final index = tabs.indexWhere((t) => t.id == tabId);
    if (index < 0) return this;
    final rest = [...tabs]..removeAt(index);
    return withTabs(rest, activeId: tabId == activeId ? rest[index.clamp(0, rest.length - 1)].id : activeId);
  }

  /// Each tab through [change]; this pane itself when none changed.
  WorkspacePane mapTabs(WorkspaceTab Function(WorkspaceTab tab) change) {
    final next = [for (final t in tabs) change(t)];
    final same = Iterable<int>.generate(tabs.length).every((i) => identical(next[i], tabs[i]));
    return same ? this : withTabs(next);
  }

  /// The tabs (history and forward, with each page's view) and the active index.
  Map<String, Object?> toJson() => {
    'tabs': [for (final t in tabs) t.toJson()],
    'active': activeIndex,
  };
}
