import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'vault_path.dart';
import 'writing_guide_text.dart';

/// The guide that says how to write files the app reads (FILE_FORMATS.md "The writing guide"), for programs
/// that work in the vault's folder.
abstract final class WritingGuide {
  /// Where such programs look for a folder's guides by themselves (agentskills.io). Hidden, so no notes app lists it.
  static final path = VaultPath('.agents/skills/note-duo/SKILL.md');

  /// SHA-256 of every version's text, the first version first. A file with another hash isn't the app's own,
  /// so these stay here for good.
  static const versions = ['cafc33ff108c58141738e4efed837486b13462811897315190ef0830b734fa61'];

  /// This app's version of the guide.
  static int get version => versions.length;

  static Uint8List get bytes => utf8.encode(writingGuideText);

  /// Which version of the guide [data] is; null when it was changed, is a newer app's or something else.
  static int? versionOf(List<int> data) {
    final at = versions.indexOf(hashOf(data));
    return at < 0 ? null : at + 1;
  }

  /// The hash of a text, the same with Windows' line endings (git may write them).
  static String hashOf(List<int> data) => sha256.convert([
    for (final (i, b) in data.indexed)
      if (b != 13 || i + 1 == data.length || data[i + 1] != 10) b,
  ]).toString();

  /// Two devices' files made one: the later version, and before any version the app knows the one it doesn't
  /// (somebody's own, or a newer app's). Null when it knows neither.
  static Uint8List? pick(Uint8List ours, Uint8List theirs) => switch ((versionOf(ours), versionOf(theirs))) {
    (null, null) => null,
    (null, _) => ours,
    (_, null) => theirs,
    (final a?, final b?) => a >= b ? ours : theirs,
  };
}
