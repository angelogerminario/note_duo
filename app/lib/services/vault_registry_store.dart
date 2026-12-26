import 'dart:convert';
import 'dart:io';

import 'atomic_file.dart';
import 'vault_record.dart';

/// Where the vault list is kept between launches.
abstract interface class VaultRegistryStore {
  Future<VaultList> load();

  Future<void> save(VaultList list);
}

/// `vaults.json` in Application Support. Writes are atomic; an unreadable file is moved aside as
/// `vaults.json.unreadable` (nothing lost) and the list starts empty.
final class FileVaultRegistryStore implements VaultRegistryStore {
  FileVaultRegistryStore(this.path);

  final String path;

  @override
  Future<VaultList> load() async {
    final file = File(path);
    if (!await file.exists()) return VaultList.empty;
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is Map<String, Object?>) return VaultList.fromJson(json);
    } on FormatException {
      // Fall through: moved aside below.
    }
    await file.rename('$path.unreadable');
    return VaultList.empty;
  }

  @override
  Future<void> save(VaultList list) async {
    await writeFileAtomically(path, const JsonEncoder.withIndent('  ').convert(list.toJson()));
  }
}

/// In memory (widget tests).
final class MemoryVaultRegistryStore implements VaultRegistryStore {
  MemoryVaultRegistryStore([this.list = VaultList.empty]);

  VaultList list;
  int saves = 0;

  @override
  Future<VaultList> load() async => list;

  @override
  Future<void> save(VaultList list) async {
    this.list = list;
    saves++;
  }
}
