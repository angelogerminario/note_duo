// Where the sidebar is as the window is laid out, folded and unfolded.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/shell/shell_state.dart';

void main() {
  test('a compact window opens on its page (internal 1089); a regular one with the column open', () {
    const fresh = ShellState();
    final compact = fresh.laidOut(compact: true);
    expect(compact.compact, isTrue);
    expect(compact.sidebarShown, isFalse);
    expect(compact.pageShown, isTrue);
    final regular = fresh.laidOut(compact: false);
    expect(regular.sidebarShown, isTrue);
    expect(regular.pageShown, isTrue);
    expect(regular.laidOut(compact: false), same(regular));
  });

  test('folding shows the page; unfolding keeps the column as it was', () {
    final regular = const ShellState().laidOut(compact: false);
    final folded = regular.laidOut(compact: true);
    expect(folded.sidebarShown, isFalse);
    expect(folded.pageShown, isTrue);
    expect(folded.laidOut(compact: false).sidebarShown, isTrue);

    final hidden = regular.toggled();
    expect(hidden.sidebarShown, isFalse);
    expect(hidden.laidOut(compact: true).laidOut(compact: false).sidebarShown, isFalse);
  });

  test('unfolding with the compact sidebar on screen opens the column', () {
    final hidden = const ShellState().laidOut(compact: false).toggled();
    final folded = hidden.laidOut(compact: true).toggled();
    expect(folded.sidebarShown, isTrue);
    final unfolded = folded.laidOut(compact: false);
    expect(unfolded.sidebarShown, isTrue);
    expect(unfolded.pageShown, isTrue);
  });

  test('picking a page hides the compact sidebar only', () {
    final compact = const ShellState().laidOut(compact: true);
    expect(compact.showingPage().sidebarShown, isFalse);
    final regular = const ShellState().laidOut(compact: false);
    expect(regular.showingPage(), same(regular));
  });

  test('the toggle and a swipe change the current layout’s sidebar only', () {
    final compact = const ShellState().laidOut(compact: true);
    final toggled = compact.toggled();
    expect(toggled.compactSidebarShown, isTrue);
    expect(toggled.regularSidebarShown, isTrue);
    expect(toggled.withSidebarShown(false), compact);
    final regular = const ShellState().laidOut(compact: false).withSidebarShown(false);
    expect(regular.regularSidebarShown, isFalse);
    expect(regular.compactSidebarShown, isFalse);
  });

  test('the inspector starts hidden; compact, it and the sidebar cover the page one at a time', () {
    final compact = const ShellState().laidOut(compact: true).showingPage();
    expect(compact.inspectorShown, isFalse);
    final inspector = compact.inspectorToggled();
    expect((inspector.inspectorShown, inspector.sidebarShown, inspector.pageShown), (true, false, false));
    final sidebar = inspector.toggled();
    expect((sidebar.inspectorShown, sidebar.sidebarShown), (false, true));
    expect(inspector.showingPage().pageShown, isTrue, reason: 'a heading picked shows the page');
  });

  test('regular, the inspector column is apart from the sidebar\'s; folding hides it', () {
    final regular = const ShellState().laidOut(compact: false).inspectorToggled();
    expect((regular.inspectorShown, regular.sidebarShown, regular.pageShown), (true, true, true));
    expect(regular.showingPage(), same(regular));
    final folded = regular.laidOut(compact: true);
    expect((folded.inspectorShown, folded.pageShown), (false, true));
    expect(folded.inspectorToggled().laidOut(compact: false).inspectorShown, isTrue);
  });

  test('regular without room for both columns: opening one folds the other away', () {
    final narrow = const ShellState().laidOut(compact: false, roomForBoth: false);
    expect((narrow.sidebarShown, narrow.inspectorShown), (true, false));
    final inspector = narrow.inspectorToggled();
    expect((inspector.sidebarShown, inspector.inspectorShown), (false, true));
    final sidebar = inspector.toggled();
    expect((sidebar.sidebarShown, sidebar.inspectorShown), (true, false));
    // Closing one leaves the other as it was.
    expect(sidebar.toggled().inspectorShown, isFalse);
    // With room, both stay open.
    final wide = const ShellState().laidOut(compact: false).inspectorToggled();
    expect((wide.sidebarShown, wide.inspectorShown), (true, true));
  });

  test('a window narrowing with both columns open folds the inspector away; widening keeps it shut', () {
    final wide = const ShellState().laidOut(compact: false).inspectorToggled();
    final narrow = wide.laidOut(compact: false, roomForBoth: false);
    expect((narrow.sidebarShown, narrow.inspectorShown, narrow.roomForBoth), (true, false, false));
    expect(narrow.laidOut(compact: false).inspectorShown, isFalse);
    expect(narrow.laidOut(compact: false, roomForBoth: false), same(narrow));
  });

  test('unfolding into a window without room for both keeps the side that was on screen', () {
    final regular = const ShellState().laidOut(compact: false).inspectorToggled();
    final folded = regular.laidOut(compact: true, roomForBoth: false).inspectorToggled();
    expect(folded.inspectorShown, isTrue);
    final unfolded = folded.laidOut(compact: false, roomForBoth: false);
    expect((unfolded.sidebarShown, unfolded.inspectorShown), (false, true));
    final onSidebar = folded.toggled().laidOut(compact: false, roomForBoth: false);
    expect((onSidebar.sidebarShown, onSidebar.inspectorShown), (true, false));
  });
}
