import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// Add Lane, or Rename Lane with [title]. [onSave] gets the name; Save is off while it is
/// empty.
Future<void> showLaneDialog(
  BuildContext context, {
  String? title,
  required void Function(String title) onSave,
}) => showAppDialog<void>(
  context: context,
  builder: (_) => _LaneDialog(
    title: title == null ? 'Add Lane' : 'Rename Lane',
    action: title == null ? 'Add' : 'Rename',
    text: title ?? '',
    onSave: onSave,
  ),
);

/// Delete [title] and its [cards] cards? (none: no question, [onDelete] at once).
void confirmDeleteLane(BuildContext context, String title, int cards, VoidCallback onDelete) {
  if (cards == 0) return onDelete();
  showAppDialog<void>(
    context: context,
    builder: (dialog) => AppDialog(
      key: const Key('board-lane-delete-dialog'),
      title: Text('Delete “$title”?'),
      body: Text(
        cards == 1
            ? 'This also deletes its card. You can undo this.'
            : 'This also deletes its $cards cards. You can undo this.',
      ),
      actions: [
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('board-lane-delete-confirm'),
          label: 'Delete Lane',
          destructive: true,
          onPress: () {
            Navigator.of(dialog).pop();
            onDelete();
          },
        ),
      ],
    ),
  );
}

class _LaneDialog extends StatefulWidget {
  const _LaneDialog({
    required this.title,
    required this.action,
    required this.text,
    required this.onSave,
  });

  final String title, action, text;

  final void Function(String text) onSave;

  @override
  State<_LaneDialog> createState() => _LaneDialogState();
}

class _LaneDialogState extends State<_LaneDialog> {
  late final _text = TextEditingController(text: widget.text)..addListener(_changed);

  void _changed() => setState(() {});

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    if (_text.text.trim().isEmpty) return;
    Navigator.of(context).pop();
    widget.onSave(_text.text);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    key: const Key('board-lane-dialog'),
    title: Text(widget.title),
    body: FTextField(
            key: const Key('board-text'),
            control: .managed(controller: _text),
            autofocus: true,
            hint: 'Name',
            textInputAction: TextInputAction.done,
            onSubmit: (_) => _save(),
          ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(
        key: const Key('board-save'),
        label: widget.action,
        primary: true,
        onPress: _text.text.trim().isEmpty ? null : _save,
      ),
    ],
  );
}
