import 'package:flutter/services.dart'
    show LogicalKeyboardKey, TextCapitalization, TextInputAction, TextInputType;
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../design/design.dart';
import 'card_sections.dart';

/// A card as written on the sheet: its words and the section it goes to (`place`: the section's
/// place in the deck, null for one the deck doesn't have yet).
typedef WrittenCard = ({String? section, int? place, String front, String back});

/// What an open sheet holds: opened again with it, nothing typed is lost.
typedef _Draft = ({List<String?> sections, int picked, String front, String back});

/// New Card, a sheet on a phone and a window with room: a real card whose halves are its question
/// and its answer (Markdown), the deck's [sections] above it with [picked] chosen, or [newSection]
/// (one to be made with its first card). Add ([onSave], ⌘↩) leaves it open, emptied, for the next
/// card. Closed with words not added, by a swipe or a tap beside it, it asks whether they go; if
/// not, it opens again with them.
Future<void> openNewCard(
  BuildContext context, {
  required List<String?> sections,
  required int picked,
  String? newSection,
  required ValueChanged<WrittenCard> onSave,
}) {
  final known = sections.length;
  final all = [...sections];
  var at = picked;
  if (newSection != null) {
    at = all.lastIndexOf(newSection);
    if (at < 0) {
      all.add(newSection);
      at = all.length - 1;
    }
  }
  return _open(
    context,
    title: 'New Card',
    draft: (sections: all, picked: at, front: '', back: ''),
    known: known,
    onSave: onSave,
  );
}

/// Edit Card: the same sheet with [card]'s words; Save closes it.
Future<void> openCard(BuildContext context, Flashcard card, {required ValueChanged<WrittenCard> onSave}) =>
    _open(
      context,
      title: 'Edit Card',
      draft: (sections: [card.section], picked: 0, front: card.front, back: card.back),
      known: 1,
      card: card,
      onSave: onSave,
    );

Future<void> _open(
  BuildContext context, {
  required String title,
  required _Draft draft,
  required int known,
  Flashcard? card,
  required ValueChanged<WrittenCard> onSave,
}) => openDraftPanel<_Draft>(
  context,
  title: title,
  id: 'card',
  question: card == null ? 'Discard this card?' : 'Discard your changes?',
  draft: draft,
  builder: (shown, left) =>
      _CardSheet(title: title, draft: shown, known: known, card: card, left: left, onSave: onSave),
);

class _CardSheet extends StatefulWidget {
  const _CardSheet({
    required this.title,
    required this.draft,
    required this.known,
    required this.card,
    required this.left,
    required this.onSave,
  });

  final String title;
  final _Draft draft;

  /// How many of the draft's sections the deck had: the ones after them are new.
  final int known;

  /// The card edited, null for a new one.
  final Flashcard? card;
  final DraftLeft<_Draft> left;
  final ValueChanged<WrittenCard> onSave;

  @override
  State<_CardSheet> createState() => _CardSheetState();
}

class _CardSheetState extends State<_CardSheet> {
  late final _sections = [...widget.draft.sections];
  late var _picked = widget.draft.picked;
  late final _front = TextEditingController(text: widget.draft.front);
  late final _back = TextEditingController(text: widget.draft.back);
  final _frontFocus = FocusNode(), _backFocus = FocusNode();

  bool get _isNew => widget.card == null;

  @override
  void initState() {
    super.initState();
    _front.addListener(() => setState(() {}));
    widget.left.unsaved = () =>
        _unsaved ? (sections: _sections, picked: _picked, front: _front.text, back: _back.text) : null;
  }

  @override
  void dispose() {
    final last = widget.left.unsaved?.call();
    widget.left.unsaved = () => last;
    _front.dispose();
    _back.dispose();
    _frontFocus.dispose();
    _backFocus.dispose();
    super.dispose();
  }

  /// Whether closing now would lose something: words of a new card, any change to an old one.
  bool get _unsaved => switch (widget.card) {
    final card? => _front.text != card.front || _back.text != card.back,
    null => _front.text.trim().isNotEmpty || _back.text.trim().isNotEmpty,
  };

  /// Closed on purpose: saved, or let go.
  void _close() {
    widget.left.unsaved = null;
    (PanelScope.maybeOf(context)?.close ?? () => Navigator.of(context).pop())();
  }

  void _cancel(BuildContext button) => _unsaved
      ? askAtCancel(button, discard: _isNew ? 'Discard Card' : 'Discard Changes', onDiscard: _close)
      : _close();

  /// Saves; a new card's sheet stays, emptied, for the next one.
  void _save([BuildContext? _]) {
    if (_front.text.trim().isEmpty) return;
    widget.onSave((
      section: _sections[_picked],
      place: _picked < widget.known ? _picked : null,
      front: _front.text,
      back: _back.text,
    ));
    if (!_isNew) return _close();
    context.theme.hapticFeedback.selectionClick().ignore();
    _front.clear();
    _back.clear();
    _frontFocus.requestFocus();
  }

  Future<void> _newSection() async {
    final name = await askName(context, title: 'New Section');
    if (name == null || !mounted) return;
    setState(() {
      _picked = _sections.lastIndexOf(name);
      if (_picked >= 0) return;
      _sections.add(name);
      _picked = _sections.length - 1;
    });
    _frontFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): _save,
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
      },
      child: SingleChildScrollView(
        padding: EdgeInsets.all(pad),
        child: Column(
          key: const Key('card-sheet'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelTitle(
              widget.title,
              cancel: PanelAction('Cancel', _cancel, key: const Key('card-close')),
              done: PanelAction(
                _isNew ? 'Add' : 'Save',
                _front.text.trim().isEmpty ? null : _save,
                key: const Key('card-save'),
              ),
            ),
            if (_isNew) ...[
              CardSections(
                sections: _sections,
                picked: _picked,
                onPick: (i) => setState(() => _picked = i),
                onNew: _newSection,
              ),
              SizedBox(height: pad),
            ],
            FCard(
              builder: (context, _, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Half(
                    label: 'Question',
                    fieldKey: const Key('card-front'),
                    controller: _front,
                    focus: _frontFocus,
                    autofocus: _isNew,
                    onNext: _backFocus.requestFocus,
                  ),
                  const FDivider(style: .delta(padding: .value(EdgeInsets.zero))),
                  _Half(
                    label: 'Answer',
                    fieldKey: const Key('card-back'),
                    controller: _back,
                    focus: _backFocus,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Half of the card: [label] small at its top and the words in the middle, large, growing with
/// them. A tap anywhere on it types there. [onNext]: one line's worth of text, however long, whose
/// Return goes on (the question: a callout's title); else Return is a new line.
class _Half extends StatelessWidget {
  const _Half({
    required this.label,
    required this.fieldKey,
    required this.controller,
    required this.focus,
    this.autofocus = false,
    this.onNext,
  });

  final String label;
  final Key fieldKey;
  final TextEditingController controller;
  final FocusNode focus;
  final bool autofocus;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, s = context.tokens.scaling;
    final size = context.text.lg.fontSize;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: focus.requestFocus,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: 120 * s),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: gap * 2, vertical: gap * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              ExcludeSemantics(child: Text(label, style: context.text.mutedXs)),
              Semantics(
                label: label,
                child: FTextField(
                  key: fieldKey,
                  control: .managed(controller: controller),
                  focusNode: focus,
                  autofocus: autofocus,
                  textAlign: TextAlign.center,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: null,
                  keyboardType: onNext == null ? TextInputType.multiline : TextInputType.text,
                  textInputAction: onNext == null ? TextInputAction.newline : TextInputAction.next,
                  onSubmit: onNext == null ? null : (_) => onNext!(),
                  style: bareField(context, size: size),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
