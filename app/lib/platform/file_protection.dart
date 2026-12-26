import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// iOS Data Protection classes the app sets (ENCRYPTION.md "Locked iPhones and iPads").
enum ProtectionClass {
  /// Unreadable while the phone is locked, except a file already open (a save in progress).
  completeUnlessOpen,

  /// The system default: readable once the phone was unlocked after starting.
  completeUntilFirstUserAuthentication,
}

/// Sets Data Protection on files (`ios/Runner/FileProtection.swift`). Elsewhere it does
/// nothing: the Mac has no per-file classes.
abstract interface class FileProtection {
  /// Whether this device has Data Protection classes (iOS).
  bool get isSupported;

  /// [root], every file and folder in it (except `.git` at its root) and, through the folders,
  /// the files made later. False when it didn't stick (a provider's folder).
  Future<bool> protectFolder(String root, ProtectionClass protection);

  /// These files, when they exist (the index and its -wal and -shm).
  Future<void> protectFiles(List<String> paths, ProtectionClass protection);
}

final class ChannelFileProtection implements FileProtection {
  static const _channel = MethodChannel('noteduo/protection');

  @override
  bool get isSupported => Platform.isIOS;

  @override
  Future<bool> protectFolder(String root, ProtectionClass protection) async {
    if (!Platform.isIOS) return true;
    try {
      return await _channel.invokeMethod<bool>('protectFolder', {
            'path': root,
            'protection': protection.name,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> protectFiles(List<String> paths, ProtectionClass protection) async {
    if (!Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('protectFiles', {'paths': paths, 'protection': protection.name});
    } on PlatformException {
      // The index stays at the default class.
    }
  }
}

final fileProtectionProvider = Provider<FileProtection>((ref) => ChannelFileProtection());
