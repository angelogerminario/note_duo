import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart' show GitRemoteAddress, GitVaultSettings;

import '../app_directories.dart';
import '../vault_record.dart';
import '../vault_registry.dart' show noRetry;

/// The repository a listed git vault syncs with ("octo/notes"), read from its settings whether it is
/// open or not; null for another vault, and where they can't be read.
final vaultRepositoryProvider = FutureProvider.autoDispose.family<String?, VaultRecord>((ref, record) async {
  if (record.kind != VaultKind.git) return null;
  final dirs = await ref.watch(appDirectoriesProvider.future);
  final url = (await GitVaultSettings.load('${dirs.documents}/${record.folderName}'))?.remoteUrl;
  return url == null ? null : GitRemoteAddress.tryParse(url)?.repositoryPath ?? url;
}, retry: noRetry);
