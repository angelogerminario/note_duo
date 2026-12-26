import 'package:flutter/services.dart' show LogicalKeyboardKey, TextCapitalization;
import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// Add Card, or Edit Card with [text]: the card's Markdown, as many lines as it needs, on the same
/// kind of sheet as a flashcard's. [onSave] gets it (⌘↩ too); it can't be saved while it is empty.
/// Closed with words not saved, it asks whether they go.
Future<void> openBoardCard(BuildContext context, {String? text, required ValueChanged<String> onSave}) {
  final title = text == null ? 'Add Card' : 'Edit Card';
  return openDraftPanel<String>(
    context,
    title: title,
    id: 'board-card',
    question: text == null ? 'Discard this card?' : 'Discard your changes?',
    draft: text ?? '',
    builder: (shown, left) => _CardSheet(title: title, was: text, shown: shown, left: left, onSave: onSave),
  );
}

class _CardSheet extends StatefulWidget {
  const _CardSheet({
    required this.title,
    required this.was,
    required this.shown,
    required this.left,
    required this.onSave,
  });

  final String title;

  /// The card edited, null for a new one.
  final String? was;
  final String shown;
  final DraftLeft<String> left;
  final ValueChanged<String> onSave;

  @override
  State<_CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<_CardSheet> {
  late final _text = TextEditingController(text: widget.shown);
  final _focus = FocusNode(debugLabel: 'board card');

  bool get _unsaved => _text.text.trim() != (widget.was ?? '').trim();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    widget.left.unsaved = () => _unsaved ? _text.text : null;
  }

  @override
  void dispose() {
    final last = widget.left.unsaved?.call();
    widget.left.unsaved = () => last;
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Closed on purpose: saved, or let go.
  void _close() {
    widget.left.unsaved = null;
    (PanelScope.maybeOf(context)?.close ?? () => Navigator.of(context).pop())();
  }

  void _cancel(BuildContext button) => _unsaved
      ? askAtCancel(
          button,
          discard: widget.was == null ? 'Discard Card' : 'Discard Changes',
          onDiscard: _close,
        )
      : _close();

  void _save([BuildContext? _]) {
    final text = _text.text;
    if (text.trim().isEmpty) return;
    _close();
    widget.onSave(text);
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, s = context.tokens.scaling;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.all(context.tokens.padding),
        child: Column(
          key: const Key('board-card-sheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelTitle(
              widget.title,
              cancel: PanelAction('Cancel', _cancel, key: const Key('board-cancel')),
              done: PanelAction(
                widget.was == null ? 'Add' : 'Save',
                _text.text.trim().isEmpty ? null : _save,
                key: const Key('board-save'),
              ),
            ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _focus.requestFocus,
              child: FCard(
                builder: (context, _, _) => ConstrainedBox(
                  constraints: BoxConstraints(minHeight: 160 * s),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: gap * 2, vertical: gap),
                    child: Semantics(
                      label: 'Card',
                      child: FTextField.multiline(
                        key: const Key('board-text'),
                        control: .managed(controller: _text),
                        focusNode: _focus,
                        autofocus: true,
                        textCapitalization: TextCapitalization.sentences,
                        minLines: 1,
                        maxLines: null,
                        style: bareField(context),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
