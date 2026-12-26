import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;

/// The system's file and folder dialogs couldn't open: said plainly where one was asked for.
final class FileDialogUnavailable implements Exception {
  const FileDialogUnavailable();

  String get message =>
      'This desktop has no file dialog for apps. Install xdg-desktop-portal and one of its backends '
      '(xdg-desktop-portal-gtk, -gnome or -kde), then try again.';

  @override
  String toString() => message;
}

/// What the dialog [open]s gives back. On Linux the dialogs are the desktop portal's, a service some
/// desktops run without: there its failure is a [FileDialogUnavailable] instead of D-Bus's own words.
Future<T> fileDialog<T>(Future<T> Function() open) async {
  if (defaultTargetPlatform != TargetPlatform.linux) return open();
  try {
    return await open();
  } on Object catch (_, stack) {
    Error.throwWithStackTrace(const FileDialogUnavailable(), stack);
  }
}
