import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../features/library/library.dart';
import '../platform/incoming_files.dart';
import '../workspace/workspace.dart';
import 'app_screen.dart';
import 'shell_state.dart';

/// Asks where files other apps gave go, while a vault's screens are up ([showSaveIncoming]); one
/// that is this vault's own (opened from the Files app) opens instead.
class IncomingScreens extends ConsumerStatefulWidget {
  const IncomingScreens({super.key, required this.root, required this.child});

  /// The open vault's folder.
  final String root;
  final Widget child;

  @override
  ConsumerState<IncomingScreens> createState() => _IncomingScreensState();
}

class _IncomingScreensState extends ConsumerState<IncomingScreens> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual(incomingFilesProvider, (_, files) => _came());
    // Those that opened the app, or wait for this vault.
    WidgetsBinding.instance.addPostFrameCallback((_) => _came());
  }

  Future<void> _came() async {
    if (_asking || !mounted) return;
    final files = ref.read(incomingFilesProvider);
    if (files.isEmpty) return;
    _asking = true;
    try {
      final own = files.length == 1 ? pathWithin(widget.root, files.single.original) : null;
      if (own != null) {
        ref.read(appScreenProvider.notifier).go(AppScreen.notes);
        ref.read(shellProvider.notifier).showPage();
        ref.read(workspaceProvider.notifier).open(Destination.open(own, own.kind));
        await ref.read(incomingFilesProvider.notifier).done(files);
      } else {
        await showSaveIncoming(context, ref, files);
      }
    } finally {
      _asking = false;
    }
    // More came while it asked; none of these when they wait for another vault.
    if (mounted && !identical(ref.read(incomingFilesProvider), files)) unawaited(_came());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Where the file at [file] is in the vault at [root]; null when it isn't there. iOS says a path
/// with `/private` before it or without.
VaultPath? pathWithin(String root, String? file) {
  if (file == null) return null;
  String plain(String path) => path.startsWith('/private/') ? path.substring('/private'.length) : path;
  final folder = plain(root.endsWith('/') ? root : '$root/'), path = plain(file);
  return path.startsWith(folder) ? VaultPath.tryParse(path.substring(folder.length)) : null;
}
