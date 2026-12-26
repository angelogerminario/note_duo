import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('cipher', () {
    for (final name in samples) {
      test('encrypts exactly like git-crypt: $name', () {
        final key = GitCryptKey.fromKeyFile(fixture('key'));
        final plain = fixture(name), expected = fixture('$name.gitcrypt');
        expect(GitCrypt.encrypt(plain, key), expected);
        expect(GitCrypt.decrypt(expected, key), plain);
      });
    }

    test('plaintext passes through', () {
      final key = GitCryptKey.generate();
      final plain = Uint8List.fromList(utf8.encode('not encrypted'));
      expect(GitCrypt.decrypt(plain, key), plain);
      expect(GitCrypt.isEncrypted(plain), isFalse);
    });

    test('tampering and wrong keys are refused', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      final data = fixture('note.md.gitcrypt');
      expect(GitCrypt.canDecrypt(data, key), isTrue);
      expect(GitCrypt.canDecrypt(data, GitCryptKey.generate()), isFalse);
      data[data.length - 1] ^= 1;
      expect(() => GitCrypt.decrypt(data, key), throwsA(const GitCryptException(GitCryptFailure.tampered)));
    });

    test('deterministic', () {
      final key = GitCryptKey.generate();
      final text = Uint8List.fromList(utf8.encode('abc' * 1000));
      expect(GitCrypt.encrypt(text, key), GitCrypt.encrypt(text, key));
      expect(GitCrypt.encrypt(text, key), isNot(GitCrypt.encrypt([...text, 1], key)));
    });
  });

  group('cipher', () {
    test('every length round trips, across block boundaries', () {
      final key = GitCryptKey.generate();
      for (final length in [1, 15, 16, 17, 31, 32, 33, 255, 256, 4097]) {
        final plain = Uint8List.fromList([for (var i = 0; i < length; i++) (i * 31 + 7) & 0xFF]);
        final data = GitCrypt.encrypt(plain, key);
        expect(data.length, GitCrypt.overhead + length);
        expect(GitCrypt.isEncrypted(data), isTrue);
        expect(GitCrypt.decrypt(data, key), plain, reason: '$length bytes');
      }
    });

    test('the nonce is the HMAC-SHA1 of the plaintext', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      final plain = fixture('note.md');
      final mac = Hmac(sha1, key.hmacKey).convert(plain).bytes.sublist(0, 12);
      expect(GitCrypt.encrypt(plain, key).sublist(10, 22), mac);
    });

    test('data too short for a nonce is not encrypted, even with the header', () {
      final key = GitCryptKey.generate();
      final short = Uint8List.fromList([...GitCrypt.header, 1, 2, 3]);
      expect(GitCrypt.isEncrypted(short), isFalse);
      expect(GitCrypt.decrypt(short, key), short);
      expect(GitCrypt.canDecrypt(short, key), isFalse);
      // Exactly the header and a nonce: an encrypted empty file.
      expect(GitCrypt.isEncrypted(fixture('empty.md.gitcrypt')), isTrue);
    });
  });
}
