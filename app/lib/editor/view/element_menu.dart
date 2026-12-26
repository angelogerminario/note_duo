import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';

import '../../design/design.dart';
import '../model/editor_doc.dart';
import 'block_spacing.dart';
import 'editor_styles.dart';
import 'line_host.dart';

/// An element that can be taken out of the note by its ⋯, and what its menu calls it.
enum NoteElement {
  callout('Callout'),
  code('Code Block'),
  formula('Formula'),
  diagram('Diagram'),
  embed('Embed');

  const NoteElement(this.label);

  final String label;

  /// Whether its text is worth keeping without it (a diagram's or a formula's source isn't).
  bool get wraps => this == callout || this == code;

  /// [block]'s element; null for text, and for what has a way out of its own (a table's Delete, a
  /// chart's menu, a divider's Backspace).
  static NoteElement? of(EditorBlock block) {
    final b = block.block;
    return switch (b.kind) {
      BlockKind.calloutHeader => callout,
      BlockKind.math => formula,
      BlockKind.code when b.isFenced && b.closed => b.language?.toLowerCase() == 'mermaid' ? diagram : code,
      _ when BlockSpacing.isEmbed(block) => embed,
      _ => null,
    };
  }
}

/// An element's ⋯ at the top right of its card. A callout and code have it always; what is drawn
/// without a card (a formula, a diagram, a picture) once a tap shows its source. It lies over the
/// block, whose words keep [room] clear of it: nothing moves for it.
class ElementButton extends StatelessWidget {
  const ElementButton._({
    required this.block,
    required this.element,
    required this.host,
    required this.centre,
    required this.height,
    required this.room,
  }) : super(key: const ValueKey('element-more'));

  final EditorBlock block;
  final NoteElement element;
  final LineHost host;

  /// How far under the top the dots are: on the element's first line.
  final double centre;
  final double height;

  /// What the words beside it leave free, inside their card's padding.
  final double room;

  /// [block]'s button; null when it has none here, or the note can't change. [line]: its first
  /// line's height.
  static ElementButton? of(EditorBlock block, LineHost host, {required bool active, required double line}) {
    final element = host.canEdit ? NoteElement.of(block) : null;
    if (element == null) return null;
    if (!active && !element.wraps) return null;
    final e = host.styles;
    const target = EditorStyles.fingerTarget;
    final (top, side) = switch (element) {
      NoteElement.callout => (e.gap * 1.5, e.gap * 2),
      NoteElement.embed => (0.0, 0.0),
      _ => (e.gap, e.gap * 1.25),
    };
    final centre = top + line / 2;
    return ElementButton._(
      block: block,
      element: element,
      host: host,
      centre: centre,
      // An embed's is one line high: its card, with buttons of its own, is right under it.
      height: element == NoteElement.embed ? line : target,
      room: target / 2 + e.gap * 1.5 - side,
    );
  }

  @override
  Widget build(BuildContext context) {
    final e = host.styles;
    final size = e.gap * 2;
    return Positioned(
      top: 0,
      right: 0,
      width: EditorStyles.fingerTarget,
      height: height,
      child: Builder(
        builder: (context) => FTappable(
          semanticsLabel: '${element.label} Options',
          onPress: () {
            final box = context.findRenderObject()! as RenderBox;
            host.showElementMenu(block.id, box.localToGlobal(Offset.zero) & box.size);
          },
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: EdgeInsets.only(top: (centre - size / 2).clamp(0, double.infinity)),
              child: Icon(AppIcons.more, size: size, color: e.dim),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ⋯'s menu for [block]: a callout's type (those of [catalog]), the element taken away around
/// its text, or with it.
List<FItemGroupMixin> elementMenu(
  EditorBlock block,
  List<SlashItem> catalog,
  NamedColors named,
  void Function(EditCommand command) run,
) {
  final element = NoteElement.of(block);
  if (element == null) return const [];
  final name = element.label;
  return [
    if (element.wraps)
      FItemGroup(
        children: [
          if (element == NoteElement.callout)
            MenuSubmenu(
              icon: FLucideIcons.repeat2,
              title: 'Change Type',
              submenu: [
                FItemGroup(
                  children: [
                    for (final SlashItem(:title, :template) in catalog)
                      if (template case SlashTemplate(kind: SlashKind.callout, name: final type?))
                        MenuAction(
                          leading: Icon(
                            calloutStyle(type, named).icon,
                            color: calloutStyle(type, named).color,
                          ),
                          title: title.replaceFirst('Callout: ', ''),
                          checked: type == block.block.calloutType,
                          onPress: () => run(SetCalloutType(type)),
                        ),
                  ],
                ),
              ],
            ),
          MenuAction(
            key: const Key('element-unwrap'),
            icon: FLucideIcons.pilcrow,
            title: 'Remove $name',
            subtitle: 'Keeps its text',
            onPress: () => run(const UnwrapElement()),
          ),
        ],
      ),
    FItemGroup(
      children: [
        MenuAction(
          key: const Key('element-delete'),
          icon: AppIcons.delete,
          title: element == NoteElement.embed
              ? 'Remove from Note'
              : element.wraps
              ? 'Delete with Its Text'
              : 'Delete $name',
          destructive: true,
          onPress: () => run(const RemoveElement()),
        ),
      ],
    ),
  ];
}
