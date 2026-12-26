import 'package:obsidian_md/obsidian_md.dart';
import 'package:test/test.dart';

import 'edit_support.dart';

// The inline commands: bold and the like, links.

void main() {
  group('toggle inline', () {
    for (final (style, input, expected) in const [
      // An empty selection inserts a pair with the caret inside.
      (InlineStyle.bold, 'a ‸b', 'a **‸**b'),
      (InlineStyle.italic, '‸', '*‸*'),
      (InlineStyle.strikethrough, 'x‸', 'x~~‸~~'),
      (InlineStyle.highlight, '‸', '==‸=='),
      (InlineStyle.code, '‸', '`‸`'),
      (InlineStyle.math, '‸', r'$‸$'),
      (InlineStyle.wikilink, 'see ‸', 'see [[‸]]'),
      // Wrap a selection, keeping the content selected.
      (InlineStyle.bold, 'a «word» b', 'a **«word»** b'),
      (InlineStyle.italic, '«x»', '*«x»*'),
      (InlineStyle.highlight, '«hi there»', '==«hi there»=='),
      (InlineStyle.code, 'run «ls -la»', 'run `«ls -la»`'),
      (InlineStyle.wikilink, '«Note»', '[[«Note»]]'),
      (InlineStyle.strikethrough, '«gone»', '~~«gone»~~'),
      (InlineStyle.math, '«x^2»', r'$«x^2»$'),
      // Whitespace at the selection edges stays outside.
      (InlineStyle.bold, 'a« word »b', 'a **«word»** b'),
      // Line prefixes stay outside.
      (InlineStyle.bold, '«- item»', '- **«item»**'),
      (InlineStyle.bold, '«## Title»', '## **«Title»**'),
      // Several lines: each one wrapped.
      (InlineStyle.bold, '«a\nb»', '«**a**\n**b**»'),
      (InlineStyle.italic, '«- a\n- b»', '- «*a*\n- *b*»'),
      (InlineStyle.bold, '«a\n\nb»', '«**a**\n\n**b**»'),
      // Toggle off when already formatted.
      (InlineStyle.bold, 'a **«b»** c', 'a «b» c'),
      (InlineStyle.bold, 'a «**b**» c', 'a «b» c'),
      (InlineStyle.bold, 'a **b‸c** d', 'a b‸c d'),
      (InlineStyle.italic, '*«i»*', '«i»'),
      (InlineStyle.highlight, '==h‸==', 'h‸'),
      (InlineStyle.code, '`c‸ode`', 'c‸ode'),
      (InlineStyle.strikethrough, '~~«s»~~', '«s»'),
      (InlineStyle.math, r'$x‸$', 'x‸'),
      (InlineStyle.wikilink, '[[No‸te]]', '«Note»'),
      (InlineStyle.wikilink, '[[Note|Al‸ias]]', '«Alias»'),
      (InlineStyle.wikilink, '[[Note#Pl‸an]]', '«Note Plan»'),
      // A caret right after formatted text starts new formatting.
      (InlineStyle.bold, '**b**‸', '**b****‸**'),
      // A whitespace-only selection: nothing to wrap.
      (InlineStyle.bold, 'a«  »b', null),
      // In a list item and in a callout.
      (InlineStyle.bold, '- a **b‸** c', '- a b‸ c'),
      (InlineStyle.italic, '> [!tip] «T»', '> [!tip] *«T»*'),
    ]) {
      test(
        '${style.name} ${input.replaceAll('\n', r'\n')}',
        () => expect(run(ToggleInline(style), input), expected),
      );
    }
  });

  group('links', () {
    test('wrap the selection, caret in the URL', () {
      expect(run(const InsertLink(), '«Apple»'), '[Apple](‸)');
    });

    test('with a URL', () {
      expect(run(const InsertLink('https://a.com'), '«Apple»'), '[Apple](https://a.com)‸');
    });

    test('from a selected URL', () {
      expect(run(const InsertLink(), '«https://a.com»'), '[‸](https://a.com)');
    });

    test('empty', () => expect(run(const InsertLink(), 'x ‸'), 'x [‸]()'));

    test('toggle off', () {
      expect(run(const InsertLink(), 'a [lab‸el](https://x.y) b'), 'a «label» b');
    });

    test('URL detection', () {
      expect(EditEngine.looksLikeUrl('https://x.com/a'), isTrue);
      expect(EditEngine.looksLikeUrl('www.apple.com'), isTrue);
      expect(EditEngine.looksLikeUrl('hello world'), isFalse);
      expect(EditEngine.looksLikeUrl(''), isFalse);
    });
  });

  test('emoji ranges stay UTF-16 correct', () {
    expect(run(const ToggleInline(InlineStyle.bold), '😀 «ok» 😀'), '😀 **«ok»** 😀');
  });
}
