import 'dart:convert';
import 'dart:io';

/// What passed, with the stamp of the code it passed on and how long it took. A test whose stamp is
/// still the same is not run again.
class GreenList {
  GreenList(this.file) {
    if (!file.existsSync()) return;
    try {
      final saved = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      for (final MapEntry(:key, :value) in saved.entries) {
        final entry = value! as Map<String, Object?>;
        _entries[key] = (stamp: entry['stamp'] as String?, ms: entry['ms']! as int);
      }
    } on Object {
      // Not readable (an older or half-written file): everything runs again.
      _entries.clear();
    }
  }

  final File file;
  final _entries = <String, ({String? stamp, int ms})>{};

  /// Whether [unit] passed on this very code.
  bool isGreen(String unit, String stamp) => _entries[unit]?.stamp == stamp;

  /// How long [unit] took the last time, for the order they run in.
  int? timeOf(String unit) => _entries[unit]?.ms;

  void passed(String unit, String stamp, int ms) => _entries[unit] = (stamp: stamp, ms: ms);

  /// Not green any more; its time is kept.
  void failed(String unit, int ms) => _entries[unit] = (stamp: null, ms: ms);

  void save() {
    file.parent.createSync(recursive: true);
    final next = File('${file.path}.next')
      ..writeAsStringSync(
        jsonEncode({
          for (final MapEntry(:key, :value) in _entries.entries) key: {'stamp': value.stamp, 'ms': value.ms},
        }),
      );
    next.renameSync(file.path);
  }
}
