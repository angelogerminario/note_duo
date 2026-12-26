import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';

import '../model/editor_doc.dart';
import '../model/text_sel.dart';
import '../model/whole_text_change.dart';

/// What the keyboard bridge needs from the editor.
abstract interface class ImeHost {
  EditorDoc get doc;

  /// A change typed on the keyboard, in note offsets. Returns true when the note now differs
  /// from what the keyboard has (a rule rewrote it).
  bool keyboardChange(int from, int to, String insert, TextSel after, {required bool composing});
  void keyboardSelection(TextSel selection);
  void floatingCursor(RawFloatingCursorPoint point);
  void performSelector(String selector);
  void keyboardClosed();

  /// The keyboard's look: the app's theme, not the system's.
  Brightness get keyboardAppearance;
}

/// One keyboard connection for the whole note (internal EDITOR §3, CodeMirror's EditContextManager).
///
/// The keyboard holds a window of the note's source around the caret: the whole note when it is
/// small, else ±[_margin] re-centred when the caret gets near an edge. Deltas from the keyboard
/// go to the editor; the editor's state is pushed back only when it differs from the
/// keyboard's (a rule rewrote a change, the caret moved) and never while the IME is composing.
class ImeBridge with TextInputClient, DeltaTextInputClient {
  ImeBridge(this.host);
  final ImeHost host;

  static const _wholeNoteLimit = 20000;
  static const _margin = 8000;
  static const _minMargin = 1000;

  TextInputConnection? _connection;
  TextEditingValue _value = TextEditingValue.empty; // what the keyboard has
  int _from = 0; // window start in the note
  int setEditingStateCount = 0; // for tests and the stats line

  bool get attached => _connection?.attached ?? false;

  /// Whether the keyboard's window holds all of [selection].
  bool covers(TextSel selection) => selection.start >= _from && selection.end <= _from + _value.text.length;
  bool get composing => _value.composing.isValid && !_value.composing.isCollapsed;

  /// Whether the next key is the input method's (the next letter, a pick among the candidates): on
  /// Linux keys come to the app first, and the input method gets those it leaves alone.
  bool get wantsKeys => composing && defaultTargetPlatform == TargetPlatform.linux;

  /// The IME's composing range in note offsets, if any.
  TextSel? get composingRange =>
      composing ? TextSel(_from + _value.composing.start, _from + _value.composing.end) : null;

  /// The look the keyboard was last given.
  Brightness? _appearance;

  TextInputConfiguration _config() => TextInputConfiguration(
    inputType: TextInputType.multiline,
    inputAction: TextInputAction.newline,
    // Linux's deltas can be wrong: one deleting around the caret (Vietnamese and other input methods)
    // puts the whole text in once more, one composing over a selection leaves the selection out
    // (fl_text_input_handler.cc). It sends its whole text instead: updateEditingValue.
    enableDeltaModel: defaultTargetPlatform != TargetPlatform.linux,
    autocorrect: true,
    enableSuggestions: true,
    textCapitalization: TextCapitalization.sentences,
    smartDashesType: SmartDashesType.disabled,
    smartQuotesType: SmartQuotesType.disabled,
    keyboardAppearance: _appearance = host.keyboardAppearance,
  );

  void attach() {
    if (attached) return _connection!.show();
    _connection = TextInput.attach(this, _config());
    _connection!.show();
    _value = TextEditingValue.empty;
    sync();
  }

  /// The theme changed with the keyboard up: it changes its look too.
  void appearanceChanged() {
    if (attached && host.keyboardAppearance != _appearance) _connection!.updateConfig(_config());
  }

  void detach() {
    _connection?.close();
    _connection = null;
    _value = _value.copyWith(composing: TextRange.empty); // what it was composing stays as typed
  }

  /// Pushes the note's window and selection to the keyboard if they differ from its state.
  void sync() {
    if (!attached || composing) return;
    final doc = host.doc;
    final (from, to) = _window(doc);
    final text = doc.text.substring(from, to);
    TextSelection local(TextSel s) => TextSelection(
      baseOffset: (s.anchor - from).clamp(0, text.length),
      extentOffset: (s.head - from).clamp(0, text.length),
    );
    final value = TextEditingValue(text: text, selection: local(doc.selection));
    if (from == _from && value.text == _value.text && value.selection == _value.selection) return;
    _from = from;
    _value = value;
    setEditingStateCount++;
    _connection!.setEditingState(value);
  }

  (int, int) _window(EditorDoc doc) {
    final length = doc.text.length;
    if (length <= _wholeNoteLimit) return (0, length);
    final head = doc.selection.head;
    var from = _from;
    var to = (from + 2 * _margin).clamp(0, length);
    final keep =
        from <= head && (head - from >= _minMargin || from == 0) && (to - head >= _minMargin || to == length);
    if (!keep) {
      from = _lineStart(doc.text, (head - _margin).clamp(0, length));
      to = (from + 2 * _margin).clamp(0, length);
    }
    return (from, _lineStart(doc.text, to, end: true));
  }

  int _lineStart(String text, int offset, {bool end = false}) {
    if (offset <= 0 || offset >= text.length) return offset.clamp(0, text.length);
    if (end) {
      final nl = text.indexOf('\n', offset);
      return nl < 0 ? text.length : nl + 1;
    }
    return text.lastIndexOf('\n', offset - 1) + 1;
  }

  /// Reports where the text is on screen (for the candidate bar, autocorrect, Scribble).
  void geometry({required Size size, required Matrix4 transform, Rect? caret, Rect? composing}) {
    if (!attached) return;
    _connection!.setEditableSizeAndTransform(size, transform);
    if (caret != null) _connection!.setCaretRect(caret);
    _connection!.setComposingRect(composing ?? caret ?? Rect.zero);
  }

  TextSel _toNote(TextSelection s) => TextSel(_from + s.baseOffset, _from + s.extentOffset);

  /// Windows' engine tells the first letter an IME composes over a selection as an insertion at
  /// the selection's start, though it has deleted the selection (engine: `ComposeChangeHook` reads
  /// the range before `AddText`). No other insertion comes with something selected.
  TextEditingDelta _overSelection(TextEditingDelta delta) {
    final selected = _value.selection;
    if (delta is! TextEditingDeltaInsertion ||
        !_isComposing(delta.composing) ||
        !selected.isValid ||
        selected.isCollapsed ||
        delta.insertionOffset != selected.start) {
      return delta;
    }
    return TextEditingDeltaReplacement(
      oldText: delta.oldText,
      replacementText: delta.textInserted,
      replacedRange: TextRange(start: selected.start, end: selected.end),
      selection: delta.selection,
      composing: delta.composing,
    );
  }

  bool _isComposing(TextRange r) => r.isValid && !r.isCollapsed;

  // MARK: DeltaTextInputClient

  @override
  void updateEditingValueWithDeltas(List<TextEditingDelta> deltas) {
    var mustSync = false;
    for (final told in deltas) {
      final delta = _overSelection(told);
      _value = delta.apply(_value);
      final after = _toNote(delta.selection);
      final composing = _isComposing(delta.composing);
      switch (delta) {
        case TextEditingDeltaInsertion(:final insertionOffset, :final textInserted):
          final at = _from + insertionOffset;
          mustSync |= host.keyboardChange(at, at, textInserted, after, composing: composing);
        case TextEditingDeltaDeletion(:final deletedRange):
          mustSync |= host.keyboardChange(
            _from + deletedRange.start,
            _from + deletedRange.end,
            '',
            after,
            composing: composing,
          );
        case TextEditingDeltaReplacement(:final replacedRange, :final replacementText):
          mustSync |= host.keyboardChange(
            _from + replacedRange.start,
            _from + replacedRange.end,
            replacementText,
            after,
            composing: composing,
          );
        case TextEditingDeltaNonTextUpdate():
          host.keyboardSelection(after);
      }
    }
    if (mustSync || !composing) sync();
  }

  /// The keyboard's whole text (Linux, tests): turned into the one replacement it is.
  @override
  void updateEditingValue(TextEditingValue value) {
    final old = _value, wasComposing = composing;
    _value = value;
    final after = _toNote(value.selection);
    var mustSync = false;
    if (old.text == value.text) {
      host.keyboardSelection(after);
    } else {
      final (:range, :text) = wholeTextChange(old, value);
      // What was composed taken back before the word (or the accented letter) comes in its place:
      // no Backspace, whose rules would take the closing one of a pair along.
      final takenBack = wasComposing && text.isEmpty && range == old.composing;
      mustSync = host.keyboardChange(
        _from + range.start,
        _from + range.end,
        text,
        after,
        composing: composing || takenBack,
      );
    }
    if (mustSync || !composing) sync();
  }

  @override
  TextEditingValue? get currentTextEditingValue => _value;

  @override
  AutofillScope? get currentAutofillScope => null;

  @override
  void performAction(TextInputAction action) {}

  @override
  void performPrivateCommand(String action, Map<String, dynamic> data) {}

  @override
  void updateFloatingCursor(RawFloatingCursorPoint point) => host.floatingCursor(point);

  @override
  void showAutocorrectionPromptRect(int start, int end) {}

  @override
  void connectionClosed() {
    _connection = null;
    host.keyboardClosed();
  }

  @override
  void performSelector(String selectorName) => host.performSelector(selectorName);
}
