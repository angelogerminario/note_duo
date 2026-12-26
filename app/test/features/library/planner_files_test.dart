// The calendar's folder and the to-do lists' note are the Calendar and To-do screens': the Files
// list leaves `Events/` and `To-do.md` out unless Settings › Folders shows them (internal 1009).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/planner_data/planner_data.dart' show isPlannerPath, showPlannerFilesPreference;
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show VaultPath;

import '../../shell/support.dart';

Finder _row(String path) => find.byKey(ValueKey('sidebar-file-$path'), skipOffstage: false);

void main() {
  final notes = {
    'Ideas.md': '# Ideas',
    'To-do.md': '## Inbox\n\n- [ ] Milk\n',
    'Events/Work/Standup.md': '---\ntitle: Standup\ndate: 2026-11-30\nallDay: true\n---\n',
    'Projects/Events.md': '# Not the calendar',
  };

  testWidgets('hidden in the Files list by default, the rest there', (tester) async {
    await pumpNoteDuo(tester, await hostWith(notes), alphaOpen(), sidebarFirst: true, size: treeWindow);
    expect(_row('Ideas.md'), findsOneWidget);
    expect(_row('Projects'), findsOneWidget);
    expect(_row('To-do.md'), findsNothing);
    expect(_row('Events'), findsNothing);
  });

  testWidgets('shown again by the setting', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      preferences: MemoryPreferencesStore({'showPlannerFiles': true}),
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_row('To-do.md'), findsOneWidget);
    expect(_row('Events'), findsOneWidget);
  });

  test("which paths are the planner's; the setting off unless set", () {
    for (final (path, planner) in [
      ('Events', true),
      ('Events/Work/Standup.md', true),
      ('To-do.md', true),
      ('Eventsful.md', false),
      ('Projects/Events', false),
      ('Projects/To-do.md', false),
    ]) {
      expect(isPlannerPath(VaultPath(path)), planner, reason: path);
    }
    expect(const DevicePreferences().get(showPlannerFilesPreference), isFalse);
    expect(
      const DevicePreferences().withValue(showPlannerFilesPreference, true).get(showPlannerFilesPreference),
      isTrue,
    );
  });
}
