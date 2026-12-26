// Which picked folders may be edited: every one that can be written to. Real temporary folders.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/services/folder_guard.dart';

import 'support.dart';

void main() {
  test('a plain folder, one with a git repository: edited, and the look leaves nothing behind', () async {
    final root = await tempFolder('Plain', {'A.md': 'a', 'Sub/B.md': 'b', '.git/HEAD': 'ref'});
    final before = await filesUnder(root);
    expect(await folderCanBeEdited(root), isTrue);
    expect(await folderCanBeEdited('$root/Sub'), isTrue);
    expect(await filesUnder(root), before);
  });

  test('a folder that can’t be written to, or is gone, isn’t edited', testOn: '!windows', () async {
    final root = await tempFolder('Locked', {'A.md': 'a'});
    await Process.run('chmod', ['555', root]);
    addTearDown(() => Process.run('chmod', ['755', root]));
    expect(await folderCanBeEdited(root), isFalse);
    expect(await folderCanBeEdited('$root/missing'), isFalse);
  });
}
