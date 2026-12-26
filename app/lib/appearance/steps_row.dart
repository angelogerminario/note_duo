import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// A setting of a few steps: on a phone ([compact]) one line with a menu, in a window all the steps at
/// the row's end. Keys: [id], `<id>-<index>` on a step (in the menu, once it is open).
class StepsRow<T> extends StatelessWidget with FTileMixin {
  const StepsRow({
    super.key,
    required this.compact,
    required this.id,
    required this.icon,
    required this.title,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });

  final bool compact;
  final String id, title;
  final IconData icon;
  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => compact
      ? SettingsChoice<T>(
          id: id,
          icon: icon,
          title: title,
          value: value,
          values: values,
          label: label,
          onChanged: onChanged,
        )
      : SegmentChoice<T>(
          id: id,
          icon: icon,
          title: title,
          value: value,
          values: values,
          label: label,
          onChanged: onChanged,
        );
}
