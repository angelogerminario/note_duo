import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  test('a link is found with text around it', () {
    expect('${themeLink(' https://example.com/sea.theme.json\n')}', 'https://example.com/sea.theme.json');
    expect('${themeLink('Try https://example.com/a.json')}', 'https://example.com/a.json');
  });

  test('a theme’s JSON is no link, even with addresses inside', () {
    expect(themeLink('{"source": "https://example.com/sea.theme.json"}'), isNull);
    expect(themeLink('just words'), isNull);
  });

  test('a name from the link', () {
    expect(themeNameFromLink(Uri.parse('https://example.com/deep-sea.theme.json')), 'Deep Sea');
    expect(themeNameFromLink(Uri.parse('https://example.com/themes/ocean.json')), 'Ocean');
    expect(themeNameFromLink(Uri.parse('https://example.com/')), isNull);
  });
}
