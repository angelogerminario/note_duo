import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'app_dialog.dart';
import 'color_pad.dart';
import 'tokens.dart';

/// Asks for a colour ([title]: Accent Color, Background): the pad ([ColorPad]) and its hex
/// code, [initial] in both. The colour, opaque; null when cancelled. With [onReset] a Default
/// button gives the theme's back (the dialog closes with null).
Future<Color?> pickColor(
  BuildContext context, {
  required String title,
  required Color initial,
  VoidCallback? onReset,
}) => showAppDialog<Color>(
  context: context,
  builder: (_) => _ColorDialog(title: title, initial: initial, onReset: onReset),
);

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({required this.title, required this.initial, required this.onReset});

  final String title;
  final Color initial;
  final VoidCallback? onReset;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late var _hsv = HSVColor.fromColor(widget.initial.withValues(alpha: 1));
  late final _hex = TextEditingController(text: hexOf(widget.initial));

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _moved(HSVColor hsv) => setState(() {
    _hsv = hsv;
    _hex.text = hexOf(hsv.toColor());
  });

  void _typed(String text) {
    if (parseHex(text) case final rgb?) setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | rgb)));
  }

  @override
  Widget build(BuildContext context) {
    final color = _hsv.toColor();
    final gap = context.tokens.gap;
    return AppDialog(
      title: Text(widget.title),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          ColorPad(key: const Key('color-dialog-pad'), color: _hsv, onChanged: _moved),
          Row(
            spacing: gap,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: context.theme.style.borderRadius.md,
                  border: Border.all(color: context.theme.colors.border),
                ),
              ),
              Expanded(
                child: FTextField(
                  key: const Key('color-dialog-hex'),
                  control: .managed(controller: _hex, onChange: (v) => _typed(v.text)),
                  hint: '#RRGGBB',
                  textInputAction: TextInputAction.done,
                  onSubmit: (_) => Navigator.of(context).pop(color),
                ),
              ),
            ],
          ),
        ],
      ),
      actions: [
        if (widget.onReset case final reset?)
          DialogButton(
            key: const Key('color-dialog-reset'),
            label: 'Default',
            onPress: () {
              reset();
              Navigator.of(context).pop();
            },
          ),
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('color-dialog-done'),
          label: 'Done',
          primary: true,
          onPress: () => Navigator.of(context).pop(color),
        ),
      ],
    );
  }
}
