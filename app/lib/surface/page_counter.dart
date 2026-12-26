import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// ‹ 3 of 12 ›, as buttons of a page's bottom bar: the page (a folder's picture) before and after. A click on the number makes it a small
/// field: a number typed goes there.
class PageCounter extends StatefulWidget {
  const PageCounter({
    super.key,
    required this.page,
    required this.count,
    required this.onPage,
    this.name = 'Page',
  });

  /// From 0.
  final int page, count;
  final ValueChanged<int> onPage;

  /// What is counted, in the buttons' labels.
  final String name;

  static const _step = 40.0;

  /// The number's room, for as many digits as the last page has.
  static double _numberOf(int count) => 44.0 + 16 * ('$count'.length - 1) + (count < 10 ? 8 : 0);

  static double widthOf(int count) => 2 * _step + _numberOf(count);

  @override
  State<PageCounter> createState() => _PageCounterState();
}

class _PageCounterState extends State<PageCounter> {
  final _text = TextEditingController(), _focus = FocusNode(debugLabel: 'page number');
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_left);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _left() {
    if (!_focus.hasFocus && _typing) setState(() => _typing = false);
  }

  void _type() {
    final now = '${widget.page + 1}';
    _text.value = TextEditingValue(
      text: now,
      selection: TextSelection(baseOffset: 0, extentOffset: now.length),
    );
    setState(() => _typing = true);
    // Asked for here: `autofocus` leaves the keyboard with a view that has it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _go() {
    final page = int.tryParse(_text.text);
    _back();
    if (page != null) widget.onPage(page.clamp(1, widget.count) - 1);
  }

  /// The keyboard to the view under it again: its keys turn the pages.
  void _back() {
    final view = Focus.maybeOf(context, createDependency: false);
    view == null ? _focus.unfocus() : view.requestFocus();
  }

  Widget _step(int by) {
    final to = widget.page + by;
    return ToolbarButton(
      key: Key(by < 0 ? 'page-previous' : 'page-next'),
      label: '${by < 0 ? 'Previous' : 'Next'} ${widget.name}',
      width: PageCounter._step,
      onPress: to < 0 || to >= widget.count ? null : () => widget.onPage(to),
      icon: Icon(by < 0 ? FLucideIcons.chevronLeft : FLucideIcons.chevronRight),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      _step(-1),
      if (_typing)
        SizedBox(width: PageCounter._numberOf(widget.count), height: 32, child: _field(context))
      else
        ToolbarButton(
          key: const Key('page-number'),
          label: '${widget.name} ${widget.page + 1} of ${widget.count}',
          width: PageCounter._numberOf(widget.count),
          onPress: _type,
          icon: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${widget.page + 1}', style: context.text.sm.medium),
                TextSpan(text: ' of ${widget.count}', style: context.text.mutedSm),
              ],
            ),
            maxLines: 1,
            style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
          ),
        ),
      _step(1),
    ],
  );

  Widget _field(BuildContext context) => CallbackShortcuts(
    bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
    child: FTextField(
      key: const Key('page-field'),
      control: .managed(controller: _text),
      focusNode: _focus,
      size: .sm,
      textAlign: TextAlign.center,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      textInputAction: TextInputAction.go,
      style: const .delta(
        constraints: BoxConstraints(),
        contentPadding: .value(EdgeInsets.symmetric(horizontal: 4, vertical: 4)),
      ),
      onTapOutside: (_) => _focus.unfocus(),
      onSubmit: (_) => _go(),
    ),
  );
}
