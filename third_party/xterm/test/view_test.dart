// The view follows its box at every step, and keeps to whole rows.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xterm/xterm.dart';

void main() {
  Future<void> show(WidgetTester tester, Terminal t, Size size, {ScrollController? scroll}) => tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox.fromSize(size: size, child: TerminalView(t, scrollController: scroll)),
            ),
          ),
        ),
      );

  testWidgets('told of every size; squeezed to nothing it keeps the last', (tester) async {
    final sizes = <(int, int)>[];
    final t = Terminal();
    t.onResize = (w, h, _, __) => sizes.add((t.viewWidth, t.viewHeight));
    for (final width in [400.0, 380.0, 300.0, 520.0]) {
      await show(tester, t, Size(width, 300));
      expect(sizes.last, (t.viewWidth, t.viewHeight), reason: 'after the buffers have it');
    }
    final (last, count) = (sizes.last, sizes.length);
    await show(tester, t, const Size(520, 2));
    await show(tester, t, const Size(0, 300));
    expect((sizes.last, sizes.length), (last, count));
  });

  testWidgets('scrolled up, the line at the top stays at the top while the width changes', (tester) async {
    final t = Terminal();
    final scroll = ScrollController();
    await show(tester, t, const Size(600, 300), scroll: scroll);
    for (var i = 0; i < 100; i++) {
      t.write('line $i ${'words ' * 12}\r\n');
    }
    await tester.pump();
    final row = scroll.position.maxScrollExtent / t.buffer.scrollBack;
    final line = [for (var i = 0; i < t.buffer.height; i++) i]
        .firstWhere((i) => t.buffer.lines[i].getText().startsWith('line 40 '));
    scroll.jumpTo(line * row);
    await tester.pump();
    for (final width in [560.0, 420.0, 300.0, 600.0]) {
      await show(tester, t, Size(width, 300), scroll: scroll);
      expect(t.buffer.lines[(scroll.offset / row).round()].getText(), startsWith('line 40 '));
    }
  });
}
