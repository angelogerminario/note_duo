import 'dart:io';

import 'package:vault/vault.dart' show OutsideFile;

/// More files than this in the folders of one drop aren't brought in: likely a slip (a whole home
/// folder), and nothing would stop it halfway.
const droppedFolderLimit = 2000;

/// A drop's folders hold more than [droppedFolderLimit] files.
final class TooManyFiles implements Exception {
  const TooManyFiles();
}

/// The files in the [folders] dropped, under their folder's name (`Trip/day/a.png`). Hidden ones are
/// left out, and so are links: they may lead anywhere, or round in a circle.
Future<List<OutsideFile>> filesInFolders(List<String> folders, {int limit = droppedFolderLimit}) async {
  final found = <OutsideFile>[];
  for (final top in folders) {
    final waiting = [(path: top, relative: _name(top))];
    while (waiting.isNotEmpty) {
      final folder = waiting.removeLast();
      await for (final entry in Directory(folder.path).list(followLinks: false)) {
        final name = _name(entry.path);
        if (name.startsWith('.')) continue;
        final relative = '${folder.relative}/$name';
        if (entry is Directory) {
          waiting.add((path: entry.path, relative: relative));
        } else if (entry is File) {
          if (found.length == limit) throw const TooManyFiles();
          found.add(OutsideFile.at(relative, entry.path));
        }
      }
    }
  }
  return found..sort((a, b) => a.relativePath.compareTo(b.relativePath));
}

String _name(String path) => path
    .split(Platform.isWindows ? RegExp(r'[/\\]') : '/')
    .lastWhere((part) => part.isNotEmpty, orElse: () => 'Folder');
