import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

/// A conflict's two versions compared: what both have and each place that differs, that place's words
/// with it (null for what both have).
typedef ConflictParts = List<(DiffBlock, TextChanges?)>;

/// Two texts compared off the UI isolate; a widget test overrides it with [TextCompare.inline] (fake
/// time never sees an isolate's answer).
final textCompareProvider = Provider<TextCompare>((ref) => const TextCompare());

final class TextCompare {
  const TextCompare() : _inline = false;
  const TextCompare.inline() : _inline = true;

  final bool _inline;

  /// What [after] changed of [before] (null: nothing to compare it with, so nothing changed); null
  /// when [after] isn't text.
  Future<TextChanges?> versions(Uint8List? before, Uint8List after) async =>
      _inline ? _versions(before, after) : await _versionsInIsolate(before, after);

  Future<ConflictParts> conflict(String mine, String theirs) async =>
      _inline ? _conflict(mine, theirs) : await _conflictInIsolate(mine, theirs);
}

Future<TextChanges?> _versionsInIsolate(Uint8List? before, Uint8List after) =>
    Isolate.run(() => _versions(before, after), debugName: 'compare versions');

Future<ConflictParts> _conflictInIsolate(String mine, String theirs) =>
    Isolate.run(() => _conflict(mine, theirs), debugName: 'compare a conflict');

TextChanges? _versions(Uint8List? before, Uint8List after) {
  final text = _text(after);
  if (text == null) return null;
  return TextChanges.between(before == null ? text : _text(before) ?? '', text);
}

String? _text(Uint8List bytes) {
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

ConflictParts _conflict(String mine, String theirs) => [
  for (final block in TextMerge.blocks(mine, theirs))
    (
      block,
      switch (block) {
        SameBlock() => null,
        DifferentBlock(:final mine, :final theirs) => TextChanges.between(mine, theirs),
      },
    ),
];
