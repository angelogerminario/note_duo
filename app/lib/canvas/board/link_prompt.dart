import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/services.dart' show TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';

import 'board_adds.dart';

/// Asks for a web address (a web card); null when cancelled.
Future<String?> askForLink(BuildContext context) =>
    showAppDialog<String>(context: context, builder: (_) => const _LinkDialog());

class _LinkDialog extends StatefulWidget {
  const _LinkDialog();

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  final _field = TextEditingController();

  String? get _url => normalizedUrl(_field.text);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _done() {
    final url = _url;
    if (url != null) Navigator.of(context).pop(url);
  }

  @override
  Widget build(BuildContext context) => AppDialog(
    key: const Key('link-dialog'),
    title: const Text('Add Web Page'),
    body: FTextField(
      key: const Key('link-field'),
      control: .managed(controller: _field, onChange: (_) => setState(() {})),
      autofocus: true,
      hint: 'https://',
      keyboardType: TextInputType.url,
      autocorrect: false,
      textInputAction: TextInputAction.done,
      onSubmit: (_) => _done(),
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(
        key: const Key('link-confirm'),
        label: 'Add',
        primary: true,
        onPress: _url == null ? null : _done,
      ),
    ],
  );
}
