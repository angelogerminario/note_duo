// Simulator only (scripts/test-ui.sh) — never run against a real vault. The Calendar
// screen on the generated vault's events and To-do.md (mock files only): on a phone Schedule under the
// strip, the month unfolded from the title, a day picked; with room Week, Month by its tab and the
// sidebar's sections; an event's details; a new event written as a note of its calendar.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:note_duo/bootstrap/note_duo_app.dart';
import 'package:note_duo/features/calendar/cal_state.dart';
import 'package:note_duo/features/calendar/calendar_data.dart';
import 'package:note_duo/services/services.dart';
import 'package:planner/planner.dart';

import '../support.dart';

Finder _key(String k) => find.byKey(Key(k));

/// A view, a sheet or a menu in: kalender's clock keeps `pumpAndSettle` going on Week.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.hitTestable().first);
  await _settle(tester);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets("the calendar's views, an event's details, a new event in its calendar's folder", (
    tester,
  ) async {
    final root = await Directory.systemTemp.createTemp('note-duo-it-');
    addTearDown(() => root.delete(recursive: true));
    final dirs = AppDirectories.under(root.path);
    await dirs.ensure();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDirectoriesProvider.overrideWith((ref) async => dirs), noNotifications],
        child: const NoteDuoApp(),
      ),
    );
    await pumpUntil(tester, find.byKey(const Key('first-launch')));
    await createMockVault(tester);
    await pumpUntil(tester, screenSwitch);
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(NoteDuoApp)));

    await showScreenBar(tester);
    await tester.tap(_key('nav-calendar'));
    await pumpUntil(tester, _key('calendar-screen'));
    await _settle(tester);
    final state = container.read(calStateProvider);
    final today = dayOnly(DateTime.now());
    await pumpUntil(tester, find.text('Lunch with Sam'));
    expect(
      state.on(today).map((o) => o.event.title),
      contains('Lunch with Sam'),
      reason: "the vault's events",
    );
    final wide = _key('view-tabs').evaluate().isNotEmpty;
    await shot(tester, 'calendar-first');

    var opened = state.on(today).firstWhere((o) => o.event.title == 'Lunch with Sam');
    if (wide) {
      expect(state.wideView, CalView.week, reason: 'with room, Week first');
      expect(_key('side-today'), findsOneWidget, reason: "the sidebar's sections");
      await _tap(tester, _key('tab-month'));
      expect(state.wideView, CalView.month);
      await shot(tester, 'calendar-month');
      // A full day hides some under "+N more" (a holiday comes first): any event with a place that shows.
      Finder? pill;
      for (
        var d = DateTime(today.year, today.month);
        d.month == today.month && pill == null;
        d = addDays(d, 1)
      ) {
        for (final o in state.on(d)) {
          final shown = _key('pill-${d.month}-${d.day}-${o.event.title}').hitTestable();
          if ((o.event.location ?? '').isEmpty || shown.evaluate().isEmpty) continue;
          (opened, pill) = (o, shown);
          break;
        }
      }
      expect(pill, isNotNull, reason: 'an event with a place in the month');
      await _tap(tester, pill!);
    } else {
      expect(state.view, CalView.schedule, reason: 'on a phone, Schedule first');
      await _tap(tester, _key('title'));
      expect((state.view, state.fold), (CalView.month, Fold.full));
      await shot(tester, 'calendar-month');
      final next = addDays(today, 1);
      await _tap(tester, _key('pill-day-${next.month}-${next.day}'));
      expect((state.view, state.day), (CalView.schedule, next), reason: 'a day of the month in Schedule');
      await _tap(tester, _key('today'));
      await _tap(tester, _key('event-Lunch with Sam'));
    }
    expect(_key('event-detail'), findsOneWidget);
    expect(find.text(opened.event.location!), findsWidgets);
    await shot(tester, 'calendar-detail');
    // Beside the pill with room, in a sheet on a phone.
    await _tap(tester, _key(wide ? 'detail-close' : 'sheet-close'));

    await _tap(tester, _key('add'));
    await _tap(tester, _key('new-event'));
    final title = find.descendant(of: _key('event-title'), matching: find.byType(EditableText));
    await tester.enterText(title, 'Pizza night');
    await _settle(tester);
    await shot(tester, 'calendar-new');
    await _tap(tester, _key('event-save'));
    for (
      var i = 0;
      i < 100 && state.events.every((e) => e.title != 'Pizza night' || e.id.startsWith('~'));
      i++
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final made = state.events.firstWhere((e) => e.title == 'Pizza night');
    expect(made.id, endsWith(' Pizza night.md'));
    expect(made.id, startsWith('Events/'), reason: "in a calendar's folder");
    await shot(tester, 'calendar-made');
  });
}
