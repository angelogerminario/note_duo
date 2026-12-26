import 'dart:convert';

import 'package:duo_ui/duo_ui.dart';
import 'package:flutter/widgets.dart';

/// A vault's picture (internal DESIGN §5 "Vault icon"): a pattern made from its name as GitHub's
/// identicons are (5 × 5 cells, the left half mirrored to the right), drawn in [accent]
/// (the theme's when none is given) on a tint of it, in a squircle. The same name always gives the same pattern.
class VaultIdenticon extends StatelessWidget {
  const VaultIdenticon(this.name, {super.key, required this.size, this.accent});

  final String name;
  final double size;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors, accent = this.accent ?? colors.primary;
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: Color.alphaBlend(accent.withValues(alpha: 0.16), colors.background),
          shape: RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(size * 0.28)),
        ),
        child: CustomPaint(painter: _CellsPainter(identiconCells(name), accent)),
      ),
    );
  }
}

/// The cells of [name]'s pattern, row by row (25): from a hash of its trimmed text (FNV-1a
/// over UTF-8), 15 bits for the left three columns, mirrored. A pattern with fewer than 5
/// cells on is turned over, so none comes out (nearly) blank.
List<bool> identiconCells(String name) {
  var hash = 0x811C9DC5;
  for (final byte in utf8.encode(name.trim())) {
    hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
  }
  // FNV's low bits mix poorly on short input: fold the high half in.
  hash ^= hash >> 16;
  final cells = List.filled(25, false);
  for (var row = 0; row < 5; row++) {
    for (var col = 0; col < 3; col++) {
      final on = (hash >> (row * 3 + col)) & 1 == 1;
      cells[row * 5 + col] = on;
      cells[row * 5 + 4 - col] = on;
    }
  }
  return cells.where((c) => c).length < 5 ? [for (final c in cells) !c] : cells;
}

/// The cells in a 5 × 5 grid with half a cell's margin all round, as one path (no seams).
class _CellsPainter extends CustomPainter {
  const _CellsPainter(this.cells, this.color);

  final List<bool> cells;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 6, margin = cell / 2, path = Path();
    for (var i = 0; i < 25; i++) {
      if (!cells[i]) continue;
      path.addRect(Rect.fromLTWH(margin + (i % 5) * cell, margin + (i ~/ 5) * cell, cell, cell));
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_CellsPainter old) => old.color != color || !_same(old.cells, cells);

  static bool _same(List<bool> a, List<bool> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
