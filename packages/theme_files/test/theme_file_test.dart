import 'dart:convert';

import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  final paper = builtinTheme('manuscript')!.doc;

  test('a theme file: format and version, keys sorted, read back the same', () {
    final text = themeFileText(paper);
    final json = jsonDecode(text) as Map<String, Object?>;
    expect((json['format'], json['version'], json['name']), ('noteduo-theme', 1, 'Manuscript'));
    expect(json.keys.toList(), [...json.keys]..sort());
    expect(readThemeFile(text), paper);
    expect(themeFileName(paper), 'Manuscript.theme.json');
    expect(themeFileName(const ThemeDoc(name: 'a/b: c')), 'a b c.theme.json');
  });

  test('the name and source given when the file has none', () {
    expect(
      readThemeFile('{"format":"noteduo-theme","light":{"background":"#fff"}}', name: 'File').name,
      'File',
    );
    expect(readThemeFile(themeFileText(paper), name: 'Other').name, 'Manuscript');
    expect(readThemeFile(themeFileText(paper), source: 'here').source, 'here');
  });

  test('what isn’t a theme says why', () {
    Matcher saying(String part) =>
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains(part)));
    expect(() => readThemeFile('{nope'), saying('valid JSON'));
    expect(() => readThemeFile('{"notes": []}'), saying('isn’t a Note Duo theme'));
    expect(() => readThemeFile('{"format":"noteduo-theme","light":{}}'), saying('no colors'));
    expect(() => readThemeFile('# A note'), saying('isn’t a Note Duo theme'));
  });

  test('ids from names, unique', () {
    expect(themeId('Ocean Breeze!', []), 'ocean-breeze');
    expect(themeId('Ocean Breeze', ['ocean-breeze', 'ocean-breeze-2']), 'ocean-breeze-3');
    expect(themeId('★', []), 'theme');
  });

  test('the vault’s themes: kept by id, read leniently', () {
    final themes = const VaultThemes()
        .withTheme('paper', paper)
        .withTheme('blank', const ThemeDoc(name: 'x'));
    final read = VaultThemes.fromJson(jsonDecode(jsonEncode(themes.toJson())));
    expect(read.themes.keys, ['paper'], reason: 'a theme without colours is left out');
    expect(read.themes['paper'], paper);
    expect(read.without('paper').themes, isEmpty);
    expect(VaultThemes.fromJson({'themes': 'x'}).themes, isEmpty);
  });
}
