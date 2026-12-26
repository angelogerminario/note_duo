// The grounds that aren't the page's (the frame, the page's bar) bring text that can be read on
// them, in every theme the app comes with; and a loud accent never hides a resting icon.
import 'dart:async';

import 'package:duo_ui/duo_ui.dart';
import 'package:duo_ui/src/dimmed_routes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:theme_files/theme_files.dart';

void main() {
  testWidgets('text on the frame and on the bar can be read, in every theme', (tester) async {
    for (final theme in builtinThemes) {
      final doc = resolveTheme(ThemeOptions(theme: 'builtin:${theme.id}'), const VaultThemes());
      for (final brightness in Brightness.values) {
        for (final surface in [ThemeSurface.frame, ThemeSurface.bar]) {
          late FColors on;
          late DuoTokens tokens;
          late Color? icon;
          await tester.pumpWidget(
            FBasicTheme(
              data: appTheme(const ThemeOptions(), brightness, TargetPlatform.macOS, doc: doc),
              child: ThemeLook(
                doc: doc,
                child: SurfaceTheme(
                  surface,
                  child: Builder(
                    builder: (context) {
                      on = context.theme.colors;
                      tokens = context.tokens;
                      icon = IconTheme.of(context).color;
                      return const SizedBox();
                    },
                  ),
                ),
              ),
            ),
          );
          final ground = surface == ThemeSurface.bar ? tokens.color('activeTab') : tokens.sidebarBackground;
          double read(Color c) => contrastOf(c.toARGB32(), ground.toARGB32());
          final where = '${theme.id} ${brightness.name} ${surface.name}';
          expect(read(on.foreground), greaterThanOrEqualTo(6), reason: where);
          expect(read(on.mutedForeground), greaterThanOrEqualTo(4.49), reason: where);
          expect(icon, on.foreground, reason: where);
          // What stands on that ground: a card, a field, a picked tab, a lit row, an error.
          double reads(Color c, Color ground) => contrastOf(c.toARGB32(), ground.toARGB32());
          if (surface == ThemeSurface.frame) {
            for (final ground in [on.background, on.card, on.muted, on.secondary]) {
              expect(reads(on.foreground, ground), greaterThanOrEqualTo(6), reason: '$where $ground');
            }
            expect(reads(on.mutedForeground, on.card), greaterThanOrEqualTo(4.49), reason: where);
            expect(reads(on.border, on.card), greaterThanOrEqualTo(1.1), reason: '$where: a card’s lines');
            expect(reads(on.error, on.background), greaterThanOrEqualTo(4.49), reason: where);
            expect(reads(tokens.link, on.card), greaterThanOrEqualTo(4.49), reason: '$where: a card’s link');
            final named = tokens.named;
            for (final hue in [named.red, named.orange, named.yellow, named.blue, named.purple, named.gray]) {
              expect(reads(hue, on.background), greaterThanOrEqualTo(4.4), reason: '$where: a hue $hue');
            }
            expect(reads(on.primary, on.background), greaterThanOrEqualTo(3), reason: where);
          }
        }
      }
    }
  });

  testWidgets('a dialog opened from the frame, or a page’s groups on it, is the page’s', (tester) async {
    final doc = resolveTheme(const ThemeOptions(theme: 'builtin:greenhouse'), const VaultThemes());
    final theme = appTheme(const ThemeOptions(), Brightness.light, TargetPlatform.iOS, doc: doc);
    late BuildContext frame, dialog;
    await tester.pumpWidget(
      WidgetsApp(
        color: theme.colors.background,
        localizationsDelegates: FLocalizations.localizationsDelegates,
        builder: (context, child) => FBasicTheme(
          data: theme,
          child: ThemeLook(doc: doc, child: child!),
        ),
        pageRouteBuilder: <T>(settings, builder) =>
            PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
        home: SurfaceTheme(
          ThemeSurface.frame,
          child: Builder(
            builder: (context) => FBasicTheme(
              data: sidebarInGroups(context.theme, 16),
              child: Builder(
                builder: (context) {
                  frame = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(frame.theme.colors.background, isNot(theme.colors.background));
    unawaited(
      showDimmedDialog<void>(
        context: frame,
        builder: (context, _) {
          dialog = context;
          return const SizedBox();
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(dialog.theme.colors, theme.colors);
  });

  test('a resting icon is the text’s colour, whatever a theme writes on its accent', () {
    const loud = ThemeDoc(
      light: {
        'background': 0xFFFFFFFF,
        'foreground': 0xFF111111,
        'accent': 0xFFAA00FF,
        'accentForeground': 0xFFFFFFFF,
      },
    );
    final forui = appTheme(
      const ThemeOptions(),
      Brightness.light,
      TargetPlatform.macOS,
      doc: themeLook(loud),
    );
    for (final variant in [FButtonVariant.ghost, FButtonVariant.outline]) {
      final style = forui.buttonStyles.resolve({variant}).resolve({});
      expect(style.iconContentStyle.iconStyle.resolve({}).color, forui.colors.foreground, reason: '$variant');
    }
  });
}
