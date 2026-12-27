/// Vault file system: FileSystem interface, VaultPath (NFC), .noteduo config, trash, migrator,
/// change stream.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/config.dart';
export 'src/file_names.dart';
export 'src/file_system.dart';
export 'src/folder_look.dart';
export 'src/io_errors.dart' show isSharedError, whileShared, whileSharedSync;
export 'src/io_file_system.dart' show IoFileSystem;
export 'src/memory_file_system.dart';
export 'src/read_only_file_system.dart';
export 'src/snapshot.dart' show FileStamp, Snapshot, diffSnapshots;
export 'src/text_decoding.dart';
export 'src/vault.dart';
export 'src/vault_encryption.dart';
export 'src/vault_import.dart';
export 'src/vault_path.dart';
export 'src/vault_types.dart';
export 'src/windows_names.dart';
export 'src/writing_guide.dart';
