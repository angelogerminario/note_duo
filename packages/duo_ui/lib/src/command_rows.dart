import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'command_dialog.dart';
import 'plain_groups.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'whole_rows.dart';

/// A group: its label, then its rows, in [columns] read across.
class CommandRows extends StatelessWidget {
  const CommandRows({
    super.key,
    required this.group,
    required this.start,
    required this.active,
    required this.anchor,
    required this.columns,
    required this.onPress,
    this.labelInset,
    this.ruled = false,
  });

  final CommandGroup group;
  final int start, active, columns;
  final GlobalKey anchor;
  final ValueChanged<CommandEntry> onPress;

  /// The label's, from the rows' side; null: the dialog's own.
  final double? labelInset;

  /// Lines between the rows (a phone's page).
  final bool ruled;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    Widget rows(int column) => ItemGroup(
      divider: ruled ? .full : .none,
      children: [
        for (final (i, entry) in group.entries.indexed)
          if (i % columns == column)
            _Row(
              anchor: start + i == active ? anchor : null,
              entry: entry,
              active: start + i == active,
              onPress: () => onPress(entry),
            ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap / 2,
      children: [
        if (group.label case final label?)
          Padding(
            padding: EdgeInsetsDirectional.only(start: labelInset ?? gap),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.mutedXs.medium,
            ),
          ),
        if (columns == 1)
          rows(0)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++)
                Expanded(child: c < group.entries.length ? rows(c) : const SizedBox.shrink()),
            ],
          ),
      ],
    );
  }
}

/// A row; the active one is filled (forui's selected item) and keeps [anchor] so ↑ ↓ can
/// scroll it into view.
class _Row extends StatelessWidget with FItemMixin {
  const _Row({required this.anchor, required this.entry, required this.active, required this.onPress});

  final GlobalKey? anchor;
  final CommandEntry entry;
  final bool active;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) => KeyedSubtree(
    key: anchor,
    child: WholeRow(
      child: FItem(
        key: entry.key,
        variant: entry.destructive ? .destructive : .primary,
        selected: active,
        prefix: Icon(entry.icon),
        title: entry.title,
        subtitle: entry.subtitle,
        details: entry.details,
        onPress: onPress,
      ),
    ),
  );
}
