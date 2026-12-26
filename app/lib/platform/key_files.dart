import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_dialogs.dart';

/// A vault key file (git-crypt's format) opened from or saved to where the user picks: the
/// Files app on iOS, an open or save panel on the Mac (`file_picker`, internal 144). Widget
/// tests override it.
final keyFilesProvider = Provider<KeyFiles>((ref) => const PickerKeyFiles());

abstract interface class KeyFiles {
  /// The picked file's bytes; null when cancelled.
  Future<Uint8List?> open();

  /// Saves [bytes] as [name] where the user picks; false when cancelled.
  Future<bool> save(String name, Uint8List bytes);
}

final class PickerKeyFiles implements KeyFiles {
  const PickerKeyFiles();

  @override
  Future<Uint8List?> open() async {
    final files = await fileDialog(() => FilePicker.pickFiles(dialogTitle: 'Import a Key File'));
    return files.isEmpty ? null : files.first.readAsBytes();
  }

  @override
  Future<bool> save(String name, Uint8List bytes) async =>
      await fileDialog(
        () => FilePicker.saveFile(fileName: name, bytes: bytes, dialogTitle: 'Export the Key File'),
      ) !=
      null;
}
