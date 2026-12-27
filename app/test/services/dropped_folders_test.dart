// The files of a folder dropped from the computer.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/dropped_folders.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('dropped_folders');
    for (final path in ['Trip/a.png', 'Trip/day/b.md', 'Trip/.git/config', 'Trip/.hidden', 'secret.txt']) {
      File('${root.path}/$path').createSync(recursive: true);
    }
  });
  tearDown(() => root.deleteSync(recursive: true));

  test('come under the folder’s name; hidden ones and links are left out', () async {
    if (!Platform.isWindows) {
      Link('${root.path}/Trip/out.txt').createSync('${root.path}/secret.txt');
      Link('${root.path}/Trip/round').createSync('${root.path}/Trip');
    }
    final files = await filesInFolders(['${root.path}/Trip']);
    expect(files.map((f) => f.relativePath), ['Trip/a.png', 'Trip/day/b.md']);
  });

  test('too many are refused', () {
    expect(filesInFolders(['${root.path}/Trip'], limit: 1), throwsA(isA<TooManyFiles>()));
  });
}
