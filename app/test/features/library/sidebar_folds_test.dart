// The sidebar's Pinned, Files and Tags titles fold their sections and unfold them:
// the rows go as a closed folder's do, the badges fade away; folded stays folded
// on this device (`preferences.json`); a filter typed shows its matches all the same.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';

import '../../shell/support.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// The title of the section whose header is [header].
Finder _title(Finder header, String label) => find.descendant(of: header, matching: find.text(label));

Future<void> _fold(WidgetTester tester, Finder header, String label) async {
  await tester.tap(_title(header, label));
  await tester.pumpAndSettle();
}

SidebarHeader _header(WidgetTester tester, Finder header) => tester.widget<SidebarHeader>(
  find.descendant(of: header, matching: find.byType(SidebarHeader), matchRoot: true).first,
);

bool? _open(WidgetTester tester, Finder header) => _header(tester, header).open;

void main() {
  final notes = {'Ideas.md': '# Ideas\n\n#area', 'Projects/Plan.md': '# Plan\n\n#money'};
  final files = _key('files-header');
  final tags = _key('sidebar-tags');

  testWidgets('the Files title folds the tree and unfolds it; folded stays folded', (tester) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      preferences: preferences,
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_open(tester, files), isTrue);
    expect(_key('sidebar-file-Ideas.md'), findsOneWidget);

    await _fold(tester, files, 'Files');
    expect(_open(tester, files), isFalse);
    expect(_key('sidebar-file-Ideas.md'), findsNothing);
    expect(_key('sidebar-file-Projects'), findsNothing);
    expect(find.text('This vault is empty'), findsNothing);
    expect(_key('sidebar-tag-area'), findsOneWidget, reason: 'Tags stay open');
    expect(preferences.saved?['sidebar.folded'], ['files']);
    await closeApp(tester);

    // A new launch with the same preferences: still folded; a tap brings the rows back.
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      preferences: preferences,
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_key('sidebar-file-Ideas.md'), findsNothing);
    await _fold(tester, files, 'Files');
    expect(_key('sidebar-file-Ideas.md'), findsOneWidget);
    expect(_key('sidebar-file-Projects'), findsOneWidget);
    expect(preferences.saved?['sidebar.folded'], isNull, reason: 'none folded: the key goes');
    await closeApp(tester);
  });

  testWidgets('the Tags title folds the badges away and brings them back', (tester) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      preferences: preferences,
      sidebarFirst: true,
      size: treeWindow,
    );
    expect(_key('sidebar-tag-area'), findsOneWidget);

    await _fold(tester, tags, 'Tags');
    expect(_open(tester, tags), isFalse);
    expect(_key('sidebar-tag-area'), findsNothing);
    expect(_key('sidebar-tag-money'), findsNothing);
    expect(_key('sidebar-file-Ideas.md'), findsOneWidget, reason: 'Files stay open');
    expect(preferences.saved?['sidebar.folded'], ['tags']);

    await _fold(tester, tags, 'Tags');
    expect(_key('sidebar-tag-area'), findsOneWidget);
    expect(_key('sidebar-tag-money'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('many tags: the most used first, the pill shows the rest and hides them again', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({
        'Ideas.md': '# Ideas\n\n#zeta #area/sub ${[for (var i = 10; i < 30; i++) '#t$i'].join(' ')}',
        'Plan.md': '# Plan\n\n#zeta',
      }),
      alphaOpen(),
      size: treeWindow,
    );
    expect(_key('sidebar-tag-zeta'), findsOneWidget, reason: 'the most used');
    expect(_key('sidebar-tag-area/sub'), findsNothing, reason: 'its parent has its notes');
    expect(_key('sidebar-tag-t29'), findsNothing);
    final pill = _key('sidebar-tags-all');
    expect(find.descendant(of: pill, matching: find.text('Show All 23')), findsOneWidget);
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(_key('sidebar-tag-area/sub'), findsOneWidget);
    expect(_key('sidebar-tag-t29'), findsOneWidget);
    await tester.ensureVisible(pill);
    await tester.pumpAndSettle();
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(_key('sidebar-tag-t29'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the Pinned title folds the pins away and brings them back', (tester) async {
    final preferences = MemoryPreferencesStore();
    await pumpNoteDuo(
      tester,
      await hostWith(notes),
      alphaOpen(),
      preferences: preferences,
      sidebarFirst: true,
      size: treeWindow,
    );
    final pinned = _key('sidebar-pinned');
    expect(pinned, findsNothing, reason: 'nothing pinned yet');
    await tester.longPress(_key('sidebar-file-Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(_key('menu-pin'));
    await tester.pumpAndSettle();
    expect(_key('sidebar-pin-Ideas.md'), findsOneWidget);
    await _fold(tester, pinned, 'Pinned');
    expect(_open(tester, pinned), isFalse);
    expect(preferences.saved?['sidebar.folded'], ['pinned']);
    expect(_key('sidebar-pin-Ideas.md'), findsNothing);
    expect(_key('sidebar-file-Ideas.md'), findsOneWidget, reason: 'Files stay open');
    await _fold(tester, pinned, 'Pinned');
    expect(_key('sidebar-pin-Ideas.md'), findsOneWidget);
    expect(preferences.saved?['sidebar.folded'], isNull, reason: 'none folded: the key goes');
    await closeApp(tester);
  });

  test('the folded sections are kept sorted; other values read as none', () {
    final prefs = const DevicePreferences().withValue(foldedSectionsPreference, {'tags', 'files'});
    expect(prefs.json['sidebar.folded'], ['files', 'tags']);
    expect(prefs.get(foldedSectionsPreference), {'files', 'tags'});
    expect(const DevicePreferences({'sidebar.folded': 'files'}).get(foldedSectionsPreference), isEmpty);
    expect(
      const DevicePreferences({
        'sidebar.folded': ['files', 3],
      }).get(foldedSectionsPreference),
      {'files'},
    );
    expect(prefs.withValue(PageWidth.preference, PageWidth.large).get(foldedSectionsPreference), {
      'files',
      'tags',
    }, reason: 'kept by other changes');
  });
}
