import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import 'editor_bar.dart';
import 'editor_names.dart';

// The toolbar's menus: what its doors open in a wide window, and Style again in the right click's
// menu. The names, their order and their keys are [EditorName]'s, everywhere the same.

/// What Insert puts in: the likeliest first, then the blocks.
const insertGroups = [
  (
    'Often',
    [
      EditorName.photo,
      EditorName.camera,
      EditorName.table,
      EditorName.date,
      EditorName.link,
      EditorName.noteLink,
      EditorName.tag,
      EditorName.callout,
    ],
  ),
  (
    'Blocks',
    [
      EditorName.codeBlock,
      EditorName.formula,
      EditorName.inlineMath,
      EditorName.diagram,
      EditorName.divider,
      EditorName.newCanvas,
      EditorName.pickCanvas,
      EditorName.embedNote,
    ],
  ),
];

/// The names of [insertGroups]'s [names] this note has: no canvases where none can be made, no camera
/// without one.
List<EditorName> insertsOf(EditorBar bar, List<EditorName> names) {
  final offered = {for (final item in bar.host.slashCatalog()) EditorName.of(item.template)};
  return [
    for (final name in names)
      if (switch (name) {
        EditorName.photo => true,
        EditorName.camera => bar.look.value.canTakePhoto,
        EditorName.tag => true,
        _ => name.command != null || offered.contains(name),
      })
        name,
  ];
}

/// "⌘B"; null without keys.
String? keysOf(EditorName name) => switch (name.keys) {
  final keys? => shortcutLabel(keys),
  null => null,
};

MenuAction _action(EditorBar bar, EditorName name, {TextStyle? style, bool checks = true}) => MenuAction(
  key: ValueKey('toolbar ${name.label}'),
  title: name.label,
  titleStyle: style,
  icon: name.icon,
  shortcut: keysOf(name),
  checked: checks && bar.look.value.lit(name),
  onPress: bar.look.value.can(name) ? () => bar.press(name) : null,
);

/// Text, then the headings, each in its size.
List<FItemGroupMixin> headingMenu(BuildContext context, EditorBar bar) {
  // From a title's size down to the smallest, in even steps.
  final from = context.text.title, to = context.text.xs.fontSize!;
  return [
    FItemGroup(
      children: [
        for (final (i, name) in EditorName.headings.indexed)
          _action(
            bar,
            name,
            style: i == 0
                ? null
                : TextStyle(
                    fontSize: from.fontSize! + (to - from.fontSize!) * (i - 1) / 5,
                    fontWeight: from.fontWeight,
                  ),
          ),
      ],
    ),
  ];
}

List<FItemGroupMixin> listMenu(EditorBar bar) => [
  for (final names in [EditorName.lists.take(4), EditorName.lists.skip(4)])
    FItemGroup(children: [for (final name in names) _action(bar, name)]),
];

List<FItemGroupMixin> styleMenu(EditorBar bar) => [
  FItemGroup(children: [for (final name in EditorName.styles) _action(bar, name)]),
];

/// What a right click on selected words offers first.
List<FItemGroupMixin> wordsMenu(EditorBar bar) {
  final commands = bar.host.commands;
  MenuAction item(String title, IconData icon, LogicalKeyboardKey key, VoidCallback run) => MenuAction(
    title: title,
    icon: icon,
    shortcut: shortcutLabel(mainKey(key)),
    onPress: () {
      if (!bar.host.hasFocus) bar.host.focus();
      run();
    },
  );
  return [
    FItemGroup(
      children: [
        item('Cut', AppIcons.cut, LogicalKeyboardKey.keyX, () => commands.copy(cut: true)),
        item('Copy', AppIcons.copy, LogicalKeyboardKey.keyC, commands.copy),
        item(
          'Paste',
          AppIcons.paste,
          LogicalKeyboardKey.keyV,
          () => unawaited(commands.paste()),
        ),
      ],
    ),
    if (bar.look.value.can(EditorName.bold))
      FItemGroup(
        children: [MenuSubmenu(title: 'Style', icon: FLucideIcons.baseline, submenu: styleMenu(bar))],
      ),
  ];
}

/// Today, Yesterday, Tomorrow.
List<FItemGroupMixin> dateMenu(EditorBar bar, {VoidCallback? then}) => [
  FItemGroup(
    children: [
      for (final item in bar.offered(EditorName.date))
        MenuAction(
          key: ValueKey('toolbar ${item.title}'),
          title: item.title,
          icon: EditorName.date.icon,
          onPress: () {
            bar.insert(item);
            then?.call();
          },
        ),
    ],
  ),
];

/// A callout's kind, "Warning".
String calloutName(SlashItem item) => item.title.replaceFirst('Callout: ', '');

/// Each kind of callout in its colour and icon, as the note draws it.
List<FItemGroupMixin> _calloutMenu(BuildContext context, EditorBar bar) {
  final named = context.tokens.named;
  return [
    FItemGroup(
      children: [
        for (final item in bar.offered(EditorName.callout))
          MenuAction(
            key: ValueKey('toolbar ${item.title}'),
            title: calloutName(item),
            leading: calloutIcon(item, named),
            onPress: () => bar.insert(item),
          ),
      ],
    ),
  ];
}

/// The icon of a callout's kind, in its colour.
Widget calloutIcon(SlashItem item, NamedColors named) {
  final style = calloutStyle(item.template.name ?? 'note', named);
  return Icon(style.icon, color: style.color);
}

List<FItemGroupMixin> insertMenu(BuildContext context, EditorBar bar) {
  FItemMixin item(EditorName name) {
    final submenu = switch (name) {
      _ when !bar.look.value.can(name) => null,
      EditorName.date => dateMenu(bar),
      EditorName.callout => _calloutMenu(context, bar),
      _ => null,
    };
    return submenu == null
        ? _action(bar, name, checks: false)
        : MenuSubmenu(
            key: ValueKey('toolbar ${name.label}'),
            title: name.label,
            icon: name.icon,
            submenu: submenu,
          );
  }

  return [
    for (final (_, names) in insertGroups)
      FItemGroup(children: [for (final name in insertsOf(bar, names)) item(name)]),
  ];
}
