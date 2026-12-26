import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:test/test.dart';

void main() {
  group('recovery phrase', () {
    // BIP39 reference vectors (trezor/python-mnemonic vectors.json).
    test('reference vectors', () {
      expect(RecoveryPhrase(List.filled(32, 0)).words, [...List.filled(23, 'abandon'), 'art']);
      expect(RecoveryPhrase(List.filled(32, 0xff)).words, [...List.filled(23, 'zoo'), 'vote']);
      const eight = 'legal winner thank year wave sausage worth useful';
      expect(RecoveryPhrase(List.filled(32, 0x7f)).words.join(' '),
          '$eight $eight ${eight.replaceFirst('useful', 'title')}');
    });

    test('parses what it prints', () {
      final phrase = RecoveryPhrase.generate();
      final typed = [for (final (i, w) in phrase.words.indexed) '${i + 1}. ${w.toUpperCase()}'].join('\n');
      expect(RecoveryPhrase.parse(typed), phrase);
      expect(RecoveryPhrase.parse(phrase.words.map((w) => w.substring(0, w.length < 4 ? w.length : 4)).join(' ')),
          phrase);
    });

    test('reports mistakes', () {
      final words = RecoveryPhrase.generate().words;
      expect(() => RecoveryPhrase.parse(words.take(23).join(' ')), throwsA(const WrongWordCount(23)));
      final wrong = [...words]..[3] = 'notaword';
      expect(() => RecoveryPhrase.parse(wrong.join(' ')), throwsA(UnknownWords([3])));
      final swapped = RecoveryPhrase(List.filled(32, 0)).words.reversed.join(' ');
      expect(() => RecoveryPhrase.parse(swapped), throwsA(const BadChecksum()));
    });

    test('the derived key is stable and exportable', () {
      final phrase = RecoveryPhrase(List.filled(32, 7));
      expect(phrase.key, phrase.key);
      expect(GitCryptKey.fromKeyFile(phrase.key.keyFile), phrase.key);
      expect(RecoveryPhrase(List.filled(32, 8)).key, isNot(phrase.key));
    });
  });

  group('recovery phrase', () {
    test('the word list is the BIP39 English file', () {
      expect(bip39English, hasLength(2048));
      expect(sha256.convert(utf8.encode('${bip39English.join('\n')}\n')).toString(),
          '2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda');
    });

    test('words for typing: validity, prefixes and suggestions', () {
      expect(RecoveryPhrase.isValidWord('Abandon'), isTrue);
      expect(RecoveryPhrase.isValidWord('aban'), isTrue);
      expect(RecoveryPhrase.isValidWord('aband'), isTrue);
      expect(RecoveryPhrase.isValidWord('abandonx'), isFalse);
      expect(RecoveryPhrase.isValidWord('aba'), isFalse);
      expect(RecoveryPhrase.isValidWord('act'), isTrue); // three-letter words exist
      expect(RecoveryPhrase.suggestions('ab'), ['abandon', 'ability', 'able', 'about']);
      expect(RecoveryPhrase.suggestions('zo', limit: 10), ['zone', 'zoo']);
      expect(RecoveryPhrase.suggestions(''), isEmpty);
    });

    test('any separators between words', () {
      final phrase = RecoveryPhrase(List.filled(32, 0x7f));
      final words = phrase.words;
      final messy = [for (final (i, w) in words.indexed) i.isEven ? '$w,\t' : '$w\u00a0 ${i + 1}.'].join('\r\n');
      expect(RecoveryPhrase.parse(messy), phrase);
      // Anything else is a word of its own.
      expect(() => RecoveryPhrase.parse('$messy )'), throwsA(const WrongWordCount(25)));
    });

    test('a phrase never prints its words', () {
      expect(RecoveryPhrase(List.filled(32, 0)).toString(), isNot(contains('abandon')));
    });
  });
}
