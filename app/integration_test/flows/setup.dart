// Simulator only (scripts/test-ui.sh) — never run against a real vault. The first setup by hand on a
// fresh device: the look, then the system's own answer to what was asked for so far. Its questions stay
// unasked (Not Now): a test can't tap them away.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/shell/workspace_screen.dart';

import '../support.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a vault, Customize, a theme, the details, Not Now, then the app', (tester) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs)],
        child: const NoteDuoApp(),
      ),
    );
    Future<void> tap(String key) async {
      await pumpUntil(tester, find.byKey(Key(key)));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tap('vault-kind-builtIn');
    await tap('vault-create');
    await pumpUntil(tester, find.byKey(const Key('setup-simple')));
    await shot(tester, 'setup-simple');
    await tap('setup-simple-other');
    await tester.tap(find.text('Greenhouse'));
    await tester.pumpAndSettle();
    await shot(tester, 'setup-theme');
    await tap('setup-theme-next');
    await shot(tester, 'setup-details');
    await tap('setup-details-next');

    // Those already answered on this device have no page.
    final app = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));
    for (SetupStep? step; (step = app.read(firstSetupProvider)) != null;) {
      await pumpUntil(tester, find.byKey(Key('setup-${step!.name}')));
      await tester.pumpAndSettle();
      await shot(tester, 'setup-${step.name}');
      await tap('setup-${step.name}-other');
    }
    await pumpUntil(tester, find.byType(WorkspaceScreen));
    final look = await File('${dirs.documents}/Vault/.noteduo/appearance.json').readAsString();
    expect(look, contains('greenhouse'));
    await tester.pumpAndSettle();
    await shot(tester, 'setup-app');
  });
}
