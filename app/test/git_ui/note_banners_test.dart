import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/document/note_document.dart';
import 'package:note_duo/editor/document/note_document_provider.dart';
import 'package:sync/sync.dart';
import 'package:vault/vault.dart';

import '../shell/support.dart';
import 'fake_sync.dart';

// A note's sync banners: its conflict, deleted on another device, updated from one.

const plans = ConflictItem(copyPath: 'Plans (iPad).md', notePath: 'Plans.md', device: 'iPad', date: '');
const text = '# Plans\n\nA list.\n';

Future<(FakeVaultHost, FakeSync)> openPlans(
  WidgetTester tester, {
  List<ConflictItem> conflicts = const [],
}) async {
  final host = await hostWith({'Plans.md': text, 'Other.md': '# Other\n'});
  final sync = FakeSync(state(conflicts: conflicts));
  await pumpNoteDuo(tester, host, alphaOpen(), sync: sync);
  tabsOf(tester).open(note('Plans.md'));
  await tester.pumpAndSettle();
  return (host, sync);
}

NoteDocument documentOf(WidgetTester tester) => ProviderScope.containerOf(
  tester.element(key('note-view')),
).read(noteDocumentProvider(VaultPath('Plans.md'))).value!;

void main() {
  testWidgets('a note with a conflict copy says so; Resolve opens its resolver', (tester) async {
    final (_, sync) = await openPlans(tester, conflicts: [plans]);
    sync.texts.addAll({'Plans.md': 'a\nmine\n', 'Plans (iPad).md': 'a\ntheirs\n'});
    expect(find.text('Also changed on iPad'), findsOneWidget);
    await tester.tap(key('note-conflict-resolve'));
    await tester.pumpAndSettle();
    expect(key('conflict-resolver'), findsOneWidget);
    await tester.tap(key('conflict-all-theirs'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('conflict-save'));
    await tester.tap(key('conflict-save'));
    await tester.pumpAndSettle();
    expect(sync.resolved, ['a\ntheirs\n']);
    expect(key('sync-panel'), findsNothing, reason: 'done, it closes');
    await closeApp(tester);
  });

  testWidgets('no banner without a conflict for this note', (tester) async {
    await openPlans(tester, conflicts: [plans.copyWithPath('Other.md')]);
    expect(key('note-conflict-banner'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('deleted on another device: Restore puts it back; Close closes the tab', (tester) async {
    final (host, _) = await openPlans(tester);
    final fs = host.files['a']!;
    await fs.delete('Plans.md');
    documentOf(tester).deletedRemotely('iPad');
    await tester.pumpAndSettle();
    expect(find.text('Deleted on iPad'), findsOneWidget);
    await tester.tap(key('note-restore'));
    await tester.pumpAndSettle();
    expect(key('note-view'), findsOneWidget);
    expect(utf8.decode(await fs.read('Plans.md')), text);

    await fs.delete('Plans.md');
    documentOf(tester).deletedRemotely('iPad');
    await tester.pumpAndSettle();
    await tester.tap(key('note-deleted-close'));
    await tester.pumpAndSettle();
    expect(tabTitles(tester), isNot(contains('Plans')));
    await closeApp(tester);
  });

  testWidgets('a change from another device: “Updated from iPad” for a moment', (tester) async {
    await openPlans(tester);
    await documentOf(tester).takeIncoming(base: text, incoming: '$text\nMore.\n', device: 'iPad');
    await tester.pump();
    expect(find.text('Updated from iPad'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Updated from iPad'), findsNothing);
    await closeApp(tester);
  });
}

extension on ConflictItem {
  ConflictItem copyWithPath(String notePath) =>
      ConflictItem(copyPath: copyPath, notePath: notePath, device: device, date: date);
}
