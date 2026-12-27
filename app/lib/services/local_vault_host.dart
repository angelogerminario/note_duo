import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart' show MemoryVaultKeyStore, VaultKeyStore;
import 'package:sync/sync.dart';
import 'package:vault/vault.dart';
import 'package:vault_index/vault_index.dart';

import '../platform/folder_access.dart';
import '../platform/system_words.dart';
import 'app_directories.dart';
import 'folder_guard.dart';
import 'known_encryption.dart';
import 'local_encryption.dart';
import 'open_documents.dart';
import 'test_vault.dart';
import 'vault_appearance.dart';
import 'vault_copy.dart';
import 'vault_record.dart';
import 'vault_session.dart';

/// Opens an index at a database path (the app: a worker isolate; tests may run it inline).
typedef IndexRunnerFactory = Future<IndexRunner> Function(String databasePath);

/// Vaults in this device's folders ([AppDirectories]) and in folders picked in Files.
final class LocalVaultHost implements VaultHost {
  LocalVaultHost({
    required this.dirs,
    required this.folders,
    IndexRunnerFactory? openIndex,
    this.testFiles = loadTestVault,
    this.git = const IsolateGitEngine(),
    this.accounts = const NoAccounts(),
    VaultKeyStore? keys,
    this.onTrouble,
  }) : _openIndex = openIndex ?? ((path) => IsolateIndexRunner.spawn(databasePath: path)),
       keys = keys ?? MemoryVaultKeyStore();

  final AppDirectories dirs;
  final FolderAccess folders;

  /// The hand-written test notes the developer option adds to the generated ones.
  final Future<Map<String, Uint8List>> Function() testFiles;
  final IndexRunnerFactory _openIndex;

  /// Git vaults: the engine, the accounts' tokens and the vault keys.
  final GitEngine git;
  final SyncAccounts accounts;

  /// Hears what goes wrong while a vault syncs (the app's error log).
  final void Function(Object error, StackTrace stack, String during)? onTrouble;
  final VaultKeyStore keys;

  /// Which local vaults this device has seen encrypted.
  late final KnownEncryption known = FileKnownEncryption('${dirs.support}/encrypted_vaults.json');

  @override
  Future<VaultSession> open(VaultRecord record) async {
    FolderGrant? grant;
    Vault? vault;
    IndexRunner? index;
    GitBackend? repository;
    try {
      final (root, resolved, access) = await _resolve(record);
      grant = access;
      final io = IoFileSystem(root);
      vault = Vault(resolved.isReadOnly ? ReadOnlyFileSystem(io) : io);
      // Git vaults are plain here (encrypted in the repository); a local one may be encrypted.
      final encryption = resolved.kind == VaultKind.git
          ? null
          : await openLocalEncryption(
              vault,
              io,
              keys,
              known: known,
              id: resolved.id,
              fixed: resolved.kind == VaultKind.folder,
              readOnly: resolved.isReadOnly,
            );
      final config = resolved.isReadOnly ? await _readConfig(vault) : await vault.bootstrap();
      // A device short of space empties the caches while the app runs (internal 1946).
      await File(dirs.indexPath(resolved.id)).parent.create(recursive: true);
      index = await _openIndex(dirs.indexPath(resolved.id));
      final indexer = VaultIndexer(vault, index);
      final settings = resolved.kind == VaultKind.git ? await GitVaultSettings.load(root) : null;
      if (settings != null) repository = await git.open(root);
      if (!resolved.isReadOnly) {
        // Before the first sync looks at the files.
        try {
          await vault.settleWritingGuide(on: config.writingGuide);
        } on Object catch (e, stack) {
          onTrouble?.call(e, stack, 'writing the guide'); // the vault opens all the same
        }
      }
      final documents = OpenDocuments();
      final sync = repository == null
          ? null
          : SyncController(
              repository: repository,
              settings: settings!,
              vault: vault,
              keys: keys,
              accounts: accounts,
              workspace: documents,
              onTrouble: onTrouble,
            );
      final session = VaultSession(
        record: resolved,
        root: root,
        vault: vault,
        config: config,
        index: index,
        indexer: indexer,
        documents: documents,
        sync: sync,
        encryption: encryption,
        indexPath: dirs.indexPath(resolved.id),
        onClose: grant?.release,
      );
      // The first scan runs in the background (progress: `indexer.progress`). It fails only
      // when the session closes under it.
      unawaited(indexer.start().catchError((Object _) {}));
      unawaited(sync?.start().catchError((Object _) {}));
      unawaited(encryption?.resume());
      return session;
    } catch (_) {
      await repository?.close();
      await vault?.close();
      await index?.close();
      await grant?.release();
      rethrow;
    }
  }

  @override
  Future<void> settleEncryption(VaultRecord record, {required bool keep}) async {
    final (root, resolved, grant) = await _resolve(record);
    try {
      await answerEncryption(
        IoFileSystem(root),
        keys,
        known,
        resolved.id,
        keep: keep && !resolved.isReadOnly,
      );
    } finally {
      await grant?.release();
    }
  }

  /// The folder, the record (with a refreshed bookmark) and the access to release.
  Future<(String, VaultRecord, FolderGrant?)> _resolve(VaultRecord record) async {
    switch (record.kind) {
      case VaultKind.builtIn || VaultKind.git:
        final root = '${dirs.documents}/${record.folderName}';
        if (!await Directory(root).exists()) {
          throw VaultUnavailable(
            'Couldn’t find “${record.folderName}” in Note Duo’s folder. Was it deleted or renamed in '
            '${SystemWords.here.fileManager}?',
          );
        }
        return (root, record, null);
      case VaultKind.folder:
        final grant = await folders.open(record.bookmark!);
        if (!await Directory(grant.path).exists()) {
          await grant.release();
          throw VaultUnavailable(
            'The folder “${record.name}” can’t be reached any more. If it’s still there, open it again with '
            'Add Vault.',
          );
        }
        final updated = record.copyWith(
          bookmark: grant.freshBookmark,
          path: grant.path,
          editable: await folderCanBeEdited(grant.path),
        );
        return (grant.path, updated, grant);
    }
  }

  /// `.noteduo/vault.json` as it is, without writing anything (a read-only folder).
  static Future<VaultConfig> _readConfig(Vault vault) async {
    final json = await vault.readMetadata(VaultConfig.fileName);
    return json == null ? const VaultConfig() : migrateConfig(jsonEncode(json)).config;
  }

  @override
  Future<VaultRecord> createBuiltIn(String name, {bool mockNotes = false, Map<String, Object?>? look}) async {
    final base = name.trim();
    if (fileNameProblem(base) != null) throw VaultInvalidName(base);
    final folder = await _freeFolder(base);
    final root = '${dirs.documents}/$folder';
    await Directory(root).create();
    if (mockNotes) await _fillWithTestVault(root, await testFiles());
    if (look != null) {
      final file = File('$root/${VaultAppearance.path.value}');
      await file.parent.create(recursive: true);
      await file.writeAsString(prettyJson(look));
    }
    return VaultRecord(id: VaultRecord.newId(), kind: VaultKind.builtIn, name: folder, folderName: folder);
  }

  @override
  Future<RemoteRefs> gitBranches(GitVaultRequest request) => GitVaultSetup.branches(git, request);

  @override
  Future<VaultRecord> cloneGit(GitVaultRequest request, {GitProgressCallback? progress}) async {
    final last = Uri.tryParse(request.url)?.pathSegments.lastWhere((s) => s.isNotEmpty, orElse: () => '');
    final base = (last ?? '').endsWith('.git') ? last!.substring(0, last.length - 4) : last ?? '';
    final folder = await _freeFolder(base.isEmpty || fileNameProblem(base) != null ? 'Vault' : base);
    await GitVaultSetup.clone(git, '${dirs.documents}/$folder', request, keys: keys, progress: progress);
    return VaultRecord(id: VaultRecord.newId(), kind: VaultKind.git, name: folder, folderName: folder);
  }

  @override
  Future<VaultRecord> connectGit(
    VaultRecord record,
    GitVaultRequest request, {
    Vault? vault,
    GitProgressCallback? progress,
  }) async {
    switch (record.kind) {
      case VaultKind.git:
        throw StateError('${record.name} is already a git vault');
      case VaultKind.builtIn:
        await GitVaultSetup.connect(
          git,
          '${dirs.documents}/${record.folderName}',
          request,
          keys: keys,
          vault: vault,
          progress: progress,
        );
        // Plain on the device from here on: its sync keeps its own.
        await known.set(record.id, null);
        return record.copyWith(kind: VaultKind.git);
      case VaultKind.folder:
        final folder = await _freeFolder(record.name);
        final root = '${dirs.documents}/$folder';
        try {
          final grant = await folders.open(record.bookmark!);
          try {
            await copyVaultContents(grant.path, root);
          } finally {
            await grant.release();
          }
          await GitVaultSetup.connect(git, root, request, keys: keys, progress: progress);
        } catch (_) {
          if (await Directory(root).exists()) await Directory(root).delete(recursive: true);
          rethrow;
        }
        return VaultRecord(id: VaultRecord.newId(), kind: VaultKind.git, name: folder, folderName: folder);
    }
  }

  @override
  Future<VaultRecord> disconnectGit(VaultRecord record) async {
    if (record.kind != VaultKind.git) return record;
    final dotGit = Directory('${dirs.documents}/${record.folderName}/.git');
    if (await dotGit.exists()) await whileShared(() => dotGit.delete(recursive: true));
    return record.copyWith(kind: VaultKind.builtIn);
  }

  /// [base], or "[base] 2", "[base] 3"… : the first name not taken in Documents.
  Future<String> _freeFolder(String base) async {
    await Directory(dirs.documents).create(recursive: true);
    var folder = base;
    for (
      var n = 2;
      await FileSystemEntity.type('${dirs.documents}/$folder') != FileSystemEntityType.notFound;
      n++
    ) {
      folder = '$base $n';
    }
    return folder;
  }

  @override
  bool get canPickFolder => folders.canPick;

  @override
  Future<VaultRecord?> pickFolder() async {
    final picked = await folders.pick();
    if (picked == null) return null;
    return VaultRecord(
      id: VaultRecord.newId(),
      kind: VaultKind.folder,
      name: picked.name,
      bookmark: picked.bookmark,
      path: picked.path,
    );
  }

  @override
  Future<VaultRecord?> pickedAgain(VaultRecord picked, Iterable<VaultRecord> vaults) async {
    final path = picked.path!;
    for (final v in vaults) {
      if (v.kind != VaultKind.folder || v.path == null || !await sameFolder(v.path!, path)) continue;
      // Its folder was moved, and another one is in its old place.
      final now = await _whereNow(v);
      if (now != null && !await sameFolder(now, path)) continue;
      return v.copyWith(bookmark: picked.bookmark, path: path);
    }
    return null;
  }

  /// Where [record]'s bookmark leads; null when it doesn't open any more.
  Future<String?> _whereNow(VaultRecord record) async {
    try {
      final grant = await folders.open(record.bookmark!);
      await grant.release();
      return grant.path;
    } on FolderUnavailable {
      return null;
    }
  }

  @override
  Future<void> forget(VaultRecord record) async {
    await _deleteIndex(record.id);
    await known.set(record.id, null);
  }

  @override
  Future<void> deleteFiles(VaultRecord record, {required List<VaultRecord> others}) async {
    if (record.kind != VaultKind.folder) {
      final name = record.folderName!;
      if (fileNameProblem(name) != null) throw VaultInvalidName(name);
      return _deleteFolder('${dirs.documents}/$name', others);
    }
    final grant = await folders.open(record.bookmark!);
    try {
      if (!await folderCanBeEdited(grant.path)) {
        throw VaultUnavailable('“${record.name}” is read-only.');
      }
      await _deleteFolder(grant.path, others);
    } finally {
      await grant.release();
    }
  }

  Future<void> _deleteFolder(String root, List<VaultRecord> others) async {
    final folder = Directory(root);
    if (!await folder.exists()) return;
    final real = await folder.resolveSymbolicLinks();
    Future<String> resolved(String path) async =>
        await Directory(path).exists() ? Directory(path).resolveSymbolicLinks() : path;
    final kept = [
      dirs.documents,
      dirs.support,
      ?Platform.environment['HOME'],
      ?Platform.environment['USERPROFILE'],
      for (final v in others) ?(v.kind == VaultKind.folder ? v.path : '${dirs.documents}/${v.folderName}'),
    ];
    for (final path in kept) {
      if (holdsFolder(real, await resolved(path))) {
        throw const VaultUnavailable('This folder holds more than this vault, so its files stay.');
      }
    }
    await whileShared(() => folder.delete(recursive: true));
  }

  @override
  Future<void> removeStaleCaches(Iterable<String> keep) async {
    final kept = keep.toSet();
    final folder = Directory('${dirs.caches}/indexes');
    if (!await folder.exists()) return;
    await for (final entry in folder.list()) {
      final name = listedName(entry.path, windows: Platform.isWindows);
      final id = name.split('.').first;
      if (name.contains('.sqlite') && !kept.contains(id)) await _deleteFile(entry.path);
    }
  }

  Future<void> _deleteIndex(String id) async {
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      await _deleteFile('${dirs.indexPath(id)}$suffix');
    }
  }

  /// No exists() first: a closing index removes its -wal and -shm between the two (the last
  /// session's, closing in its isolate), and the delete then threw.
  Future<void> _deleteFile(String path) async {
    try {
      await whileShared(() => File(path).delete());
    } on PathNotFoundException {
      // Already gone.
    } on FileSystemException catch (e) {
      // Windows: still open in the isolate that closes it; the next launch removes it.
      if (!isSharedError(e)) rethrow;
    }
  }
}

/// [writeTestVault] in a worker isolate. Only ever into a new built-in vault: the developer option.
Future<void> _fillWithTestVault(String root, Map<String, Uint8List> bundled) {
  final now = DateTime.now();
  return Isolate.run(() => writeTestVault(root, now, bundled));
}
