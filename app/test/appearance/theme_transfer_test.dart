// A theme read for adding (internal 1244): a link's fetched and named from it, its source kept;
// the fonts it names matched to the bundled and the vault's, the others to fetch; a file's
// name; text that isn't a theme refused with words for people.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/appearance/theme_transfer.dart';
import 'package:note_duo/services/services.dart';
import 'package:theme_files/theme_files.dart';

const _theme = '''
{
  "format": "noteduo-theme",
  "light": { "background": "#FFFFFF", "foreground": "#111111" },
  "fonts": { "app": "Pacifico", "note": "System", "serif": "Lora", "code": "Victor Mono" },
  "darkFonts": { "note": "Caveat" }
}
''';

void main() {
  test('a link: fetched, named from it, kept as the source; the fonts it lacks to fetch', () async {
    final asked = <Uri>[];
    Future<Uint8List> web(Uri uri) async {
      asked.add(uri);
      return utf8.encode(_theme);
    }

    const link = 'https://example.com/sunset-glow.theme.json';
    final read = await readThemeInput('  $link ', web: web, vaultFonts: const {'victor mono'});
    expect(asked, [Uri.parse(link)]);
    expect((read.doc.name, read.doc.source), ('Sunset Glow', link));
    expect(read.fonts, ['Pacifico', 'Caveat'], reason: 'Lora is bundled, Victor Mono in the vault');
    expect(read.doc.fonts.app, 'Pacifico', reason: 'drawn once fetched');
  });

  test('pasted text and files: their names; not a theme says why', () async {
    Future<Uint8List> offline(Uri uri) => throw const WebFetchFailure('offline');
    expect((await readThemeInput(_theme, web: offline)).doc.name, 'Imported Theme');
    expect((await readThemeInput(_theme, web: offline, fileName: 'Dusk.theme.json')).doc.name, 'Dusk');
    final own = themeFileText(builtinTheme('manuscript')!.doc);
    expect((await readThemeInput(own, web: offline, fileName: 'x.theme.json')).doc.name, 'Manuscript');
    expect(readThemeInput('hello', web: offline), throwsFormatException);
    expect(readThemeInput(':root { --background: #fff; }', web: offline), throwsFormatException);
    expect(readThemeInput('https://example.com/a.json', web: offline), throwsA(isA<WebFetchFailure>()));
  });
}
