import 'package:flutter/services.dart' show TextInputAction, TextSelection;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'app_dialog.dart';

/// Asks for a name ([title]: New List, Rename List, New Calendar), [initial] in the field;
/// null when cancelled or left empty. Its button says Add, or Rename with an [initial].
Future<String?> askName(BuildContext context, {required String title, String initial = ''}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _NameDialog(title: title, initial: initial),
    );

/// The dialog owns its field's controller: the field still shows while the dialog leaves.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial});

  final String title, initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.initial.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() {
    final name = _text.text.trim();
    if (name.isNotEmpty) Navigator.of(context).pop(name);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    title: Text(widget.title),
    body: FTextField(
      key: const Key('name-field'),
      control: .managed(controller: _text),
      autofocus: true,
      hint: 'Name',
      textInputAction: TextInputAction.done,
      onSubmit: (_) => _done(),
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(
        key: const Key('name-done'),
        label: widget.initial.isEmpty ? 'Add' : 'Rename',
        primary: true,
        onPress: _done,
      ),
    ],
  );
}
