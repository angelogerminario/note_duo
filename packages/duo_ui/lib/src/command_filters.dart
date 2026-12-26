import 'package:flutter/widgets.dart';

import 'command_dialog.dart';
import 'pick_pill.dart';
import 'text_styles.dart';
import 'tokens.dart';
import 'touch.dart';

/// All, then each kind with how many there are: a tap (or Tab) shows only those.
class CommandFilterRow extends StatelessWidget {
  const CommandFilterRow({
    super.key,
    required this.filters,
    required this.picked,
    required this.onPick,
    this.edge,
    this.says = true,
  });

  final List<({CommandFilter filter, int count})> filters;
  final String? picked;
  final ValueChanged<String?> onPick;

  /// From the sides to the first and the last; null: the dialog's own.
  final double? edge;

  /// Whether it says that Tab goes through them, on a computer: not where they are narrow.
  final bool says;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.only(bottom: tokens.gap),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: edge ?? tokens.gap),
              child: Row(
                spacing: tokens.gap / 2,
                children: [
                  _chip(context, null, 'All', null),
                  for (final (:filter, :count) in filters)
                    _chip(
                      context,
                      filter.id,
                      filter.label,
                      count >= filter.cap ? '${filter.cap}+' : '$count',
                    ),
                ],
              ),
            ),
          ),
          if (says && !context.isTouch)
            Padding(
              padding: EdgeInsetsDirectional.only(end: tokens.gap * 1.5),
              child: Text('Tab switches', style: context.text.mutedXs),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, String? id, String label, String? count) {
    return PickPill(
      key: Key('command-filter-${id ?? 'all'}'),
      label: label,
      count: count,
      picked: id == picked,
      onPress: () => onPick(id),
    );
  }
}
