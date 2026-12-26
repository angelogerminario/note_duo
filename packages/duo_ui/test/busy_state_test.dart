// BusyState: one piece of work at a time, its problem shown, nothing after the page is gone.
import 'dart:async';

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('busy while the work runs; a failure is the problem; a second run waits its turn', (
    tester,
  ) async {
    await tester.pumpWidget(const _Page());
    final page = tester.state<_PageState>(find.byType(_Page));
    final work = Completer<void>();
    final first = page.runBusy(() => work.future, describe: (e) => 'no: $e');
    await tester.pump();
    expect(page.busy, isTrue);
    expect(await page.runBusy(() async {}, describe: (e) => ''), isFalse, reason: 'one at a time');
    work.completeError('offline');
    expect(await first, isFalse);
    await tester.pump();
    expect((page.busy, page.problem), (false, 'no: offline'));
    expect(await page.runBusy(() async {}, describe: (e) => ''), isTrue);
    await tester.pump();
    expect(page.problem, isNull, reason: 'cleared by the next run');
  });

  testWidgets('a page gone while the work runs is left alone', (tester) async {
    await tester.pumpWidget(const _Page());
    final page = tester.state<_PageState>(find.byType(_Page));
    final work = Completer<void>();
    final run = page.runBusy(() => work.future, describe: (e) => '$e');
    await tester.pumpWidget(const SizedBox());
    work.completeError('late');
    expect(await run, isFalse);
  });
}

class _Page extends StatefulWidget {
  const _Page();

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with BusyState {
  @override
  Widget build(BuildContext context) => const SizedBox();
}
