import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/file_views.dart';
import '../../services/services.dart';

/// Opens [path] in the system's app for its kind. The file itself, or in an encrypted vault a decrypted
/// copy, gone with the vault (the app says nothing when it is done).
Future<void> openInItsApp(BuildContext context, WidgetRef ref, VaultPath path) async {
  final files = ref.read(readableFilesProvider);
  if (files == null) return;
  if (startsAProgram(path.name)) return _showError(context, 'Note Duo can’t open programs.');
  final open = ref.read(systemOpenProvider);
  await _withFile(context, files, path, keep: true, (file) async {
    if (runsWhenOpened(file)) {
      if (context.mounted) _showError(context, 'Note Duo can’t open programs.');
      return;
    }
    if (await open(file) || !context.mounted) return;
    _showError(context, 'No app on this computer opens “${path.name}”.');
  });
}

/// The share sheet for [path], pointing at [origin] (global) on an iPad and the Mac.
Future<void> shareFile(BuildContext context, WidgetRef ref, VaultPath path, Rect origin) async {
  final files = ref.read(readableFilesProvider);
  final sheet = ref.read(shareSheetProvider);
  if (files == null) return;
  await _withFile(
    context,
    files,
    path,
    // Windows' share window answers before the other app has read the file.
    keep: defaultTargetPlatform == TargetPlatform.windows,
    (file) => sheet.shareFile(file, name: path.name, origin: origin),
  );
}

Future<void> _withFile(
  BuildContext context,
  ReadableFiles files,
  VaultPath path,
  Future<void> Function(String file) show, {
  bool keep = false,
}) async {
  final ReadableFile file;
  try {
    file = await files.open(path);
  } on Object catch (error) {
    if (context.mounted) _showError(context, describeFileError(error));
    return;
  }
  try {
    await show(file.path);
  } finally {
    if (!keep) await file.done();
  }
}

void _showError(BuildContext context, String message) =>
    showMessage(context, key: const Key('file-error'), title: 'Couldn’t open the file', message: message);

/// Share in a file's page header, where the system has it.
class FileShareButton extends ConsumerWidget {
  const FileShareButton({super.key, required this.path});

  final VaultPath path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(fileViewsProvider).canShare) return const SizedBox.shrink();
    final ready = ref.watch(readableFilesProvider) != null;
    return Builder(
      builder: (context) => ChromeButton(
        key: const Key('file-share'),
        icon: AppIcons.share,
        semanticsLabel: 'Share',
        onPress: ready
            ? () {
                final box = context.findRenderObject()! as RenderBox;
                unawaited(shareFile(context, ref, path, box.localToGlobal(Offset.zero) & box.size));
              }
            : null,
      ),
    );
  }
}
