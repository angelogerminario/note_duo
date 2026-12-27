// The few system calls `dart:io` has no name for.
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

final _process = DynamicLibrary.process();

/// Lets the file at [path] be run (rwxr-xr-x). Nothing to do on Windows.
void makeRunnable(String path) {
  if (Platform.isWindows) return;
  final chmod = _process
      .lookupFunction<Int Function(Pointer<Utf8>, UnsignedInt), int Function(Pointer<Utf8>, int)>('chmod');
  final name = path.toNativeUtf8();
  try {
    if (chmod(name, 0x1ed) != 0) throw FileSystemException('Can’t be made a program', path);
  } finally {
    malloc.free(name);
  }
}

/// The folders at [a] and [b] trade places in one step, so there is a whole one at [a] whenever the
/// computer stops. Throws where the system or its disk can't: Windows never, Linux from 3.15 on with
/// glibc 2.28 and most of its file systems, the Mac with APFS (for the tests).
void exchangeFolders(String a, String b) {
  if (Platform.isWindows) throw const FileSystemException('Folders can’t trade places here');
  final from = a.toNativeUtf8(), to = b.toNativeUtf8();
  try {
    final int done;
    if (Platform.isMacOS) {
      done = _process
          .lookupFunction<
            Int Function(Pointer<Utf8>, Pointer<Utf8>, UnsignedInt),
            int Function(Pointer<Utf8>, Pointer<Utf8>, int)
          >('renamex_np')(from, to, 2 /* RENAME_SWAP */);
    } else {
      done = _process
          .lookupFunction<
            Int Function(Int, Pointer<Utf8>, Int, Pointer<Utf8>, UnsignedInt),
            int Function(int, Pointer<Utf8>, int, Pointer<Utf8>, int)
          >('renameat2')(_here, from, _here, to, 2 /* RENAME_EXCHANGE */);
    }
    if (done != 0) throw FileSystemException('Folders can’t trade places here', a);
  } on ArgumentError {
    throw FileSystemException('This system can’t trade folders', a); // an old libc without the call
  } finally {
    malloc.free(from);
    malloc.free(to);
  }
}

const _here = -100; // AT_FDCWD
