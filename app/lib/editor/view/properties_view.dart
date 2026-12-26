import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_styles.dart';

/// A note's properties away from the caret (internal EDITOR §6, internal PARITY M19): one typed row each, a
/// type icon and the key, then the value: text, chips for lists and tags, a date, a number, a
/// checkbox. A checkbox toggles in place ([onCheckbox]); a tap anywhere else opens the YAML.
class PropertiesView extends StatelessWidget {
  const PropertiesView({super.key, required this.properties, required this.styles, this.onCheckbox});

  final List<Property> properties;
  final EditorStyles styles;

  /// Sets a checkbox property; null when the note can't be edited.
  final void Function(Property property, bool value)? onCheckbox;

  @override
  Widget build(BuildContext context) {
    final e = styles;
    return LayoutBuilder(
      builder: (context, constraints) {
        final keyWidth = math.min(150.0, constraints.maxWidth * 0.36);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in properties)
              Padding(
                padding: EdgeInsets.symmetric(vertical: e.gap / 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: keyWidth, child: _key(p)),
                    SizedBox(width: e.gap),
                    Expanded(child: _value(p)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _key(Property p) {
    final e = styles;
    final style = e.body.copyWith(color: e.dim);
    return Row(
      children: [
        Icon(propertyIcon(p), size: (style.fontSize ?? 17) * 0.85, color: e.dim),
        SizedBox(width: e.gap / 2),
        Flexible(
          child: Text(p.key, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }

  Widget _value(Property p) {
    final e = styles;
    final body = e.body;
    return switch (p.value) {
      CheckboxValue(:final value) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: FCheckbox(
          semanticsLabel: p.key,
          value: value,
          enabled: onCheckbox != null,
          onChange: (checked) => onCheckbox?.call(p, checked),
        ),
      ),
      ListValue(:final items) when items.isNotEmpty => IgnorePointer(
        // Taps go to the editor: they open the YAML.
        child: Wrap(
          spacing: e.gap / 2,
          runSpacing: e.gap / 2,
          // forui's outline badges; a link in one takes the link colour.
          children: [
            for (final item in items)
              FBadge(variant: .outline, child: _plain(isTags(p) ? tagText(item) : item, const TextStyle())),
          ],
        ),
      ),
      ListValue() || NullValue() => Text('Empty', style: body.copyWith(color: e.dim)),
      NumberValue(:final value) => Text(numberText(value), style: body),
      DateValue(:final date) => Text(date.iso, style: body),
      DateTimeValue(:final text) => Text(text.replaceFirst('T', ' '), style: body),
      TextValue(:final text) => _plain(text, body),
    };
  }

  /// A value's text: a wikilink as its alias or name in the link colour, a URL in it too.
  Widget _plain(String text, TextStyle style) {
    if (_wikilink.firstMatch(text.trim()) case final m?) {
      return Text(m[3] ?? m[1]!, style: style.copyWith(color: styles.link));
    }
    final url = text.startsWith('http://') || text.startsWith('https://');
    return Text(text, style: url ? style.copyWith(color: styles.link) : style);
  }

  static final _wikilink = RegExp(r'^\[\[([^\]|#]+)(#[^\]|]*)?(?:\|([^\]]+))?\]\]$');
}

/// Whether [p] holds the note's tags.
bool isTags(Property p) => const {'tags', 'tag'}.contains(p.key.toLowerCase());

/// A tag as the note shows it, with its `#`.
String tagText(String tag) => tag.startsWith('#') ? tag : '#$tag';

/// A number without a needless `.0`.
String numberText(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// The icon of a property's type (Obsidian's: tags, aliases, then by value).
IconData propertyIcon(Property p) => switch (p.key.toLowerCase()) {
  'tags' || 'tag' => FLucideIcons.tags,
  'aliases' || 'alias' => FLucideIcons.forward,
  'cssclasses' || 'cssclass' => FLucideIcons.paintbrush,
  _ => switch (p.value) {
    ListValue() => FLucideIcons.list,
    NumberValue() => FLucideIcons.binary,
    CheckboxValue() => FLucideIcons.squareCheck,
    DateValue() => FLucideIcons.calendar,
    DateTimeValue() => FLucideIcons.clock,
    NullValue() || TextValue() => FLucideIcons.text,
  },
};

/// The edit that sets checkbox [p] to [value] in [text] (the note): its value after the
/// colon, replaced; null when the entry has no plain `true`/`false` there.
({int from, int to, String insert})? checkboxEdit(String text, Property p, bool value) {
  final entry = p.range.of(text);
  final colon = entry.indexOf(':');
  if (colon < 0) return null;
  final match = RegExp(r'^\s*(true|false)\b', caseSensitive: false).firstMatch(entry.substring(colon + 1));
  if (match == null) return null;
  final from = p.range.start + colon + 1 + match.start + match[0]!.length - match[1]!.length;
  return (from: from, to: from + match[1]!.length, insert: value ? 'true' : 'false');
}
