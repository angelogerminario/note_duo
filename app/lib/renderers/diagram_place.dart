import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// A diagram's place while its picture is drawn: a quiet box [height] high with its kind, or its
/// title.
class DiagramPlace extends StatelessWidget {
  const DiagramPlace({super.key, required this.source, required this.height});

  final String source;
  final double height;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, color = context.theme.colors.mutedForeground;
    final (icon, name) = diagramName(source);
    return Container(
      height: height,
      padding: EdgeInsets.all(gap / 2),
      decoration: BoxDecoration(
        color: context.theme.colors.muted,
        borderRadius: BorderRadius.all(context.tokens.corner(12)),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: gap,
            children: [
              Icon(icon, size: gap * 2.5, color: color),
              Text(name, maxLines: 1, style: context.text.mutedSm),
            ],
          ),
        ),
      ),
    );
  }
}

/// A diagram that can't be drawn: that it can't, [message] (Mermaid's) and the start of its
/// source; [onEdit] (the note can be changed) puts the caret in it.
class DiagramMistake extends StatelessWidget {
  const DiagramMistake({
    super.key,
    required this.source,
    required this.message,
    required this.mono,
    this.onEdit,
  });

  final String source, message;
  final TextStyle mono;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, colors = context.theme.colors, text = context.text;
    final code = mono.copyWith(fontSize: text.sm.fontSize, color: colors.mutedForeground);
    return SizedBox(
      width: double.infinity,
      child: FCard(
        child: Padding(
          padding: EdgeInsets.fromLTRB(gap * 1.5, gap / 4, 0, gap * 1.25),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(minHeight: gap * 4),
                child: Row(
                  children: [
                    Icon(FLucideIcons.triangleAlert, size: gap * 2, color: context.tokens.named.orange),
                    SizedBox(width: gap),
                    Expanded(
                      child: Text(
                        'Can’t draw this diagram',
                        style: text.sm.copyWith(fontWeight: FontWeight.w500, height: 1.4),
                      ),
                    ),
                    if (onEdit != null)
                      FButton(
                        key: const Key('diagram-edit'),
                        variant: .ghost,
                        mainAxisSize: .min,
                        onPress: onEdit,
                        child: Text('Edit', style: TextStyle(color: colors.primary)),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsetsDirectional.only(end: gap * 1.5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: gap / 2,
                  children: [
                    Text(message, maxLines: 4, overflow: TextOverflow.ellipsis, style: text.mutedSm),
                    Text(source.trim(), maxLines: 4, overflow: TextOverflow.ellipsis, style: code),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a diagram is called before it is drawn: its title where it has one, else its kind.
(IconData, String) diagramName(String source) {
  final title = RegExp(
    r'^[ \t]*(?:pie[ \t]+(?:showData[ \t]+)?)?title:?[ \t]+(\S.*?)[ \t]*$',
    multiLine: true,
  ).firstMatch(source)?[1];
  final body = source
      .replaceFirst(RegExp(r'^\s*---\n[\s\S]*?\n---[ \t]*\n'), '')
      .replaceAll(RegExp(r'^[ \t]*%%.*$', multiLine: true), '');
  final (icon, kind) = switch (RegExp(r'[A-Za-z]+').matchAsPrefix(body.trimLeft())?[0]) {
    'graph' || 'flowchart' => (FLucideIcons.workflow, 'Flowchart'),
    'sequenceDiagram' => (FLucideIcons.workflow, 'Sequence diagram'),
    'classDiagram' => (FLucideIcons.workflow, 'Class diagram'),
    'stateDiagram' => (FLucideIcons.workflow, 'State diagram'),
    'erDiagram' => (FLucideIcons.workflow, 'Entity diagram'),
    'gitGraph' => (FLucideIcons.gitBranch, 'Git graph'),
    'mindmap' => (FLucideIcons.workflow, 'Mind map'),
    'pie' => (FLucideIcons.chartPie, 'Pie chart'),
    'gantt' => (FLucideIcons.chartGantt, 'Gantt chart'),
    'xychart' => (FLucideIcons.chartColumn, 'Chart'),
    'quadrantChart' => (FLucideIcons.chartScatter, 'Quadrant chart'),
    'timeline' || 'journey' => (FLucideIcons.workflow, 'Timeline'),
    _ => (FLucideIcons.workflow, 'Diagram'),
  };
  return (icon, title ?? kind);
}
