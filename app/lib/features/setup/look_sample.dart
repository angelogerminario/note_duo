import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'sample_sheet.dart';

/// A note in a window of the app, in the look in use: its page, frame, text, corners and accent. It runs
/// off the picture's lower edge.
class LookSample extends StatelessWidget {
  const LookSample({super.key});

  /// From this width on the window has its sidebar.
  static const _withSidebar = 420.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final gap = context.tokens.gap, top = MediaQuery.paddingOf(context).top;
      final wide = box.maxHeight > box.maxWidth || box.maxHeight > 560;
      final width = (box.maxWidth - gap * 5).clamp(0.0, 560.0);
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: EdgeInsets.only(top: top + (wide ? box.maxHeight * 0.14 : gap * 2.5)),
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minWidth: width,
            maxWidth: width,
            minHeight: 0,
            maxHeight: double.infinity,
            child: SampleSheet(
              openBelow: true,
              child: SizedBox(
                height: box.maxHeight,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (width >= _withSidebar) ...[
                      SizedBox(
                        width: width * 0.32,
                        child: const SurfaceTheme(ThemeSurface.frame, child: _Files()),
                      ),
                      const Rule(vertical: true),
                    ],
                    const Expanded(child: _Note()),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// The window's sidebar: a few notes, the one open lit.
class _Files extends StatelessWidget {
  const _Files();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors, gap = tokens.gap;
    return ColoredBox(
      color: tokens.sidebarBackground,
      child: Padding(
        padding: EdgeInsets.all(gap),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 2,
          children: [
            for (final (icon, name, open) in const [
              (FLucideIcons.folder, 'Home', false),
              (FLucideIcons.fileText, 'Kitchen', true),
              (FLucideIcons.fileText, 'Floor plan', false),
              (FLucideIcons.folder, 'Work', false),
              (FLucideIcons.folder, 'Recipes', false),
            ])
              DecoratedBox(
                decoration: BoxDecoration(
                  color: open ? tokens.ui.sidebarAccent : null,
                  borderRadius: BorderRadius.all(tokens.corner(6)),
                ),
                child: Padding(
                  padding: EdgeInsets.all(gap * 0.75),
                  child: Row(
                    spacing: gap * 0.75,
                    children: [
                      Icon(icon, size: 15, color: open ? colors.primary : colors.mutedForeground),
                      Expanded(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.xs,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The note itself, in the note's own text styles.
class _Note extends StatelessWidget {
  const _Note();

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, editor = tokens.editor, gap = tokens.gap;
    final body = editor.body;
    return ColoredBox(
      color: context.theme.colors.background,
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: double.infinity,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: tokens.padding * 1.25, vertical: tokens.padding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              Text('Kitchen', style: editor.heading(1)),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'The cabinets come on Friday. All sizes are in '),
                    TextSpan(
                      text: 'Floor plan',
                      style: TextStyle(color: tokens.link),
                    ),
                    const TextSpan(text: '.'),
                  ],
                ),
                style: body,
              ),
              for (final (words, done) in const [('Order the tiles', true), ('Call the electrician', false)])
                _Task(words, done: done),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: tokens.wash(context.theme.colors.primary),
                  borderRadius: BorderRadius.all(tokens.corner(8)),
                ),
                child: Padding(
                  padding: EdgeInsets.all(gap * 1.5),
                  child: Text('The paint samples are in the garage.', style: body),
                ),
              ),
              Text('Measured', style: editor.heading(2)),
              Text('The wall by the window is 2.40 m, the one by the door 3.15 m.', style: body),
              Text('To buy', style: editor.heading(2)),
              for (final words in const ['Handles for the drawers', 'A lamp over the sink'])
                _Task(words, done: false),
            ],
          ),
        ),
      ),
    );
  }
}

class _Task extends StatelessWidget {
  const _Task(this.words, {required this.done});

  final String words;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens, colors = context.theme.colors, body = tokens.editor.body;
    final size = body.fontSize!;
    return Row(
      spacing: tokens.gap,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: done ? colors.primary : null,
            border: done ? null : Border.all(color: colors.mutedForeground, width: 1.5),
            borderRadius: BorderRadius.all(tokens.cornerAt(size * 0.25)),
          ),
          child: done ? Icon(FLucideIcons.check, size: size * 0.75, color: colors.primaryForeground) : null,
        ),
        Expanded(
          child: Text(words, style: done ? body.copyWith(color: colors.mutedForeground) : body),
        ),
      ],
    );
  }
}
