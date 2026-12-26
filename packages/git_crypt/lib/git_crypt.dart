/// git-crypt compatible encryption: key file, AES-CTR + HMAC blobs, BIP39 recovery phrase.
///
/// Pure Dart: never imports `package:flutter` or `dart:ui` (internal PLAN §5.3).
library;

export 'src/bip39_words.dart';
export 'src/cipher.dart';
export 'src/key.dart';
export 'src/key_store.dart';
export 'src/recovery_phrase.dart';
