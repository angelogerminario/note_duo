// The right panel's tabs at the width it opens with, in the app's own font: each word whole, on one
// line, all three in the bar ("Outlin / e", "Termi / nal" before).
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/platform/terminal.dart';

import '../features/calendar/support.dart' show loadFonts;
import 'support.dart';

final class _NoShell implements ShellHost {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  setUpAll(loadFonts);

  testWidgets('Outline, Links and Terminal are whole at the panel’s own width', (tester) async {
    await pumpNoteDuo(
      tester,
      await hostWith({'Ideas.md': '# Ideas'}),
      alphaOpen(),
      size: const Size(1300, 800),
      overrides: [shellHostProvider.overrideWithValue(_NoShell())],
    );
    tabsOf(tester).open(note('Ideas.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-inspector')));
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byKey(const Key('inspector-tabs')));
    for (final word in ['Outline', 'Links', 'Terminal']) {
      final text = find.descendant(of: find.byKey(const Key('inspector-tabs')), matching: find.text(word));
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: word);
      expect(paragraph.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(paragraph.size.width + 0.5));
      expect(bar.expandToInclude(tester.getRect(text)), bar, reason: '$word is in the bar');
      expect(text.hitTestable(), findsOneWidget, reason: '$word can be picked');
    }
    await closeApp(tester);
  }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.macOS}));
}
