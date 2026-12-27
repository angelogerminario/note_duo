import 'package:duo_ui/duo_ui.dart' show FBuildContext;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../ink/ink_environment.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'board/canvas_board.dart';
import 'board/canvas_clipboard.dart';
import 'canvas_save_problem.dart';
import 'document/canvas_document_provider.dart';
import 'recording/recording_files.dart';

/// A canvas page in a tab: its open document's board, or why there is none.
class CanvasView extends ConsumerWidget {
  const CanvasView({
    super.key,
    required this.path,
    this.pickFile,
    this.pickImage,
    this.place,
    this.onPlace,
    this.find,
    this.menu,
  });

  final VaultPath path;

  /// Picks a note or file for a note card (the shell's quick switcher).
  final Future<VaultPath?> Function(BuildContext context)? pickFile;

  /// Picks an image of the vault for a paper canvas's pages (the shell's image picker).
  final Future<VaultPath?> Function(BuildContext context)? pickImage;

  /// Where the board was left, and where to tell where it is (its tab's view state).
  final BoardPlace? place;
  final ValueChanged<BoardPlace>? onPlace;

  /// The page's find.
  final PageFind? find;

  /// The page's additions to a phone's ⋯ menu (the canvas's settings, internal 1201).
  final PageMenu? menu;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (ref.watch(canvasDocumentProvider(path))) {
    // The same board widget on every change: only a board turning unreadable rebuilds here.
    AsyncData(value: final document?) => ListenableBuilder(
      listenable: document,
      builder: (context, board) =>
          document.doc == null ? const _Message('This file isn’t a valid canvas.') : board!,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CanvasBoard(
            document: document,
            clipboard: ref.watch(canvasClipboardProvider),
            ink: ref.watch(inkEnvironmentProvider),
            pickFile: pickFile,
            pickImage: pickImage,
            // In a new tab: the board stays where it was.
            openFile: (file) => ref
                .read(workspaceProvider.notifier)
                .open(Destination.open(file, file.kind), newTab: true, from: CanvasDestination(path)),
            place: place,
            onPlace: onPlace,
            find: find,
            menu: menu,
            readNote: (path) async => ref.read(openVaultProvider).value?.vault.readText(path),
            recordings: ref.watch(canvasRecordingsProvider(path)),
            saveFiles: (files) async => switch (ref.read(noteActionsProvider)) {
              final actions? => actions.attachIncoming(files, beside: path),
              null => throw const VaultReadOnly(),
            },
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: CanvasSaveProblem(
              document: document,
              recordings: ref.watch(canvasRecordingsProvider(path)),
            ),
          ),
        ],
      ),
    ),
    AsyncData() => const _Message('This canvas isn’t in the vault.'),
    AsyncError() => const _Message('This canvas can’t be opened.'),
    _ => const SizedBox.shrink(),
  };
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(text, style: TextStyle(color: context.theme.colors.mutedForeground)),
  );
}
