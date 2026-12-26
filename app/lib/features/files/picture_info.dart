import 'dart:async';

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/file_views.dart' show openLink;
import 'exif_words.dart' show placeText;
import 'file_facts.dart';
import 'picture_bytes.dart';
import 'picture_exif.dart';

/// Opens the map a place is shown on; tests override it.
final mapOpenProvider = Provider<Future<bool> Function(Uri link)>((ref) => openLink);

/// A picture's Info: its kind, size, when it was taken and added, the notes that use it, then the camera's
/// facts where the file has them, and All EXIF Data, which opens a page of everything the file says in this
/// one's place. Its rows alone: a phone's sheet ([openPictureInfo]) or the side panel is around them.
class PictureInfo extends ConsumerStatefulWidget {
  const PictureInfo({super.key, required this.path, this.onOpened});

  final VaultPath path;

  /// A note that uses it was opened.
  final VoidCallback? onOpened;

  @override
  ConsumerState<PictureInfo> createState() => _PictureInfoState();
}

/// The Info of the picture at [path] in a sheet, on a phone.
Future<void> openPictureInfo(BuildContext context, VaultPath path) => openScrollingPanel<void>(
  context,
  title: 'Info',
  (close) => PictureInfo(path: path, onOpened: close),
);

class _PictureInfoState extends ConsumerState<PictureInfo> {
  bool _all = false;

  void _show({required bool all}) {
    setState(() => _all = all);
    // The other page from its top.
    final position = Scrollable.maybeOf(context)?.position;
    if (position != null && position.hasPixels) position.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final exif = ref.watch(pictureExifProvider(widget.path)).value ?? const PictureExif();
    return LightMorphPages(
      child: _all && !exif.isEmpty
          ? KeyedSubtree(key: const Key('picture-exif'), child: _everything(exif))
          : KeyedSubtree(key: const Key('picture-facts'), child: _facts(exif)),
    );
  }

  Widget _facts(PictureExif exif) {
    final item = ref.watch(fileItemProvider(widget.path));
    final uses = ref.watch(fileUsesProvider(widget.path)).value ?? const <VaultPath>[];
    final size = ref.watch(pictureSizeProvider(widget.path)).value;
    return _column([
      FactRow('Kind', kindText(widget.path)),
      if (size != null || item != null)
        FactRow(
          'Size',
          [if (size != null) pixelsText(size), if (item != null) fileSizeText(item.size)].join(', '),
        ),
      if (exif.taken case final taken?) FactRow('Taken', taken),
      if (item != null) FactRow('Added', dateText(item)),
      if (uses.isEmpty)
        const FactRow('Used in', 'No notes', muted: true)
      else
        FactRow.of(
          'Used in',
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: context.tokens.gap,
            children: [
              for (final use in uses.take(_mostUses)) FileUseLink(path: use, onOpened: widget.onOpened),
              if (uses.length > _mostUses)
                Text('and ${uses.length - _mostUses} more', style: context.text.mutedSm),
            ],
          ),
        ),
      if (exif.camera.isNotEmpty || exif.place != null) ...[
        _line,
        const _Heading('Camera'),
        for (final row in exif.camera) FactRow(row.name, row.value),
        if (exif.place case final place?) FactRow.of('Location', _MapLink(place: place)),
      ],
      if (!exif.isEmpty) ...[
        _line,
        FTappable(
          key: const Key('picture-all-exif'),
          onPress: () => _show(all: true),
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: context.tokens.gap * 1.25),
            child: Row(
              children: [
                Expanded(child: Text('All EXIF Data', style: context.text.sm.medium)),
                Icon(FLucideIcons.chevronRight, size: 16, color: context.theme.colors.mutedForeground),
              ],
            ),
          ),
        ),
      ],
    ]);
  }

  Widget _everything(PictureExif exif) => _column([
    PanelTitle('EXIF Data', style: context.text.sm.semiBold, onBack: _back),
    for (final (i, group) in exif.groups.indexed) ...[
      if (i > 0) _line,
      _Heading(group.title),
      for (final row in group.rows) FactRow(row.name, row.value),
    ],
  ]);

  // One callback: the header asks whether it changed.
  void _back() => _show(all: false);

  static Widget _column(List<Widget> rows) =>
      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);

  Widget get _line => Padding(
    padding: EdgeInsets.symmetric(vertical: context.tokens.gap),
    child: const Rule(),
  );

  /// The most notes listed.
  static const _mostUses = 5;
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: context.tokens.gap * (context.isTouch ? 0.7 : 1)),
    child: Semantics(header: true, child: Text(text, style: context.text.sm.semiBold)),
  );
}

/// A fact's name and its value at the other end.
class FactRow extends StatelessWidget {
  const FactRow(this.name, String this.value, {super.key, this.muted = false}) : child = null;

  const FactRow.of(this.name, Widget this.child, {super.key}) : value = null, muted = false;

  final String name;
  final String? value;
  final Widget? child;

  /// Said quietly: there is none.
  final bool muted;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: context.tokens.gap * (context.isTouch ? 0.7 : 1)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.tokens.gap * 2,
      children: [
        // Its own width, so the value has the rest; a long name wraps.
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 136 * context.tokens.scaling),
          child: Text(name, style: context.text.mutedSm),
        ),
        Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child:
                child ??
                Text(value!, textAlign: TextAlign.end, style: muted ? context.text.mutedSm : context.text.sm),
          ),
        ),
      ],
    ),
  );
}

/// "38.7223, −9.1393", which opens the map there.
class _MapLink extends ConsumerWidget {
  const _MapLink({required this.place});

  final ({double latitude, double longitude}) place;

  Uri get _link {
    final at = '${place.latitude},${place.longitude}';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => Uri.https('maps.apple.com', '/', {'ll': at, 'q': at}),
      _ => Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': at}),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => FTappable(
    key: const Key('picture-place'),
    onPress: () => unawaited(ref.read(mapOpenProvider)(_link)),
    child: Text(
      placeText(place),
      style: context.text.sm.medium.copyWith(color: context.theme.colors.primary),
    ),
  );
}
