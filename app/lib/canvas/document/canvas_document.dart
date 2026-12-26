import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:sync/sync.dart' show IncomingResult;
import 'package:vault/vault.dart';

import '../../services/file_work.dart';
import '../../services/open_documents.dart';
import '../../services/save_failures.dart';
import 'canvas_incoming.dart';

/// Canvases from this many UTF-16 code units are decoded in a worker isolate (a big drawing
/// shouldn't cost the UI a frame).
const int decodeInIsolateFrom = 256 * 1024;

/// Reads a `.canvas` file's text; null when it isn't JSON Canvas.
Future<CanvasDoc?> decodeCanvasText(String text) async {
  try {
    return text.length < decodeInIsolateFrom ? CanvasDoc.decode(text) : await _decodeInIsolate(text);
  } on FormatException {
    return null;
  }
}

/// Top level: the closure takes only the text to the isolate.
Future<CanvasDoc> _decodeInIsolate(String text) => Isolate.run(() => CanvasDoc.decode(text));

/// An open canvas (CANVAS.md): the board ([doc]), its undo history, the debounced save and the
/// vault's changes to its file. One per canvas, shared by every tab showing it
/// (`canvasDocumentProvider`).
///
/// A gesture changes the board through [begin] / [update] / [end] (one undo step, saved when
/// it ends); a command through [apply]. A change from elsewhere merges with unsaved changes
/// (canvasIncoming), clears the history, and waits for a gesture in progress to end. The
/// file's reads and writes go one at a time, and a save never writes over a change it hasn't
/// seen.
class CanvasDocument extends ChangeNotifier with SaveFailures implements OpenDocument {
  CanvasDocument({
    required this.vault,
    required VaultPath path,
    required String text,
    required CanvasDoc? doc,
    this.readOnly = false,
    this.saveDelay = const Duration(milliseconds: 600),
  }) : _path = path,
       _saved = text,
       _doc = doc,
       _savedDoc = doc {
    _changes = vault.changes.listen(_vaultChanged);
  }

  final Vault vault;
  final bool readOnly;
  final Duration saveDelay;
  final history = CanvasHistory();
  VaultPath _path;
  CanvasDoc? _doc;
  late final StreamSubscription<VaultChange> _changes;

  /// What the file holds, and the board it reads as (null: not known, the board differs).
  String _saved;
  CanvasDoc? _savedDoc;

  /// The board before the gesture in progress.
  CanvasDoc? _start;
  bool _reloadAfterGesture = false;
  bool _missing = false;
  bool _closed = false;
  late final _file = FileWork(vault, delay: saveDelay, save: flush);

  @override
  VaultPath get path => _path;

  /// The board; null while the file isn't JSON Canvas (the page says so).
  CanvasDoc? get doc => _doc;

  /// The file was deleted (or moved away by someone else) while open.
  bool get isMissing => _missing;

  bool get canEdit => !readOnly && !_missing && !_closed && _doc != null;
  bool get isDirty => _doc != null && !identical(_doc, _savedDoc);

  @override
  bool get unsaved => !readOnly && !_missing && isDirty;

  bool get canUndo => canEdit && _start == null && history.canUndo;
  bool get canRedo => canEdit && _start == null && history.canRedo;

  /// A gesture (a drag, a card's text being edited) is changing the board.
  bool get isInteracting => _start != null;

  /// While a recording goes on (`CanvasRecordings`), when in it: strokes drawn and text cards
  /// typed meanwhile keep it (CANVAS.md §4 "Recordings"). Null: none.
  RecordedAt? Function()? recordingClock;

  /// When in the recording going on, if one is.
  RecordedAt? get recordingNow => recordingClock?.call();

  // MARK: Edits

  /// [change] of the board as one undo step; false when it changes nothing. On a paper canvas
  /// a page is added in the same step when something reaches the last one.
  bool apply(CanvasDoc Function(CanvasDoc doc) change) {
    final doc = _doc;
    if (!canEdit || doc == null || _start != null) return false;
    final next = change(doc).grown();
    if (identical(next, doc) || next == doc) return false;
    history.record(doc);
    _doc = next;
    _changed();
    return true;
  }

  /// [change] of what the app derives from the board (handwriting's text), saved but not an
  /// undo step; false when it changes nothing or a gesture is changing the board.
  bool amend(CanvasDoc Function(CanvasDoc doc) change) {
    final doc = _doc;
    if (!canEdit || doc == null || _start != null) return false;
    final next = change(doc);
    if (identical(next, doc) || next == doc) return false;
    _doc = next;
    _changed();
    return true;
  }

  /// A gesture starts (a drag, a resize): its updates are one undo step.
  void begin() {
    if (canEdit) _start ??= _doc;
  }

  /// The board as the gesture has it now; saved when it ends, or after a pause with [save]
  /// (a card's text being typed: the gesture lasts minutes).
  void update(CanvasDoc next, {bool save = false}) {
    if (_start == null || !canEdit) return;
    _doc = next.grown();
    if (save) _file.saveSoon();
    notifyListeners();
  }

  void end() {
    final start = _start;
    _start = null;
    if (start != null && !identical(start, _doc) && start != _doc) {
      history.record(start);
      _changed();
    }
    _afterGesture();
  }

  /// The gesture is undone (a second finger turned it into a pinch).
  void cancel() {
    final start = _start;
    _start = null;
    if (start != null && !identical(start, _doc)) {
      _doc = start;
      if (isDirty) _file.saveSoon(); // saved during the gesture (the app left): as it was again
      notifyListeners();
    }
    _afterGesture();
  }

  void undo() => _step(history.undo);

  void redo() => _step(history.redo);

  void _step(CanvasDoc? Function(CanvasDoc current) step) {
    final doc = _doc;
    if (!canEdit || doc == null || _start != null) return;
    final next = step(doc);
    if (next == null) return;
    _doc = next;
    _changed();
  }

  void _changed() {
    _file.saveSoon();
    notifyListeners();
  }

  void _afterGesture() {
    if (!_reloadAfterGesture) return;
    _reloadAfterGesture = false;
    unawaited(reload());
  }

  // MARK: Saving

  /// Writes the board now if it has unsaved changes (also before a git commit and before the
  /// vault closes).
  @override
  Future<void> flush() {
    _file.dontSave();
    return _file.queue(_flush);
  }

  Future<void> _flush() async {
    final doc = _doc;
    if (!unsaved || doc == null) {
      if (saveWorked() && !_closed) notifyListeners();
      return;
    }
    // The file changed since it was last read (a sync's checkout, another app) and the news
    // hasn't arrived: take the change first rather than write over it.
    final onDisk = await _file.read(_path);
    if (onDisk != null && onDisk != _saved) {
      if (_closed) {
        // Closing: merged unseen; their version kept as a copy where both changed the same.
        final merged = await canvasIncomingOf(doc, base: _saved, theirs: onDisk);
        if (merged == null) return; // theirs isn't a canvas: the file stays as it is
        if (merged.conflict) await _file.keepCopy(_path, onDisk);
        await _write(merged.doc);
        return;
      }
      final readable = await _takeFile(onDisk);
      if (!readable && !_closed) {
        // Never written over: told, so what was drawn here isn't lost unseen.
        saveFailed(const FormatException('The file isn’t a canvas any more'), StackTrace.current);
        notifyListeners();
      }
      // Not taken (a gesture in progress, a change meanwhile): it is, later, then saved.
      if (_saved != onDisk) return;
    }
    final current = _doc;
    if (isDirty && current != null) await _write(current);
  }

  /// Whether [doc] is in the file now; a failure stays in [saveError] (the changes stay), unless
  /// someone else writes the file then ([tell] false).
  Future<bool> _write(CanvasDoc doc, {bool tell = true}) async {
    var written = false;
    try {
      final text = await encodeCanvasOf(doc);
      await vault.writeText(_path, text);
      _saved = text;
      if (identical(_doc, doc)) _savedDoc = doc;
      saveWorked();
      written = true;
    } on Object catch (error, stack) {
      if (tell) saveFailed(error, stack);
    }
    if (!_closed) notifyListeners();
    return written;
  }

  /// Stops following the file and saves what is left; the future completes with the save.
  Future<void> close() {
    _start = null;
    final last = flush();
    _closed = true;
    unawaited(_changes.cancel());
    return last;
  }

  @override
  void dispose() {
    if (!_closed) unawaited(close());
    super.dispose();
  }

  // MARK: The file changing elsewhere

  /// Reads the file again (one read at a time) and takes or merges what changed.
  Future<void> reload() => _file.queue(() async {
    final String text;
    try {
      text = await vault.readText(_path);
    } on VaultNotFound {
      if (!_closed && !_missing) {
        _missing = true;
        notifyListeners();
      }
      return;
    } on VaultException {
      return;
    }
    await _takeFile(text);
  });

  /// Takes [text], read from the file (after the gesture in progress). False when it isn't a
  /// canvas: the board stays as it is.
  Future<bool> _takeFile(String text) async {
    if (_closed || (text == _saved && !_missing)) return true;
    if (_start != null) {
      _reloadAfterGesture = true;
      return true;
    }
    final ours = _doc;
    final CanvasDoc? next;
    var conflict = false;
    if (ours == null || !isDirty) {
      next = await decodeCanvasText(text);
      if (next == null && ours != null) return false;
    } else {
      final merged = await canvasIncomingOf(ours, base: _saved, theirs: text);
      if (merged == null) return false;
      (next, conflict) = (merged.doc, merged.conflict);
    }
    if (_closed) return true;
    if (!identical(_doc, ours) || _start != null) {
      // Changed meanwhile: merge again from what it is now (after this read).
      unawaited(reload());
      return true;
    }
    final dirty = ours != null && isDirty;
    _missing = false;
    _saved = text;
    _doc = next;
    _savedDoc = dirty ? null : next;
    history.clear();
    if (dirty) _file.saveSoon();
    if (conflict) unawaited(_file.keepCopy(_path, text));
    notifyListeners();
    return true;
  }

  void _vaultChanged(VaultChange change) {
    if (_closed) return;
    switch (change) {
      case VaultCreated(path: final p) || VaultModified(path: final p) when p == _path:
        unawaited(reload());
      case VaultMoved(:final from, :final to) when from == _path:
        _path = to;
        notifyListeners();
      case VaultMoved(:final to) when to == _path:
        unawaited(reload());
      case VaultDeleted(path: final p) when p == _path:
        unawaited(reload());
      case VaultRescanNeeded():
        unawaited(reload());
      default:
    }
  }

  // MARK: A git sync (OpenDocument)

  /// The file is what counts (the sync reads it).
  @override
  String? get openText => null;

  /// Another device's version merged card by card with the unsaved changes, in memory, then
  /// written: the checkout leaves the file alone. During a gesture the file route instead (the
  /// board takes it when the gesture ends).
  @override
  Future<IncomingResult> takeIncoming({
    required String? base,
    required String incoming,
    required String device,
  }) => _file.queue(() async {
    if (_closed || readOnly || _missing || _doc == null || _start != null) return IncomingResult.notOpen;
    // A change from another app not taken yet comes first.
    final onDisk = await _file.read(_path);
    if (onDisk != null && onDisk != _saved) {
      await _takeFile(onDisk);
      if (_saved != onDisk) return IncomingResult.notOpen;
    }
    CanvasDoc? ours;
    CanvasIncoming? merged;
    while (!_closed && _start == null && _doc != null && !identical(_doc, ours)) {
      ours = _doc; // changed while a big canvas merged: again
      merged = await canvasIncomingOf(ours!, base: base, theirs: incoming);
      if (merged == null) return IncomingResult.notOpen; // not a canvas: the file merge decides
    }
    if (merged == null || _closed || _start != null || !identical(_doc, ours)) return IncomingResult.notOpen;
    _doc = merged.doc;
    history.clear();
    notifyListeners();
    if (!await _write(merged.doc, tell: false)) {
      _file.saveSoon();
      return IncomingResult.notOpen; // the checkout writes the file; the board follows it
    }
    return merged.conflict ? IncomingResult.conflicted : IncomingResult.merged;
  });

  /// A restored version: the board becomes it (no undo past it) and is saved. The file refusing it,
  /// the board is as it was and the caller, who writes the file instead, tells.
  @override
  Future<bool> replaceText(String text) => _file.queue(() async {
    final next = await decodeCanvasText(text);
    if (next == null || !canEdit || _start != null) return false;
    final was = _doc;
    _doc = next;
    notifyListeners();
    final written = await _write(next, tell: false);
    if (written) {
      history.clear();
    } else if (identical(_doc, next)) {
      _doc = was;
    }
    if (!_closed) notifyListeners();
    return written;
  });

  @override
  void deletedRemotely(String device) {
    if (_closed || _missing) return;
    _missing = true;
    notifyListeners();
  }
}
