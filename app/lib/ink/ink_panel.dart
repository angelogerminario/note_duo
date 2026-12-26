import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:json_canvas/json_canvas.dart';

import '../design/design.dart';
import '../services/device_preferences.dart';
import 'canvas_palette.dart';
import 'color_dot.dart';
import 'ink_kinds.dart';
import 'ink_preview.dart';
import 'ink_tool.dart';
import 'ink_tools.dart';

/// The pen's, the highlighter's or Shapes' options, in a panel over the toolbar (as
/// Apple Notes' picker, not a menu):
///
///   (~) (~) (~) (~) (~)          the pen's types, or Shapes' kinds (CANVAS.md §2), each with the
///   Pen Fine… Fou… Bru… Pen…     line it draws; the highlighter only its line
///   ○ ● ● ● ● ● ● ＋              Default (the text color), the canvas's six, a custom one
///   ● ● ●                        the custom colors picked on this device, the newest first
///   Width               3 pt
///   ━━━━━━━━○──────────────      the width, finely (squared: the thin end moves slowly)
///
/// ＋ swaps the colors and the width for a picker (‹, a hex field, shades over hues) with the
/// morph; the picked color applies as it moves and is remembered on this device when the finger
/// lifts. A pick applies at once and the panel stays; the tool tapped again, another tool, Esc or
/// a touch on the board closes it ([InkTools.styling]). A board's and a PDF's.
class InkPanel extends ConsumerStatefulWidget {
  const InkPanel({super.key, required this.tools, required this.tool, required this.room});

  final InkTools tools;

  /// The pen, the highlighter or Shapes.
  final CanvasTool tool;

  /// The width the panel may take (the board's, less its margins).
  final double room;

  static const colorNames = ['Red', 'Orange', 'Yellow', 'Green', 'Cyan', 'Purple'];

  /// A color's button: a toolbar button's width; a row holds eight.
  static const button = 40.0;
  static const width = 8 * button;

  /// Room around the panel's rows, inside the pill's own inset.
  static const padding = 16.0;

  /// Between its parts: the types, the colors, the width.
  static const gap = 12.0;

  @override
  ConsumerState<InkPanel> createState() => _InkPanelState();
}

class _InkPanelState extends ConsumerState<InkPanel> {
  InkTools get board => widget.tools;

  /// The picker shows, in place of the colors and the width.
  bool _picking = false;

  /// The color being picked: HSV, so a grey keeps its hue.
  HSVColor _hsv = const HSVColor.fromAHSV(1, 0, 0, 0);

  /// The custom color this picking last remembered: a refined pick replaces it.
  String? _remembered;

  final _hex = TextEditingController();
  final _hexFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _hexFocus.addListener(() => board.typing = _hexFocus.hasFocus);
  }

  @override
  void didUpdateWidget(InkPanel old) {
    super.didUpdateWidget(old);
    if (old.tool != widget.tool) _back();
  }

  @override
  void dispose() {
    if (board.typing) {
      // Not while the tree is torn down: the board's listeners rebuild. (The field's focus
      // goes with it, unannounced.)
      final board = this.board;
      scheduleMicrotask(() => board.typing = false);
    }
    _hex.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  InkStyle get _style => board.styleOf(widget.tool);

  void _set({CanvasColor? color, double? width}) =>
      board.setStyle(widget.tool, (color: color ?? _style.color, width: width ?? _style.width));

  void _pick(CanvasColor? color) => board.setStyle(widget.tool, (color: color, width: _style.width));

  void _openPicker(CanvasPalette palette) {
    unawaited(context.theme.hapticFeedback.selectionClick());
    final color = palette.ink(_style.color);
    setState(() {
      _hsv = HSVColor.fromColor(color);
      _hex.text = hexOf(color);
      _remembered = null;
      _picking = true;
    });
  }

  void _back() {
    if (!_picking) return;
    _hexFocus.unfocus();
    setState(() => _picking = false);
  }

  /// The pad moved: the color applies, and shows in the hex field.
  void _moved(HSVColor hsv) {
    setState(() => _hsv = hsv);
    final color = hsv.toColor();
    _set(color: CanvasColor.hex(color.toARGB32()));
    if (!_hexFocus.hasFocus) _hex.text = hexOf(color);
  }

  /// A hex typed: applied (and remembered) once it spells a color.
  void _typed(String text) {
    final rgb = parseHex(text);
    if (rgb == null) return;
    setState(() => _hsv = HSVColor.fromColor(Color(0xFF000000 | rgb)));
    _set(color: CanvasColor.hex(rgb));
    _remember();
  }

  /// The tool's color, if custom, first among this device's custom colors.
  void _remember() {
    final hex = _style.color?.rgb == null ? null : _style.color!.raw;
    if (hex == null) return;
    final replacing = _remembered;
    _remembered = hex;
    unawaited(ref.read(devicePreferencesProvider.notifier).rememberColor(hex, replacing: replacing));
  }

  @override
  Widget build(BuildContext context) {
    final palette = CanvasPalette.of(context), style = _style;
    final width = (widget.room - 2 * InkPanel.padding).clamp(4 * InkPanel.button, InkPanel.width);
    return ToolbarPill(
      key: const Key('canvas-ink-panel'),
      child: Container(
        width: width + 2 * InkPanel.padding,
        padding: const EdgeInsets.all(InkPanel.padding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _kinds(context, palette, width),
            const SizedBox(height: InkPanel.gap),
            LightMorphPages(
              child: KeyedSubtree(
                key: ValueKey(_picking),
                // The pages lay out unbounded across: each takes the panel's width.
                child: SizedBox(
                  width: width,
                  child: _picking ? _picker(context) : _options(context, palette, style),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The pen's types or Shapes' kinds as tiles, each with the line it draws in its own color and
  /// width; the highlighter, which has none, only its line.
  Widget _kinds(BuildContext context, CanvasPalette palette, double width) {
    InkSample sample(InkTool ink, InkStyle style, [InkShape? shape]) =>
        InkSample(tool: ink, style: style, color: palette.ink(style.color), shape: shape);
    final tiles = switch (widget.tool) {
      CanvasTool.pen => [
        for (final type in penTypes)
          InkKindTile(
            key: Key('ink-type-${type.name}'),
            sample: sample(type, board.styleOfInk(type)),
            name: type == InkTool.fountain ? 'Fountain' : penTypeName(type),
            label: penTypeName(type),
            picked: board.penType == type,
            onPress: () => pickWithTap(context, () => board.penType = type),
          ),
      ],
      CanvasTool.shapes => [
        for (final shape in InkShape.values)
          InkKindTile(
            key: Key('ink-shape-${shape.name}'),
            sample: sample(InkTool.fineliner, _style, shape),
            name: shapeName(shape),
            label: shapeName(shape),
            picked: board.shape == shape,
            onPress: () => pickWithTap(context, () => board.shape = shape),
          ),
      ],
      _ => const <Widget>[],
    };
    if (tiles.isEmpty) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: context.theme.colors.muted,
          borderRadius: ToolbarMetrics.buttonRadius(context),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: ExcludeSemantics(child: sample(InkTool.marker, _style)),
        ),
      );
    }
    // Five in a row; in a narrow side of two, three, so a name stays readable.
    const space = 6.0;
    final across = width < 280 ? 3 : tiles.length;
    final each = ((width - (across - 1) * space) / across).floorToDouble();
    return Wrap(
      key: const Key('ink-kinds'),
      spacing: space,
      runSpacing: space,
      children: [for (final tile in tiles) SizedBox(width: each, child: tile)],
    );
  }

  /// The colors and the width.
  Widget _options(BuildContext context, CanvasPalette palette, InkStyle style) {
    final custom = ref.watch(customColorsPreference.provider);
    Widget color(String key, CanvasColor? c, String name) => InkColorButton(
      c,
      key: Key(key),
      palette: palette,
      label: name,
      picked: style.color == c,
      onPress: () => _pick(c),
    );
    final measure = board.measure, ink = board.inkOf(widget.tool) ?? InkTool.pen;
    return Column(
      key: const Key('ink-options'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          children: [
            color('ink-color-none', null, 'Default'),
            for (final (i, name) in InkPanel.colorNames.indexed)
              color('ink-color-${i + 1}', CanvasColor.preset(i + 1), name),
            ToolbarButton(
              key: const Key('ink-color-add'),
              icon: const Icon(AppIcons.add),
              label: 'Custom Color',
              onPress: () => _openPicker(palette),
            ),
            for (final hex in custom) color('ink-color-$hex', CanvasColor(hex), hex),
          ],
        ),
        const SizedBox(height: InkPanel.gap),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: DefaultTextStyle.merge(
            style: context.text.mutedSm,
            child: Row(
              children: [
                const Expanded(child: Text('Width')),
                Text(measure.say(style.width), key: const Key('ink-width-value')),
              ],
            ),
          ),
        ),
        FSlider(
          key: const Key('ink-width'),
          control: .liftedContinuous(
            value: FSliderValue(max: sliderAt(measure.widthsOf(ink), style.width)),
            onChange: (v) {
              final width = measure.widthAt(ink, v.max);
              if (width != style.width) _set(width: width);
            },
          ),
          // The label above says the width: no percentage tooltip.
          tooltipControls: const .disabled(),
          semanticFormatterCallback: (v) => measure.say(measure.widthAt(ink, v.max), spoken: true),
          semanticValueFormatterCallback: (v) => measure.say(measure.widthAt(ink, v), spoken: true),
        ),
      ],
    );
  }

  /// ‹, the hex field, the pad.
  Widget _picker(BuildContext context) => Column(
    key: const Key('ink-picker'),
    mainAxisSize: MainAxisSize.min,
    children: [
      Row(
        children: [
          ToolbarBackChip(
            key: const Key('ink-picker-back'),
            icon: const Icon(AppIcons.add),
            onPress: _back,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FTextField(
              key: const Key('ink-hex'),
              // Typed only: the pad's moves write the field too.
              control: .managed(
                controller: _hex,
                onChange: (v) => _hexFocus.hasFocus ? _typed(v.text) : null,
              ),
              focusNode: _hexFocus,
              hint: '#RRGGBB',
              textCapitalization: .characters,
              textInputAction: .done,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
                LengthLimitingTextInputFormatter(7),
              ],
              onSubmit: (_) => _hexFocus.unfocus(),
              onTapOutside: (_) => _hexFocus.unfocus(),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: ColorPad(color: _hsv, onChanged: _moved, onEnd: _remember),
      ),
    ],
  );
}
