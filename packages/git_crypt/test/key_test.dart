import 'dart:typed_data';

import 'package:git_crypt/git_crypt.dart';
import 'package:git_crypt/src/bytes.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('key', () {
    test('the key file round trips byte for byte', () {
      final file = fixture('key');
      final key = GitCryptKey.fromKeyFile(file);
      expect((key.aesKey.length, key.hmacKey.length), (32, 64));
      expect(key.keyFile, file);
    });

    test('a legacy key file', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      expect(GitCryptKey.fromKeyFile([...key.aesKey, ...key.hmacKey]), key);
    });

    test('broken and named keys are refused', () {
      final file = fixture('key');
      expect(() => GitCryptKey.fromKeyFile(file.sublist(0, 60)),
          throwsA(const GitCryptKeyFileException(KeyFileProblem.malformed)));
      final future = Uint8List.fromList(file)..[15] = 3; // format version 3
      expect(() => GitCryptKey.fromKeyFile(future), throwsA(const GitCryptKeyFileException(KeyFileProblem.incompatible)));
      final generated = GitCryptKey.generate();
      final named = GitCryptKey(generated.aesKey, generated.hmacKey, keyName: 'work');
      expect(() => GitCryptKey.fromKeyFile(named.keyFile),
          throwsA(const GitCryptKeyFileException(KeyFileProblem.namedKey, keyName: 'work')));
    });

    test('the fingerprint is stable and short', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      expect(key.fingerprint, hasLength(16));
      expect(GitCryptKey.fromKeyFile(key.keyFile).fingerprint, key.fingerprint);
      expect(GitCryptKey.generate().fingerprint, isNot(key.fingerprint));
    });
  });

  group('key', () {
    // Made by an earlier version: a phrase written down there
    // must unlock the same vault here.
    test('keys from a seed match an earlier version', () {
      final sevens = GitCryptKey.derivedFromSeed(List.filled(32, 7));
      expect(hexOfBytes(sevens.aesKey), 'f7d97f92736c2438d394dcc750154fe5702f624c4be35a96616bdcaee7a95f87');
      expect(
        hexOfBytes(sevens.hmacKey),
        'a63bcf199430c6292cdbccf54df239d17c92c21dfe6ca5dcda660a39f2f5d5a3'
        '3684115e0c18bf05d14445ba772398ca5f3e6b551fb764c9ce2e472d89859921',
      );
      expect(sevens.fingerprint, '05373d1e30206494');
      final counting = GitCryptKey.derivedFromSeed([for (var i = 0; i < 32; i++) i * 8 + 1]);
      expect(hexOfBytes(counting.aesKey), '3965a2faa951456de236d616275278566f407dfc63cdb25352d55cf8bfd2dec3');
      expect(counting.fingerprint, '3dbf18c111c36f0e');
    });

    test('HKDF-SHA256 matches RFC 5869', () {
      final ikm = List.filled(22, 0x0b);
      expect(
        hexOfBytes(hkdfSha256(
          ikm: ikm,
          salt: [for (var i = 0; i <= 0x0c; i++) i],
          info: [for (var i = 0xf0; i <= 0xf9; i++) i],
          length: 42,
        )),
        '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865',
      );
      expect(
        hexOfBytes(hkdfSha256(ikm: ikm, salt: const [], info: const [], length: 42)),
        '8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8',
      );
    });

    test('unknown fields: even ones are skipped, odd ones refused', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
      final magic = key.keyFile.sublist(0, 16); // \0GITCRYPTKEY + version
      List<int> entry(int version, {List<int> extra = const []}) => [
            ...u32(1), ...u32(4), ...u32(version), //
            ...extra,
            ...u32(3), ...u32(32), ...key.aesKey,
            ...u32(5), ...u32(64), ...key.hmacKey,
            ...u32(0),
          ];
      // An even header field and an even entry field are skipped; version 1 entries ignored.
      final tolerant = [
        ...magic, ...u32(2), ...u32(3), 1, 2, 3, ...u32(0), //
        ...entry(1), ...entry(0, extra: [...u32(4), ...u32(2), 9, 9]),
      ];
      expect(GitCryptKey.fromKeyFile(tolerant), key);
      final criticalHeader = [...magic, ...u32(7), ...u32(0), ...u32(0), ...entry(0)];
      expect(() => GitCryptKey.fromKeyFile(criticalHeader),
          throwsA(const GitCryptKeyFileException(KeyFileProblem.incompatible)));
      final criticalEntry = [...magic, ...u32(0), ...entry(0, extra: [...u32(9), ...u32(0)])];
      expect(() => GitCryptKey.fromKeyFile(criticalEntry),
          throwsA(const GitCryptKeyFileException(KeyFileProblem.incompatible)));
      final onlyVersion1 = [...magic, ...u32(0), ...entry(1)];
      expect(() => GitCryptKey.fromKeyFile(onlyVersion1), throwsA(const GitCryptKeyFileException(KeyFileProblem.malformed)));
      expect(() => GitCryptKey.fromKeyFile(List.filled(95, 1)), throwsA(isA<GitCryptKeyFileException>()));
    });

    test('a key never prints its bytes', () {
      final key = GitCryptKey.fromKeyFile(fixture('key'));
      expect(key.toString(), 'GitCryptKey(${key.fingerprint})');
      expect(() => GitCryptKey(const [1, 2], const [3]), throwsArgumentError);
    });
  });
}
