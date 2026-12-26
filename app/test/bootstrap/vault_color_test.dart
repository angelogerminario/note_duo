// A vault's own colour: always picked for a new one; for one opened from a folder or a repository only
// when it has neither a look nor themes.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/services/services.dart';
import 'package:vault/vault.dart' show MemoryFileSystem;

import '../layout_rules.dart';
import 'support.dart';

const _folder = VaultRecord(id: 'f', kind: VaultKind.folder, name: 'Uni', bookmark: '', editable: true);

Finder _key(String key) => find.byKey(Key(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _color(AccentColor color) => find.descendant(
  of: _key('vault-color'),
  matching: find.byWidgetPredicate((w) => w is FTappable && w.semanticsLabel == 'Color, ${color.label}'),
);

Future<Map<String, Object?>> _look(FakeVaultHost host, String id) async {
  final bytes = await host.files[id]!.read('.noteduo/appearance.json');
  return jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
}

void main() {
  for (final size in const [Size(375, 667), Size(740, 820), Size(1100, 760)]) {
    testWidgets('a new vault keeps the colour picked for it, at $size', (tester) async {
      final host = FakeVaultHost();
      await pumpNoteDuo(tester, host, MemoryVaultRegistryStore(), size: size);
      for (final way in ['vault-kind-builtIn', 'vault-kind-folder', 'vault-kind-git']) {
        await tester.ensureVisible(_key(way));
        expectOnScreen(tester, _key(way));
      }
      await _tap(tester, _key('vault-kind-builtIn'));
      await _tap(tester, _color(AccentColor.green));
      final button = tester.element(_key('vault-create'));
      expect(
        button.theme.colors.primary,
        AccentColor.green.primary(button.theme.colors.brightness),
        reason: 'the page is in it at once',
      );
      await _tap(tester, _key('vault-create'));
      expect(_key('vault-color-page'), findsNothing, reason: 'asked once');
      expect((await _look(host, 'new1'))['accent'], 'green');
      final app = tester.element(_key('vault-status'));
      expect(app.theme.colors.primary, AccentColor.green.primary(app.theme.colors.brightness));
      await closeApp(tester);
    });
  }

  testWidgets('leaving the new vault\'s page takes its colour back', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore());
    final before = tester.element(_key('vault-kinds')).theme.colors.primary;
    await _tap(tester, _key('vault-kind-builtIn'));
    await _tap(tester, _color(AccentColor.red));
    await _tap(tester, _key('panel-back'));
    expect(tester.element(_key('vault-kinds')).theme.colors.primary, before);
    await closeApp(tester);
  });

  testWidgets('a folder without a look is given a colour before its notes show', (tester) async {
    final host = FakeVaultHost()..nextPick = _folder;
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore());
    await _tap(tester, _key('vault-kind-folder'));
    expect(_key('vault-color-page'), findsOneWidget);
    expect(_key('vault-status'), findsNothing);
    await _tap(tester, _color(AccentColor.violet));
    await _tap(tester, _key('vault-color-done'));
    expect(_key('vault-color-page'), findsNothing);
    expect(_key('vault-status'), findsOneWidget);
    expect((await _look(host, 'f'))['accent'], 'violet');
    await closeApp(tester);
  });

  for (final (what, file, text) in [
    ('a look', 'appearance', '{"accent":"red","version":2}'),
    ('themes', 'themes', '{"version":1,"themes":{"mine":{"name":"Mine","light":{"primary":"#336699"}}}}'),
  ]) {
    testWidgets('a folder with $what of its own opens as it is', (tester) async {
      final files = MemoryFileSystem();
      await files.createFolder('.noteduo');
      await files.write('.noteduo/$file.json', utf8.encode(text));
      final host = FakeVaultHost()
        ..nextPick = _folder
        ..files['f'] = files;
      await pumpNoteDuo(tester, host, MemoryVaultRegistryStore());
      await _tap(tester, _key('vault-kind-folder'));
      expect(_key('vault-color-page'), findsNothing);
      expect(_key('vault-status'), findsOneWidget);
      expect(utf8.decode(await files.read('.noteduo/$file.json')), text, reason: 'untouched');
      await closeApp(tester);
    });
  }

  testWidgets('a folder that is only read, and a vault known already, are not asked about', (tester) async {
    final host = FakeVaultHost()..nextPick = _folder.copyWith(editable: false);
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore());
    await _tap(tester, _key('vault-kind-folder'));
    expect(_key('vault-color-page'), findsNothing);
    await closeApp(tester);

    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(const VaultList([vaultA], 'a')));
    expect(_key('vault-color-page'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the next vault starts with a colour no other has', (tester) async {
    final host = FakeVaultHost();
    await pumpNoteDuo(tester, host, MemoryVaultRegistryStore());
    await _tap(tester, _key('vault-kind-builtIn'));
    await _tap(tester, _key('vault-create'));
    expect((await _look(host, 'new1'))['accent'], 'blue');
    await _tap(tester, _key('open-vaults'));
    await _tap(tester, _key('vault-add'));
    await _tap(tester, _key('vault-kind-builtIn'));
    await _tap(tester, _key('vault-create'));
    expect((await _look(host, 'new2'))['accent'], isNot('blue'));
    await closeApp(tester);
  });

  testWidgets('the name can be typed with the keyboard up on a small phone', (tester) async {
    await pumpNoteDuo(tester, FakeVaultHost(), MemoryVaultRegistryStore(), size: const Size(375, 667));
    await _tap(tester, _key('vault-kind-builtIn'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 2);
    await tester.showKeyboard(_key('vault-name'));
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('vault-name')).bottom, lessThan(667 - 300), reason: 'over the keyboard');
    await tester.ensureVisible(_key('vault-create'));
    await tester.pumpAndSettle();
    expect(tester.getRect(_key('vault-create')).bottom, lessThanOrEqualTo(667 - 300));
    await closeApp(tester);
  });
}
