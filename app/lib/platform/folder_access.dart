import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_folders.dart';

// Dart side of the `vault_access` channel (internal PLAN §5.5; ios/Runner/VaultAccess.swift,
// macos/Runner/VaultAccess.swift, Android's VaultAccess.kt): pick a folder, keep it by a
// security-scoped bookmark (Android: its path, with All files access), start and stop access.
// Once access is started, dart:io works on the folder. No coordinated I/O and no file presenter yet.

/// A folder the user picked (Files on iOS, an open panel on the Mac, the system's dialog elsewhere).
final class PickedFolder {
  const PickedFolder({required this.path, required this.name, required this.bookmark});

  final String path, name;

  /// Security-scoped bookmark, base64.
  final String bookmark;
}

/// Access to a picked folder, started from its bookmark. [release] stops it.
final class FolderGrant {
  FolderGrant({required this.path, this.freshBookmark, required Future<void> Function() release})
    : _release = release;

  final String path;

  /// Set when the bookmark was stale: store this one instead.
  final String? freshBookmark;
  final Future<void> Function() _release;
  bool _released = false;

  Future<void> release() async {
    if (_released) return;
    _released = true;
    await _release();
  }
}

/// The folder can't be reached any more (moved, deleted, its provider signed out, permission
/// revoked).
final class FolderUnavailable implements Exception {
  const FolderUnavailable(this.message);

  final String message;

  @override
  String toString() => 'FolderUnavailable($message)';
}

abstract interface class FolderAccess {
  /// The platform has a folder picker.
  bool get canPick;

  /// Shows the picker; null when the user cancels.
  Future<PickedFolder?> pick();

  /// Resolves [bookmark] and starts access ([FolderUnavailable] when it can't).
  Future<FolderGrant> open(String bookmark);
}

final class ChannelFolderAccess implements FolderAccess {
  const ChannelFolderAccess();

  static const _channel = MethodChannel('noteduo/vault_access');

  @override
  bool get canPick => Platform.isIOS || Platform.isMacOS || Platform.isAndroid;

  @override
  Future<PickedFolder?> pick() async {
    final Map<String, Object?>? result;
    try {
      result = await _channel.invokeMapMethod<String, Object?>('pick');
    } on PlatformException catch (e) {
      // Android: All files access refused, a cloud drive's folder (VaultAccess.kt).
      throw FolderUnavailable(e.message ?? e.code);
    }
    if (result == null) return null;
    return PickedFolder(
      path: result['path']! as String,
      name: result['name']! as String,
      bookmark: result['bookmark']! as String,
    );
  }

  @override
  Future<FolderGrant> open(String bookmark) async {
    final Map<String, Object?> result;
    try {
      result = (await _channel.invokeMapMethod<String, Object?>('open', {'bookmark': bookmark}))!;
    } on PlatformException catch (e) {
      throw FolderUnavailable(e.message ?? e.code);
    }
    final token = result['token']! as String;
    return FolderGrant(
      path: result['path']! as String,
      freshBookmark: result['bookmark'] as String?,
      release: () => _channel.invokeMethod<void>('release', {'token': token}),
    );
  }
}

/// The platform's folder access; tests override it with a fake.
final folderAccessProvider = Provider<FolderAccess>(
  (ref) => Platform.isWindows || Platform.isLinux ? const PathFolderAccess() : const ChannelFolderAccess(),
);
