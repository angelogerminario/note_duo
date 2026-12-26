// Text from elsewhere (internal EDITOR §7): it lands as edits, its block tinted a moment, the
// others untouched.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/editor/view/incoming_tint.dart';
import 'package:vault/vault.dart';

import 'support.dart';

void main() {
  editorTest('text from elsewhere tints its block, then fades', 'One\n\nTwo\n\nEnd\n', (t, h) async {
    final first = h.editor.doc.blocks.first.id;
    await h.fs.write(EditorHarness.path.toString(), utf8.encode('One\n\nTwo, edited\n\nEnd\n'));
    await h.vault.pollNow();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 10));
    }
    expect(h.editor.doc.text, 'One\n\nTwo, edited\n\nEnd\n');
    expect(h.editor.doc.blocks.first.id, first);
    double tint(String text) => t
        .widget<IncomingTint>(
          find.ancestor(of: find.text(text, findRichText: true), matching: find.byType(IncomingTint)),
        )
        .tint
        .value;
    expect(tint('Two, edited'), 1);
    expect(tint('One'), 0);
    await t.pump(const Duration(seconds: 3));
    expect(tint('Two, edited'), 0);
  });
}
