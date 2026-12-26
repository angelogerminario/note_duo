import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart' show IconData;

import '../platform/device_auth.dart';
import '../platform/system_words.dart';
import '../services/services.dart';

/// The icon of a vault's kind (internal DESIGN §5: Lucide).
IconData vaultIcon(VaultKind kind) => switch (kind) {
  VaultKind.builtIn => FLucideIcons.hardDrive,
  VaultKind.folder => FLucideIcons.folderOpen,
  VaultKind.git => FLucideIcons.gitBranch,
};

/// Where the app's own folder shows: in Files on iOS (which names the device: On My iPad), in
/// Documents on Windows and Linux.
String get appFolderPlace => switch (defaultTargetPlatform) {
  TargetPlatform.iOS => 'Files › On My ${SystemWords.here.deviceName} › $iosAppName',
  TargetPlatform.windows || TargetPlatform.linux => 'Documents › Note Duo',
  _ => 'Note Duo’s folder',
};

/// Where a vault is, in words.
String vaultPlace(VaultRecord record) => switch (record.kind) {
  VaultKind.builtIn => '$appFolderPlace › ${record.folderName}',
  VaultKind.folder => '${_lastParts(record.path ?? record.name)}${record.isReadOnly ? ' · read-only' : ''}',
  VaultKind.git => 'Git · $appFolderPlace › ${record.folderName}',
};

/// Where a vault is, short enough for a row of the vault list: "On this iPhone", "Git · octo/notes"
/// ([repository], where it is known), "iCloud Drive › Recipes".
String vaultPlaceShort(VaultRecord record, {String? repository}) => switch (record.kind) {
  VaultKind.builtIn => 'On this ${SystemWords.here.deviceName}',
  VaultKind.folder => vaultPlace(record),
  VaultKind.git => repository == null ? 'Git' : 'Git · $repository',
};

/// A picked folder's path as the system's file manager says it: iCloud Drive by its name (an app's
/// own folder there by the app's), else its last two parts.
String _lastParts(String path) {
  final parts = path.split('/').where((p) => p.isNotEmpty).toList();
  final cloud = parts.lastIndexOf('Mobile Documents') + 1;
  if (cloud > 0 && cloud < parts.length) {
    final app = parts[cloud].split('~').last;
    final inside = parts.sublist(cloud + 1);
    if (app != 'CloudDocs' && inside.firstOrNull == 'Documents') inside.removeAt(0);
    return [
      'iCloud Drive',
      if (app != 'CloudDocs') '${app[0].toUpperCase()}${app.substring(1)}',
      if (inside.length > 2) '…',
      ...inside.skip(inside.length > 2 ? inside.length - 2 : 0),
    ].join(' › ');
  }
  return parts.length <= 2 ? parts.join(' › ') : '… › ${parts.sublist(parts.length - 2).join(' › ')}';
}

/// What the device unlocks with, as an icon (Face ID, Touch ID, Optic ID, Windows Hello, the passcode).
IconData biometryIcon(Biometry b) => switch (b) {
  Biometry.faceID => FLucideIcons.scanFace,
  Biometry.touchID => FLucideIcons.fingerprint,
  Biometry.opticID => FLucideIcons.eye,
  Biometry.windowsHello => FLucideIcons.scanFace,
  Biometry.none => FLucideIcons.lockKeyhole,
};

/// What a vault holds: "93 notes · 38 files", "1 note".
String contentsWords(int notes, int files) => [
  notes == 1 ? '1 note' : '$notes notes',
  if (files > 0) files == 1 ? '1 file' : '$files files',
].join(' · ');
