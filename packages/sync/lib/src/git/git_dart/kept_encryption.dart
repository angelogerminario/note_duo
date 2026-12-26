// The vault's encryption rules as this device last agreed to them. They sync with the notes, so anyone who can
// push could turn encryption off for everybody: what these encrypt is never stored readable until the user
// says so (docs/formats/ENCRYPTION.md).
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../git_crypt_filter.dart';

/// `.git/noteduo/encryption-rules.json`: each folder's `.gitattributes`.
final class KeptEncryption {
  KeptEncryption(String gitDir) : _file = File(p.join(gitDir, 'noteduo', 'encryption-rules.json'));

  final File _file;
  Map<String, String>? _texts;
  bool _read = false;

  /// Folder → text; null when this device has none yet.
  Map<String, String>? get texts {
    if (_read) return _texts;
    _read = true;
    try {
      _texts = (jsonDecode(_file.readAsStringSync()) as Map).cast<String, String>().map(MapEntry.new);
    } on Object {
      _texts = null; // none yet
    }
    return _texts;
  }

  /// Whether there are rules agreed to and [current] are others.
  bool differs(Map<String, String> current) => texts != null && !_same(texts!, current);

  /// Takes [current] over where it encrypts at least as much. Anything else waits: the old rules stay.
  void follow(Map<String, String> current) {
    final kept = texts;
    if (kept != null && (_same(kept, current) || !_onlyAdds(kept, current))) return;
    _file.parent.createSync(recursive: true);
    final temp = File('${_file.path}.tmp')..writeAsStringSync(jsonEncode(current), flush: true);
    temp.renameSync(_file.path);
    _texts = current;
  }

  /// The user agreed to the rules as they are: the next scan takes them over.
  void forget() {
    if (_file.existsSync()) _file.deleteSync();
    _texts = null;
    _read = true;
  }

  static bool _same(Map<String, String> a, Map<String, String> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

  static bool _onlyAdds(Map<String, String> old, Map<String, String> now) {
    for (final MapEntry(key: folder, value: text) in old.entries) {
      final had = _ruling(text), has = _ruling(now[folder] ?? '');
      if (has.length < had.length) return false;
      for (var i = 0; i < had.length; i++) {
        if (has[i] != had[i]) return false;
      }
      if (!has.skip(had.length).every(_encrypts)) return false;
    }
    return now.entries.where((e) => !old.containsKey(e.key)).every((e) => _ruling(e.value).every(_encrypts));
  }

  /// The lines that could have a say in what is encrypted.
  static List<String> _ruling(String text) => [
        for (final line in LineSplitter.split(text))
          if (line.trim() case final l when l.isNotEmpty && !l.startsWith('#') && !_harmless.hasMatch(l)) l,
      ];

  static final _harmless =
      RegExp(r'^[^\s"\[]\S*(?:[ \t]+(?:[-!]?(?:text|binary|diff|merge|eol)|(?:text|eol|diff|merge)=[\w-]+))+$');

  static bool _encrypts(String line) =>
      RegExp(r'^[^\s"\[]\S*[ \t]+filter=git-crypt(?:[ \t]+diff=git-crypt)?$').hasMatch(line) ||
      GitCryptFilter.attributeLines.contains(line);
}
