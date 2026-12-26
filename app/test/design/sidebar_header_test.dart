// A section's title in a sidebar (SidebarHeader): with an icon (the calendar's sections) it is the
// same element as without (Pinned, Files, Tags): the chevron comes right after the title, the
// action at the row's end.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/design/design.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: NoteDuoApp(
        home: SizedBox(
          width: 320,
          child: Column(
            children: [
              SidebarHeader(key: const Key('plain'), label: 'Pinned', open: true, onToggle: () {}),
              SidebarHeader(
                key: const Key('with-icon'),
                label: 'Today',
                icon: FLucideIcons.sun,
                open: true,
                onToggle: () {},
                action: const Icon(FLucideIcons.plus),
                onAction: () {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Rect _in(WidgetTester tester, String header, Finder what) =>
    tester.getRect(find.descendant(of: find.byKey(Key(header)), matching: what).first);

void main() {
  testWidgets('with an icon the chevron follows the title as without one', (tester) async {
    await _pump(tester);
    double after(String header, String label) =>
        _in(tester, header, find.byType(SidebarChevron)).left - _in(tester, header, find.text(label)).right;
    expect(after('with-icon', 'Today'), after('plain', 'Pinned'));
    final chevron = _in(tester, 'with-icon', find.byType(SidebarChevron));
    final action = _in(tester, 'with-icon', find.byIcon(FLucideIcons.plus));
    expect(
      action.left - chevron.right,
      greaterThan(chevron.width * 4),
      reason: 'the action stays at the end',
    );
  });
}
