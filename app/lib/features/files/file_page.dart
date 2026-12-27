import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../pdf/pdf_reader.dart';
import '../../pdf/pdf_view.dart';
import '../../platform/file_views.dart';
import '../../surface/desk.dart';
import '../../workspace/workspace.dart' show BoardPlace, PageFind, PageMenu, PageNote;
import 'audio_page.dart';
import 'file_actions.dart';
import 'file_card.dart';
import 'picture_page.dart';
import 'video_page.dart';

/// A vault file that isn't a note or a canvas, opened in a tab: an image to zoom (GIFs and WebPs
/// play), an SVG on a white sheet, a PDF to read and write on (`PdfView`, docs/formats/PDF.md),
/// audio and video to play (`AudioPage`, `VideoPage`); anything else gets a card with Open and Share
/// (`FileCard`). The file is read through the vault, so an encrypted one shows too.
class FilePage extends ConsumerWidget {
  const FilePage({
    super.key,
    required this.path,
    this.note,
    this.menu,
    this.reader,
    this.find,
    this.place,
    this.onPlace,
    this.onShow,
    this.onTrash,
    this.bare,
    this.strip = true,
  });

  final VaultPath path;

  /// The words by the page's name (a phone's: a PDF's page number, a picture's place in its folder).
  final PageNote? note;

  /// A PDF's additions to a phone's ⋯ menu.
  final PageMenu? menu;

  /// A PDF's: its reader, find in this page, where its tab left it.
  final PdfReader? reader;
  final PageFind? find;
  final BoardPlace? place;
  final ValueChanged<BoardPlace>? onPlace;

  /// A picture's: another of its folder takes its place here; and to the trash.
  final ValueChanged<VaultPath>? onShow, onTrash;

  /// A phone's picture or PDF: the page alone, its bars away.
  final ValueNotifier<bool>? bare;

  /// Whether a PDF's column of small pages may show.
  final bool strip;

  @override
  Widget build(BuildContext context, WidgetRef ref) => switch (path.kind) {
    VaultItemKind.pdf => ColoredBox(
      color: deskColor(context.theme.colors),
      child: PdfView(
        key: ValueKey(path),
        path: path,
        note: note,
        menu: menu,
        reader: reader,
        find: find,
        place: place,
        onPlace: onPlace,
        strip: strip,
        bare: bare,
        onShare: ref.watch(fileViewsProvider).canShare
            ? (origin) => unawaited(shareFile(context, ref, path, origin))
            : null,
      ),
    ),
    VaultItemKind.audio => _belowTop(AudioPage(key: ValueKey(path), path: path)),
    VaultItemKind.image || VaultItemKind.drawing => PicturePage(
      path: path,
      note: note,
      bare: bare,
      onShow: onShow,
      onTrash: onTrash,
    ),
    VaultItemKind.video => _belowTop(VideoPage(key: ValueKey(path), path: path)),
    _ => _belowTop(FileCard(key: const Key('file-other'), path: path)),
  };

  /// A PDF and a picture go under a phone's top bar, which a tap puts away; the others start below it.
  static Widget _belowTop(Widget page) => SafeArea(left: false, right: false, bottom: false, child: page);
}
