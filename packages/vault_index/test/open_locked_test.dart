import 'dart:io';
import 'dart:isolate';

import 'package:test/test.dart';
import 'package:vault_index/vault_index.dart';

void main() {
  test('an index opened while others open and close it isn’t "locked"', () async {
    final folder = Directory.systemTemp.createTempSync('index-locked-');
    addTearDown(() => folder.deleteSync(recursive: true));
    for (var round = 0; round < 40; round++) {
      final path = '${folder.path}/$round.sqlite';
      await Future.wait([for (var i = 0; i < 4; i++) _openIn(path)]);
    }
  });
}

/// Opened and closed again in an isolate of its own, as the app's index worker does.
Future<void> _openIn(String path) => Isolate.run(() => NoteIndex.openOrReset(path).close());
