// The top of a note in miniature (internal 1275): what is left of its text, and its pictures.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';
import 'package:note_duo/editor/editor.dart';
import 'package:note_duo/editor/view/link_host.dart' show ImageEmbed;

/// A 1 × 1 PNG.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  group('previewText', () {
    test('without the frontmatter and the heading that is the title', () {
      expect(previewText('---\na: 1\n---\n\n# Plan\n\nThe roadmap.\n', title: 'Plan').trim(), 'The roadmap.');
      expect(previewText('\n# Plan\n\nThe roadmap.\n', title: 'Trip').trim(), '# Plan\n\nThe roadmap.');
      expect(previewText('The roadmap.\n\n# Plan\n', title: 'Plan'), 'The roadmap.\n\n# Plan\n');
      expect(previewText('', title: 'Plan'), '');
      expect(previewText('# Plan', title: 'Plan'), '');
    });

    test('a long note is cut where a line ends', () {
      final text = previewText('First.\n![[A picture with a long name.png]]\nLast.', length: 20);
      expect(text, 'First.\n');
      expect(previewText('x' * 50, length: 20), 'x' * 20, reason: 'one endless line');
    });
  });

  testWidgets(
    'a miniature: the same whatever the text size; a vault picture drawn, a web one not asked for',
    (tester) async {
      final asked = <String>[];
      Future<void> pump(double textScale) => tester.pumpWidget(
        ProviderScope(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: FBasicTheme(
              data: appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.iOS),
              child: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
                child: Center(
                  child: SizedBox(
                    width: 80,
                    height: 90,
                    child: NotePreview(
                      text: '![[Dinner.png]]\nPepper\n![](https://example.com/a.png)\n[[Plan]]',
                      embed: (target) async {
                        asked.add('$target');
                        return ImageEmbed('Dinner.png', bytes: _png);
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await pump(1);
      await tester.pump();
      final picture = tester.getRect(find.byType(Image));
      expect(asked, hasLength(1), reason: 'the vault\'s picture only');
      expect(picture.width, lessThanOrEqualTo(80));
      expect(picture.width, greaterThan(70), reason: 'across the card');
      final words = tester.getRect(find.textContaining('Pepper', findRichText: true));
      expect(words.top, greaterThanOrEqualTo(picture.bottom));
      expect(words.height, lessThan(15));

      await pump(3);
      await tester.pump();
      expect(tester.getRect(find.textContaining('Pepper', findRichText: true)), words);
    },
  );
}
