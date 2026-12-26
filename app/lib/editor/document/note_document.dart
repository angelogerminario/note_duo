import 'dart:async';

import 'package:obsidian_md/obsidian_md.dart';
import 'package:sync/sync.dart' show IncomingResult;
import 'package:vault/vault.dart';

import '../../services/file_work.dart';
import '../../services/open_documents.dart';
import '../../services/save_failures.dart';
import 'incoming_text.dart';
import 'text_buffer.dart';

export 'text_buffer.dart';

/// An open note being edited (internal PLAN §5.4): a [TextBuffer] kept in its file, with the debounced
/// save and the vault's changes to the file. One per note, shared by every tab showing it
/// (`noteDocumentProvider`).
///
/// The file's reads and writes go one at a time (a save, a reload, a git sync's merge), and a
/// save never writes over a change it hasn't seen: it takes it first.
///
/// Read-only (a picked folder): the text never changes; the selection still does.
class NoteDocument extends TextBuffer with SaveFailures implements OpenDocument {
  NoteDocument({
    required this.vault,
    required VaultPath path,
    required super.text,
    super.blocks,
    this.readOnly = false,
    this.saveDelay = const Duration(milliseconds: 600),
    super.engine,
  }) : _path = path,
       _saved = text {
    _changes = vault.changes.listen(_vaultChanged);
  }

  final Vault vault;
  final bool readOnly;
  final Duration saveDelay;
  VaultPath _path;
  late final StreamSubscription<VaultChange> _changes;

  /// What the file holds, as far as this document knows.
  String _saved;
  late final _file = FileWork(vault, delay: saveDelay, save: flush);
  bool _missing = false;
  bool _closed = false;

  @override
  VaultPath get path => _path;

  /// Whether the text has edits the file doesn't have yet.
  bool get isDirty => doc.text != _saved;

  /// The file was deleted (or moved away by someone else) while open.
  @override
  bool get isMissing => _missing;

  /// The device that deleted the note while it was open here (a git sync), until it's back.
  String? get deletedOn => _deletedOn;
  String? _deletedOn;

  /// The last change another device brought, until [clearRemoteUpdate] (the note shows
  /// "Updated from iPad" a moment); its id tells two changes from the same device apart.
  ({String device, int id})? get remoteUpdate => _remoteUpdate;
  ({String device, int id})? _remoteUpdate;
  int _remoteUpdates = 0;

  void clearRemoteUpdate() {
    if (_remoteUpdate == null) return;
    _remoteUpdate = null;
    notifyListeners();
  }

  @override
  bool get unsaved => !readOnly && !_missing && isDirty;

  @override
  bool get canEdit => !readOnly && !_missing && !_closed;

  @override
  List<SourceRange> get incoming => _incoming;
  @override
  int get incomingId => _incomingId;
  List<SourceRange> _incoming = const [];
  int _incomingId = 0;

  @override
  void edited() => _file.saveSoon();

  // MARK: Saving

  /// Writes the text now if it has unsaved edits (also when the app goes to the background,
  /// before a git commit and before the vault closes).
  @override
  Future<void> flush() {
    _file.dontSave();
    return _file.queue(_flush);
  }

  Future<void> _flush() async {
    if (!unsaved) return _nothingToSave();
    // The file changed since it was last read (a sync's checkout, another app) and the news
    // hasn't arrived: take the change first rather than write over it.
    final onDisk = await _file.read(_path);
    if (onDisk != null && onDisk != _saved) {
      if (_closed) {
        // Closing: merged unseen; their words where both changed the same go to a copy.
        final merged = await incomingTextOf(base: _saved, ours: doc.text, theirs: onDisk);
        if (merged.conflict case final theirs?) await _file.keepCopy(_path, theirs);
        await _write(merged.text);
        return;
      }
      await _takeFile(onDisk);
      if (!unsaved) return _nothingToSave();
    }
    await _write(doc.text);
  }

  /// The edits were taken back, or came from elsewhere too: a failed save doesn't matter any more.
  void _nothingToSave() {
    if (saveWorked() && !_closed) notifyListeners();
  }

  /// Whether [text] is in the file now; a failure stays in [saveError] (the edits stay), unless
  /// someone else writes the file then ([tell] false). A save changes nothing on the screen: only a
  /// failure that comes or goes is told.
  Future<bool> _write(String text, {bool tell = true}) async {
    final was = saveError;
    var written = false;
    try {
      await vault.writeText(_path, text);
      _saved = text;
      saveWorked();
      written = true;
    } catch (error, stack) {
      if (tell) saveFailed(error, stack);
    }
    if (!_closed && saveError != was) notifyListeners();
    return written;
  }

  /// Stops following the file and saves what is left; the future completes with the save.
  Future<void> close() {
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

  void _vaultChanged(VaultChange change) {
    if (_closed) return;
    switch (change) {
      case VaultCreated(path: final p) || VaultModified(path: final p) when p == _path:
        unawaited(reload());
      case VaultMoved(:final from, :final to) when from == _path:
        // Renamed or moved: the edits follow it (the tabs follow it too).
        _path = to;
        unawaited(flush());
      case VaultMoved(:final to) when to == _path:
        unawaited(reload());
      case VaultDeleted(path: final p) when p == _path:
        _gone();
      case VaultRescanNeeded():
        unawaited(reload());
      default:
    }
  }

  void _gone() {
    _file.dontSave();
    _missing = true;
    notifyListeners();
  }

  /// Reads the file again and takes it when someone else changed it (internal EDITOR §7), merged
  /// with its own unsaved edits word by word (sync's three-way merge), applied as edits so
  /// untouched blocks keep their ids and the selection maps through. Where both changed the
  /// same words the note keeps its own and the other version is kept as a conflict copy next
  /// to it: nothing is lost, no conflict markers.
  Future<void> reload() => _file.queue(() async {
    final String text;
    try {
      text = await vault.readText(_path);
    } on VaultNotFound {
      if (!_closed) _gone();
      return;
    } on VaultException {
      return;
    }
    await _takeFile(text);
  });

  /// Takes [text], read from the file.
  Future<void> _takeFile(String text) async {
    if (_closed) return;
    final wasMissing = _missing;
    _missing = false;
    _deletedOn = null;
    if (text == _saved && !wasMissing) return;
    // Back from missing: the file is what it is now.
    final base = wasMissing ? doc.text : _saved;
    var ours = doc.text;
    var incoming = await incomingTextOf(base: base, ours: ours, theirs: text);
    while (!_closed && doc.text != ours) {
      ours = doc.text; // typed while a long note merged
      incoming = await incomingTextOf(base: base, ours: ours, theirs: text);
    }
    if (_closed) return;
    _saved = text;
    _arrived(incoming);
    if (incoming.text != text) _file.saveSoon(); // the merge kept edits the file lacks
    if (incoming.conflict case final theirs?) unawaited(_file.keepCopy(_path, theirs));
    notifyListeners();
  }

  /// Takes [incoming]'s edits as text from elsewhere: the history clears and the editor tints
  /// where they landed. Whether the text changed.
  bool _arrived(IncomingText incoming) {
    if (!_take(incoming.edits, incoming.text)) return false;
    history.clear();
    _incoming = insertedRanges(incoming.edits);
    _incomingId++;
    return true;
  }

  /// Applies [edits] (ascending, in the current text's offsets) from the last, each as one
  /// replacement; many at once as a single one. Whether the text changed.
  bool _take(List<TextEdit> edits, String result) {
    if (edits.isEmpty) return false;
    if (edits.length > 64) return doc.adopt(result) != null;
    for (final e in edits.reversed) {
      final t = doc.text;
      doc.adopt(t.substring(0, e.range.start) + e.replacement + t.substring(e.range.end));
    }
    assert(doc.text == result);
    return true;
  }

  // MARK: A git sync (OpenDocument)

  @override
  String? get openText => doc.text;

  /// Another device's version merged with the unsaved edits, in memory, then written: the
  /// checkout leaves the file alone, so no pending save can write over it. The sync keeps
  /// their version as a conflict copy when both changed the same words.
  @override
  Future<IncomingResult> takeIncoming({
    required String? base,
    required String incoming,
    required String device,
  }) {
    _file.dontSave();
    return _file.queue(() async {
      if (_closed || readOnly || _missing) return IncomingResult.notOpen;
      // A change from another app not taken yet comes first.
      final onDisk = await _file.read(_path);
      if (onDisk != null && onDisk != _saved) await _takeFile(onDisk);
      var ours = doc.text;
      var merged = await incomingTextOf(base: base, ours: ours, theirs: incoming);
      while (!_closed && doc.text != ours) {
        ours = doc.text;
        merged = await incomingTextOf(base: base, ours: ours, theirs: incoming);
      }
      if (_closed) return IncomingResult.notOpen;
      if (_arrived(merged)) _remoteUpdate = (device: device, id: ++_remoteUpdates);
      notifyListeners();
      if (!await _write(merged.text, tell: false)) {
        _file.saveSoon();
        return IncomingResult.notOpen; // the checkout writes the file; the note follows it
      }
      return merged.conflict == null ? IncomingResult.merged : IncomingResult.conflicted;
    });
  }

  /// A restored version or fixed links: saved, then taken as edits (the blocks it doesn't touch
  /// stay). The file refusing it, the note stays as it was and the caller, who writes the file
  /// instead, tells.
  @override
  Future<bool> replaceText(String text) {
    _file.dontSave();
    return _file.queue(() async {
      if (!canEdit) return false;
      var ours = doc.text;
      if (!await _write(text, tell: false)) {
        if (isDirty) _file.saveSoon();
        return false;
      }
      final base = ours;
      var change = await incomingTextOf(base: base, ours: ours, theirs: text);
      while (doc.text != ours) {
        ours = doc.text; // typed meanwhile
        change = await incomingTextOf(base: base, ours: ours, theirs: text);
      }
      // Closed meanwhile too: its last save, waiting behind this, writes the text it has.
      _arrived(change);
      if (_closed) return true;
      if (isDirty) _file.saveSoon();
      notifyListeners();
      return true;
    });
  }

  @override
  void deletedRemotely(String device) {
    if (_closed || _missing) return;
    _deletedOn = device;
    _gone();
  }

  /// Puts a note another device deleted back, with what it had here; the sync uploads it again.
  /// Whether it was written.
  Future<bool> restoreDeleted() => _file.queue(() async {
    if (_closed || !_missing) return false;
    if (!await _write(doc.text)) return false;
    _missing = false;
    _deletedOn = null;
    notifyListeners();
    return true;
  });
}
