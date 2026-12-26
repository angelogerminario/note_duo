// The same sessions (text, cursor moves, colours, full-screen programs, resizes) through xterm.js
// 6.1, the engine of VS Code's and Obsidian's terminals, and through this one: after every step
// the same screen, cursor, scrollback and colours. tool/xterm_js_sessions.js recorded them.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:xterm/core.dart';

/// Where this one differs on purpose (CHANGES.md): xterm.js moves the cursor, and pushes text out,
/// when lines *under* it wrap; scrolls a saved cursor; has a scrollback row on the full screen;
/// restores a cursor never saved; colours part of a joined line's empty end.
const _onPurpose = {
  'cursor': {2, 8, 12, 13, 17, 18, 21, 23},
  'edit': {8, 12, 17, 21},
  'alt': {6, 7, 8, 10, 11, 21},
  'sgr': {17},
};

void main() {
  final file = File('test/fixtures/xterm_js_sessions.json.gz');
  final here = file.existsSync() ? file : File('third_party/xterm/${file.path}');
  final all = jsonDecode(utf8.decode(gzip.decode(here.readAsBytesSync()))) as Map<String, dynamic>;

  for (final MapEntry(key: kind, value: sessions) in all.entries) {
    test('$kind sessions look as in xterm.js', () {
      final different = <int, String>{};
      for (final session in (sessions as List).cast<Map<String, dynamic>>()) {
        if (_firstDifference(session) case final what?) different[session['seed'] as int] = what;
      }
      different.removeWhere((seed, _) => _onPurpose[kind]?.contains(seed) ?? false);
      expect(different, isEmpty);
    });
  }
}

String? _firstDifference(Map<String, dynamic> session) {
  final [columns, rows] = (session['start'] as List).cast<int>();
  final scrollback = session['scrollback'] as int;
  final t = Terminal(maxLines: scrollback + 100)..resize(columns, rows);

  for (final (i, step) in (session['steps'] as List).cast<Map<String, dynamic>>().indexed) {
    if (step case {'resize': [final int width, final int height]}) {
      t.resize(width, height);
    } else {
      t.write(step['write'] as String);
    }

    String row(int line) => t.buffer.lines[line].getText().replaceAll(RegExp(r' +$'), '');
    final lines = (step['lines'] as List).cast<String>(), base = step['base'] as int;
    final what = [
      for (var r = 0; r < t.viewHeight; r++)
        if (row(t.buffer.scrollBack + r) != (base + r < lines.length ? lines[base + r] : ''))
          'row $r: "${row(t.buffer.scrollBack + r)}", not "${lines.elementAtOrNull(base + r)}"',
      if (t.buffer.cursorX != min(step['x'] as int, t.viewWidth - 1) || t.buffer.cursorY != step['y'])
        'cursor ${t.buffer.cursorX},${t.buffer.cursorY}, not ${step['x']},${step['y']}',
      // The two keep a different number of lines when the scrollback is full.
      for (var up = 1; up <= (scrollback > 100 ? max(base, t.buffer.scrollBack) : 0); up++)
        if (up > base || up > t.buffer.scrollBack || row(t.buffer.scrollBack - up) != lines[base - up])
          '$up over the screen',
      if (step['attrs'] case final List<dynamic> want)
        for (var r = 0; r < t.viewHeight; r++)
          if (_styles(t, r) != want[r]) 'styles of row $r: ${_styles(t, r)}, not ${want[r]}',
    ];
    if (what.isNotEmpty) return 'step $i (${step['resize'] ?? jsonEncode(step['write'])}): ${what.first}';
  }
  return null;
}

/// A row's styles as the recording writes them: runs of `count x flags/text/background`.
String _styles(Terminal t, int row) {
  final line = t.buffer.lines[t.buffer.scrollBack + row];
  String color(int c) => switch (c & CellColor.typeMask) {
    CellColor.normal => 'd',
    CellColor.rgb => 'r${c & CellColor.valueMask}',
    _ => 'p${c & CellColor.valueMask}',
  };
  final runs = <(String, int)>[];
  for (var x = 0; x < t.viewWidth; x++) {
    final style = '${line.getAttributes(x)}/${color(line.getForeground(x))}/${color(line.getBackground(x))}';
    if (runs.lastOrNull case (final last, final count) when last == style) {
      runs.last = (last, count + 1);
    } else {
      runs.add((style, 1));
    }
  }
  return [for (final (style, count) in runs) '${count}x$style'].join(' ');
}
