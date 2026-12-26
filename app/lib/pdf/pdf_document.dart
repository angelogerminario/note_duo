import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:pdf_ink/pdf_ink.dart';
import 'package:sync/sync.dart' show IncomingResult;
import 'package:vault/vault.dart';

import '../services/services.dart';
import '../workspace/workspace.dart';
import 'pdf_engine.dart';

/// One undo step: each page it changed, its strokes before and after.
typedef PdfStep = Map<int, (List<PdfInk>, List<PdfInk>)>;

/// A PDF open to write on (docs/formats/PDF.md): its pages, the app's strokes on each (read
/// as the pages come into view), undo and redo, and the save, 1.5 s after the last change, at
/// a close and before a sync. One per PDF, shared by the tabs showing it. When the file
/// changes elsewhere it is read again and the strokes not saved yet go onto it.
class PdfDocument extends ChangeNotifier with SaveFailures implements OpenDocument {
  PdfDocument({required this.vault, required this.path, required PdfSource source, required this.readOnly})
    : _source = source {
    _changes = vault.changes.where((c) => vaultChangeTouches(c, path)).listen((_) => unawaited(_checkDisk()));
  }

  final Vault vault;
  @override
  final VaultPath path;

  /// The vault can't be written (a folder picked in Files).
  final bool readOnly;
  final PdfSource _source;
  late final StreamSubscription<VaultChange> _changes;

  static const saveDelay = Duration(milliseconds: 1500);

  /// Bumps when the file is read again: drawn pages are drawn again.
  int get generation => _generation;
  int _generation = 0;

  /// Why the PDF can't be shown any more (it changed elsewhere into something unreadable).
  PdfProblem? get problem => _problem;
  PdfProblem? _problem;

  bool _closed = false, _disposed = false, _reloading = false, _gone = false;

  Float64List get sizes => _source.sizes;
  int get pageCount => sizes.length ~/ 2;
  (double, double) pageSize(int page) => (sizes[2 * page], sizes[2 * page + 1]);
  PdfSource get source => _source;

  /// Whether strokes can be written: a writable PDF in a vault that can be written.
  bool get canEdit => !readOnly && !_gone && !_closed && _problem == null && _source.writable;

  /// Strokes as in the file, and as shown, per page read.
  final _saved = <int, List<PdfInk>>{}, _ink = <int, List<PdfInk>>{};
  final _loading = <int>{};

  /// Page [page]'s strokes; null until read ([want] reads them).
  List<PdfInk>? inkOn(int page) => _ink[page];

  /// Reads page [page]'s strokes, once.
  void want(int page) {
    if (_ink.containsKey(page) || _loading.contains(page) || _closed || _reloading) return;
    if (page < 0 || page >= pageCount) return;
    _loading.add(page);
    final generation = _generation;
    unawaited(() async {
      PdfPageInk? read;
      try {
        read = await _source.pageInk(page);
      } on Object {
        read = null;
      }
      if (generation != _generation || _closed) return;
      _loading.remove(page);
      final ink = read?.ink ?? const <PdfInk>[];
      _saved[page] = ink;
      _ink[page] = ink;
      _notify();
    }());
  }

  // MARK: Changes and undo

  final _undo = <PdfStep>[], _redo = <PdfStep>[];

  /// The pages' strokes as a gesture (the eraser, a move) began.
  Map<int, List<PdfInk>>? _before;

  bool get canUndo => _undo.isNotEmpty && canEdit && _before == null;
  bool get canRedo => _redo.isNotEmpty && canEdit && _before == null;
  bool get isInteracting => _before != null;

  /// [pages] (page → its strokes now) as one undo step.
  void change(Map<int, List<PdfInk>> pages) {
    if (!canEdit || pages.isEmpty) return;
    final step = <int, (List<PdfInk>, List<PdfInk>)>{};
    for (final MapEntry(key: page, value: ink) in pages.entries) {
      final before = _ink[page];
      if (before == null) continue;
      step[page] = (before, ink);
      _ink[page] = ink;
    }
    _record(step);
  }

  /// A gesture's start: [update]s until [end] are one undo step.
  void begin() {
    if (canEdit) _before = {};
  }

  void update(int page, List<PdfInk> ink) {
    final before = _before, now = _ink[page];
    if (before == null || now == null) return;
    before.putIfAbsent(page, () => now);
    _ink[page] = ink;
    _notify();
  }

  void end({required bool commit}) {
    final before = _before;
    _before = null;
    if (before == null) return;
    if (!commit) {
      _ink.addAll(before);
      return _notify();
    }
    _record({
      for (final MapEntry(key: page, value: ink) in before.entries)
        if (!identical(ink, _ink[page])) page: (ink, _ink[page]!),
    });
  }

  void _record(PdfStep step) {
    if (step.isEmpty) return _notify();
    _undo.add(step);
    if (_undo.length > 200) _undo.removeAt(0);
    _redo.clear();
    _changed();
  }

  void undo() {
    if (!canUndo) return;
    final step = _undo.removeLast();
    _redo.add(step);
    for (final MapEntry(key: page, value: (before, _)) in step.entries) {
      _ink[page] = before;
    }
    _changed();
  }

  void redo() {
    if (!canRedo) return;
    final step = _redo.removeLast();
    _undo.add(step);
    for (final MapEntry(key: page, value: (_, after)) in step.entries) {
      _ink[page] = after;
    }
    _changed();
  }

  // MARK: Saving

  Timer? _timer;
  Future<void>? _saving;

  void _changed() {
    _notify();
    _timer?.cancel();
    _timer = Timer(saveDelay, () => unawaited(flush()));
  }

  @override
  bool get unsaved => !_gone && !readOnly && _problem == null && hasUnsavedChanges;

  /// Whether some strokes aren't in the file yet.
  bool get hasUnsavedChanges => _ink.entries.any((e) => !identical(e.value, _saved[e.key]));

  @override
  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    for (var saving = _saving; saving != null; saving = _saving) {
      await saving;
    }
    if (_gone || _problem != null || readOnly) return;
    final changes = <int, PdfPageChange>{}, now = <int, List<PdfInk>>{};
    for (final MapEntry(key: page, value: ink) in _ink.entries) {
      final saved = _saved[page];
      if (saved == null || identical(saved, ink)) continue;
      now[page] = ink;
      if (inkChange(saved, ink) case final change?) changes[page] = change;
    }
    if (now.isEmpty) {
      if (saveWorked()) _notify();
      return;
    }
    final done = Completer<void>();
    _saving = done.future;
    try {
      if (changes.isNotEmpty) await _source.save(changes);
      _saved.addAll(now);
      saveWorked();
      _notify();
    } on Object catch (error, stack) {
      if (error is VaultFileChanged || error is PdfChangedOnDisk) {
        _saving = null;
        done.complete();
        return _reload();
      }
      saveFailed(error, stack);
      _notify();
    } finally {
      if (!done.isCompleted) {
        _saving = null;
        done.complete();
      }
    }
  }

  // MARK: Changes from elsewhere

  Future<void> _checkDisk() async {
    if (_closed || _reloading) return;
    for (var saving = _saving; saving != null; saving = _saving) {
      await saving;
    }
    if (_closed || !await _source.changedOnDisk()) return;
    await _reload();
  }

  /// The file read again; the strokes written since the last save go onto it.
  Future<void> _reload() async {
    if (_closed || _reloading) return;
    _reloading = true;
    _timer?.cancel();
    _before = null;
    try {
      final problem = await _source.reopen();
      _generation++;
      _loading.clear();
      if (problem != null) {
        _problem = problem;
        return;
      }
      final saved = <int, List<PdfInk>>{}, ink = <int, List<PdfInk>>{};
      for (final MapEntry(key: page, value: now) in _ink.entries) {
        if (page >= pageCount) continue;
        final fresh = (await _source.pageInk(page))?.ink ?? const <PdfInk>[];
        saved[page] = fresh;
        final before = _saved[page];
        ink[page] = before == null || identical(before, now) ? fresh : rebaseInk(before, now, fresh);
      }
      _saved
        ..clear()
        ..addAll(saved);
      _ink
        ..clear()
        ..addAll(ink);
      // The steps were about strokes that may have changed.
      _undo.clear();
      _redo.clear();
    } finally {
      _reloading = false;
      _notify();
    }
    if (hasUnsavedChanges) _changed();
  }

  // MARK: OpenDocument

  @override
  String? get openText => null;

  @override
  Future<bool> replaceText(String text) async => false;

  /// A PDF isn't text: the sync merges the file, and the document reads it again.
  @override
  Future<IncomingResult> takeIncoming({
    required String? base,
    required String incoming,
    required String device,
  }) async => IncomingResult.notOpen;

  @override
  void deletedRemotely(String device) {
    _gone = true;
    _timer?.cancel();
    _notify();
  }

  /// Saves what's left, then lets the file go.
  Future<void> close() async {
    if (_closed) return;
    await flush();
    _closed = true;
    unawaited(_changes.cancel()); // not awaited: a test's fake time never completes it
    await _source.close();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}

final _random = math.Random.secure();

/// A new stroke's id: `nd-` and 10 base-36 characters (PDF.md).
String newInkId() {
  const digits = '0123456789abcdefghijklmnopqrstuvwxyz';
  return PdfInk.idPrefix +
      String.fromCharCodes([for (var i = 0; i < 10; i++) digits.codeUnitAt(_random.nextInt(36))]);
}
