import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// "Show in Finder" (internal 389): a file or folder in the system's file manager, through the
// `vault_access` channel (macos/ios Runner/VaultAccess.swift; windows and linux
// runner/files_channel).

/// Shows files in the system's file manager.
abstract interface class FileReveal {
  /// The file manager's name, for the menus: "Finder", "Files".
  String get place;

  /// Shows [path] (absolute) there: selected in its folder where the platform can (Finder),
  /// else the folder opened (Files: a folder itself, a file's folder). Whether it went.
  Future<bool> reveal(String path, {required bool folder});
}

/// The platform's file manager; null on Android, whose Files can't be sent to an app's own folder
/// (the menus then leave the item out). Tests override it.
final fileRevealProvider = Provider<FileReveal?>(
  (ref) => switch (defaultTargetPlatform) {
    TargetPlatform.macOS => const ChannelFileReveal('Finder'),
    TargetPlatform.iOS => const ChannelFileReveal('Files'),
    TargetPlatform.windows => const ChannelFileReveal('File Explorer'),
    TargetPlatform.linux => const ChannelFileReveal('File Manager'),
    _ => null,
  },
);

final class ChannelFileReveal implements FileReveal {
  const ChannelFileReveal(this.place);

  static const _channel = MethodChannel('noteduo/vault_access');

  @override
  final String place;

  @override
  Future<bool> reveal(String path, {required bool folder}) async {
    try {
      return await _channel.invokeMethod<bool>('reveal', {'path': path, 'folder': folder}) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
