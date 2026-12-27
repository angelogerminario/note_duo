import 'dart:ffi';
import 'dart:math' as math;
import 'dart:typed_data';

import 'aes_ctr.dart';
import 'native_memory.dart';

/// CNG, part of Windows (bcrypt.h). It has no CTR: the counter blocks are encrypted one by one
/// (ECB, what CTR is made of) and XORed here.
final class WindowsAes implements AesCtr {
  /// `BCRYPT_AES_ECB_ALG_HANDLE`, there since Windows 10.
  static const _aesEcb = 0x000001b1;

  static final _bcrypt = DynamicLibrary.open('bcrypt.dll');
  static final _makeKey = _bcrypt
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<IntPtr>, Pointer<Uint8>, Uint32, Pointer<Uint8>, Uint32, Uint32),
        int Function(int, Pointer<IntPtr>, Pointer<Uint8>, int, Pointer<Uint8>, int, int)
      >('BCryptGenerateSymmetricKey');
  static final _encrypt = _bcrypt
      .lookupFunction<
        Int32 Function(
          IntPtr,
          Pointer<Uint8>,
          Uint32,
          Pointer<Void>,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint8>,
          Uint32,
          Pointer<Uint32>,
          Uint32,
        ),
        int Function(
          int,
          Pointer<Uint8>,
          int,
          Pointer<Void>,
          Pointer<Uint8>,
          int,
          Pointer<Uint8>,
          int,
          Pointer<Uint32>,
          int,
        )
      >('BCryptEncrypt');
  static final _destroyKey = _bcrypt.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
    'BCryptDestroyKey',
  );

  @override
  void apply(Uint8List key, Uint8List nonce, Uint8List data) {
    // Key · the handle · how much was written · the counter blocks.
    final room = math.min(aesChunk, (data.length + 15) & ~15);
    withWipedMemory(48 + room, (memory, bytes) {
      bytes.setAll(0, key);
      final handle = (memory + 32).cast<IntPtr>(), written = (memory + 40).cast<Uint32>();
      final made = _makeKey(_aesEcb, handle, nullptr, 0, memory, key.length, 0);
      if (made != 0) throw AesException('BCryptGenerateSymmetricKey', made);
      final aes = handle.value;
      try {
        final blocks = memory + 48;
        final stream = Uint8List.sublistView(bytes, 48);
        for (var at = 0; at < data.length; at += room) {
          final n = math.min(room, data.length - at), full = (n + 15) & ~15;
          fillCounterBlocks(stream, nonce, at ~/ 16, full ~/ 16);
          final status = _encrypt(aes, blocks, full, nullptr, nullptr, 0, blocks, full, written, 0);
          if (status != 0 || written.value != full) throw AesException('BCryptEncrypt', status);
          xorInto(data, at, stream, n);
        }
      } finally {
        _destroyKey(aes);
      }
    });
  }
}

/// [count] of CTR's blocks into [out]: `nonce · i`, i from [first].
void fillCounterBlocks(Uint8List out, Uint8List nonce, int first, int count) {
  final numbers = ByteData.sublistView(out);
  for (var i = 0; i < count; i++) {
    out.setRange(i * 16, i * 16 + 12, nonce);
    numbers.setUint32(i * 16 + 12, first + i);
  }
}

/// XORs [n] bytes of [stream] into [data] from [at].
void xorInto(Uint8List data, int at, Uint8List stream, int n) {
  for (var i = 0; i < n; i++) {
    data[at + i] ^= stream[i];
  }
}
