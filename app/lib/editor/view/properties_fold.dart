import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_styles.dart';
import 'properties_view.dart';

/// A property's value small enough for one chip: its words and, where they don't say what they
/// are, an icon.
typedef PropertyChip = ({Property property, String text, IconData? icon});

/// The values of [properties] a folded note shows, and how many more it has: its tags first
/// ([_mostTags] of them), then the first date, the first ticked box, the first number, and short
/// texts while there is room for [_most] in all, in the note's order. An unticked box, a link or a
/// long text waits for the tap: alone it says little.
({List<PropertyChip> chips, int more}) propertiesAtAGlance(List<Property> properties) {
  final tags = <PropertyChip>[];
  final values = <PropertyChip>[], texts = <PropertyChip>[];
  final shown = <Type>{};
  var hidden = 0;
  for (final p in properties) {
    void first(Object value, String text, IconData icon) =>
        shown.add(value.runtimeType) ? values.add((property: p, text: text, icon: icon)) : hidden++;
    switch (p.value) {
      case ListValue(:final items) when isTags(p) && items.isNotEmpty:
        for (final item in items) {
          tags.length < _mostTags ? tags.add((property: p, text: tagText(item), icon: null)) : hidden++;
        }
      case TextValue(:final text) when isTags(p) && text.trim().isNotEmpty:
        tags.add((property: p, text: tagText(text.trim()), icon: null));
      case final DateValue value:
        final d = value.date;
        first(value, abbreviatedDate(DateTime(d.year, d.month, d.day)), propertyIcon(p));
      case final CheckboxValue value when value.value:
        first(value, p.key, propertyIcon(p));
      case final NumberValue value:
        first(value, numberText(value.value), propertyIcon(p));
      case TextValue(:final text) when _short(p, text):
        texts.add((property: p, text: text.trim(), icon: null));
      default:
        hidden++;
    }
  }
  final room = (_most - tags.length - values.length).clamp(0, texts.length);
  final picked = [...values, ...texts.take(room)]
    ..sort((a, b) => a.property.range.start.compareTo(b.property.range.start));
  return (chips: [...tags, ...picked], more: hidden + texts.length - room);
}

const _mostTags = 3, _most = 5;

/// Whether a text tells something by itself on a chip: a word or two, not the note's own name.
bool _short(Property p, String text) {
  final t = text.trim();
  return t.isNotEmpty &&
      t.length <= 24 &&
      !t.contains('\n') &&
      !t.contains('[[') &&
      !t.contains('://') &&
      p.key.toLowerCase() != 'title';
}

/// A note's properties away from the caret: folded, its tags and first values as chips
/// ([propertiesAtAGlance]) and how many more there are; a tap on them unfolds the typed rows
/// ([child], a [PropertiesView]) under one quiet row that folds them again. The chips' (or that
/// row's) box, [headerKey], is the editor's fold target; a tap on a row under it opens the YAML.
class PropertiesFold extends StatelessWidget {
  const PropertiesFold({
    super.key,
    required this.headerKey,
    required this.properties,
    required this.open,
    required this.styles,
    required this.child,
  });

  final GlobalKey headerKey;
  final List<Property> properties;
  final bool open;
  final EditorStyles styles;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final e = styles;
    return Padding(
      key: const Key('properties-box'),
      padding: EdgeInsets.symmetric(vertical: e.cardSpace),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            label: 'Properties, ${properties.length}',
            child: KeyedSubtree(
              key: const Key('properties-fold'),
              child: ConstrainedBox(
                key: headerKey,
                constraints: const BoxConstraints(minHeight: EditorStyles.fingerTarget),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  heightFactor: 1,
                  child: open ? _title() : _glance(context),
                ),
              ),
            ),
          ),
          if (open) child,
        ],
      ),
    );
  }

  TextStyle get _small => styles.body.copyWith(fontSize: (styles.body.fontSize ?? 17) * 0.88, height: 1.25);

  Widget _title() => _row([
    Text('Properties', style: _small.copyWith(color: styles.dim)),
    Icon(FLucideIcons.chevronDown, size: _small.fontSize, color: styles.dim),
  ]);

  Widget _glance(BuildContext context) {
    final e = styles;
    final (:chips, :more) = propertiesAtAGlance(properties);
    final colors = context.theme.colors;
    final count = properties.length;
    return Wrap(
      spacing: e.gap * 0.75,
      runSpacing: e.gap * 0.75,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final c in chips)
          DecoratedBox(
            decoration: ShapeDecoration(
              shape: context.tokens.pill(
                side: BorderSide(color: colors.border, width: context.theme.style.borderWidth),
              ),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: e.gap * 1.25, vertical: e.gap * 0.6),
              child: _row([
                if (c.icon case final icon?) Icon(icon, size: _small.fontSize, color: e.dim),
                Flexible(
                  child: Text(c.text, style: _small, maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ]),
            ),
          ),
        if (more > 0 || chips.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: e.gap * 0.6),
            child: _row([
              Text(
                chips.isEmpty ? '$count ${count == 1 ? 'property' : 'properties'}' : '$more more',
                style: _small.copyWith(color: e.dim),
              ),
              Icon(FLucideIcons.chevronRight, size: _small.fontSize, color: e.dim),
            ]),
          ),
      ],
    );
  }

  Widget _row(List<Widget> children) =>
      Row(mainAxisSize: MainAxisSize.min, spacing: styles.gap / 2, children: children);
}
