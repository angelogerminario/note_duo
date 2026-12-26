import 'package:duo_ui/duo_ui.dart' show FTextField;
import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';

import '../../ink/canvas_palette.dart';

/// The field an arrow's label or a group's name is typed in, over the arrow's middle or the
/// group's name (CANVAS.md §3). Return or a tap elsewhere ends it ([onDone]); the board keeps
/// its text.
class LabelField extends StatefulWidget {
  const LabelField({
    super.key,
    required this.controller,
    required this.palette,
    required this.onDone,
    this.group = false,
  });

  final TextEditingController controller;

  /// A group's name: left-aligned, like the name it covers.
  final bool group;
  final CanvasPalette palette;
  final VoidCallback onDone;

  @override
  State<LabelField> createState() => _LabelFieldState();
}

class _LabelFieldState extends State<LabelField> {
  final _focus = FocusNode(debugLabel: 'arrow label');

  @override
  void initState() {
    super.initState();
    widget.controller.selection = TextSelection(baseOffset: 0, extentOffset: widget.controller.text.length);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: widget.palette.board,
    child: FTextField(
      key: const ValueKey('canvas-label-field'),
      control: .managed(controller: widget.controller),
      focusNode: _focus,
      autofocus: true,
      hint: widget.group ? 'Group name' : 'Label',
      textAlign: widget.group ? TextAlign.start : TextAlign.center,
      textInputAction: TextInputAction.done,
      onSubmit: (_) => widget.onDone(),
    ),
  );
}
