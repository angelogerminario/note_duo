import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'aes_ctr.dart';
import 'native_memory.dart';

/// CommonCrypto, part of iOS and macOS (CommonCryptor.h).
final class AppleAes implements AesCtr {
  static const _encrypt = 0, _aes = 0, _noPadding = 0, _ctr = 4, _bigEndianCounter = 2;

  static final _system = DynamicLibrary.process();
  static final _create = _system
      .lookupFunction<
        Int32 Function(
          Uint32,
          Uint32,
          Uint32,
          Uint32,
          Pointer<Uint8>,
          Pointer<Uint8>,
          Size,
          Pointer<Uint8>,
          Size,
          Int32,
          Uint32,
          Pointer<Pointer<Void>>,
        ),
        int Function(
          int,
          int,
          int,
          int,
          Pointer<Uint8>,
          Pointer<Uint8>,
          int,
          Pointer<Uint8>,
          int,
          int,
          int,
          Pointer<Pointer<Void>>,
        )
      >('CCCryptorCreateWithMode');
  static final _update = _system
      .lookupFunction<
        Int32 Function(Pointer<Void>, Pointer<Uint8>, Size, Pointer<Uint8>, Size, Pointer<Size>),
        int Function(Pointer<Void>, Pointer<Uint8>, int, Pointer<Uint8>, int, Pointer<Size>)
      >('CCCryptorUpdate');
  static final _release = _system.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>(
    'CCCryptorRelease',
  );

  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    // First counter block · key · the handle · how much was written · the data's piece.
    final room = math.min(aesChunk, data.length);
    withWipedMemory(64 + room, (memory, bytes) {
      bytes
        ..setAll(0, nonce)
        ..setAll(16, key);
      final handle = (memory + 48).cast<Pointer<Void>>(), written = (memory + 56).cast<Size>();
      final made = _create(
        _encrypt,
        _ctr,
        _aes,
        _noPadding,
        memory,
        memory + 16,
        key.length,
        nullptr,
        0,
        0,
        _bigEndianCounter,
        handle,
      );
      if (made != 0) throw AesException('CCCryptorCreateWithMode', made);
      final cryptor = handle.value;
      try {
        for (var at = 0; at < data.length; at += room) {
          final n = math.min(room, data.length - at);
          bytes.setRange(64, 64 + n, data, at);
          final status = _update(cryptor, memory + 64, n, memory + 64, n, written);
          if (status != 0 || written.value != n) throw AesException('CCCryptorUpdate', status);
          data.setRange(at, at + n, bytes, 64);
        }
      } finally {
        _release(cryptor);
      }
    });
  }
}
