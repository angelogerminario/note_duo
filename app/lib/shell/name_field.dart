import 'dart:async';

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoAdaptiveTextSelectionToolbar, cupertinoTextSelectionHandleControls;
import 'package:duo_ui/duo_ui.dart' show DuoTokensContext, FBuildContext, FTappable, TouchContext;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../features/library/library_operations.dart' show runFileAction, showFileError;
import '../services/services.dart';
import '../workspace/workspace.dart';

/// A page's name, renamed in place (internal 1167): a phone's large title, the
/// header's last crumb. Tap (click) it to type; Return or leaving it renames the file as the
/// title menu's Rename does (links follow), Escape or an empty name puts the name back. A new
/// note's ([nameEditProvider]) takes the focus at once with "Untitled" selected: typing names
/// it, leaving keeps it. Only words in a read-only vault. On one line (the crumb) it is words until tapped, cut short where they don't fit, its name then
/// selected.
class NameField extends ConsumerStatefulWidget {
  const NameField({super.key, required this.path, this.style, this.maxLines});

  final VaultPath path;

  /// Its words' look (else the surrounding text's).
  final TextStyle? style;

  /// null: it wraps (a phone's title); 1: one line as wide as the name (the header's crumb).
  final int? maxLines;

  @override
  ConsumerState<NameField> createState() => _NameFieldState();
}

class _NameFieldState extends ConsumerState<NameField>
    implements TextSelectionGestureDetectorBuilderDelegate {
  late final _text = TextEditingController(text: widget.path.stem);
  final _focus = FocusNode(debugLabel: 'name');
  late final _gestures = TextSelectionGestureDetectorBuilder(delegate: this);
  bool _handles = false;

  /// One line's: a field (else its words), from a tap until it is left.
  bool _editing = false;

  /// Focused, what is typed not written yet: a page closed meanwhile writes it (internal 1947).
  bool _unsaved = false;
  NoteActions? _actions;
  late BuildContext _app;

  @override
  final editableTextKey = GlobalKey<EditableTextState>();

  @override
  bool get forcePressEnabled => false;

  @override
  bool get selectionEnabled => true;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) _unsaved = true;
      if (_focus.hasFocus || !mounted) return;
      if (_editing) setState(() => _editing = false);
      _commit();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeAsk());
  }

  @override
  void didUpdateWidget(NameField old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      // Another note in its place while its name was typed.
      if (_unsaved) unawaited(_commitClosed(_actions, _app, old.path, _text.text.trim()));
      _unsaved = _focus.hasFocus;
      _text.text = widget.path.stem;
      WidgetsBinding.instance.addPostFrameCallback((_) => _takeAsk());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = Navigator.of(context, rootNavigator: true).context;
  }

  @override
  void dispose() {
    if (_unsaved) unawaited(_commitClosed(_actions, _app, widget.path, _text.text.trim()));
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Asked for (a new note): focused, its name selected.
  void _takeAsk() {
    if (mounted && ref.read(nameEditProvider.notifier).take(widget.path)) _edit();
  }

  /// Focused, its name selected (one line's: made a field first).
  void _edit() {
    if (widget.maxLines == 1 && !_editing) {
      setState(() => _editing = true);
      WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
      return;
    }
    if (!mounted) return;
    _focus.requestFocus();
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
  }

  /// [_commit] for a page that is gone (the back button closes it before the focus leaves).
  static Future<void> _commitClosed(
    NoteActions? actions,
    BuildContext app,
    VaultPath was,
    String name,
  ) async {
    if (actions == null || !actions.canWrite || name.isEmpty || name == was.stem) return;
    try {
      if (await actions.session.vault.exists(was)) await actions.rename(was, name);
    } on Object catch (e) {
      if (app.mounted) showFileError(app, describeFileError(e));
    }
  }

  /// The name typed, written: the file renamed (an error says why and the name comes back).
  Future<void> _commit() async {
    _unsaved = false;
    final name = _text.text.trim(), was = widget.path;
    if (name.isEmpty || name == was.stem) {
      _text.text = was.stem;
      return;
    }
    final now = await runFileAction(context, ref, (a) => a.rename(was, name));
    if (now == null && mounted && !_focus.hasFocus) _text.text = widget.path.stem;
  }

  void _cancel() {
    _text.text = widget.path.stem;
    _focus.unfocus();
  }

  /// As forui's (Flutter's) text field shows them: after a hold, or on a selection with words.
  void _selectionChanged(TextSelection selection, SelectionChangedCause? cause) {
    final show = switch (cause) {
      _ when !_gestures.shouldShowSelectionToolbar => false,
      SelectionChangedCause.keyboard => false,
      SelectionChangedCause.longPress || SelectionChangedCause.stylusHandwriting => true,
      _ => _text.text.isNotEmpty,
    };
    if (show != _handles) setState(() => _handles = show);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(nameEditProvider, (_, asked) {
      if (asked == widget.path) _takeAsk();
    });
    final style = widget.style ?? DefaultTextStyle.of(context).style;
    _actions = ref.watch(noteActionsProvider);
    final writable = _actions?.canWrite ?? false;
    if (!writable) {
      return Text(
        widget.path.stem,
        style: style,
        maxLines: widget.maxLines,
        overflow: widget.maxLines == null ? null : .ellipsis,
      );
    }
    if (widget.maxLines == 1 && !_editing) {
      return FTappable(
        onPress: _edit,
        child: Text(widget.path.stem, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
      );
    }
    final colors = context.theme.colors;
    final touch = context.isTouch;
    Widget field = EditableText(
      key: editableTextKey,
      controller: _text,
      focusNode: _focus,
      style: style,
      maxLines: widget.maxLines,
      cursorColor: colors.primary,
      backgroundCursorColor: colors.mutedForeground,
      selectionColor: context.tokens.selection,
      keyboardAppearance: colors.brightness,
      textInputAction: TextInputAction.done,
      inputFormatters: [FilteringTextInputFormatter.deny(RegExp('[\r\n]'))],
      rendererIgnoresPointer: true,
      showSelectionHandles: _handles,
      selectionControls: touch ? cupertinoTextSelectionHandleControls : null,
      contextMenuBuilder: (context, state) =>
          CupertinoAdaptiveTextSelectionToolbar.editableText(editableTextState: state),
      onSelectionChanged: _selectionChanged,
      onSubmitted: (_) => _focus.unfocus(),
    );
    // One line: as wide as the name (at least a tap's room), in the header's path.
    if (widget.maxLines == 1) {
      field = ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44),
        child: IntrinsicWidth(child: field),
      );
    }
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _cancel},
      child: _gestures.buildGestureDetector(behavior: HitTestBehavior.translucent, child: field),
    );
  }
}
