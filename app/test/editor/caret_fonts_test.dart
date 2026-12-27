// The caret on an empty line in the themes' own fonts (loadFonts), text sizes and line heights: as high
// as in a line of text, and where it is once a letter is there.
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:theme_files/theme_files.dart';

import '../features/calendar/support.dart' show loadFonts;
import 'caret_place.dart';
import 'support.dart';

class _Fixed extends Appearance {
  _Fixed(this.options);
  final ThemeOptions options;

  @override
  ThemeOptions build() => options;
}

void main() {
  setUpAll(loadFonts);
  const notes = [
    'Some text|',
    'Some text|\nmore',
    '## Title|\nbody',
    '- one\n- |\n- two',
    '- [ ] one|',
    '> one|\n> two',
    '```\none|\n```',
  ];
  const looks = {
    "the app's own": ThemeDoc(),
    'Lora, larger': ThemeDoc(
      fonts: ThemeFonts(note: 'Lora'),
      text: ThemeText(size: 1.3),
    ),
    'Libre Baskerville, open lines': ThemeDoc(
      fonts: ThemeFonts(note: 'Libre Baskerville', code: 'Fira Code'),
      text: ThemeText(lineHeight: 2),
    ),
    'JetBrains Mono, tight lines': ThemeDoc(
      fonts: ThemeFonts(note: 'JetBrains Mono'),
      text: ThemeText(lineHeight: 1.3),
    ),
  };
  for (final MapEntry(key: name, value: look) in looks.entries) {
    for (final note in notes) {
      final (text, at) = marked(note);
      final written = note.replaceAll('\n', '⏎');
      editorTest(
        'Return in $name: $written',
        text,
        overrides: [appearanceProvider.overrideWith(() => _Fixed(ThemeOptions(custom: look)))],
        (t, h) async {
          await caretAt(t, h.editor, at);
          await send(t, h.editor, insert(h.editor, '\n'));
          await expectCaretKeepsWithALetter(t, h, written);
        },
      );
    }
  }
}
