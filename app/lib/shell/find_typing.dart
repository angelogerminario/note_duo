import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../design/design.dart';
import '../workspace/workspace.dart';

/// The field of find in the page, the same in a phone's bar and in the side panel: what is typed goes
/// to [find]; asked for (⌘F, again too) it takes the focus, its text selected; ↵ goes to the next match
/// and keeps the field (⇧↵ the previous), esc closes.
mixin FindTyping<W extends StatefulWidget> on State<W> {
  PageFind get find;

  late final TextEditingController _text = TextEditingController(text: find.query)
    ..addListener(() => find.search(_text.text));
  final _focus = FocusNode(debugLabel: 'page-find');

  @override
  void initState() {
    super.initState();
    find.addListener(_changed);
    _changed();
  }

  @override
  void dispose() {
    find.removeListener(_changed);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (!find.isOpen && _text.text.isNotEmpty) _text.clear();
    if (!find.takeFocusRequest()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _focus.requestFocus();
      _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    });
  }

  void closeFind() {
    _focus.unfocus();
    find.close();
  }

  Widget findField({bool bare = false, Widget? suffix}) => SearchBox(
    key: const Key('page-find-field'),
    control: .managed(controller: _text),
    focusNode: _focus,
    bare: bare,
    clearable: false,
    suffix: suffix,
    hint: 'Find in page',
    // ↵ steps on and keeps the field (and the keyboard).
    onEditingComplete: find.next,
  );

  /// [child] with the field's keys.
  Widget findKeys(Widget child) => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.enter, shift: true): find.previous,
      const SingleActivator(LogicalKeyboardKey.escape): closeFind,
    },
    child: child,
  );
}
