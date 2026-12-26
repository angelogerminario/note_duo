import 'dart:io';
import 'dart:math';

import 'package:vault/vault.dart' show whileShared;

final _random = Random();

/// Writes [text] to [path] whole or not at all: into a temporary file beside it (its own
/// random name, so two saves at once don't share one), flushed, then renamed over [path].
/// Creates the missing folders.
Future<void> writeFileAtomically(String path, String text) async {
  await File(path).parent.create(recursive: true);
  final temp = File('$path.${_random.nextInt(1 << 32).toRadixString(36)}.tmp');
  try {
    await temp.writeAsString(text, flush: true);
    await whileShared(() => temp.rename(path));
  } on Object {
    if (await temp.exists()) await temp.delete();
    rethrow;
  }
}
