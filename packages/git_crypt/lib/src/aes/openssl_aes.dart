import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'aes_ctr.dart';
import 'native_memory.dart';

typedef _Init = int Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Uint8>, Pointer<Uint8>);
typedef _Update = int Function(Pointer<Void>, Pointer<Uint8>, Pointer<Int32>, Pointer<Uint8>, int);

/// OpenSSL's libcrypto (evp.h), which nearly every Linux desktop has.
final class OpenSslAes implements AesCtr {
  OpenSslAes(DynamicLibrary crypto)
    : _new = crypto.lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>('EVP_CIPHER_CTX_new'),
      _free = crypto.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>(
        'EVP_CIPHER_CTX_free',
      ),
      _aes256Ctr = crypto.lookupFunction<Pointer<Void> Function(), Pointer<Void> Function()>(
        'EVP_aes_256_ctr',
      ),
      _init = crypto
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Void>, Pointer<Void>, Pointer<Uint8>, Pointer<Uint8>),
            _Init
          >('EVP_EncryptInit_ex'),
      _update = crypto
          .lookupFunction<
            Int32 Function(Pointer<Void>, Pointer<Uint8>, Pointer<Int32>, Pointer<Uint8>, Int32),
            _Update
          >('EVP_EncryptUpdate');

  /// The one installed (3.x, then 1.1), or null.
  static OpenSslAes? find() {
    for (final name in ['libcrypto.so.3', 'libcrypto.so.1.1']) {
      try {
        return OpenSslAes(DynamicLibrary.open(name));
      } on ArgumentError {
        continue;
      }
    }
    return null;
  }

  final Pointer<Void> Function() _new, _aes256Ctr;
  final void Function(Pointer<Void>) _free;
  final _Init _init;
  final _Update _update;

  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    // First counter block · key · how much was written · the data's piece.
    final room = math.min(aesChunk, data.length);
    withWipedMemory(64 + room, (memory, bytes) {
      bytes
        ..setAll(0, nonce)
        ..setAll(16, key);
      final written = (memory + 48).cast<Int32>();
      final context = _new();
      if (context == nullptr) throw const AesException('EVP_CIPHER_CTX_new', 0);
      try {
        final made = _init(context, _aes256Ctr(), nullptr, memory + 16, memory);
        if (made != 1) throw AesException('EVP_EncryptInit_ex', made);
        for (var at = 0; at < data.length; at += room) {
          final n = math.min(room, data.length - at);
          bytes.setRange(64, 64 + n, data, at);
          final status = _update(context, memory + 64, written, memory + 64, n);
          if (status != 1 || written.value != n) throw AesException('EVP_EncryptUpdate', status);
          data.setRange(at, at + n, bytes, 64);
        }
      } finally {
        _free(context);
      }
    });
  }
}
