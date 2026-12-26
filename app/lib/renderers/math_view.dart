import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';

/// LaTeX rendered (internal EDITOR §6, internal PARITY M12) with `flutter_math_fork` (KaTeX's layout in
/// Flutter): a `$$…$$` block in display style, a `$…$` in text style. A formula it can't
/// parse shows its source in [fallback].
class MathView extends StatelessWidget {
  const MathView({
    super.key,
    required this.tex,
    required this.style,
    required this.fallback,
    this.display = false,
    this.live = false,
  });

  final String tex;
  final TextStyle style;
  final TextStyle fallback;

  /// A block's formula (display style); else inline.
  final bool display;

  /// Drawn under its source while it is edited: a formula it can't parse shows the parser's
  /// message instead of the source (already shown above it).
  final bool live;

  @override
  Widget build(BuildContext context) {
    final formula = Math.tex(
      tex,
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: style,
      textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
      onErrorFallback: (error) => Text(live ? error.message : (display ? tex : '\$$tex\$'), style: fallback),
    );
    if (display || formula.parseError != null) return formula;
    // In a line of text there is nowhere to scroll it: wider than the line (a table's cell, a card on
    // Home), it shrinks to it.
    return FittedBox(fit: BoxFit.scaleDown, child: formula);
  }
}

/// The formula of a math block (`$$` and the blank around it removed, quote markers too);
/// null when empty.
String? blockTex(String inner) {
  final open = inner.indexOf(r'$$'), close = inner.lastIndexOf(r'$$');
  if (open < 0 || close <= open) return null;
  final tex = inner.substring(open + 2, close).trim();
  return tex.isEmpty ? null : tex;
}
