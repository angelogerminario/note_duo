import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'app_switch.dart';
import 'plain_groups.dart';
import 'status_labels.dart';
import 'text_styles.dart';
import 'tokens.dart';

// Settings rows (internal FORUI L14): forui's tile groups and tiles. A row that is a tile
// ([SettingsLink], [SettingsValue], [SettingsSwitch], [SettingsChoice], [SettingsLater],
// [SettingsText], or a widget that builds one and says so with forui's `FTileMixin`) goes in a
// section as it is; anything else (a field, a button, a note) sits in a plain tile of its own.

/// A group of Settings rows: forui's tile group, a heading above it, an optional footnote
/// under it, the rows in one frame with a line between them. A row outside a section is a
/// framed tile of its own. [action] sits at the heading's end (Clear in the sync panel).
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key, this.title, this.action, this.footer, required this.children});

  final String? title;
  final Widget? action;
  final String? footer;
  final List<Widget> children;

  /// forui's description is set solid (a line height of 1): a footnote that wraps needs room.
  static const _footnote = TextStyle(height: 1.4);

  @override
  Widget build(BuildContext context) {
    final label = title == null
        ? null
        : action == null
        ? Text(title!)
        : Row(
            children: [
              Expanded(child: Text(title!)),
              action!,
            ],
          );
    if (children.isEmpty) {
      // forui's group draws its frame even with nothing in it: the words only.
      final style = context.theme.tileGroupStyle;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap / 2,
        children: [
          if (label != null) DefaultTextStyle.merge(style: style.labelTextStyle.base, child: label),
          if (footer case final footer?)
            Text(footer, style: style.descriptionTextStyle.base.merge(_footnote)),
        ],
      );
    }
    return TileGroup(
      label: label,
      description: footer == null ? null : Text(footer!, style: _footnote),
      children: [for (final child in children) _SectionRow(child)],
    );
  }
}

/// A section of Settings that isn't rows (a grid of pictures, a strip of cards): [title], [action]
/// and [footer] where a [SettingsSection]'s are, [child] on the page itself between them.
class SettingsBlock extends StatelessWidget {
  const SettingsBlock({super.key, required this.title, this.action, this.footer, required this.child});

  final String title;
  final Widget? action;
  final String? footer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final style = context.theme.tileGroupStyle;
    final gap = context.tokens.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DefaultTextStyle.merge(
          style: style.labelTextStyle.base,
          child: Row(
            children: [
              Expanded(child: Semantics(header: true, child: Text(title))),
              ?action,
            ],
          ),
        ),
        SizedBox(height: action == null ? gap : gap / 2),
        child,
        if (footer case final footer?) ...[
          SizedBox(height: gap),
          Text(footer, style: style.descriptionTextStyle.base.merge(SettingsSection._footnote)),
        ],
      ],
    );
  }
}

/// What a section's heading leads to, at its end (a [SettingsBlock]'s `action`): [label] in the
/// link's colour, [icon] before it or a chevron after it; a finger's room to hit, however small it
/// looks.
class HeadingLink extends StatelessWidget {
  const HeadingLink({super.key, this.icon, required this.label, required this.onPress});

  final IconData? icon;
  final String label;
  final VoidCallback? onPress;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final size = 16 * tokens.scaling;
    return FTappable(
      onPress: onPress,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 36 * tokens.scaling),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: tokens.gap / 4,
          children: [
            if (icon case final icon?) Icon(icon, size: size, color: tokens.link),
            Text(label, style: context.text.sm.copyWith(color: tokens.link)),
            if (icon == null) Icon(FLucideIcons.chevronRight, size: size, color: tokens.link),
          ],
        ),
      ),
    );
  }
}

/// A section's child as a row: as it is when it draws its own tile, else in a plain one.
class _SectionRow extends StatelessWidget with FTileMixin {
  const _SectionRow(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => child is FTileMixin ? child : FTile.raw(child: child);
}

/// A row that opens something (a page of Settings, another panel): a chevron after its value.
class SettingsLink extends StatelessWidget with FTileMixin {
  const SettingsLink({
    super.key,
    this.icon,
    required this.title,
    this.detail,
    this.value,
    this.opensMenu = false,
    required this.onPressed,
  });

  final IconData? icon;
  final String title;
  final String? detail;
  final String? value;

  /// It opens a menu, not a page: two small arrows at its end, as a [SettingsChoice]'s.
  final bool opensMenu;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FTile(
    prefix: icon == null ? null : Icon(icon),
    title: Text(title),
    subtitle: detail == null ? null : Text(detail!),
    details: value == null ? null : Text(value!),
    suffix: Icon(opensMenu ? FLucideIcons.chevronsUpDown : FLucideIcons.chevronRight),
    onPress: onPressed,
  );
}

/// A row that shows a value as text, or [trailing] in its place (a switch, a progress bar, a
/// badge).
class SettingsValue extends StatelessWidget with FTileMixin {
  const SettingsValue({super.key, this.icon, required this.title, this.detail, this.value, this.trailing})
    : assert(value == null || trailing == null);

  final IconData? icon;
  final String title;
  final String? detail;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => FTile(
    prefix: icon == null ? null : Icon(icon),
    title: Text(title),
    subtitle: detail == null ? null : Text(detail!),
    details: value == null ? null : Text(value!),
    suffix: trailing,
  );
}

/// A row with an on/off [value]: forui's switch at its end. Off with [onChanged] null.
class SettingsSwitch extends StatelessWidget with FTileMixin {
  const SettingsSwitch({
    super.key,
    this.switchKey,
    this.icon,
    required this.title,
    this.detail,
    required this.value,
    required this.onChanged,
  });

  /// The switch's own key (tests flip it).
  final Key? switchKey;
  final IconData? icon;
  final String title;
  final String? detail;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => FTile(
    prefix: icon == null ? null : Icon(icon),
    title: Text(title),
    subtitle: detail == null ? null : Text(detail!),
    suffix: AppSwitch(
      key: switchKey,
      inRow: true,
      semanticsLabel: title,
      value: value,
      enabled: onChanged != null,
      onChange: onChanged,
    ),
    onPress: onChanged == null ? null : () => onChanged!(!value),
  );
}

/// A row that picks one of [values]: forui's select menu tile, the choice's [label] at its
/// end, the list in a menu under it (a check on the chosen one, [leading] before each when
/// given). Keys: [id] on the tile, `<id>-<index>` on the menu's rows (`<id>-<itemId(value)>`
/// with [itemId]).
class SettingsChoice<T> extends StatelessWidget with FTileMixin {
  const SettingsChoice({
    super.key,
    required this.id,
    this.icon,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    this.leading,
    this.itemId,
    required this.onChanged,
  });

  final String id;
  final IconData? icon;
  final String title;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final Widget Function(T)? leading;
  final String Function(T)? itemId;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => FSelectMenuTile<T>(
    key: Key(id),
    enabled: onChanged != null,
    prefix: icon == null ? null : Icon(icon),
    title: Text(title),
    details: Text(label(value)),
    selectControl: .lifted(
      value: {value},
      onChange: (chosen) {
        // A tap on another row adds it to the set; one on the chosen row empties it.
        final picked = chosen.difference({value});
        if (picked.isNotEmpty) onChanged?.call(picked.first);
      },
    ),
    menu: [
      for (final (i, item) in values.indexed)
        FSelectTile<T>.suffix(
          key: Key('$id-${itemId?.call(item) ?? i}'),
          prefix: leading?.call(item),
          title: Text(label(item)),
          value: item,
        ),
    ],
  );
}

/// A row of words that may wrap (an event, a file waiting to upload, a commit): [text], a
/// muted [detail] under it, [trailing] at its end (a dismiss button, a Restore button).
/// [maxLines] cuts the text with an ellipsis.
class SettingsText extends StatelessWidget with FTileMixin {
  const SettingsText({super.key, this.icon, required this.text, this.detail, this.trailing, this.maxLines});

  final IconData? icon;
  final String text;
  final String? detail;
  final Widget? trailing;
  final int? maxLines;

  @override
  Widget build(BuildContext context) => FTile.raw(
    prefix: icon == null ? null : Icon(icon),
    child: Row(
      spacing: context.tokens.gap,
      children: [
        Expanded(
          child: _Words(text: text, detail: detail, maxLines: maxLines),
        ),
        ?trailing,
      ],
    ),
  );
}

/// [SettingsText]'s words. forui's tile content cuts its text to one line (its default text
/// style's `maxLines`) and sets it solid (a line height of 1): these wrap, with room.
class _Words extends StatelessWidget {
  const _Words({required this.text, required this.detail, required this.maxLines});

  final String text;
  final String? detail;
  final int? maxLines;

  static const _wrapping = TextStyle(height: 1.4);

  @override
  Widget build(BuildContext context) => DefaultTextStyle(
    style: DefaultTextStyle.of(context).style,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          maxLines: maxLines,
          overflow: maxLines == null ? null : TextOverflow.ellipsis,
          style: _wrapping,
        ),
        if (detail case final detail?) Text(detail, style: context.text.mutedNote.merge(_wrapping)),
      ],
    ),
  );
}

/// A setting still to come: shown so the page has its final shape, marked "Later", not tappable.
class SettingsLater extends StatelessWidget with FTileMixin {
  const SettingsLater({super.key, required this.icon, required this.title, this.detail});

  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) =>
      SettingsValue(icon: icon, title: title, detail: detail, trailing: const LaterBadge());
}
