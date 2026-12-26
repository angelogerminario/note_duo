import 'package:test/test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  test('3, 4, 6 and 8 digits; written back as #RRGGBB or #RRGGBBAA', () {
    expect(parseHexColor('#fff'), 0xFFFFFFFF);
    expect(parseHexColor(' #F5F1E6 '), 0xFFF5F1E6);
    expect(parseHexColor('#00000080'), 0x80000000);
    expect(parseHexColor('#0f08'), 0x8800FF00);
    expect(hexOfArgb(0xFFF5F1E6), '#F5F1E6');
    expect(hexOfArgb(0x80EAB308), '#EAB30880');
  });

  test('what isn’t a colour is null', () {
    for (final text in ['', '#', '#12345', '#12345678a', '#ggg', 'white', 'rgb(1 2 3)']) {
      expect(parseHexColor(text), isNull, reason: text);
    }
  });
}
