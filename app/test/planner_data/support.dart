import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/services.dart';
import 'package:note_duo/workspace/workspace.dart';
import 'package:vault/vault.dart';

import '../bootstrap/support.dart';

/// The app's providers on vault "Alpha" (id `a`, in memory, an inline index) holding [files]
/// (path → text), open. Mock files only.
Future<(ProviderContainer, VaultSession)> plannerVault(
  Map<String, String> files, {
  MemoryPreferencesStore? preferences,
  List<Override> overrides = const [],
}) async {
  final host = FakeVaultHost();
  final fs = host.files['a'] = MemoryFileSystem();
  for (final MapEntry(key: path, value: text) in files.entries) {
    final slash = path.lastIndexOf('/');
    if (slash > 0) await fs.createFolder(path.substring(0, slash));
    await fs.write(path, utf8.encode(text));
  }
  final container = ProviderContainer(
    overrides: [
      vaultRegistryStoreProvider.overrideWith(
        (ref) async => MemoryVaultRegistryStore(const VaultList([vaultA], 'a')),
      ),
      vaultHostProvider.overrideWith((ref) async => host),
      workspaceStoreProvider.overrideWith((ref) async => MemoryWorkspaceStore()),
      preferencesStoreProvider.overrideWith((ref) async => preferences ?? MemoryPreferencesStore()),
      ...overrides,
    ],
  );
  addTearDown(container.dispose);
  final session = (await container.read(openVaultProvider.future))!;
  await session.indexer.settled();
  return (container, session);
}

/// [provider] kept alive (an auto-dispose one too) and read when [ok] (within 3 s).
Future<T> until<T>(
  ProviderContainer container,
  ProviderListenable<T> provider,
  bool Function(T value) ok,
) async {
  final sub = container.listen(provider, (_, _) {}, fireImmediately: true);
  addTearDown(sub.close);
  for (var i = 0; i < 300; i++) {
    final value = sub.read();
    if (ok(value)) return value;
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  fail('$provider never got there: ${sub.read()}');
}
