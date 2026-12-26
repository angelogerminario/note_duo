import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

// Google Fonts' CSS as its API answers without a browser's user agent (TrueType files), written
// here in its shape.
const _css = '''
/* latin */
@font-face {
  font-family: 'Lora';
  font-style: italic;
  font-weight: 400;
  src: url(https://fonts.gstatic.com/s/lora/v35/italic.ttf) format('truetype');
}
@font-face {
  font-family: 'Lora';
  font-style: normal;
  font-weight: 700;
  src: url(https://fonts.gstatic.com/s/lora/v35/bold.ttf) format('truetype');
}
@font-face {
  font-family: 'Lora';
  font-style: normal;
  font-weight: 400;
  font-display: swap;
  src: url(https://fonts.gstatic.com/s/lora/v35/regular.ttf) format('truetype');
}
@font-face {
  font-family: 'Lora';
  font-style: normal;
  font-weight: 500;
  src: url('https://fonts.gstatic.com/s/lora/v35/regular.ttf') format('truetype');
}
''';

void main() {
  test('the request: the family’s name with pluses, the weights asked for', () {
    expect(
      '${googleFontsCss('Architects Daughter')}',
      'https://fonts.googleapis.com/css2?family=Architects+Daughter',
    );
    expect(
      '${googleFontsCss('Lora', [400, 700])}',
      'https://fonts.googleapis.com/css2?family=Lora:wght@400;700',
    );
    expect(googleFontWeights.last, isEmpty, reason: 'the family’s own weight last');
  });

  test('the upright files, one per address, lightest first', () {
    expect(fontFilesIn(_css), [
      (weight: 400, url: Uri.parse('https://fonts.gstatic.com/s/lora/v35/regular.ttf')),
      (weight: 700, url: Uri.parse('https://fonts.gstatic.com/s/lora/v35/bold.ttf')),
    ]);
    expect(fontFilesIn('@font-face { src: url(http://x/a.ttf); }'), isEmpty, reason: 'https only');
    expect(fontFilesIn('nothing'), isEmpty);
  });

  test('a kept file’s name and back', () {
    expect(fontFileName('Architects Daughter', 400), 'Architects Daughter-400.ttf');
    expect(fontFileName('a/b', 700), 'a b-700.ttf');
    expect(fontFileFamily('Architects Daughter-400.ttf'), 'Architects Daughter');
    expect(fontFileFamily('Fira-Code-700.TTF'), 'Fira-Code');
    expect(fontFileFamily('notes.json'), isNull);
    expect(fontFileFamily('Lora.ttf'), isNull);
  });

  test('the fonts an import fetches: not the device’s, none it has, none twice', () {
    expect(fontsToFetch(['Lora', 'Inter', 'Menlo', 'lora', 'Fira Code'], has: (f) => f == 'Inter'), [
      'Lora',
      'Fira Code',
    ]);
    expect(fontsToFetch(const [], has: (_) => false), isEmpty);
  });
}
