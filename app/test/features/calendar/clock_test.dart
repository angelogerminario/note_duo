// Hours as the device's clock says them, everywhere in the calendar.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  // No "09:30" or "18:00" left on the screen.
  final old = find.byWidgetPredicate(
    (w) => w is Text && RegExp(r'\b\d\d:\d\d(?! [AP]M)').hasMatch(w.data ?? w.textSpan?.toPlainText() ?? ''),
  );

  testWidgets('a device on 12-hour time: AM and PM in the lists, the details and the editor', (tester) async {
    await pumpCalendar(tester, use24Hour: false);
    expect(find.text('9:30 AM'), findsWidgets);
    expect(find.text('12:30 PM'), findsWidgets);
    expect(old, findsNothing);
    await tap(tester, inPage(key('event-Lunch with Sam')).first);
    expect(find.textContaining('12:30 PM – 1:30 PM'), findsOneWidget);
    await tap(tester, key('detail-edit'));
    expect(find.textContaining('12:30 PM'), findsWidgets);
    expect(old, findsNothing);
  });

  testWidgets('the hours beside Week follow it too', (tester) async {
    await pumpCalendar(tester, size: wide, use24Hour: false);
    expect(find.text('2 PM'), findsOneWidget);
    expect(find.text('14:00'), findsNothing);
  });

  testWidgets('a device on 24-hour time', (tester) async {
    await pumpCalendar(tester);
    expect(find.text('09:30'), findsWidgets);
    expect(find.textContaining('AM'), findsNothing);
  });
}
