import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'bip39_words.dart';
import 'bytes.dart';
import 'key.dart';

// The 24-word recovery phrase for a vault key (BIP39 English words and checksum: 256-bit seed +
// 8 checksum bits = 24 × 11 bits). The seed becomes the git-crypt key through
// `GitCryptKey.derivedFromSeed`; the phrase is the only copy the user keeps.

/// Why typed words aren't a phrase.
sealed class RecoveryPhraseException implements Exception {
  const RecoveryPhraseException();
}

final class WrongWordCount extends RecoveryPhraseException {
  const WrongWordCount(this.count);
  final int count;
  @override
  bool operator ==(Object other) => other is WrongWordCount && other.count == count;
  @override
  int get hashCode => count.hashCode;
  @override
  String toString() => 'WrongWordCount($count of ${RecoveryPhrase.wordCount})';
}

/// Words not in the list, by position (0-based).
final class UnknownWords extends RecoveryPhraseException {
  UnknownWords(Iterable<int> positions) : positions = List.unmodifiable(positions);
  final List<int> positions;
  @override
  bool operator ==(Object other) => other is UnknownWords && bytesEqual(other.positions, positions);
  @override
  int get hashCode => Object.hashAll(positions);
  @override
  String toString() => 'UnknownWords($positions)';
}

/// Every word is valid but the checksum fails: a word is wrong or out of order.
final class BadChecksum extends RecoveryPhraseException {
  const BadChecksum();
  @override
  bool operator ==(Object other) => other is BadChecksum;
  @override
  int get hashCode => 0;
  @override
  String toString() => 'BadChecksum';
}

final class RecoveryPhrase {
  /// Copies [seed], which must be 32 bytes.
  RecoveryPhrase(List<int> seed) : seed = Uint8List.fromList(seed) {
    if (seed.length != seedLength) throw ArgumentError.value(seed.length, 'seed', 'must be $seedLength bytes');
  }

  /// A fresh random phrase.
  factory RecoveryPhrase.generate() => RecoveryPhrase(randomBytes(seedLength));

  /// Parses typed words (any spacing, case, line breaks, numbering). Words may be given by their
  /// first four letters, which BIP39 guarantees are unique. Throws a [RecoveryPhraseException].
  factory RecoveryPhrase.parse(String text) {
    final typed = text.toLowerCase().split(_separators).where((w) => w.isNotEmpty).toList();
    if (typed.length != wordCount) throw WrongWordCount(typed.length);
    final indices = <int>[], unknown = <int>[];
    for (var position = 0; position < typed.length; position++) {
      final index = _index(typed[position]);
      if (index == null) {
        unknown.add(position);
      } else {
        indices.add(index);
      }
    }
    if (unknown.isNotEmpty) throw UnknownWords(unknown);
    // 24 × 11 bits = 33 bytes: the seed, then the checksum.
    final bytes = Uint8List(seedLength + 1);
    var bit = 0;
    for (final index in indices) {
      for (var i = 10; i >= 0; i--, bit++) {
        if (index >> i & 1 == 1) bytes[bit >> 3] |= 0x80 >> (bit & 7);
      }
    }
    final seed = Uint8List.sublistView(bytes, 0, seedLength);
    if (bytes[seedLength] != _checksum(seed)) throw const BadChecksum();
    return RecoveryPhrase(seed);
  }

  static const wordCount = 24;
  static const seedLength = 32;

  final Uint8List seed;

  GitCryptKey get key => GitCryptKey.derivedFromSeed(seed);

  List<String> get words {
    final bytes = [...seed, _checksum(seed)];
    return [
      for (var start = 0; start < 8 * bytes.length; start += 11)
        bip39English[_bits(bytes, start, 11)],
    ];
  }

  /// Whether [word] (or its first four letters) is in the list, for live feedback while typing.
  static bool isValidWord(String word) => _index(word.toLowerCase()) != null;

  /// Words starting with [prefix], for suggestions.
  static List<String> suggestions(String prefix, {int limit = 4}) {
    final p = prefix.toLowerCase();
    if (p.isEmpty) return const [];
    return bip39English.where((w) => w.startsWith(p)).take(limit).toList();
  }

  static final _separators = RegExp(r'[\s,.\p{N}]+', unicode: true);

  static final Map<String, int> _lookup = {
    for (var i = 0; i < bip39English.length; i++) ...{
      bip39English[i]: i,
      bip39English[i].substring(0, bip39English[i].length < 4 ? bip39English[i].length : 4): i,
    },
  };

  static int? _index(String word) {
    final exact = _lookup[word];
    if (exact != null) return exact;
    if (word.length < 4) return null;
    final i = _lookup[word.substring(0, 4)];
    return i != null && bip39English[i].startsWith(word) ? i : null;
  }

  static int _checksum(List<int> seed) => sha256.convert(seed).bytes[0];

  /// [count] bits of [bytes] from bit [start], most significant first.
  static int _bits(List<int> bytes, int start, int count) {
    var value = 0;
    for (var bit = start; bit < start + count; bit++) {
      value = value << 1 | (bytes[bit >> 3] >> (7 - (bit & 7)) & 1);
    }
    return value;
  }

  @override
  bool operator ==(Object other) => other is RecoveryPhrase && bytesEqual(other.seed, seed);
  @override
  int get hashCode => Object.hashAll(seed);

  /// Never prints the words.
  @override
  String toString() => 'RecoveryPhrase(…)';
}
