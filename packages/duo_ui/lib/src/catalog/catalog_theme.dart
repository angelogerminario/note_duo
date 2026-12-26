import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../choice_glyphs.dart';
import '../choice_row.dart';
import '../menus.dart';
import '../picked_ring.dart';
import '../setting_choices.dart';
import '../settings_rows.dart';
import '../text_styles.dart';
import '../theme_card.dart';
import '../theme_options.dart';
import '../theme_resolve.dart';
import '../theme_sketch.dart';
import '../tokens.dart';
import 'catalog_part.dart';

/// What the theme sets: its type, its colours, its small pictures.
final catalogTheme = <CatalogPart>[
  CatalogPart(id: 'type', title: 'Type', shows: const {}, builder: (_) => const _Type()),
  CatalogPart(id: 'colors', title: 'Colors', shows: const {}, builder: (_) => const _Colors()),
  CatalogPart(
    id: 'themes',
    title: 'Themes',
    about: 'Each drawn in its own colors, corners and font. The second is in use.',
    shows: const {ThemeCard, PickedRing, ThemeSketch, ThemeSwatches},
    builder: (_) => const _Themes(),
  ),
  CatalogPart(
    id: 'choices',
    title: 'Choices shown',
    about: 'A few choices, all on the page: colors, steps.',
    shows: const {ChoiceRow, SwatchChoice, SegmentChoice, SegmentBar, CornerGlyph, LinesGlyph},
    builder: (_) => const _Choices(),
  ),
];

/// forui's type ladder as the theme sets it for this platform and the Size option (body and
/// display), then the app's named styles (`context.text`).
class _Type extends StatelessWidget {
  const _Type();

  @override
  Widget build(BuildContext context) {
    final type = context.theme.typography;
    final color = context.theme.colors.foreground;
    final text = context.text;
    final styles = [
      ('display xl2', type.display.xl2),
      ('display xl', type.display.xl),
      ('display lg', type.display.lg),
      ('body lg', type.body.lg),
      ('body md', type.body.md),
      ('body sm', type.body.sm),
      ('body xs', type.body.xs),
      ('body xs2', type.body.xs2),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.tokens.gap / 2,
      children: [
        for (final (name, style) in styles)
          Text('$name · ${style.fontSize?.toStringAsFixed(1)}', style: style.copyWith(color: color)),
        Text('title (a page’s)', style: text.title),
        Text('heading (a section’s)', style: text.heading),
        Text('muted sm (a row’s detail)', style: text.mutedSm),
        Text('mono · Geist Mono', style: text.mono),
      ],
    );
  }
}

/// The theme's colours, each surface with the text that goes on it.
class _Colors extends StatelessWidget {
  const _Colors();

  @override
  Widget build(BuildContext context) {
    final c = context.theme.colors;
    final colors = [
      ('background', c.background, c.foreground),
      ('card', c.card, c.foreground),
      ('primary', c.primary, c.primaryForeground),
      ('secondary', c.secondary, c.secondaryForeground),
      ('muted', c.muted, c.mutedForeground),
      ('destructive', c.destructive, c.destructiveForeground),
      ('error', c.error, c.errorForeground),
      ('border', c.border, c.foreground),
    ];
    final gap = context.tokens.gap;
    return Wrap(
      spacing: gap * 1.5,
      runSpacing: gap * 1.5,
      children: [
        for (final (name, color, on) in colors)
          Column(
            mainAxisSize: MainAxisSize.min,
            spacing: gap / 2,
            children: [
              Container(
                width: gap * 9,
                height: gap * 5,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: context.theme.style.borderRadius.md,
                  border: Border.all(color: c.border),
                ),
                child: ExcludeSemantics(
                  child: Text('Aa', style: context.text.sm.copyWith(color: on)),
                ),
              ),
              Text(name, style: context.text.mutedXs),
            ],
          ),
      ],
    );
  }
}

/// Two themes to pick from (one from elsewhere, with a menu), and one about to be added.
class _Themes extends StatefulWidget {
  const _Themes();

  @override
  State<_Themes> createState() => _ThemesState();
}

class _ThemesState extends State<_Themes> {
  var _inUse = 'mine';

  @override
  Widget build(BuildContext context) {
    final doc = ThemeLook.maybeOf(context) ?? defaultLook;
    Widget card(String id, String name, {List<FItemGroupMixin> menu = const []}) => SizedBox(
      width: 100,
      child: ThemeCard(
        id: id,
        name: name,
        doc: doc,
        inUse: id == _inUse,
        onPress: () => setState(() => _inUse = id),
        menu: menu,
      ),
    );
    return CatalogColumn([
      Wrap(
        spacing: context.tokens.gap,
        runSpacing: context.tokens.gap,
        children: [
          card('plain', 'A theme'),
          card(
            'mine',
            'A theme of yours',
            menu: [
              FItemGroup(
                children: [MenuAction(icon: FLucideIcons.pencil, title: 'Rename…', onPress: catalogPress)],
              ),
            ],
          ),
        ],
      ),
      CatalogState('By day and by night', ThemeSwatches(doc)),
    ]);
  }
}

class _Choices extends StatefulWidget {
  const _Choices();

  @override
  State<_Choices> createState() => _ChoicesState();
}

class _ChoicesState extends State<_Choices> {
  var _mode = AppearanceMode.system;
  var _accent = AccentColor.blue;
  var _corners = 10.0, _spacing = 1.6;

  @override
  Widget build(BuildContext context) {
    final brightness = context.theme.colors.brightness;
    return CatalogColumn([
      SegmentBar<AppearanceMode>(
        id: 'sample-mode',
        title: 'Mode',
        value: _mode,
        values: AppearanceMode.values,
        label: (m) => m.label,
        onChanged: (m) => setState(() => _mode = m),
      ),
      SettingsSection(
        children: [
          SwatchChoice<AccentColor>(
            id: 'sample-accent',
            icon: FLucideIcons.paintbrush,
            title: 'Colors',
            value: _accent,
            values: [...AccentColor.values]..remove(AccentColor.base),
            label: (a) => a.label,
            color: (a) => a.primary(brightness),
            mark: (a) => a == AccentColor.custom ? FLucideIcons.pipette : null,
            onChanged: (a) => setState(() => _accent = a),
          ),
          SegmentChoice<double>(
            id: 'sample-corners',
            icon: FLucideIcons.squareRoundCorner,
            title: 'Steps',
            value: _corners,
            values: const [0, 5, 10],
            label: (v) => v == 0 ? 'None' : '${v.round()} points',
            picture: CornerGlyph.new,
            onChanged: (v) => setState(() => _corners = v),
          ),
          SegmentChoice<double>(
            id: 'sample-spacing',
            title: 'Steps of text',
            value: _spacing,
            values: const [1.3, 1.6, 2],
            label: (v) => '$v×',
            picture: LinesGlyph.new,
            onChanged: (v) => setState(() => _spacing = v),
          ),
        ],
      ),
    ]);
  }
}
