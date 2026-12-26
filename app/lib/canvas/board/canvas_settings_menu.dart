import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:json_canvas/json_canvas.dart';

import '../../design/design.dart';
import '../../surface/toolbar_edge.dart';
import 'board_actions.dart';
import 'dot_grid.dart';
import 'pdf_paper_menu.dart';

/// The toolbar ⚙'s menu (CANVAS.md §2): a paper canvas's Page Size (and orientation), Paper and Paper
/// Color (a PDF's pages: Open PDF instead), or an endless canvas's Background (on this device); where
/// the toolbar is; then, on paper, Convert to Endless… (after a warning: there is no way back to
/// paper). A change of the canvas is one undo step; the pages only on a canvas that can be changed.
List<FItemGroupMixin> canvasSettingsMenu(
  BuildContext context, {
  required BoardActions actions,
  required ToolbarEdge edge,
  required ValueChanged<ToolbarEdge>? onEdge,
  required BoardGrid grid,
  required ValueChanged<BoardGrid>? onGrid,
}) {
  final document = actions.document;
  final paper = document.doc?.paper;
  final canEdit = document.canEdit;
  final pdf = paper?.style == PaperStyle.pdf;
  void pages(CanvasPaper Function(CanvasPaper paper) change) => _apply(actions, (doc) {
    final paper = doc.paper;
    return paper == null ? doc : doc.withPaper(change(paper));
  });
  // A new shape: the page in view across the board again.
  void shape(CanvasPaper Function(CanvasPaper paper) change) {
    pages(change);
    actions.commands.zoomToFit();
  }

  MenuAction pick(
    String key,
    String title,
    IconData? icon, {
    required bool checked,
    required VoidCallback run,
  }) => MenuAction(key: Key(key), title: title, icon: icon, checked: checked, onPress: run);

  return [
    if (paper != null && canEdit)
      FItemGroup(
        children: [
          MenuSubmenu(
            key: const Key('canvas-page-size'),
            title: 'Page Size',
            icon: FLucideIcons.ruler,
            submenu: [
              FItemGroup(
                children: [
                  for (final size in PaperSize.values)
                    if (size != PaperSize.custom)
                      pick(
                        'canvas-size-${size.name}',
                        size.label,
                        null,
                        checked: paper.size == size,
                        run: () => shape((p) => p.withSize(size)),
                      ),
                  pick(
                    'canvas-size-custom',
                    'Custom…',
                    null,
                    checked: paper.size == PaperSize.custom,
                    run: () => unawaited(_customSize(context, actions, paper)),
                  ),
                ],
              ),
              FItemGroup(
                children: [
                  pick(
                    'canvas-portrait',
                    'Portrait',
                    FLucideIcons.rectangleVertical,
                    checked: !paper.isLandscape,
                    run: () => shape((p) => p.withLandscape(false)),
                  ),
                  pick(
                    'canvas-landscape',
                    'Landscape',
                    FLucideIcons.rectangleHorizontal,
                    checked: paper.isLandscape,
                    run: () => shape((p) => p.withLandscape(true)),
                  ),
                ],
              ),
            ],
          ),
          if (!pdf)
            MenuSubmenu(
              key: const Key('canvas-paper-style'),
              title: 'Paper',
              icon: paperStyleIcon(paper.style),
              submenu: [
                FItemGroup(
                  children: [
                    for (final style in PaperStyle.values)
                      if (style != PaperStyle.image && style != PaperStyle.pdf)
                        pick(
                          'canvas-style-${style.name}',
                          style.label,
                          paperStyleIcon(style),
                          checked: paper.style == style,
                          run: () => pages((p) => p.withStyle(style)),
                        ),
                    if (actions.pickImage case final pickImage?)
                      pick(
                        'canvas-style-image',
                        'Picture…',
                        paperStyleIcon(PaperStyle.image),
                        checked: paper.style == PaperStyle.image,
                        run: () => unawaited(() async {
                          final image = await pickImage(context);
                          if (image != null) pages((p) => p.withStyle(PaperStyle.image, image: image.value));
                        }()),
                      ),
                  ],
                ),
              ],
            ),
          if (!pdf)
            MenuSubmenu(
              key: const Key('canvas-paper-color'),
              title: 'Paper Color',
              icon: AppIcons.color,
              submenu: [
                FItemGroup(
                  children: [
                    for (final tone in PaperTone.values)
                      pick(
                        'canvas-tone-${tone.name}',
                        tone.label,
                        switch (tone.isDark) {
                          true => FLucideIcons.moon,
                          false => FLucideIcons.sun,
                          null => FLucideIcons.sunMoon,
                        },
                        checked: (paper.tone ?? PaperTone.white) == tone,
                        run: () => pages((p) => p.withTone(tone)),
                      ),
                  ],
                ),
              ],
            ),
        ],
      ),
    if (pdf) pdfPaperMenu(context, document: document, open: actions.openFile),
    if (paper == null)
      FItemGroup(
        children: [
          MenuSubmenu(
            key: const Key('canvas-background'),
            title: 'Background',
            icon: grid.icon,
            submenu: [
              FItemGroup(
                children: [
                  for (final g in BoardGrid.values)
                    pick(
                      'canvas-grid-${g.name}',
                      g.label,
                      g.icon,
                      checked: g == grid,
                      run: () => onGrid?.call(g),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    // A phone's bar has a place of its own (internal 1187).
    if (onEdge != null)
      FItemGroup(
        children: [
          MenuSubmenu(
            key: const Key('canvas-toolbar-position'),
            title: 'Toolbar Position',
            icon: edge.icon,
            submenu: [
              FItemGroup(
                children: [
                  for (final e in ToolbarEdge.values)
                    pick(
                      'canvas-toolbar-${e.name}',
                      e.label,
                      e.icon,
                      checked: e == edge,
                      run: () => onEdge(e),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    if (paper != null && canEdit)
      FItemGroup(
        children: [
          MenuAction(
            key: const Key('canvas-kind-endless'),
            title: 'Convert to Endless…',
            icon: FLucideIcons.infinity,
            onPress: () => unawaited(_toEndless(context, actions)),
          ),
        ],
      ),
  ];
}

/// The icon of a paper's style.
IconData paperStyleIcon(PaperStyle style) => switch (style) {
  PaperStyle.blank => FLucideIcons.square,
  PaperStyle.lined => FLucideIcons.alignJustify,
  PaperStyle.grid => FLucideIcons.grid3x3,
  PaperStyle.dots => FLucideIcons.grip,
  PaperStyle.image => AppIcons.picture,
  PaperStyle.pdf => AppIcons.pdf,
};

void _apply(BoardActions actions, CanvasDoc Function(CanvasDoc doc) change) => actions.commands.apply(change);

/// Turns a paper canvas into an endless board, once the user has read that it can't become
/// paper again.
/// The pages go; what is on them stays where it is. One undo step.
Future<void> _toEndless(BuildContext context, BoardActions actions) async {
  final sure = await showAppDialog<bool>(
    context: context,
    builder: (context) => AppDialog(
      key: const Key('canvas-endless-dialog'),
      title: const Text('Convert to an endless canvas?'),
      body: const Text('This removes the pages but keeps your content. You can’t undo this later.'),
      actions: [
        const DialogButton.cancel(),
        DialogButton(
          key: const Key('canvas-endless-confirm'),
          label: 'Convert',
          destructive: true,
          onPress: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
  if (sure != true || !context.mounted) return;
  _apply(actions, (doc) => doc.withPaper(null));
}

/// Custom…: the page's width and height in millimetres.
Future<void> _customSize(BuildContext context, BoardActions actions, CanvasPaper paper) async {
  final size = await showAppDialog<(double, double)>(
    context: context,
    builder: (_) => _PageSizeDialog(width: paper.width, height: paper.height),
  );
  if (size == null || !context.mounted) return;
  _apply(
    actions,
    (doc) => doc.paper == null ? doc : doc.withPaper(doc.paper!.withCustomSize(size.$1, size.$2)),
  );
  actions.commands.zoomToFit();
}

const _pointsPerMm = CanvasPaper.pointsPerMm;

class _PageSizeDialog extends StatefulWidget {
  const _PageSizeDialog({required this.width, required this.height});

  /// In points.
  final double width, height;

  @override
  State<_PageSizeDialog> createState() => _PageSizeDialogState();
}

class _PageSizeDialogState extends State<_PageSizeDialog> {
  late final _width = TextEditingController(text: _mm(widget.width));
  late final _height = TextEditingController(text: _mm(widget.height));

  static String _mm(double points) => (points / _pointsPerMm).round().toString();

  /// The size typed, in points; null while a side isn't a number of millimetres in range.
  (double, double)? get _size {
    double? side(TextEditingController c) => switch (double.tryParse(c.text.trim().replaceAll(',', '.'))) {
      final mm? when mm * _pointsPerMm >= CanvasPaper.minSide && mm * _pointsPerMm <= CanvasPaper.maxSide =>
        mm * _pointsPerMm,
      _ => null,
    };
    final w = side(_width), h = side(_height);
    return w == null || h == null ? null : (w, h);
  }

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _done() {
    if (_size case final size?) Navigator.of(context).pop(size);
  }

  Widget _field(String key, String label, TextEditingController controller, {bool last = false}) =>
      FTextField(
        key: Key(key),
        control: .managed(controller: controller, onChange: (_) => setState(() {})),
        label: Text(label),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        onSubmit: last ? (_) => _done() : null,
      );

  @override
  Widget build(BuildContext context) => AppDialog(
    key: const Key('page-size-dialog'),
    title: const Text('Page Size'),
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Row(
          spacing: 12,
          children: [
            Expanded(child: _field('page-width', 'Width (mm)', _width)),
            Expanded(child: _field('page-height', 'Height (mm)', _height, last: true)),
          ],
        ),
        Text('Between 26 and 5,080 mm.', style: context.text.mutedSm),
      ],
    ),
    actions: [
      const DialogButton.cancel(),
      DialogButton(
        key: const Key('page-size-confirm'),
        label: 'Done',
        primary: true,
        onPress: _size == null ? null : _done,
      ),
    ],
  );
}
