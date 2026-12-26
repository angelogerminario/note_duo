import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'file_dialogs.dart';

/// A theme file (FILE_FORMATS.md "Themes") opened from or saved to where the user picks: the Files app on iOS, an open or save
/// panel on the Mac (`file_picker`, as the key files: internal 144). Widget tests override it.
final themeFilesProvider = Provider<ThemeFiles>((ref) => const PickerThemeFiles());

abstract interface class ThemeFiles {
  /// The picked file's name and text; null when cancelled. [FormatException] when it isn't
  /// text.
  Future<({String name, String text})?> open();

  /// Saves [text] as [name] where the user picks; false when cancelled.
  Future<bool> save(String name, String text);
}

final class PickerThemeFiles implements ThemeFiles {
  const PickerThemeFiles();

  @override
  Future<({String name, String text})?> open() async {
    final files = await fileDialog(() => FilePicker.pickFiles(dialogTitle: 'Import a Theme'));
    if (files.isEmpty) return null;
    final file = files.first;
    return (name: file.name, text: utf8.decode(await file.readAsBytes()));
  }

  @override
  Future<bool> save(String name, String text) async =>
      await fileDialog(
        () => FilePicker.saveFile(fileName: name, bytes: utf8.encode(text), dialogTitle: 'Export the Theme'),
      ) !=
      null;
}
