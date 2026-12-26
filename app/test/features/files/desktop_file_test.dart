// A file the app doesn't draw on a computer (internal 1334): its own app opens it, no Share on Linux,
// and no program ever started.
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/file_views.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../../shell/support.dart';

void main() {
  final opened = <String>[];
  var taken = true;

  setUp(() {
    opened.clear();
    taken = true;
  });

  Future<void> openFile(WidgetTester tester, String path, {Size size = const Size(590, 1200)}) async {
    final host = await hostWith({'Ideas.md': '# Ideas'});
    await host.files['a']!.write(path, Uint8List(4));
    await pumpNoteDuo(
      tester,
      host,
      alphaOpen(),
      size: size,
      overrides: [
        fileViewsProvider.overrideWithValue(
          const FileViews(canOpen: true, canShare: false),
        ),
        systemOpenProvider.overrideWithValue((path) async {
          opened.add(path);
          return taken;
        }),
        readableFilesProvider.overrideWithValue(
          ReadableFiles(
            root: '/vault',
            encrypted: () => false,
            read: (_) async => Uint8List(0),
            folder: '/nowhere',
            protection: FakeFileProtection(),
          ),
        ),
      ],
    );
    tabsOf(tester).open(FileDestination(VaultPath(path)));
    await tester.pumpAndSettle();
  }

  testWidgets('its page opens it in its own app; no Share', (tester) async {
    await openFile(tester, 'Data.zip', size: const Size(1100, 800));
    expect(find.byKey(const Key('file-other-share')), findsNothing);
    await tester.tap(find.byKey(const Key('file-other-open')));
    await tester.pumpAndSettle();
    expect(opened, ['/vault/Data.zip']);
    expect(find.byKey(const Key('file-share')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a phone-wide window’s ⋯ menu has no Share either', (tester) async {
    await openFile(tester, 'Data.zip');
    await tester.tap(find.byKey(const Key('phone-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('title-menu-share')), findsNothing);
    await closeApp(tester);
  });

  testWidgets('no app for it, or a program: said, not silent', (tester) async {
    await openFile(tester, 'Data.xyz');
    taken = false;
    await tester.tap(find.byKey(const Key('file-other-open')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('file-error')), findsOneWidget);
    await closeApp(tester);

    for (final program in ['Setup.exe', 'Setup.pkg', 'Run.terminal']) {
      opened.clear();
      await openFile(tester, program);
      await tester.tap(find.byKey(const Key('file-other-open')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('file-error')), findsOneWidget);
      expect(opened, isEmpty, reason: program);
      await closeApp(tester);
    }
  });
}
