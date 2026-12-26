import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../ink/canvas_palette.dart';
import '../../surface/board_viewport.dart';
import '../recording/recorded_places.dart' show recordingStart;
import 'web_page.dart' show isWebAddress;

/// What a card's title strip shows: a file card's icon and name, a web card's host, a group's name; `opens`
/// where the card has the ↗ (a file, a web page; a group has none). Text cards have no strip.
typedef StripTitle = ({IconData? icon, String title, bool opens});

/// A button at a strip's end, before its ↗ (a live web card's ← and ↻); off without its
/// `onPress`.
typedef StripButton = ({Key key, IconData icon, String label, VoidCallback? onPress});

StripTitle? stripTitleOf(CanvasNode node, {KindPaths kinds = const KindPaths(), bool use24Hour = true}) => switch (node.content) {
  FileContent(:final path, :final subpath) => () {
    final file = VaultPath(path);
    if (file.kind == VaultItemKind.audio) {
      return (icon: AppIcons.audio, title: _soundName(file, use24Hour), opens: true);
    }
    final name = file.kind == VaultItemKind.note ? file.stem : file.name;
    return (icon: pathIconAmong(kinds, file), title: name + (subpath ?? ''), opens: true);
  }(),
  LinkContent(:final url) => (icon: FLucideIcons.globe, title: hostOf(url) ?? url, opens: isWebAddress(url)),
  GroupContent(:final label?) when label.isNotEmpty => (icon: null, title: label, opens: false),
  _ => null,
};

/// A recording by when it started ("26 Nov, 09:00", its year when it isn't this one's, on the device's clock); another
/// sound by its file's name.
String _soundName(VaultPath file, bool use24Hour) {
  final at = recordingStart(file.name);
  if (at == null) return file.name;
  return '${abbreviatedDate(at, thisYear: DateTime.now().year)}, ${clockTime(at, use24Hour: use24Hour)}';
}

/// A web address's host; null when it has none.
String? hostOf(String url) {
  final host = Uri.tryParse(url)?.host;
  return host == null || host.isEmpty ? null : host;
}

/// The strip's size: the same on the screen at any zoom, as Obsidian's labels,
/// so a card's strip is a part of the card that grows as you zoom out, up to a third
/// of it ([CanvasQueries.stripHeight]). A group's sits over its frame, off the cards in it.
abstract final class StripGeometry {
  /// Its height on the screen.
  static const height = 28.0;

  /// Its height in canvas points on a card of [frame] at [scale].
  static double of(CanvasRect frame, double scale) => CanvasQueries.stripHeight(frame, height / scale);

  /// [node] as the board draws it at [scale], in canvas points: a named group with its strip
  /// over its frame ([CanvasQueries.drawnFrame]).
  static CanvasRect drawn(CanvasNode node, double scale) => CanvasQueries.drawnFrame(node, height / scale);

  /// How many buttons [node]'s strip has at its end: the ↗, and on a live web card ← and ↻
  /// before it ([CardStrip.buttons]).
  static int buttons(CanvasNode node, {bool live = false}) {
    final title = stripTitleOf(node);
    if (title == null) return 0;
    return (title.opens ? 1 : 0) + (live && node.content is LinkContent && title.opens ? 2 : 0);
  }

  /// Where a tap opens [node] (the ↗, the strip's right end), in canvas points; null without one.
  static CanvasRect? openButton(CanvasNode node, double scale) {
    if (stripTitleOf(node)?.opens != true) return null;
    final f = node.frame, h = of(f, scale);
    return CanvasRect(f.right - h, f.top, h, h);
  }
}

/// [child] under the title strip of [node] (none for a card without one), inside the border. The strip follows [viewport]'s zoom without rebuilding [child]: only its height
/// changes, and what is under it moves. [onOpen]: the ↗ is a button (a card being edited, over
/// the board); without it, the board's input opens the card ([StripGeometry.openButton]).
/// [opens] false: no ↗ (a board in a note).
class CardStrip extends StatefulWidget {
  const CardStrip({
    super.key,
    required this.node,
    required this.viewport,
    required this.palette,
    required this.color,
    required this.child,
    this.opens = true,
    this.onOpen,
    this.buttons = const [],
  });

  final CanvasNode node;
  final BoardViewport viewport;
  final CanvasPalette palette;
  final Color? color;
  final Widget child;
  final bool opens;
  final VoidCallback? onOpen;

  /// Buttons before the ↗ ([StripGeometry.buttons] counts them).
  final List<StripButton> buttons;

  @override
  State<CardStrip> createState() => _CardStripState();
}

class _CardStripState extends State<CardStrip> {
  late double _scale = widget.viewport.scale;

  @override
  void initState() {
    super.initState();
    widget.viewport.addListener(_moved);
  }

  @override
  void didUpdateWidget(CardStrip old) {
    super.didUpdateWidget(old);
    if (old.viewport != widget.viewport) {
      old.viewport.removeListener(_moved);
      widget.viewport.addListener(_moved);
      _scale = widget.viewport.scale;
    }
  }

  @override
  void dispose() {
    widget.viewport.removeListener(_moved);
    super.dispose();
  }

  // A pan changes nothing here; a zoom, the strip's height.
  void _moved() {
    if (widget.viewport.scale != _scale) setState(() => _scale = widget.viewport.scale);
  }

  @override
  Widget build(BuildContext context) {
    final title = stripTitleOf(widget.node, kinds: NoteKinds.of(context), use24Hour: context.use24Hour);
    if (title == null) return widget.child;
    final h = StripGeometry.of(widget.node.frame, _scale);
    return Column(
      children: [
        SizedBox(
          key: ValueKey('strip-${widget.node.id}'),
          height: h,
          child: LayoutBuilder(
            // Laid out at its size on the screen, then scaled to the card's: its text stays sharp.
            builder: (context, box) => FittedBox(
              fit: BoxFit.fill,
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: box.maxWidth * StripGeometry.height / h,
                height: StripGeometry.height,
                child: _Bar(
                  id: widget.node.id,
                  title: title,
                  palette: widget.palette,
                  color: widget.color,
                  opens: widget.opens && title.opens,
                  onOpen: widget.onOpen,
                  buttons: widget.buttons,
                ),
              ),
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}

/// The strip itself, at its size on the screen: the card's color, the icon and title at the
/// start, the ↗ at the end.
class _Bar extends StatelessWidget {
  const _Bar({
    required this.id,
    required this.title,
    required this.palette,
    required this.color,
    required this.opens,
    required this.onOpen,
    required this.buttons,
  });

  final String id;
  final StripTitle title;
  final CanvasPalette palette;
  final Color? color;
  final bool opens;
  final VoidCallback? onOpen;
  final List<StripButton> buttons;

  @override
  Widget build(BuildContext context) {
    const side = StripGeometry.height;
    final arrow = Icon(AppIcons.open, size: 16, color: palette.dim);
    return ColoredBox(
      color: palette.strip(color),
      child: Row(
        children: [
          const SizedBox(width: 8),
          if (title.icon case final icon?) ...[
            Icon(icon, size: 14, color: palette.dim),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(
              title.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.sm.copyWith(color: palette.text, fontWeight: FontWeight.w600),
            ),
          ),
          for (final b in buttons)
            SizedBox.square(
              dimension: side,
              child: FTappable(
                key: b.key,
                semanticsLabel: b.label,
                onPress: b.onPress,
                child: Center(
                  child: Icon(
                    b.icon,
                    size: 15,
                    color: b.onPress == null ? palette.dim.withValues(alpha: 0.4) : palette.dim,
                  ),
                ),
              ),
            ),
          if (opens)
            SizedBox.square(
              dimension: side,
              child: onOpen == null
                  ? Center(child: arrow)
                  : FTappable(
                      key: ValueKey('strip-open-$id'),
                      semanticsLabel: 'Open',
                      onPress: onOpen,
                      child: Center(child: arrow),
                    ),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}
