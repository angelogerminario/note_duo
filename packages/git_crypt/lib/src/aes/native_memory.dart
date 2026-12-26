import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Runs [use] with [size] bytes of native memory, wiped before they are given back: keys and
/// notes go through them.
T withWipedMemory<T>(int size, T Function(Pointer<Uint8> memory, Uint8List bytes) use) {
  final memory = calloc<Uint8>(size);
  final bytes = memory.asTypedList(size);
  try {
    return use(memory, bytes);
  } finally {
    bytes.fillRange(0, size, 0);
    calloc.free(memory);
  }
}

final class AesException implements Exception {
  const AesException(this.step, this.status);

  final String step;
  final int status;

  @override
  String toString() => 'AesException: $step gave $status';
}
