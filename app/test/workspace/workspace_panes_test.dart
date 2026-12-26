// Two sides: splitting a tab off, moving tabs between the sides, closing
// a side, the operations that act on the focused side, and the version 2 snapshot.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

final a = NoteDestination(VaultPath('a.md'));
final b = NoteDestination(VaultPath('b.md'));
final c = NoteDestination(VaultPath('c.md'));
const home = Destination.home;

List<Destination> side(Workspace ws, int i) => [for (final t in ws.panes[i].tabs) t.destination];

/// Tabs a, b, c on one side, c open.
Workspace three() => Workspace().open(a).openInNewTab(b).openInNewTab(c);

void main() {
  test('a tab split off goes to a new side, focused; the rest stay', () {
    final ws = three();
    final split = ws.splitOff(ws.activeId);
    expect(split.isSplit, isTrue);
    expect(side(split, 0), [a, b]);
    expect(side(split, 1), [c]);
    expect(split.focused, 1);
    expect(split.current, c);
    expect(split.split, 0.5);
    expect(split.panes[0].activeTab.destination, b, reason: 'the left side shows the tab beside it');

    final left = ws.splitOff(ws.tabs.first.id, right: false);
    expect(side(left, 0), [a]);
    expect(side(left, 1), [b, c]);
    expect(left.focused, 0);
    expect(left.splitOff(left.activeId), same(left), reason: 'two sides at most');
  });

  test('a page opened beside: a new side on the right, then the other side’s tab; focus stays', () {
    final one = three().openBeside(a, from: c);
    expect(side(one, 0), [a, b, c]);
    expect(side(one, 1), [a]);
    expect(one.panes[1].activeTab.current.from, c);
    expect((one.focused, one.current), (0, c));

    final next = one.openBeside(b, from: c);
    expect(side(next, 1), [b], reason: 'it takes the last one’s place');
    expect(next.panes[1].activeTab.canGoBack, isTrue);
    expect((next.focused, next.current), (0, c));
    expect(next.openBeside(b), same(next), reason: 'it is there already');

    final back = next.focusPane(1).openBeside(a);
    expect(back.panes[0].activeTab.destination, a, reason: 'the other way too');
    expect(back.focused, 1);
    final ids = [for (final t in back.allTabs) ...{t.id, ...t.history.map((e) => e.id)}];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('the lone tab split off leaves a Home tab behind', () {
    final ws = Workspace().open(a);
    final split = ws.splitOff(ws.activeId);
    expect(side(split, 0), [home]);
    expect(side(split, 1), [a]);
    final ids = {for (final t in split.allTabs) t.id};
    expect(ids.length, 2, reason: 'fresh ids');
    expect(split.nextId, greaterThan(ids.reduce((x, y) => x > y ? x : y)));
  });

  test('the app acts on the focused side', () {
    var ws = three().splitOff(three().activeId); // [a, b] | [c], right focused
    ws = ws.open(home);
    expect(side(ws, 1), [home]);
    expect(ws.panes[1].activeTab.history.length, 2);
    ws = ws.openInNewTab(a);
    expect(side(ws, 1), [home, a]);
    expect(side(ws, 0), [a, b]);
    ws = ws.focusPane(0).activateTab(1);
    expect(ws.focused, 0);
    expect(ws.current, a);
    ws = ws.activateAdjacentTab(1);
    expect(ws.current, b);
    expect(ws.panes[1].activeTab.destination, a, reason: 'the other side keeps its tab');
  });

  test('activating a tab of the other side focuses that side', () {
    final ws = three().splitOff(three().activeId);
    final other = ws.panes[0].tabs.first.id;
    final next = ws.activate(other);
    expect(next.focused, 0);
    expect(next.current, a);
    expect(next.panes[1].activeTab.destination, c);
  });

  test('moving a tab to the other side shows it there; an emptied side closes', () {
    final ws = three().splitOff(three().activeId); // [a, b] | [c]
    final aId = ws.panes[0].tabs.first.id;
    final moved = ws.moveToPane(aId, 1, index: 0);
    expect(side(moved, 0), [b]);
    expect(side(moved, 1), [a, c]);
    expect(moved.focused, 1);
    expect(moved.current, a);

    final after = ws.moveToPane(aId, 1);
    expect(side(after, 1), [c, a], reason: 'after the active tab without an index');

    final cId = ws.panes[1].tabs.single.id;
    final merged = ws.moveToPane(cId, 0);
    expect(merged.isSplit, isFalse);
    expect(side(merged, 0), [a, b, c]);
    expect(merged.current, c);
    expect(ws.moveToPane(cId, 1), same(ws), reason: 'already there');
  });

  test("closing a side's last tab closes the side; the other takes the window", () {
    final ws = three().splitOff(three().activeId); // [a, b] | [c]
    final closed = ws.close(ws.panes[1].tabs.single.id);
    expect(closed.isSplit, isFalse);
    expect(closed.focused, 0);
    expect(side(closed, 0), [a, b]);
    expect(closed.canReopenClosedTab, isTrue);
    expect(closed.reopenClosedTab().current, c);

    final leftGone = ws.focusPane(0).closeOthers(ws.panes[0].tabs.first.id);
    expect(side(leftGone, 0), [a]);
    expect(side(leftGone, 1), [c], reason: 'close others stays on its side');
  });

  test('reorder and move act on the side holding the tab', () {
    final ws = three().splitOff(three().activeId); // [a, b] | [c]
    final [aId, bId] = [for (final t in ws.panes[0].tabs) t.id];
    final reordered = ws.reorder([bId, aId]);
    expect(side(reordered, 0), [b, a]);
    expect(side(reordered, 1), [c]);
    expect(ws.moveTab(aId, 1).panes[0].tabs.last.id, aId);
  });

  test('views and moved files reach both sides', () {
    final ws = three().splitOff(three().activeId);
    final entry = ws.panes[0].activeTab.current.id;
    final viewed = ws.setView(entry, const EditorViewState(scrollOffset: 40));
    expect(viewed.panes[0].activeTab.current.view.scrollOffset, 40);
    final moved = ws.applying(PathMove(VaultPath('c.md'), VaultPath('d.md')));
    expect(side(moved, 1), [NoteDestination(VaultPath('d.md'))]);
  });

  test('the split is kept between a tenth and nine tenths', () {
    final ws = three().splitOff(three().activeId);
    expect(ws.resizeSplit(0.3).split, 0.3);
    expect(ws.resizeSplit(0.01).split, 0.1);
    expect(ws.resizeSplit(2).split, 0.9);
    expect(ws.resizeSplit(0.5), same(ws));
  });

  test('two sides round-trip as version 2; one side stays version 1', () {
    final ws = three().splitOff(three().activeId).resizeSplit(0.4).focusPane(0);
    final json = jsonDecode(jsonEncode(ws.toJson())) as Map<String, Object?>;
    expect(json['version'], 2);
    final restored = Workspace.fromJson(json);
    expect(restored.toJson(), ws.toJson());
    expect(restored.focused, 0);
    expect(restored.split, 0.4);
    expect(side(restored, 1), [c]);
    expect(three().toJson()['version'], 1);
  });

  test('a saved side that comes back empty is dropped', () {
    final restored = Workspace.fromJson({
      'version': 2,
      'panes': [
        {
          'tabs': [
            {
              'history': [
                {'page': 'nonsense'},
              ],
            },
          ],
          'active': 0,
        },
        three().panes.single.toJson(),
      ],
      'focused': 1,
      'split': 7,
    });
    expect(restored.isSplit, isFalse);
    expect(restored.focused, 0);
    expect(restored.panes.single.id, 0);
    expect(side(restored, 0), [a, b, c]);
  });

  test('in the one strip of both sides, a tab changes side past where they meet', () {
    // a b | c, all in one strip.
    final one = three();
    final ws = one.splitOff(one.activeId);
    int id(Destination d) => ws.allTabs.firstWhere((t) => t.destination == d).id;

    // Along its own side, and to the meeting point: it stays.
    expect(side(ws.moveInAll(id(a), 1), 0), [b, a]);
    final atEnd = ws.moveInAll(id(c), 2);
    expect(side(atEnd, 0), [a, b]);
    expect(side(atEnd, 1), [c]);
    final bAtEnd = ws.moveInAll(id(b), 1);
    expect(side(bAtEnd, 0), [a, b]);
    expect(side(bAtEnd, 1), [c]);

    // Past it: the other side takes it, shown and focused.
    final cFirst = ws.moveInAll(id(c), 0);
    expect(cFirst.isSplit, isFalse, reason: 'the side it emptied closes');
    expect(side(cFirst, 0), [c, a, b]);
    final bRight = ws.moveInAll(id(b), 2);
    expect(side(bRight, 0), [a]);
    expect(side(bRight, 1), [c, b]);
    expect(bRight.focused, 1);
    expect(bRight.current, b);
  });

  test("Close Other Tabs in the one strip closes both sides' others", () {
    final one = three();
    final ws = one.splitOff(one.activeId);
    final bId = ws.panes[0].tabs[1].id;
    final mine = ws.closeOthers(bId);
    expect(side(mine, 0), [b]);
    expect(side(mine, 1), [c], reason: 'the other side keeps its tabs');
    final all = ws.closeOthers(bId, everywhere: true);
    expect(all.isSplit, isFalse);
    expect(all.allTabs.single.id, bId);
    expect(all.canReopenClosedTab, isTrue);
  });

  test("a side closed (the divider dragged to its edge): its tabs join the other's, in order", () {
    final ws = three().splitOff(three().activeId); // [a, b] | [c], right focused
    final right = ws.closePane(1);
    expect(right.isSplit, isFalse);
    expect(side(right, 0), [a, b, c]);
    expect(right.current, b, reason: "the left side's open tab");
    expect(right.panes.single.id, ws.panes[0].id);
    expect(right.canReopenClosedTab, isFalse, reason: 'nothing closed');

    final left = ws.closePane(0);
    expect(side(left, 0), [a, b, c]);
    expect(left.current, c);
    expect(left.focused, 0);
    expect(left.panes.single.id, ws.panes[1].id);
    expect(right.closePane(0), same(right), reason: 'one side: nothing to close');
  });
}
