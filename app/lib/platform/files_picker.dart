import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_dialogs.dart';
import 'pasteboard.dart';

/// Files picked to be copied into a vault, several at once: the Files app on iOS, the system's on
/// Android, an open panel on a computer (`file_picker`). Widget tests override it.
final filesPickerProvider = Provider<FilesPicker>((ref) => const PackageFilesPicker());

abstract interface class FilesPicker {
  /// The picked files, each with its own name; empty when cancelled.
  Future<List<PastedFile>> pick();
}

final class PackageFilesPicker implements FilesPicker {
  const PackageFilesPicker();

  @override
  Future<List<PastedFile>> pick() async => [
    for (final f in await fileDialog(() => FilePicker.pickFiles(dialogTitle: 'Add Files')))
      PastedFile(bytes: await f.readAsBytes(), name: f.name, extension: (f.extension ?? 'bin').toLowerCase()),
  ];
}
