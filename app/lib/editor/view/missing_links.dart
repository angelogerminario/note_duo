import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../document/text_buffer.dart';
import '../model/editor_link.dart';
import 'line_host.dart';
import 'note_editor.dart';

/// Which of the note's wikilinks lead nowhere, for their look: the vault is asked once for all of
/// them ([NoteEditor.links], through the index in its isolate), again when the note's links or
/// the vault's files change, a moment after the last change.
mixin MissingLinks on State<NoteEditor> implements LineHost {
  TextBuffer get document;

  var _missing = const <String>{};

  /// The targets that lead nowhere: another set when the answer changed.
  Set<String> get missingLinks => _missing;

  /// The targets [_missing] answers for; null: ask again whatever they are.
  Set<String>? _askedFor;
  StreamSubscription<void>? _changes;
  Timer? _later;
  int _revision = -1;

  static const _settle = Duration(milliseconds: 300);

  /// A wikilink's target; what comes after `#` or `|` isn't it. One in code is taken too: it costs
  /// a question, and nothing draws it.
  static final _wikiLink = RegExp(r'\[\[([^\[\]#|\\\n]+)');

  @override
  bool isMissing(LinkTarget target) =>
      _missing.isNotEmpty && target is WikiLinkTarget && _missing.contains(target.target.target);

  /// The document is another (or the first): its links are asked for at once.
  void watchLinks() {
    unawaited(_changes?.cancel());
    _missing = const {};
    _askedFor = null;
    _revision = document.doc.revision;
    _changes = widget.links?.changes.listen((_) {
      _askedFor = null;
      _askLater();
    });
    unawaited(_ask());
  }

  /// The note changed: its links are looked at again if its text did.
  void linksMayHaveChanged() {
    if (document.doc.revision == _revision) return;
    _revision = document.doc.revision;
    _askLater();
  }

  void _askLater() {
    _later?.cancel();
    _later = Timer(_settle, () => unawaited(_ask()));
  }

  Future<void> _ask() async {
    final links = widget.links;
    if (links == null) return;
    final targets = {for (final m in _wikiLink.allMatches(document.doc.text)) m[1]!.trim()}..remove('');
    if (setEquals(targets, _askedFor)) return;
    _askedFor = targets;
    Set<String> found;
    try {
      found = targets.isEmpty ? const {} : await links.missing(targets);
    } on Object {
      return; // the vault closed under it
    }
    // Another question since: its answer counts.
    if (!mounted || !identical(_askedFor, targets) || setEquals(found, _missing)) return;
    setState(() => _missing = found);
  }

  @override
  void dispose() {
    _later?.cancel();
    unawaited(_changes?.cancel());
    super.dispose();
  }
}
