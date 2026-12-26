// Devices for the sync policy's end-to-end tests: each one a clone of the sandbox's remote
// (real git over smart HTTP), a Vault on the folder, open documents in a fake workspace, and
// a SyncController with auto sync off (the tests press "Sync").
import 'dart:io';

import 'package:git_crypt/git_crypt.dart';
import 'package:path/path.dart' as p;
import 'package:sync/sync.dart';
import 'package:vault/vault.dart';

import '../../git/support/sandbox.dart';

/// Open documents: text in memory, saved when asked (as the app's documents are).
final class FakeWorkspace implements SyncWorkspace {
  FakeWorkspace(this.vault);
  final Vault vault;
  final docs = <VaultPath, String>{};
  final updatedBy = <VaultPath, String>{};
  final deletedBy = <VaultPath, String>{};

  /// Being typed in right now: [saveAll] leaves them unsaved.
  final held = <VaultPath>{};
  bool protected = false;

  /// The index's rename plan, when a test needs one.
  Future<List<LinkFix>> Function(VaultPath from, VaultPath to)? planner;

  Future<void> open(String path) async {
    final p = VaultPath(path);
    docs[p] = await vault.readText(p);
  }

  /// Typing (unsaved).
  void type(String path, String text) => docs[VaultPath(path)] = text;

  String? text(String path) => docs[VaultPath(path)];

  @override
  Future<void> saveAll() async {
    for (final MapEntry(key: path, value: text) in docs.entries) {
      if (held.contains(path)) continue;
      if (!await vault.exists(path) || await vault.readText(path) != text) await vault.writeText(path, text);
    }
  }

  @override
  List<VaultPath> openPaths() => [...docs.keys];

  @override
  Future<IncomingResult> applyIncoming(VaultPath path,
      {required String? base, required String incoming, required String device}) async {
    final ours = docs[path];
    if (ours == null) return IncomingResult.notOpen;
    final merged = VaultContentMerger.mergeText(path.value, base, ours, incoming);
    if (merged == null) return IncomingResult.notOpen;
    docs[path] = merged.text;
    updatedBy[path] = device;
    await vault.writeText(path, merged.text);
    return merged.isClean ? IncomingResult.merged : IncomingResult.conflicted;
  }

  @override
  void markDeletedRemotely(VaultPath path, String device) => deletedBy[path] = device;

  @override
  String? openText(VaultPath path) => docs[path];

  @override
  Future<bool> replaceOpenText(VaultPath path, String text) async {
    if (!docs.containsKey(path)) return false;
    docs[path] = text;
    await vault.writeText(path, text);
    return true;
  }

  @override
  Future<List<LinkFix>> planLinkFixes(VaultPath from, VaultPath to) async => await planner?.call(from, to) ?? const [];

  @override
  Future<void> protectFiles(bool on) async => protected = on;
}

final class Device {
  Device(this.name, this.folder, this.vault, this.docs, this.sync);
  final String name, folder;
  final Vault vault;
  final FakeWorkspace docs;
  final SyncController sync;

  SyncProblem? get problem => sync.state.problem;
  String? read(String path) => readFile(folder, path);
  void write(String path, String text) => writeFile(folder, path, text);
  void delete(String path) => File(p.join(folder, path)).deleteSync();

  Future<void> dispose() async {
    await sync.stop();
    await vault.close();
  }
}

String? readFile(String folder, String path) => read(folder, path);
void writeFile(String folder, String path, String text) => write(folder, path, text);

/// Clones the remote as [name] (a locked encrypted clone stays without files).
Future<Device> device(GitSandbox box, String name, {VaultKeyStore? keys, GitFilter? filter}) async {
  final folder = box.folder(name);
  GitBackend repo;
  try {
    repo = await engine.clone(folder, url: box.url, filter: filter);
  } on GitFilterUnavailable {
    repo = await engine.open(folder);
  }
  final settings = GitVaultSettings(
      remoteUrl: box.url,
      branch: 'main',
      authorName: name,
      authorEmail: '$name@example.com',
      deviceName: name,
      autoSync: false);
  await settings.save(folder);
  final vault = Vault(IoFileSystem(folder));
  final docs = FakeWorkspace(vault);
  final sync = SyncController(repository: repo, settings: settings, vault: vault, keys: keys, workspace: docs);
  await sync.start();
  return Device(name, folder, vault, docs, sync);
}
