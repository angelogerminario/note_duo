import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:vault/vault.dart' show listedName, withSlashes;

import 'file_dialogs.dart';
import 'folder_access.dart';

/// Picked folders on Windows and Linux: the system's own dialog (file_picker), and no bookmark to
/// keep, since a program there reads any of the user's folders. Its path is the bookmark.
final class PathFolderAccess implements FolderAccess {
  const PathFolderAccess({this.pickPath = _dialog, this.windows});

  /// The dialog's folder; null when cancelled.
  final Future<String?> Function() pickPath;
  final bool? windows;

  static Future<String?> _dialog() async {
    final folder = await fileDialog(
      () => FilePicker.pickDirectory(
        dialogTitle: 'Open a Folder',
        windowsOptions: const WindowsOptions(lockParentWindow: true),
      ),
    );
    return folder?.toFilePath(windows: Platform.isWindows);
  }

  @override
  bool get canPick => true;

  @override
  Future<PickedFolder?> pick() async {
    final picked = await pickPath();
    if (picked == null || picked.isEmpty) return null;
    final windows = this.windows ?? Platform.isWindows;
    var path = withSlashes(picked, windows: windows);
    while (path.length > 1 && path.endsWith('/') && !path.endsWith(':/')) {
      path = path.substring(0, path.length - 1);
    }
    final name = listedName(path, windows: windows);
    // A whole drive (`D:/`) has no name of its own.
    return PickedFolder(path: path, name: name.isEmpty ? path.split('/').first : name, bookmark: path);
  }

  @override
  Future<FolderGrant> open(String bookmark) async {
    if (!await Directory(bookmark).exists()) {
      throw FolderUnavailable('There is no folder at $bookmark');
    }
    return FolderGrant(path: bookmark, release: () async {});
  }
}
