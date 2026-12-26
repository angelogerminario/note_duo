import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:theme_files/theme_files.dart';

import '../design/design.dart';
import 'colors_page.dart';
import 'theme_colors.dart';

/// One colour of the look ([name], its key), in the mode on screen: a pad and its hex code, the app
/// changing as it moves, kept once it rests; Theme's Own takes it back.
class ColorPage extends ConsumerStatefulWidget {
  const ColorPage(this.name, {super.key});

  final String name;

  /// How long a colour rests before it is kept.
  static const rest = Duration(milliseconds: 250);

  @override
  ConsumerState<ColorPage> createState() => _ColorPageState();
}

class _ColorPageState extends ConsumerState<ColorPage> {
  final _hex = TextEditingController();
  late final Appearance _appearance = ref.read(appearanceProvider.notifier);
  ThemeBrightness? _mode;
  late HSVColor _hsv;
  Timer? _rests;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final mode = themeBrightness(context.theme.colors.brightness);
    if (mode == _mode) return;
    _mode = mode;
    _read();
  }

  /// The pad and the code at the colour on screen.
  void _read() {
    final now = Color(ref.read(themeDocProvider).colors(_mode!)[widget.name]!);
    _hsv = HSVColor.fromColor(now.withValues(alpha: 1));
    _hex.text = hexOf(now);
  }

  @override
  void dispose() {
    if (_rests?.isActive ?? false) {
      _rests!.cancel();
      // Not while the tree is torn down.
      scheduleMicrotask(() => _appearance.change((o) => o));
    }
    _hex.dispose();
    super.dispose();
  }

  /// Shows [hsv] now, its see-through as it was; keeps it once it rests.
  void _show(HSVColor hsv) {
    setState(() => _hsv = hsv);
    final mode = _mode!;
    final alpha = ref.read(themeDocProvider).colors(mode)[widget.name]! & 0xFF000000;
    final argb = alpha | hsv.toColor().toARGB32() & 0xFFFFFF;
    _appearance.show((o) => withColor(o, mode, widget.name, argb));
    _rests?.cancel();
    _rests = Timer(ColorPage.rest, () => _appearance.change((o) => o));
  }

  void _takeBack() {
    _rests?.cancel();
    _appearance.change((o) => withColor(o, _mode!, widget.name, null));
    setState(_read);
  }

  @override
  Widget build(BuildContext context) {
    final mode = _mode!, gap = context.tokens.gap;
    final options = ref.watch(appearanceProvider);
    final colors = ref.watch(themeDocProvider).colors(mode);
    final changed = changedColors(options, mode).contains(widget.name);
    final fix = options.custom.colors(mode).containsKey(widget.name) ? readable(widget.name, colors) : null;
    // Fix, or a change from elsewhere: the pad follows while no finger is on it.
    ref.listen(themeDocProvider, (_, doc) {
      if (_rests?.isActive ?? false) return;
      if (hexOf(Color(doc.colors(_mode!)[widget.name]!)) != hexOf(_hsv.toColor())) setState(_read);
    });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        ColorPad(
          key: const Key('theme-color-pad'),
          color: _hsv,
          onChanged: (hsv) {
            _hex.text = hexOf(hsv.toColor());
            _show(hsv);
          },
        ),
        Row(
          spacing: gap,
          children: [
            ColorSwatchBox(Color(colors[widget.name]!), side: 32),
            Expanded(
              child: FTextField(
                key: const Key('theme-color-hex'),
                control: .managed(
                  controller: _hex,
                  onChange: (v) {
                    final rgb = parseHex(v.text);
                    if (rgb == null || rgb == _hsv.toColor().toARGB32() & 0xFFFFFF) return;
                    _show(HSVColor.fromColor(Color(0xFF000000 | rgb)));
                  },
                ),
                hint: '#RRGGBB',
              ),
            ),
          ],
        ),
        if (fix != null)
          Row(
            spacing: gap,
            children: [
              Expanded(
                child: Text(
                  'Hard to read',
                  style: context.text.sm.copyWith(color: context.theme.colors.error),
                ),
              ),
              FixColorButton(name: widget.name, fixed: fix),
            ],
          ),
        FButton(
          key: const Key('theme-color-own'),
          variant: .outline,
          onPress: changed ? _takeBack : null,
          child: const Text('Theme’s Own'),
        ),
      ],
    );
  }
}
