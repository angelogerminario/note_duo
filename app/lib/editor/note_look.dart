import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'note_links.dart';
import 'note_top.dart';
import 'view/note_preview.dart';

/// What a [FileLook] shows of a file: a note's `text`, a picture's `bytes`, or its name alone.
typedef _Look = ({VaultPath path, String? text, Uint8List? bytes});

/// A look at the file at [path] before it is opened: a note's name over its first lines, drawn as a
/// link's preview draws them ([NotePreview]); a picture; the name of any other file. It is read once
/// [path] has stayed for [rest], so going through a list costs nothing; meanwhile the last one stays,
/// and an answer that comes after another path is asked for is dropped.
class FileLook extends ConsumerStatefulWidget {
  const FileLook({super.key, required this.path, this.rest = const Duration(milliseconds: 120)});

  /// Null: nothing to show.
  final VaultPath? path;
  final Duration rest;

  @override
  ConsumerState<FileLook> createState() => _FileLookState();
}

class _FileLookState extends ConsumerState<FileLook> {
  Timer? _timer;
  _Look? _look;

  /// The page, not built again with the rows beside it.
  final _page = MadeOnce();

  @override
  void initState() {
    super.initState();
    _ask();
  }

  @override
  void didUpdateWidget(FileLook old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _ask();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _ask() {
    _timer?.cancel();
    final path = widget.path;
    if (path == null || path == _look?.path) return;
    _timer = Timer(widget.rest, () => unawaited(_read(path)));
  }

  Future<void> _read(VaultPath path) async {
    final vault = ref.read(openVaultProvider).value?.vault;
    if (vault == null) return;
    String? text;
    Uint8List? bytes;
    try {
      if (path.kind == VaultItemKind.note) {
        text = previewText(await readNoteTop(vault, path), title: path.stem);
      } else if (path.kind == VaultItemKind.image) {
        bytes = await vault.readBytes(path);
      }
    } on Object {
      // Gone or unreadable: its name alone.
    }
    if (mounted && widget.path == path) setState(() => _look = (path: path, text: text, bytes: bytes));
  }

  @override
  Widget build(BuildContext context) {
    final look = _look;
    if (look == null || widget.path == null) return const SizedBox.expand();
    return _page(
      look,
      () => _LookPage(
        key: ValueKey(look.path),
        look: look,
        links: WorkspaceLinks(ProviderScope.containerOf(context, listen: false), look.path),
      ),
    );
  }
}

class _LookPage extends StatelessWidget {
  const _LookPage({super.key, required this.look, required this.links});

  final _Look look;
  final WorkspaceLinks links;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, text = look.text, bytes = look.bytes;
    final note = look.path.kind == VaultItemKind.note;
    return SingleChildScrollView(
      key: const Key('file-look'),
      padding: EdgeInsets.all(tokens.gap * 2.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: tokens.gap * 1.5,
        children: [
          Text(note ? look.path.stem : look.path.name, style: context.text.heading),
          if (text != null && text.trim().isEmpty)
            Text('Empty note', style: context.text.mutedSm)
          else if (text != null)
            NotePreview(
              text: text,
              embed: links.embed,
              textSize: context.text.sm.fontSize ?? 14,
              maxHeight: double.maxFinite,
            )
          else if (bytes != null)
            Image(
              image: CappedImage.memory(bytes, width: 1024),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
        ],
      ),
    );
  }
}
