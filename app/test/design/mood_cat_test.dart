// The vault's cat: what it does for each mood, that it comes to rest, and Reduce Motion.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_duo/design/design.dart';

void main() {
  Future<void> show(WidgetTester tester, CatMood mood, {bool still = false}) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Center(
        child: MoodCat(size: 28, color: const Color(0xFF2255CC), mood: mood),
      ),
    ),
  );
  Cat cat(WidgetTester tester) => tester.widget<Cat>(find.byType(Cat));

  testWidgets('it looks both ways while the sync works, smiles, then rests', (tester) async {
    await show(tester, CatMood.calm);
    expect(tester.hasRunningAnimations, isFalse);
    await show(tester, CatMood.busy);
    final looks = <double>[];
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      looks.add(cat(tester).look);
    }
    expect(looks, containsAll(<double>[-1, 1]));
    await show(tester, CatMood.calm);
    await tester.pump(const Duration(milliseconds: 100));
    expect(cat(tester).eyes, CatEyes.happy);
    await tester.pumpAndSettle();
    expect((cat(tester).eyes, cat(tester).look), (CatEyes.open, 0));
  });

  testWidgets('asleep and hurt come to rest too, so nothing is drawn while nothing happens', (tester) async {
    await show(tester, CatMood.calm);
    for (final mood in [CatMood.asleep, CatMood.hurt]) {
      await show(tester, mood);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isTrue, reason: '$mood');
      await tester.pumpAndSettle();
      expect(cat(tester).eyes, mood.eyes);
    }
  });

  testWidgets('its open eyes blink now and then, shut or crossed ones and Reduce Motion never', (
    tester,
  ) async {
    Future<int> blinks(CatMood mood, {bool still = false}) async {
      await show(tester, mood, still: still);
      var count = 0, shut = false;
      for (var i = 0; i < 600; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        final now = cat(tester).blink > 0.3;
        if (now && !shut) count++;
        shut = now;
      }
      return count;
    }

    // 30 seconds, a blink every 2 to 7.
    expect(await blinks(CatMood.calm), inInclusiveRange(4, 15));
    expect(await blinks(CatMood.busy), inInclusiveRange(4, 15));
    expect(await blinks(CatMood.asleep), 0);
    expect(await blinks(CatMood.hurt), 0);
    expect(await blinks(CatMood.calm, still: true), 0);
  });

  testWidgets('with Reduce Motion nothing moves', (tester) async {
    for (final mood in [...CatMood.values, CatMood.calm]) {
      await show(tester, mood, still: true);
      expect(cat(tester).eyes, mood.eyes);
      expect(tester.hasRunningAnimations, isFalse, reason: '$mood');
    }
  });
}
