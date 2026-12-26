// The Terminal tab's real shell (internal 1222): the user's login shell on a terminal of its
// own, in the folder asked, with a terminal's names. In a temporary folder.
@TestOn('mac-os || linux')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/terminal.dart';

void main() {
  test("the login shell starts in the folder, on a terminal with xterm's names", () async {
    final folder = await Directory.systemTemp.createTemp('shell');
    addTearDown(() => folder.delete(recursive: true));
    final shell = await const PtyShellHost().start(folder.path, columns: 100, rows: 30);
    addTearDown(shell.close);
    final out = StringBuffer();
    final done = shell.output.listen((b) => out.write(utf8.decode(b, allowMalformed: true))).asFuture<void>();
    shell.write(
      utf8.encode(
        r'echo "T=$TERM C=$COLORTERM S=$(stty size)"; pwd; exit 0'
        '\r',
      ),
    );
    expect(await shell.exitCode.timeout(const Duration(seconds: 30)), 0);
    await done;
    expect(out.toString(), contains('T=xterm-256color C=truecolor S=30 100'));
    expect(out.toString(), contains(folder.resolveSymbolicLinksSync()));
  });
}
