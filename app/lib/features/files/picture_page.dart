import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../../design/design.dart';
import '../../platform/file_views.dart';
import '../../services/services.dart';
import '../../surface/page_counter.dart';
import '../../surface/wide_bottom.dart';
import '../../surface/zoom_steps.dart';
import '../../workspace/workspace.dart' show PageNote;
import 'file_actions.dart';
import 'picture_info.dart';
import 'picture_strip.dart';
import 'picture_view.dart';
import 'zoomable_image.dart';

/// A picture's page: the picture as big as the page has room for, the folder's pictures in a row at the
/// bottom (a swipe, an arrow key or a tap there shows another in the same tab). On a phone its place in the
/// folder is by its name and the bar at its bottom has the row, Share, Info and Trash; a tap on the picture puts them
/// away ([bare]). A wider page's bar has its place, the row and the zoom; its buttons are in the page's header and
/// its Info in the side panel.
class PicturePage extends ConsumerStatefulWidget {
  const PicturePage({super.key, required this.path, this.note, this.bare, this.onShow, this.onTrash});

  final VaultPath path;
  final PageNote? note;

  /// A phone's: the picture alone, without the bars.
  final ValueNotifier<bool>? bare;

  /// Another picture of the folder takes this one's place; none: this one alone.
  final ValueChanged<VaultPath>? onShow;

  /// Moves it to the trash; none in a vault that can't be written.
  final ValueChanged<VaultPath>? onTrash;

  @override
  ConsumerState<PicturePage> createState() => _PicturePageState();
}

class _PicturePageState extends ConsumerState<PicturePage> {
  final _focus = FocusNode(debugLabel: 'picture');
  PageController? _pages;

  /// The folder's pictures now, this one among them.
  List<VaultPath> _pictures = const [];
  final _zoom = ImageZoom();
  bool _zoomed = false;

  /// The row is being scrolled: the picture is there at once.
  bool _scrolling = false;

  int get _shown => _pictures.indexOf(widget.path);

  @override
  void initState() {
    super.initState();
    // The arrow keys work at once when nothing else has the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = FocusManager.instance.primaryFocus;
      if (mounted && now != null && _focus.ancestors.contains(now)) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(PicturePage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _zoomed = false;
    if (old.note != widget.note) old.note?.clear(this);
  }

  @override
  void dispose() {
    widget.note?.clear(this);
    _pages?.dispose();
    _zoom.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _show(int index) {
    if (index < 0 || index >= _pictures.length || index == _shown) return;
    widget.onShow?.call(_pictures[index]);
  }

  void _scrolledTo(int index) {
    _scrolling = true;
    _show(index);
  }

  /// The pages follow the picture shown (a tap in the strip, a key, a folder that changed).
  void _follow() {
    final pages = _pages, shown = _shown;
    if (!mounted || pages == null || !pages.hasClients || shown < 0) return;
    final at = pages.page ?? 0, scrolling = _scrolling;
    _scrolling = false;
    if (scrolling) return at == shown ? null : pages.jumpToPage(shown);
    // A swipe is on its way there by itself.
    if (at.round() == shown) return;
    final over = context.glide;
    if ((at - shown).abs() > 1.5 || over == Duration.zero) return pages.jumpToPage(shown);
    unawaited(pages.animateToPage(shown, duration: over, curve: Motion.ease));
  }

  /// "2 of 3" by a phone's name; a wider page has it in its bar.
  void _say({required bool phone}) =>
      widget.note?.say(this, phone && _pictures.length > 1 ? '${_shown + 1} of ${_pictures.length}' : null);

  @override
  Widget build(BuildContext context) {
    final path = widget.path, items = ref.watch(vaultItemsProvider).value;
    final listed = [
      for (final item in items ?? const <VaultItem>[])
        if (item.path.parent == path.parent &&
            (item.kind == VaultItemKind.image || item.kind == VaultItemKind.drawing))
          item.path,
    ];
    final next = widget.onShow != null && listed.contains(path) ? listed : [path];
    // Another list (it was read, a picture came or went): the pages start again at this one.
    if (_pages == null || !_same(next, _pictures)) {
      _pictures = next;
      final before = _pages;
      _pages = PageController(initialPage: _shown);
      if (before != null) WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
    }
    final phone = PhoneToolbarPlace.of(context) != null, many = _pictures.length > 1;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _follow();
      _say(phone: phone);
    });
    final bare = phone ? widget.bare : null, safe = MediaQuery.paddingOf(context);
    final strip = many ? PictureStrip.height : 0.0;
    final room = phone
        ? EdgeInsets.only(
            top: safe.top,
            bottom: 1 + (many ? strip + 2 * _barGap : 0) + _buttonsHeight(context) + _gap,
          )
        : EdgeInsets.fromLTRB(
            _margin,
            safe.top + _margin,
            _margin,
            1 + PictureStrip.height + 2 * _barGap + wideBottom(context) + _margin,
          );
    final keys = {
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => _show(_shown + 1),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _show(_shown - 1),
      const SingleActivator(LogicalKeyboardKey.space): () => _show(_shown + 1),
      for (final meta in [true, false]) ...{
        SingleActivator(LogicalKeyboardKey.equal, meta: meta, control: !meta): () => _zoom.by(1.25),
        SingleActivator(LogicalKeyboardKey.minus, meta: meta, control: !meta): () => _zoom.by(0.8),
        SingleActivator(LogicalKeyboardKey.digit0, meta: meta, control: !meta): _zoom.fit,
      },
    };
    return CallbackShortcuts(
      bindings: keys,
      child: Focus(
        focusNode: _focus,
        child: bare == null
            ? _stage(room, phone: phone, bare: false)
            : ValueListenableBuilder(
                valueListenable: bare,
                builder: (context, bare, _) => _stage(room, phone: phone, bare: bare),
              ),
      ),
    );
  }

  /// Round a picture in a wide page, between the bar's parts, and inside the bar.
  static const _margin = 24.0, _gap = 16.0, _barGap = 8.0;

  /// A phone's buttons, down to the screen's bottom.
  static double _buttonsHeight(BuildContext context) => ToolbarNamedButton.height + _under(context);
  static double _under(BuildContext context) =>
      math.max(_barGap / 2, MediaQuery.paddingOf(context).bottom - PhoneToolbarPlace.dip);

  /// The picture shown (or swiped to), and what is over it.
  Widget _stage(EdgeInsets room, {required bool phone, required bool bare}) {
    final many = _pictures.length > 1;
    return AnimatedContainer(
      duration: context.motion(Motion.sheet),
      color: bare ? const Color(0xFF000000) : context.theme.colors.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerDown: (_) => _focus.requestFocus(),
            child: PageView.builder(
              key: ObjectKey(_pages),
              controller: _pages,
              // Zoomed in, a drag moves the picture.
              physics: _zoomed || !many ? const NeverScrollableScrollPhysics() : null,
              onPageChanged: _show,
              itemCount: _pictures.length,
              itemBuilder: (context, i) => PictureView(
                key: ValueKey(_pictures[i]),
                path: _pictures[i],
                room: room,
                zoom: _pictures[i] == widget.path ? _zoom : null,
                onTap: phone && widget.bare != null ? () => widget.bare!.value = !widget.bare!.value : null,
                onZoomed: (zoomed) {
                  if (_pictures[i] == widget.path) setState(() => _zoomed = zoomed);
                },
              ),
            ),
          ),
          if (phone) _phoneBars(shown: !bare) else _wideBar(),
        ],
      ),
    );
  }

  PictureStrip get _strip =>
      PictureStrip(pictures: _pictures, shown: _shown, onShow: _show, onScrolledTo: _scrolledTo);

  /// A phone's bar, plain as the one at the page's top and as wide as the screen: the folder's pictures, and
  /// the buttons under them.
  Widget _phoneBars({required bool shown}) => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: IgnorePointer(
      ignoring: !shown,
      child: ExcludeSemantics(
        excluding: !shown,
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: context.motion(Motion.appearTouch),
          child: ColoredBox(
            color: context.theme.colors.background,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Rule(),
                if (_pictures.length > 1)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: _barGap),
                    child: _strip,
                  ),
                Padding(
                  key: const Key('picture-bar'),
                  padding: EdgeInsets.only(bottom: _under(context)),
                  child: Row(children: [for (final button in _buttons()) Expanded(child: button)]),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _buttons() {
    final path = widget.path;
    return [
      if (ref.watch(fileViewsProvider).canShare)
        Builder(
          builder: (context) => ToolbarNamedButton(
            key: const Key('picture-share'),
            icon: const Icon(AppIcons.share),
            name: 'Share',
            onPress: () {
              final box = context.findRenderObject()! as RenderBox;
              unawaited(shareFile(context, ref, path, box.localToGlobal(Offset.zero) & box.size));
            },
          ),
        ),
      ToolbarNamedButton(
        key: const Key('picture-info'),
        icon: const Icon(AppIcons.info),
        name: 'Info',
        onPress: () => unawaited(openPictureInfo(context, path)),
      ),
      if (widget.onTrash case final onTrash?)
        ToolbarNamedButton(
          key: const Key('picture-trash'),
          icon: const Icon(AppIcons.delete),
          name: 'Trash',
          label: 'Move to Trash',
          destructive: true,
          onPress: () => onTrash(path),
        ),
    ];
  }

  /// A wide page's bar, plain as a phone's and as wide as the page: its place in the folder, the folder's
  /// pictures, the zoom.
  Widget _wideBar() => Positioned(
    left: 0,
    right: 0,
    bottom: 0,
    child: ColoredBox(
      key: const Key('picture-bar'),
      color: context.theme.colors.background,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Rule(),
          Padding(
            padding: EdgeInsets.fromLTRB(
              barOverCorner(context) ? barOfScreensRoom : _barGap,
              _barGap,
              _barGap,
              _barGap + wideBottom(context),
            ),
            child: SizedBox(
              height: PictureStrip.height,
              child: LayoutBuilder(builder: (context, box) => _wideRow(box.maxWidth)),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _wideRow(double width) {
    final count = _pictures.length;
    final zoom = ListenableBuilder(
      listenable: _zoom,
      builder: (context, _) =>
          ZoomSteps(scale: _zoom.scale, fits: _zoom.fits, onZoom: _zoom.by, onFit: _zoom.fit),
    );
    if (count < 2) return Center(child: zoom);
    // Both ends as wide, so that the row is in the middle; a narrow page has no counter.
    final end = math.max(PageCounter.widthOf(count), ZoomSteps.width);
    final counts = width >= 2 * end + PictureStrip.widthOf(math.min(count, 4)) + 2 * _gap;
    return Row(
      children: [
        if (counts)
          SizedBox(
            width: end,
            child: Align(
              alignment: Alignment.centerLeft,
              child: PageCounter(page: _shown, count: count, onPage: _show, name: 'Picture'),
            ),
          ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(left: counts ? _gap : 0, right: _gap),
            child: _strip,
          ),
        ),
        SizedBox(
          width: counts ? end : ZoomSteps.width,
          child: Align(alignment: Alignment.centerRight, child: zoom),
        ),
      ],
    );
  }

  static bool _same(List<VaultPath> a, List<VaultPath> b) =>
      a.length == b.length && Iterable<int>.generate(a.length).every((i) => a[i] == b[i]);
}
