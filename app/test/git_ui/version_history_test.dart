import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/git_ui/history_list.dart' show AmountText;
import 'package:sync/sync.dart';

import '../shell/support.dart';
import 'fake_sync.dart';

// A note's version history, from its row's menu: a list beside the note, a slider on a phone.

FileVersion version(int n, DateTime at, String device) => FileVersion(
  CommitSummary(
    id: GitId(n.toRadixString(16).padLeft(40, 'a')),
    summary: 'Edit',
    message: 'Edit',
    date: at,
    authorName: 'Octo',
    device: device,
    parentCount: 1,
  ),
  GitId(n.toRadixString(16).padLeft(40, 'b')),
  'Plans.md',
);

const wide = Size(1200, 900);

Future<FakeSync> openHistory(
  WidgetTester tester,
  List<FileVersion> versions, {
  bool shallow = false,
  Size size = wide,
  Map<int, String> texts = const {},
}) async {
  final sync = FakeSync(state())
    ..history['Plans.md'] = versions
    ..shallow = shallow;
  sync.texts['Plans.md'] = 'now';
  for (final (i, v) in versions.indexed) {
    sync.blobs[v.blob] = texts[i] ?? 'text ${v.commit.device} ${v.commit.date.minute}';
  }
  await pumpNoteDuo(
    tester,
    await hostWith({'Plans.md': 'now'}),
    alphaOpen(),
    sync: sync,
    sidebarFirst: true,
    size: size,
  );
  await tester.longPress(find.byKey(const ValueKey('sidebar-file-Plans.md')));
  await tester.pumpAndSettle();
  await tester.tap(key('menu-history'));
  await tester.pumpAndSettle();
  return sync;
}

/// The words of the note on the page, each line's.
List<String> noteText(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(
    find.descendant(of: key('version-preview'), matching: find.byType(Text)),
  ))
    t.textSpan?.toPlainText(includeSemanticsLabels: false) ?? t.data ?? '',
];

Future<void> tapKey(WidgetTester tester, String k) async {
  await tester.ensureVisible(key(k));
  await tester.tap(key(k));
  await tester.pumpAndSettle();
}

void main() {
  final t = DateTime(2026, 11, 24, 10, 30);
  final latest = version(1, t, 'iPhone');
  final close = version(2, t.subtract(const Duration(minutes: 5)), 'Mac');
  final dayBefore = version(3, t.subtract(const Duration(days: 1)), 'iPhone');

  const texts = {0: 'one 2 three\nfour', 1: 'one two three', 2: 'one two'};

  testWidgets('a list beside the note: what a version changed, its amount; Restore asks first', (
    tester,
  ) async {
    final sync = await openHistory(tester, [latest, close, dayBefore], texts: texts);
    expect(find.text(dayHeading(t)), findsOneWidget);
    expect(find.text(dayHeading(dayBefore.commit.date)), findsOneWidget);
    expect(find.text('Mac, iPhone · 2 saves'), findsOneWidget);
    // The last session, against the version before it.
    expect(noteText(tester), ['one two2 three', 'four']);
    expect(find.text('+3 −1', findRichText: true), findsOneWidget);
    await tapKey(tester, 'version-marks');
    expect(noteText(tester), ['one 2 three', 'four']);

    await tapKey(tester, 'history-version-${dayBefore.commit.id}');
    expect(noteText(tester), ['one two']);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-cancel');
    expect(sync.calls, isEmpty);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-confirm');
    expect(sync.calls, ['restore Plans.md ${dayBefore.blob}']);
    expect(key('version-preview'), findsNothing, reason: 'restored, the panel closes');
    await closeApp(tester);
  });

  testWidgets('the arrows move through the list; a session opens on its saves', (tester) async {
    final sync = await openHistory(tester, [latest, close, dayBefore], texts: texts);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(noteText(tester), ['one two']);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown); // the last one stays
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(noteText(tester), ['one two2 three', 'four']);

    await tapKey(tester, 'history-session-${latest.commit.id}');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(noteText(tester), ['one two three']);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-cancel');
    expect(sync.calls, isEmpty);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-confirm');
    expect(sync.calls, ['restore Plans.md ${close.blob}']);
    await closeApp(tester);
  });

  testWidgets('the note as it is now, against the last version; nothing to restore', (tester) async {
    await openHistory(tester, [latest], texts: const {0: 'then'});
    await tapKey(tester, 'history-now');
    expect(noteText(tester), ['then', 'now']);
    expect(key('version-restore'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a phone: the marks slide through time, the arrows step; Restore', (tester) async {
    final sync = await openHistory(tester, [latest, close, dayBefore], texts: texts, size: treeWindow);
    expect(key('history-list'), findsNothing);
    final marks = tester.getRect(key('history-marks'));
    // The oldest at the left, now at the right.
    final drag = await tester.startGesture(marks.center);
    await drag.moveTo(marks.centerLeft + const Offset(30, 0));
    await drag.moveTo(marks.centerLeft + const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(noteText(tester), ['one two']);
    await drag.moveTo(marks.centerRight - const Offset(4, 0));
    await tester.pumpAndSettle();
    expect(find.text('Now'), findsOneWidget);
    await drag.up();
    await tapKey(tester, 'history-older');
    expect(noteText(tester), ['one two2 three', 'four']);
    expect(find.text('3 words added, 1 removed'), findsOneWidget);
    await tapKey(tester, 'history-older');
    await tapKey(tester, 'history-newer');
    await tapKey(tester, 'history-session-${latest.commit.id}');
    await tapKey(tester, 'history-older');
    expect(noteText(tester), ['one two three']);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-confirm');
    expect(sync.calls, ['restore Plans.md ${close.blob}']);
    await closeApp(tester);
  });

  testWidgets('a phone on its side: the list beside the note, Restore and its question in reach', (
    tester,
  ) async {
    final sync = await openHistory(tester, [latest, close, dayBefore], texts: texts);
    tester.view.physicalSize = const Size(800, 393) * tester.view.devicePixelRatio;
    await tester.pumpAndSettle();
    expect(key('history-list'), findsOneWidget);
    await tapKey(tester, 'version-restore');
    await tapKey(tester, 'version-restore-confirm');
    expect(sync.calls, ['restore Plans.md ${latest.blob}']);
    await closeApp(tester);
  });

  testWidgets('older versions not downloaded: the oldest claims no changes', (tester) async {
    await openHistory(tester, [latest], shallow: true, texts: const {0: 'then'});
    expect(noteText(tester), ['then']);
    // Now's amount alone is there.
    expect(find.byType(AmountText), findsOneWidget);
    expect(find.textContaining('weren’t downloaded'), findsOneWidget);
    await closeApp(tester);
    await openHistory(tester, [latest], shallow: true, texts: const {0: 'then'}, size: treeWindow);
    expect(find.textContaining('weren’t downloaded'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('no versions yet; a shallow clone says older ones weren’t downloaded', (tester) async {
    await openHistory(tester, const [], shallow: true);
    expect(find.textContaining('No saved versions yet'), findsOneWidget);
    expect(find.textContaining('weren’t downloaded'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a vault without git has no Version History', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Plans.md': 'now'}),
      alphaOpen(),
      sidebarFirst: true,
      size: treeWindow,
    );
    await tester.longPress(find.byKey(const ValueKey('sidebar-file-Plans.md')));
    await tester.pumpAndSettle();
    expect(key('menu-rename'), findsOneWidget);
    expect(key('menu-history'), findsNothing);
    await closeApp(tester);
  });
}
