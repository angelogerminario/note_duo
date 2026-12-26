import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_math_fork/flutter_math.dart';

import '../design/design.dart';
import 'math_view.dart';

/// A math block's formula away from the caret, centred. One a little too wide shrinks to fit; one
/// that would get too small to read ([least]) stays at the text's size on a soft card, its start
/// shown and the rest fading out: a tap opens it large ([showFormula]). One that can't be parsed
/// shows its source. [onEdit] (the note can be changed) puts the caret in its source.
class FormulaBlock extends StatelessWidget {
  const FormulaBlock({
    super.key,
    required this.tex,
    required this.style,
    required this.fallback,
    this.onEdit,
  });

  final String tex;
  final TextStyle style, fallback;
  final VoidCallback? onEdit;

  /// The smallest a formula shrinks to, of the text's size.
  static const least = 0.8;

  @override
  Widget build(BuildContext context) {
    final formula = Math.tex(
      tex,
      mathStyle: MathStyle.display,
      textStyle: style,
      textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
    );
    if (formula.parseError != null) return Center(child: Text(tex, style: fallback));
    final gap = context.tokens.gap;
    return _Fitted(
      padding: EdgeInsets.symmetric(horizontal: gap * 1.5, vertical: gap * 0.75),
      least: least,
      formula: formula,
      card: _card(context),
      button: FTappable(
        key: const Key('formula-large'),
        semanticsLabel: 'Show the formula large',
        behavior: HitTestBehavior.opaque,
        onPress: () => showFormula(context, tex: tex, onEdit: onEdit),
        child: _over(context),
      ),
    );
  }

  Widget _card(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.theme.colors.muted,
      borderRadius: BorderRadius.all(context.tokens.corner(12)),
    ),
  );

  /// The fade over the formula's cut end, and what the tap does.
  Widget _over(BuildContext context) {
    final colors = context.theme.colors, gap = context.tokens.gap;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.horizontal(right: context.tokens.corner(12)),
          gradient: LinearGradient(
            colors: [colors.muted.withValues(alpha: 0), colors.muted, colors.muted],
            stops: const [0, 0.6, 1],
          ),
        ),
        child: SizedBox(
          width: gap * 12,
          height: double.infinity,
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: gap * 1.5),
              child: Icon(FLucideIcons.maximize2, size: gap * 2, color: colors.mutedForeground),
            ),
          ),
        ),
      ),
    );
  }
}

/// [tex] whole over the app, as large as fits: sideways on a window taller than wide. Fingers zoom it;
/// × (or Escape) closes it, Edit goes to its source.
Future<void> showFormula(BuildContext context, {required String tex, VoidCallback? onEdit}) =>
    showAppDialog<void>(
      context: context,
      builder: (dialog) => _LargeFormula(
        tex: tex,
        onEdit: onEdit == null
            ? null
            : () {
                Navigator.of(dialog).pop();
                onEdit();
              },
      ),
    );

class _LargeFormula extends StatelessWidget {
  const _LargeFormula({required this.tex, this.onEdit});

  final String tex;
  final VoidCallback? onEdit;

  /// How much larger than the note's text it gets at most.
  static const _most = 2.5;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap, colors = context.theme.colors;
    final route = ModalRoute.of(context)?.animation ?? kAlwaysCompleteAnimation;
    final formula = MathView(
      tex: tex,
      display: true,
      style: context.tokens.editor.body.copyWith(color: colors.foreground),
      fallback: context.tokens.editor.mono,
    );
    return FadeTransition(
      opacity: route,
      child: ColoredBox(
        key: const Key('formula-shown'),
        color: colors.background,
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 6,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(gap * 2, gap * 7, gap * 2, gap * 3),
                    child: _Largest(most: _most, child: formula),
                  ),
                ),
              ),
              PositionedDirectional(
                top: gap,
                end: gap * 1.5,
                start: gap * 1.5,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    RoundButton(
                      key: const Key('formula-close'),
                      icon: AppIcons.close,
                      semanticsLabel: 'Close',
                      onPress: () => Navigator.of(context).pop(),
                    ),
                    if (onEdit != null)
                      FButton(
                        key: const Key('formula-edit'),
                        variant: .ghost,
                        mainAxisSize: .min,
                        onPress: onEdit,
                        child: const Text('Edit'),
                      ),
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

/// The formula in a card or not, whichever its width asks for: [formula] laid out at its own size;
/// it is shrunk down to [least] to fit, else drawn on [card] from its start, [button] over it all.
class _Fitted extends SlottedMultiChildRenderObjectWidget<_Part, RenderBox> {
  const _Fitted({
    required this.padding,
    required this.least,
    required this.formula,
    required this.card,
    required this.button,
  });

  final EdgeInsets padding;
  final double least;
  final Widget formula, card, button;

  @override
  Iterable<_Part> get slots => _Part.values;

  @override
  Widget childForSlot(_Part slot) => switch (slot) {
    _Part.formula => formula,
    _Part.card => card,
    _Part.button => button,
  };

  @override
  _RenderFitted createRenderObject(BuildContext context) => _RenderFitted(padding, least);

  @override
  void updateRenderObject(BuildContext context, _RenderFitted renderObject) => renderObject.padding = padding;
}

enum _Part { card, formula, button }

class _RenderFitted extends RenderBox with SlottedContainerRenderObjectMixin<_Part, RenderBox> {
  _RenderFitted(this._padding, this.least);

  final double least;

  EdgeInsets _padding;
  set padding(EdgeInsets value) {
    if (value == _padding) return;
    _padding = value;
    markNeedsLayout();
  }

  /// How large the formula is drawn; null: on its card.
  double? _scale;

  RenderBox get _formula => childForSlot(_Part.formula)!;

  static Offset _at(RenderBox child) => (child.parentData! as BoxParentData).offset;

  /// The size for a [formula] this big, and its scale (null: on a card).
  (Size, double?) _fit(Size formula, double width) {
    final scale = formula.width <= width ? 1.0 : width / formula.width;
    return scale >= least
        ? (Size(width, formula.height * scale), scale)
        : (Size(width, math.max(formula.height + _padding.vertical, 48)), null);
  }

  double _width(BoxConstraints c, Size formula) => c.hasBoundedWidth ? c.maxWidth : formula.width;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final formula = _formula.getDryLayout(const BoxConstraints());
    return constraints.constrain(_fit(formula, _width(constraints, formula)).$1);
  }

  @override
  void performLayout() {
    final formula = _formula..layout(const BoxConstraints(), parentUsesSize: true);
    final (wanted, scale) = _fit(formula.size, _width(constraints, formula.size));
    size = constraints.constrain(wanted);
    _scale = scale;
    (formula.parentData! as BoxParentData).offset = scale == null
        ? Offset(_padding.left, (size.height - formula.size.height) / 2)
        : Offset((size.width - formula.size.width * scale) / 2, 0);
    for (final part in [_Part.card, _Part.button]) {
      childForSlot(part)!.layout(BoxConstraints.tight(size));
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final formula = _formula, at = offset + _at(formula), scale = _scale;
    if (scale == null) {
      context.paintChild(childForSlot(_Part.card)!, offset);
      context.pushClipRect(needsCompositing, offset, Offset.zero & size, (context, offset) {
        context.paintChild(formula, offset + _at(formula));
      });
      context.paintChild(childForSlot(_Part.button)!, offset);
    } else if (scale == 1) {
      context.paintChild(formula, at);
    } else {
      context.pushTransform(needsCompositing, at, Matrix4.diagonal3Values(scale, scale, 1), (
        context,
        offset,
      ) {
        context.paintChild(formula, offset);
      });
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final at = _at(child), scale = _scale;
    transform.translateByDouble(at.dx, at.dy, 0, 1);
    if (child == childForSlot(_Part.formula) && scale != null) transform.scaleByDouble(scale, scale, 1, 1);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      _scale == null && childForSlot(_Part.button)!.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) =>
      visitor(_scale == null ? childForSlot(_Part.button)! : _formula);
}

/// [child] in the middle at [most] times its size, shrunk to fit; turned a quarter where the room is
/// taller than wide.
class _Largest extends StatelessWidget {
  const _Largest({required this.most, required this.child});

  final double most;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scale = math.max(most, media.textScaler.scale(1));
    return LayoutBuilder(
      builder: (context, constraints) => RotatedBox(
        quarterTurns: constraints.maxHeight > constraints.maxWidth ? 1 : 0,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: MediaQuery(
              data: media.copyWith(textScaler: TextScaler.linear(scale)),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
