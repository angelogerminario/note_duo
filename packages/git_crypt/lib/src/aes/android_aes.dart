import 'dart:math' as math;
import 'dart:typed_data';

import 'package:jni/jni.dart';

import 'aes_ctr.dart';
import 'native_memory.dart';

/// Android's `javax.crypto.Cipher`, called from Dart: the system has no C function for it.
final class AndroidAes implements AesCtr {
  AndroidAes()
    : _cipher = JClass.forName('javax/crypto/Cipher'),
      _keySpec = JClass.forName('javax/crypto/spec/SecretKeySpec'),
      _ivSpec = JClass.forName('javax/crypto/spec/IvParameterSpec');

  static const _encrypt = 1;

  final JClass _cipher, _keySpec, _ivSpec;
  late final _getInstance = _cipher.staticMethodId(
    'getInstance',
    '(Ljava/lang/String;)Ljavax/crypto/Cipher;',
  );
  late final _init = _cipher.instanceMethodId(
    'init',
    '(ILjava/security/Key;Ljava/security/spec/AlgorithmParameterSpec;)V',
  );
  late final _update = _cipher.instanceMethodId('update', '([BII[BI)I');
  late final _newKey = _keySpec.constructorId('([BLjava/lang/String;)V');
  late final _newIv = _ivSpec.constructorId('([B)V');

  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    if (data.isEmpty) return;
    using((arena) {
      T own<T extends JObject>(T object) => object..releasedBy(arena);
      final cipher = own(_getInstance.call(_cipher, JObject.type, [own('AES/CTR/NoPadding'.toJString())]));
      final keyBytes = own(JByteArray.of(key));
      final secret = own(_newKey.call<JObject>(_keySpec, [keyBytes, own('AES'.toJString())]));
      final start = own(_newIv.call<JObject>(_ivSpec, [own(JByteArray.of(Uint8List(16)..setAll(0, nonce)))]));
      _init.call(cipher, jvoid.type, [JValueInt(_encrypt), secret, start]);

      final room = math.min(aesChunk, data.length);
      // A block to spare: some versions ask for more room than they fill.
      final piece = own(JByteArray(room + 16));
      for (var at = 0; at < data.length; at += room) {
        final n = math.min(room, data.length - at);
        piece.setRange(0, n, data, at);
        final written = _update.call(cipher, jint.type, [
          piece,
          JValueInt(0),
          JValueInt(n),
          piece,
          JValueInt(0),
        ]);
        if (written != n) throw AesException('Cipher.update', written);
        data.setRange(at, at + n, piece.getRange(0, n));
      }
      // What Java's memory still holds of them.
      piece.setRange(0, room, Uint8List(room));
      keyBytes.setRange(0, key.length, Uint8List(key.length));
    });
  }
}
