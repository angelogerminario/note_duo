import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import 'pdf_reader.dart';

/// "Page 14 of 64": a number typed goes there.
class PdfPageField extends StatefulWidget {
  const PdfPageField({super.key, required this.reader, required this.count, this.onPicked});

  final PdfReader reader;
  final int count;
  final VoidCallback? onPicked;

  @override
  State<PdfPageField> createState() => _PdfPageFieldState();
}

class _PdfPageFieldState extends State<PdfPageField> {
  final _text = TextEditingController(), _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.reader.addListener(_say);
    _focus.addListener(_focused);
    _say();
  }

  @override
  void didUpdateWidget(PdfPageField old) {
    super.didUpdateWidget(old);
    if (old.reader == widget.reader) return;
    old.reader.removeListener(_say);
    widget.reader.addListener(_say);
    _say();
  }

  @override
  void dispose() {
    widget.reader.removeListener(_say);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _say() {
    if (!_focus.hasFocus) _text.text = '${widget.reader.page + 1}';
  }

  void _focused() {
    if (!_focus.hasFocus) return _say();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
  }

  void _go() {
    final page = int.tryParse(_text.text);
    _focus.unfocus();
    if (page == null || widget.count == 0) return;
    widget.reader.go(page.clamp(1, widget.count) - 1);
    widget.onPicked?.call();
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: context.tokens.gap,
    children: [
      Text('Page', style: context.text.mutedSm),
      SizedBox(
        width: 64 * context.tokens.scaling,
        child: FTextField(
          control: .managed(controller: _text),
          focusNode: _focus,
          size: .sm,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          textInputAction: TextInputAction.go,
          onSubmit: (_) => _go(),
        ),
      ),
      Text('of ${widget.count}', style: context.text.mutedSm),
    ],
  );
}
