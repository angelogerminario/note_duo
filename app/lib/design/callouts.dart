import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// How a callout type looks: Obsidian's Lucide icon and the theme's color for it (internal DESIGN §5).
typedef CalloutStyle = ({IconData icon, Color color});

/// The kind callout [type] looks like (case-insensitive; its other names too): a `callout.<kind>`
/// colour of the theme. Unknown types look like `note`.
String calloutKind(String type) => switch (type.toLowerCase()) {
  'abstract' || 'summary' || 'tldr' => 'abstract',
  'info' => 'info',
  'todo' => 'todo',
  'tip' || 'hint' || 'important' => 'tip',
  'success' || 'check' || 'done' => 'success',
  'question' || 'help' || 'faq' => 'question',
  'warning' || 'caution' || 'attention' => 'warning',
  'failure' || 'fail' || 'missing' => 'failure',
  'danger' || 'error' => 'danger',
  'bug' => 'bug',
  'example' => 'example',
  'quote' || 'cite' => 'quote',
  _ => 'note',
};

/// The style of callout [type].
CalloutStyle calloutStyle(String type, NamedColors colors) {
  final kind = calloutKind(type);
  return (
    icon: switch (kind) {
      'abstract' => FLucideIcons.clipboardList,
      'info' => FLucideIcons.info,
      'todo' => FLucideIcons.circleCheck,
      'tip' => FLucideIcons.flame,
      'success' => FLucideIcons.check,
      'question' => FLucideIcons.circleHelp,
      'warning' => FLucideIcons.triangleAlert,
      'failure' => FLucideIcons.x,
      'danger' => FLucideIcons.zap,
      'bug' => FLucideIcons.bug,
      'example' => FLucideIcons.list,
      'quote' => FLucideIcons.quote,
      _ => FLucideIcons.pencil,
    },
    color: colors.callout(kind),
  );
}

/// A JSON Canvas color: presets `"1"`…`"6"` (red, orange, yellow, green, cyan, purple) or
/// `#RRGGBB`. null when unset or not a color.
Color? canvasColor(String? value, NamedColors colors) {
  if (value == null || value.isEmpty) return null;
  if (value.length == 1) return '123456'.contains(value) ? colors.canvas(int.parse(value)) : null;
  if (value.length != 7 || !value.startsWith('#')) return null;
  final rgb = int.tryParse(value.substring(1), radix: 16);
  return rgb == null ? null : Color(0xFF000000 | rgb);
}
