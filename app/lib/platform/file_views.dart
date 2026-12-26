import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart' show ShareParams, SharePlus, XFile;
import 'package:url_launcher/url_launcher.dart' show LaunchMode, launchUrl;
import 'package:vault/vault.dart' show nativePath;

/// What the system does with a file: opens it in its own app on a computer, shares it (share_plus).

/// What a system can do with a file.
final class FileViews {
  const FileViews({required this.canOpen, required this.canShare});

  /// This device's.
  factory FileViews.platform() => FileViews(
    canOpen: Platform.isMacOS || Platform.isWindows || Platform.isLinux,
    // Linux has no share sheet (share_plus sends only text there, by e-mail).
    canShare: !Platform.isLinux,
  );

  /// In its own app; on a phone or a tablet Share is the way there.
  final bool canOpen;
  final bool canShare;
}

final fileViewsProvider = Provider<FileViews>((ref) => FileViews.platform());

/// Opens a file (its path) in the system's app for its kind. Whether one took it.
final systemOpenProvider = Provider<Future<bool> Function(String path)>((ref) => _openFile);

Future<bool> _openFile(String path) async {
  try {
    if (Platform.isWindows) return await openWindowsFile(path);
    return await launchUrl(Uri.file(path));
  } on PlatformException {
    return false; // no app for it
  }
}

/// Opens exactly the file at [path] in its app on Windows, through our runner: url_launcher hands
/// Windows a `file:` address, which ends at a `#`. "Plan #2.md" didn't open, and
/// "tool.exe#.txt" would have run tool.exe.
@visibleForTesting
Future<bool> openWindowsFile(String path) async =>
    await const MethodChannel(
      'noteduo/vault_access',
    ).invokeMethod<bool>('open', {'path': nativePath(path, windows: true)}) ??
    false;

/// Opens [link] (a note's, an event's, a card's) in the browser or the app it belongs to, unless it
/// is one that may not ([mayOpenLink]). Whether something took it.
Future<bool> openLink(Uri link) async {
  if (!mayOpenLink(link)) return false;
  try {
    if (Platform.isWindows) {
      if (windowsFileOf(link) case final file?) return await openWindowsFile(file);
    }
    return await launchUrl(link, mode: LaunchMode.externalApplication);
  } on PlatformException {
    return false; // no app for it
  } on UnsupportedError {
    return false; // a `file:` address that is no path
  }
}

/// The file [link] is on Windows: a `file:` address, or a path typed as a link (`C:/Notes/a.pdf`
/// reads as an address of the scheme "c", and Windows would open it, or run it). Null: another
/// kind of link. Throws [UnsupportedError] for a `file:` address that is no path.
@visibleForTesting
String? windowsFileOf(Uri link) {
  if (link.scheme.length == 1) return '${link.scheme}:${Uri.decodeComponent(link.path)}';
  return link.isScheme('file') ? link.toFilePath(windows: true) : null;
}

/// The kinds of file a computer runs, installs or mounts when it is told to open
/// one: programs, scripts (Windows runs Python's with it installed), installers, disk images.
final _programs = {
  ...'appref-ms application bat chm cmd com cpl exe gadget hta jar js jse lnk msc msi msp pif'.split(' '),
  ...'ps1 psm1 reg scf scr url vb vbe vbs ws wsc wsf wsh xll diagcab settingcontent-ms library-ms'.split(' '),
  ...'msix msixbundle appx appxbundle appinstaller iso img vhd vhdx'.split(' '),
  ...'app dmg pkg mpkg terminal tool workflow action scpt scptd applescript'.split(' '),
  ...'fileloc inetloc prefpane mobileconfig'.split(' '),
  ...'appimage desktop run sh bash zsh csh ksh fish command py pyw pyz pl rb'.split(' '),
};

/// Links to Windows' own handlers that have been used to run code from a document (Follina's
/// `ms-msdt:`, a search window showing a server's programs).
const _riskySchemes = {
  'ms-msdt',
  'search-ms',
  'search',
  'ms-officecmd',
  'ms-appinstaller',
  'ms-cxh',
  'ms-cxh-full',
  // Folders and apps of Windows' own by name.
  'shell',
  'javascript',
  'vbscript',
};

/// Whether opening the file at [path] would start a program. A vault may come from anyone (a
/// shared repository), so the app opens none (internal 1334); the file manager still shows it.
bool startsAProgram(String path) {
  final name = path.substring(path.lastIndexOf(RegExp(r'[/\\]')) + 1);
  // Windows reads `a.exe:x` as a stream of a.exe.
  return _programs.contains(_extension(name)) || _programs.contains(_extension(name.split(':').first));
}

/// [name]'s extension, lowercase; Windows drops the dots and spaces a name ends in.
String _extension(String name) {
  final trimmed = name.replaceFirst(RegExp(r'[. ]+$'), '');
  final dot = trimmed.lastIndexOf('.');
  return dot < 0 ? '' : trimmed.substring(dot + 1).toLowerCase();
}

/// Whether a link in a note may go to the system: on Windows and Linux a `file:` one must be a
/// file of this computer's (an address with a server would sign in to it) and no program, and
/// none goes to a handler known to run code ([_riskySchemes], internal 1347).
bool mayOpenLink(Uri link, {bool? desktop}) {
  if (!(desktop ?? (Platform.isWindows || Platform.isLinux))) return true;
  if (_riskySchemes.contains(link.scheme.toLowerCase())) return false;
  final drive = link.scheme.length == 1;
  if (!drive && !link.isScheme('file')) return true;
  if (link.host.isNotEmpty || link.path.startsWith('//')) return false;
  try {
    return !startsAProgram(Uri.decodeComponent(link.path).replaceFirst(RegExp(r'/+$'), ''));
  } on Object {
    return false; // a path that isn't text
  }
}

/// The system's share sheet for a file.
class ShareSheet {
  const ShareSheet();

  /// Shares the file at [path] named [name]; on an iPad and the Mac the sheet points at
  /// [origin] (global). Completes when the sheet closes.
  Future<void> shareFile(String path, {required String name, required Rect origin}) async {
    // Windows' share window takes only `\` paths, and nothing without a title.
    final windows = Platform.isWindows;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(nativePath(path, windows: windows))],
        fileNameOverrides: [name],
        title: windows ? name : null,
        sharePositionOrigin: origin,
      ),
    );
  }
}

final shareSheetProvider = Provider<ShareSheet>((ref) => const ShareSheet());
