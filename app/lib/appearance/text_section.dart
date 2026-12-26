import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import 'adjust_section.dart' show noteFontName;
import 'theme_values.dart';

/// The fonts, a note's text size and its line spacing.
class TextSection extends ConsumerWidget {
  const TextSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(themeDocProvider);
    final fonts = doc.fontsIn(themeBrightness(context.theme.colors.brightness));
    void change(ThemeOptions Function(ThemeOptions) f) => ref.read(appearanceProvider.notifier).change(f);
    void setFonts(ThemeFonts Function(ThemeFonts) f) =>
        change((o) => o.copyWith(custom: o.custom.copyWith(fonts: f(o.custom.fonts))));
    void setText(ThemeText Function(ThemeText) f) =>
        change((o) => o.copyWith(custom: o.custom.copyWith(text: f(o.custom.text))));
    final size = doc.text.size ?? 1, spacing = doc.text.lineHeight ?? 1.6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.padding,
      children: [
        SettingsSection(
          children: [
            _FontRow(
              id: 'theme-note-font',
              title: 'Note Font',
              font: noteFontName(doc, themeBrightness(context.theme.colors.brightness)),
              // The font picked is the note's: no longer the theme's serif in its place.
              onChanged: (f) => change(
                (o) => o.copyWith(
                  noteText: NoteText.sans,
                  custom: o.custom.copyWith(fonts: o.custom.fonts.copyWith(note: f)),
                ),
              ),
            ),
            SegmentChoice<double>(
              id: 'theme-note-size',
              title: 'Text Size',
              value: size,
              values: stepValues(noteSizeSteps, size),
              label: (v) => stepLabel(noteSizeSteps, v),
              picture: (v) => Text('A', maxLines: 1, style: TextStyle(fontSize: 16 * v * v, height: 1.2)),
              onChanged: (v) => setText((t) => t.copyWith(size: v)),
            ),
            SegmentChoice<double>(
              id: 'theme-line-spacing',
              title: 'Line Spacing',
              value: spacing,
              values: stepValues(lineSpacingSteps, spacing),
              label: (v) => stepLabel(lineSpacingSteps, v),
              picture: LinesGlyph.new,
              onChanged: (v) => setText((t) => t.copyWith(lineHeight: v)),
            ),
          ],
        ),
        SettingsSection(
          children: [
            _FontRow(
              id: 'theme-app-font',
              title: 'App Font',
              font: fonts.app ?? DefaultFonts.sans,
              onChanged: (f) => setFonts((own) => own.copyWith(app: f)),
            ),
            _FontRow(
              id: 'theme-code-font',
              title: 'Code Font',
              code: true,
              font: fonts.code ?? DefaultFonts.mono,
              onChanged: (f) => setFonts((own) => own.copyWith(code: f)),
            ),
          ],
        ),
      ],
    );
  }
}

/// A font to pick from a list, each name beside two letters of it.
class _FontRow extends StatelessWidget with FTileMixin {
  const _FontRow({
    required this.id,
    required this.title,
    required this.font,
    this.code = false,
    required this.onChanged,
  });

  final String id, title, font;
  final bool code;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SettingsChoice<String>(
    id: id,
    title: title,
    value: font,
    values: [for (final f in code ? codeFonts : textFonts) f.name, if (themeFont(font) == null) font],
    label: (name) => name,
    itemId: (name) => name,
    leading: (name) => Text(
      code ? '{ }' : 'Aa',
      style: TextStyle(fontFamily: fontFamily(name, code ? DefaultFonts.mono : DefaultFonts.sans)),
    ),
    onChanged: onChanged,
  );
}
