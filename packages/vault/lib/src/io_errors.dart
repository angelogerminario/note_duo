import 'dart:io';

enum FsErrorKind { notFound, exists, denied, other }

/// What the system's error [code] means: Windows numbers its errors differently, and Linux and
/// the Mac differ on a folder that isn't empty (39, 66).
FsErrorKind fsErrorKind(int? code, {bool notFound = false, bool? windows}) {
  if (notFound) return FsErrorKind.notFound;
  if (windows ?? Platform.isWindows) {
    return switch (code) {
      2 || 3 => FsErrorKind.notFound, // FILE_NOT_FOUND, PATH_NOT_FOUND
      80 || 183 || 145 => FsErrorKind.exists, // FILE_EXISTS, ALREADY_EXISTS, DIR_NOT_EMPTY
      5 || 19 => FsErrorKind.denied, // ACCESS_DENIED, WRITE_PROTECT
      _ => FsErrorKind.other,
    };
  }
  return switch (code) {
    2 => FsErrorKind.notFound, // ENOENT
    17 || 39 || 66 => FsErrorKind.exists, // EEXIST, ENOTEMPTY (Linux, Mac)
    1 || 13 => FsErrorKind.denied, // EPERM, EACCES
    _ => FsErrorKind.other,
  };
}

/// How long to wait before each new try of [whileShared].
const _waits = [Duration(milliseconds: 10), Duration(milliseconds: 40), Duration(milliseconds: 150)];

/// Whether Windows refused because another program has the file open for a moment (a virus
/// scanner, its search, Obsidian): ACCESS_DENIED, SHARING_VIOLATION, LOCK_VIOLATION.
bool isSharedError(Object error, {bool? windows}) =>
    (windows ?? Platform.isWindows) &&
    error is FileSystemException &&
    const {5, 32, 33}.contains(error.osError?.errorCode);

/// [body] (a rename, a delete), tried again for 200 ms while Windows says another program has the
/// file. Elsewhere an open file never stands in the way: one try.
Future<T> whileShared<T>(
  Future<T> Function() body, {
  bool? windows,
  Future<void> Function(Duration wait)? pause,
}) async {
  for (final wait in _waits) {
    try {
      return await body();
    } on FileSystemException catch (e) {
      if (!isSharedError(e, windows: windows)) rethrow;
      await (pause ?? Future<void>.delayed)(wait);
    }
  }
  return body();
}

/// [whileShared] for dart:io's synchronous calls (git's work, off the UI isolate).
T whileSharedSync<T>(T Function() body, {bool? windows, void Function(Duration wait)? pause}) {
  for (final wait in _waits) {
    try {
      return body();
    } on FileSystemException catch (e) {
      if (!isSharedError(e, windows: windows)) rethrow;
      (pause ?? sleep)(wait);
    }
  }
  return body();
}
