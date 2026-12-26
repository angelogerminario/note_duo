import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'link_host.dart';

/// What a file embed's card shows under its header (internal EDITOR §6): the shell gives a canvas
/// its live, read-only board (`canvasEmbedBody`), so the editor never imports the canvas.
/// Without one, or when [builder] gives null, a file embed is a card that opens the file.
class FileEmbedBodies extends InheritedWidget {
  const FileEmbedBodies({super.key, required this.builder, required super.child});

  /// The body of `file`'s card, `height` high; null: none. Keep it the same function across
  /// builds (a top-level one): a new one rebuilds every embed.
  final Widget? Function(FileEmbed file, double height) builder;

  static FileEmbedBodies? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FileEmbedBodies>();

  @override
  bool updateShouldNotify(FileEmbedBodies old) => old.builder != builder;
}

/// No bodies below here (an embed inside an embedded canvas: no board within a board).
Widget? noFileEmbedBody(FileEmbed file, double height) => null;

/// An embed body's height from the text after `|`: `|500`, or `|WxH`'s height, between 160 and
/// 1200; 360 without one.
double embedBodyHeight(String? size) {
  final m = RegExp(r'^\s*(\d+)(?:x(\d+))?\s*$').firstMatch(size ?? '');
  if (m == null) return 360;
  final value = double.parse(m[2] ?? m[1]!);
  return math.min(1200, math.max(160, value));
}
