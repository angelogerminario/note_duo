import 'dart:io';
import 'dart:isolate';

/// Top-level items a vault copy leaves out: the trash, Finder's litter, and a git folder of
/// its own (the copy gets a new repository).
const _skipped = {'.trash', '.DS_Store', '.git'};

/// Copies every file of the folder [from] into [to] (made if missing), keeping the layout, in a
/// worker isolate. The number of files copied.
Future<int> copyVaultContents(String from, String to) => Isolate.run(() => _copy(from, to));

Future<int> _copy(String from, String to) async {
  await Directory(to).create(recursive: true);
  var copied = 0;
  await for (final top in Directory(from).list(followLinks: false)) {
    final name = top.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
    if (_skipped.contains(name)) continue;
    final entries = top is Directory ? top.list(recursive: true, followLinks: false) : Stream.value(top);
    await for (final entry in entries) {
      if (entry is! File) continue;
      final target = File('$to${entry.path.substring(from.length)}');
      await target.parent.create(recursive: true);
      await entry.copy(target.path);
      copied++;
    }
  }
  return copied;
}
