// The workspace: its tabs, their history, moves and reopening, the view state per page,
// closing other tabs, reordering from the strip.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

final a = NoteDestination(VaultPath('a.md'));
final b = NoteDestination(VaultPath('b.md'));
final c = NoteDestination(VaultPath('c.md'));
const home = Destination.home;

List<Destination> pages(List<HistoryEntry> entries) => [for (final e in entries) e.destination];
List<Destination> currents(Workspace ws) => [for (final t in ws.tabs) t.destination];

void main() {
  test('tab history goes back and forward', () {
    var id = 1;
    var tab = WorkspaceTab(0, const [HistoryEntry(0, home)]);
    WorkspaceTab open(Destination d) => tab = tab.open(HistoryEntry(id++, d));
    expect(tab.destination, home);
    expect(tab.canGoBack, isFalse);
    open(a);
    open(b);
    open(b); // same page: no new step
    expect(pages(tab.history), [home, a, b]);
    expect(pages(tab.backList), [a, home]);
    tab = tab.goBack(2);
    expect(tab.destination, home);
    expect(tab.lastStepWasBack, isTrue);
    expect(pages(tab.forwardList), [a, b]);
    tab = tab.goForward();
    expect(tab.destination, a);
    expect(tab.lastStepWasBack, isFalse);
    open(c); // opening drops the forward pages
    expect(tab.canGoForward, isFalse);
    tab = tab.goBack(10);
    expect(tab.destination, home);
  });

  test("a phone's history is a stack from Home (internal 1178)", () {
    var id = 1;
    var tab = WorkspaceTab(0, const [HistoryEntry(0, home)]);
    WorkspaceTab open(Destination d) => tab = tab.openStacked(HistoryEntry(id++, d));
    open(a);
    open(b); // a link from a: stacked
    expect(pages(tab.history), [home, a, b]);
    tab = tab.goBack();
    expect(pages(tab.history), [home, a]);
    open(home); // Home again: the root alone, gone back to
    expect(pages(tab.history), [home]);
    expect(tab.history.single.id, 0);
    expect(tab.lastStepWasBack, isTrue);
    expect(tab.canGoForward, isFalse);
    open(c); // from Home: Home → c, whatever came before
    expect(pages(tab.history), [home, c]);
    open(c); // the same page: nothing
    expect(pages(tab.history), [home, c]);
    // A tab left from before, without Home: Home comes back as a new root.
    var old = WorkspaceTab(5, [HistoryEntry(6, a), HistoryEntry(7, b)]);
    old = old.openStacked(HistoryEntry(8, home));
    expect(pages(old.history), [home]);
    expect(old.history.single.id, 8);
  });

  test("a phone's ‹ goes where the page was opened from, else Home (internal 1218)", () {
    // Built on the unfolded Duo: a, then b picked in the sidebar, then c from a link in b.
    var ws = Workspace().open(a).open(b).open(c, from: b);
    expect(ws.activeTab.chainBack.map((e) => e.destination), [b]);
    ws = ws.phoneBack();
    expect(ws.current, b);
    ws = ws.phoneBack(); // b wasn't opened from a: Home, not a
    expect(pages(ws.activeTab.history), [home]);

    // From a page in another tab: that tab, then Home.
    ws = Workspace().open(a).openInNewTab(b, a);
    final first = ws.tabs.first.id;
    ws = ws.phoneBack();
    expect(ws.activeId, first);
    expect(ws.current, a);
    expect(ws.phoneBack().current, home);

    // That tab moved on: the page opens again in place of this one, and goes on from there.
    ws = Workspace().open(b).open(a, from: b).openInNewTab(c, a);
    final second = ws.activeId;
    ws = ws.activate(ws.tabs.first.id).open(home).activate(second);
    ws = ws.phoneBack();
    expect(ws.activeId, second);
    expect(pages(ws.activeTab.history), [a]);
    expect(ws.activeTab.current.from, b, reason: 'known from the other tab');
    expect(ws.activeTab.lastStepWasBack, isTrue);
  });

  test('where a page was opened from is saved and follows moves', () {
    var ws = Workspace().open(a).open(b, from: a);
    ws = Workspace.fromJson(ws.toJson());
    expect(ws.activeTab.current.from, a);
    expect(ws.activeTab.history.first.from, isNull);
    ws = ws.applying(PathMove(VaultPath('a.md'), VaultPath('z.md')));
    expect(ws.activeTab.current.from, NoteDestination(VaultPath('z.md')));
    expect(ws.activeTab.withView(ws.activeTab.current.id, EditorViewState.top).current.from, isNotNull);
  });

  test("a phone opens a new tab's page in the active tab", () {
    final ws = Workspace().openStacked(a).openStacked(b);
    expect(ws.tabs, hasLength(1));
    expect(pages(ws.activeTab.history), [home, a, b]);
    expect(identical(ws.openStacked(b), ws), isTrue);
  });

  test('open replaces in the active tab; a new tab goes after it', () {
    var ws = Workspace().open(a);
    expect(ws.tabs, hasLength(1));
    final first = ws.activeTab;
    ws = ws.openInNewTab(b).activate(first.id).openInNewTab(c);
    expect(currents(ws), [a, c, b]);
    expect(ws.current, c);
    expect(ws.activeTab.canGoBack, isFalse);
  });

  test('closing picks the neighbour and never leaves no tab', () {
    var ws = Workspace().open(a).openInNewTab(b).openInNewTab(c);
    ws = ws.activate(ws.tabs[1].id).closeActiveTab();
    expect(ws.current, c); // the tab after it
    ws = ws.closeActiveTab();
    expect(ws.current, a); // was last: the one before
    ws = ws.closeActiveTab();
    expect(ws.tabs, hasLength(1));
    expect(ws.current, home);
  });

  test('reopening a closed tab restores its history and place', () {
    var ws = Workspace().open(a).open(b).openInNewTab(c);
    ws = ws.activate(ws.tabs[0].id).closeActiveTab();
    expect(currents(ws), [c]);
    ws = ws.reopenClosedTab();
    expect(currents(ws), [b, c]);
    expect(ws.current, b);
    expect(pages(ws.activeTab.backList), [a, home]);
    expect(ws.canReopenClosedTab, isFalse);
  });

  test('reopening replaces the lone Home tab', () {
    var ws = Workspace().open(a).closeActiveTab();
    expect(ws.current, home);
    ws = ws.reopenClosedTab();
    expect(ws.tabs, hasLength(1));
    expect(ws.current, a);
  });

  test('switching by number and wrapping', () {
    var ws = Workspace().open(a).openInNewTab(b).openInNewTab(c);
    ws = ws.activateTab(1);
    expect(ws.current, a);
    ws = ws.activateTab(9);
    expect(ws.current, c);
    ws = ws.activateTab(7); // no 7th tab: unchanged
    expect(ws.current, c);
    ws = ws.activateAdjacentTab(1);
    expect(ws.current, a);
    ws = ws.activateAdjacentTab(-1);
    expect(ws.current, c);
  });

  test('moveTab reorders', () {
    var ws = Workspace().open(a).openInNewTab(b).openInNewTab(c);
    ws = ws.moveTab(ws.tabs[2].id, 0);
    expect(currents(ws), [c, a, b]);
    ws = ws.moveTab(ws.tabs[0].id, 99);
    expect(currents(ws), [a, b, c]);
    expect(ws.current, c); // the active tab is still the same tab
  });

  test('moves follow files in every tab and closed tab', () {
    var ws = Workspace().open(a).open(b).openInNewTab(b).closeActiveTab();
    ws = ws.applying(PathMove(VaultPath('b.md'), VaultPath('c.md')));
    expect(pages(ws.activeTab.history), [home, a, c]);
    ws = ws.reopenClosedTab();
    expect(ws.current, c);
  });

  test('a folder move moves the pages inside it; other moves change nothing', () {
    final x = NoteDestination(VaultPath('A/x.md'), anchor: 'H');
    var ws = Workspace().open(x).open(a);
    final before = ws;
    ws = ws.applying(PathMove(VaultPath('Z'), VaultPath('Y')));
    expect(ws, same(before));
    ws = ws.applying(PathMove(VaultPath('A'), VaultPath('B/C')));
    expect(pages(ws.activeTab.history), [home, NoteDestination(VaultPath('B/C/x.md'), anchor: 'H'), a]);
  });


  test('each page keeps its view; back and reopen bring it back', () {
    var ws = Workspace().open(a);
    final aPage = ws.activeTab.current.id;
    ws = ws.setView(aPage, const EditorViewState(scrollOffset: 420));
    ws = ws.open(b);
    expect(ws.activeTab.current.view, EditorViewState.top);
    ws = ws.goBack();
    expect(ws.activeTab.current.view.scrollOffset, 420);
    ws = ws.openInNewTab(c).activateTab(1).closeActiveTab().reopenClosedTab();
    expect(ws.activeTab.current.view.scrollOffset, 420);
    // A page that is gone changes nothing.
    expect(ws.setView(9999, EditorViewState.top), same(ws));
  });

  test('closing the other tabs keeps one and each can be reopened', () {
    var ws = Workspace().open(a).openInNewTab(b).openInNewTab(c);
    ws = ws.closeOthers(ws.tabs[1].id);
    expect(currents(ws), [b]);
    ws = ws.reopenClosedTab().reopenClosedTab();
    expect(currents(ws), [a, b, c]);
  });

  test('reorder follows the strip; unknown ids are ignored', () {
    var ws = Workspace().open(a).openInNewTab(b).openInNewTab(c);
    final ids = [for (final t in ws.tabs) t.id];
    ws = ws.reorder([ids[2], 999, ids[0]]);
    expect(currents(ws), [c, a, b]);
    expect(ws.current, c);
    expect(ws.reorder([for (final t in ws.tabs) t.id]), same(ws));
  });

  test('ids stay unique across opens, new tabs and reopens', () {
    final ws = Workspace().open(a).openInNewTab(b).closeActiveTab().reopenClosedTab().open(c);
    final ids = [
      for (final t in ws.tabs) ...[
        t.id,
        for (final e in [...t.history, ...t.forward]) e.id,
      ],
    ];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('only the last 20 closed tabs are kept', () {
    var ws = Workspace();
    for (var i = 0; i < 25; i++) {
      ws = ws.openInNewTab(NoteDestination(VaultPath('n$i.md'))).closeActiveTab();
    }
    expect(ws.closed, hasLength(Workspace.closedTabLimit));
    expect(ws.closed.first.history.last.destination, NoteDestination(VaultPath('n5.md')));
  });
}
