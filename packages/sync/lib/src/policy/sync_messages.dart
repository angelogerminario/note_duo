// Names the sync policy writes into the vault and its history: conflict copies and commit
// messages.
import 'package:clock/clock.dart';

import '../git/git_types.dart';

/// A conflict copy's parts: "Folder/Meeting (conflict, iPad, 2026-11-11 14.32).md".
final class ConflictCopyInfo {
  const ConflictCopyInfo({required this.originalPath, required this.device, required this.date});

  /// The note the copy belongs to.
  final String originalPath;
  final String device;

  /// As written in the name ("2026-11-11 14.32").
  final String date;

  @override
  bool operator ==(Object other) =>
      other is ConflictCopyInfo &&
      other.originalPath == originalPath &&
      other.device == device &&
      other.date == date;
  @override
  int get hashCode => Object.hash(originalPath, device, date);
}

abstract final class ConflictCopy {
  /// "Note (conflict, iPad, 2026-11-11 14.32).md" next to the note; local time.
  static String name(String path, String device, {DateTime? date}) {
    final (stem, ext) = splitExtension(path);
    final safeDevice = device.replaceAll('/', '-').replaceAll(')', '');
    return '$stem (conflict, $safeDevice, ${stamp(date ?? clock.now())})$ext';
  }

  /// Recognizes a conflict copy's path.
  static ConflictCopyInfo? parse(String path) {
    // A file without an extension: the date's "14.32" isn't one.
    final (stem, ext) = path.endsWith(')') ? (path, '') : splitExtension(path);
    const marker = ' (conflict, ';
    final open = stem.lastIndexOf(marker);
    if (!stem.endsWith(')') || open < 0) return null;
    final inner = stem.substring(open + marker.length, stem.length - 1);
    final comma = inner.lastIndexOf(', ');
    if (comma < 0) return null;
    return ConflictCopyInfo(
      originalPath: stem.substring(0, open) + ext,
      device: inner.substring(0, comma),
      date: inner.substring(comma + 2),
    );
  }

  /// "2026-11-11 14.32" (local time): conflict copies, reset backups.
  static String stamp(DateTime date) {
    final d = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)} ${two(d.hour)}.${two(d.minute)}';
  }

}

/// (path without its extension, ".ext" or ""): the extension of the last component only, as
/// spelled; a leading dot is not an extension.
(String, String) splitExtension(String path) {
  final slash = path.lastIndexOf('/');
  final dot = path.lastIndexOf('.');
  if (dot <= slash + 1) return (path, '');
  return (path.substring(0, dot), path.substring(dot));
}

abstract final class SyncMessages {
  /// "iPhone: edited A, B and 2 more\n\nDevice: iPhone". Encrypted vaults name no notes
  /// (they'd be readable on the host).
  static String commit(List<GitChange> changes, String device, {bool encrypted = false}) {
    if (encrypted) return _withDevice('$device: updated notes', device);
    final names = [for (final change in changes) _stem(change.path)];
    var summary = names.take(2).join(', ');
    if (names.length > 2) summary += ' and ${names.length - 2} more';
    final verb = changes.every((c) => c.kind == GitChangeKind.added)
        ? 'added'
        : changes.every((c) => c.kind == GitChangeKind.deleted)
            ? 'deleted'
            : 'edited';
    return _withDevice('$device: $verb $summary', device);
  }

  static String merge(String device, String theirDevice) =>
      _withDevice('$device: merged changes from $theirDevice', device);

  static String encryptionOn(String device) => _withDevice('$device: turned on encryption', device);

  static String encryptionOff(String device) => _withDevice('$device: turned off encryption', device);

  static String pdfsUnencrypted(String device) => _withDevice('$device: stopped encrypting PDFs', device);

  static String withoutTooBig(String device) => _withDevice('$device: left out files too big for the host', device);

  static String _withDevice(String summary, String device) => '$summary\n\nDevice: $device';

  static String _stem(String path) {
    final name = path.substring(path.lastIndexOf('/') + 1);
    final dot = name.lastIndexOf('.');
    return dot <= 0 ? name : name.substring(0, dot);
  }
}
