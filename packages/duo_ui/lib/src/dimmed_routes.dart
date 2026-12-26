import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import 'surface_theme.dart';

// forui's dialog and sheet routes, the app behind them under a plain layer of the theme's barrier
// colour. forui draws its barrier as a backdrop filter, which sees only what Flutter drew in the
// same layer: with a native view on the screen (a canvas's web card) the window is several layers,
// and only some of what is behind was dimmed or blurred (internal 1617).

/// The barrier: the theme's colour fading in with the route, under forui's own, which takes the taps.
mixin _Dimmed<T> on ModalRoute<T> {
  FCapturedTheme? get capturedFTheme;

  /// Whether the app behind is dimmed: not where what is behind is what one looks at.
  bool get dims;

  @override
  Widget buildModalBarrier() {
    if (!dims) return super.buildModalBarrier();
    final dim = IgnorePointer(
      child: FadeTransition(
        opacity: animation!.drive(CurveTween(curve: barrierCurve)),
        child: Builder(
          builder: (context) => ColoredBox(key: const Key('route-dim'), color: context.theme.colors.barrier),
        ),
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [capturedFTheme?.wrap(dim) ?? dim, super.buildModalBarrier()],
    );
  }
}

class _DialogRoute<T> extends FDialogRoute<T> with _Dimmed<T> {
  _DialogRoute({
    required this.dims,
    required super.style,
    required super.builder,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.capturedFTheme,
    super.capturedThemes,
    super.settings,
  }) : super(useSafeArea: false);

  @override
  final bool dims;
}

class _SheetRoute<T> extends FModalSheetRoute<T> with _Dimmed<T> {
  _SheetRoute({
    required this.dims,
    required super.style,
    required super.side,
    required super.builder,
    super.mainAxisMaxRatio,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.capturedFTheme,
    super.capturedThemes,
    super.constraints,
    super.useSafeArea,
  });

  @override
  final bool dims;
}

/// Shows what [builder] makes on forui's dialog route, the app behind dimmed (as it is without [dims]).
Future<T?> showDimmedDialog<T>({
  required BuildContext context,
  required Widget Function(BuildContext context, Animation<double> animation) builder,
  bool useRootNavigator = false,
  String? barrierLabel,
  RouteSettings? routeSettings,
  bool dims = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: useRootNavigator);
  final from = SurfaceTheme.over(context, navigator.context);
  final words = FLocalizations.of(context) ?? FDefaultLocalizations();
  return navigator.push(
    _DialogRoute<T>(
      dims: dims,
      style: from.theme.dialogRouteStyle.copyWith(barrierFilter: () => null),
      builder: builder,
      capturedThemes: InheritedTheme.capture(from: from, to: navigator.context),
      capturedFTheme: FTheme.capture(from: from, to: navigator.context),
      barrierLabel: barrierLabel ?? words.barrierLabel,
      barrierOnTapHint: words.barrierOnTapHint(words.dialogSemanticsLabel),
      settings: routeSettings,
    ),
  );
}

/// Shows what [builder] makes on forui's modal sheet from the bottom, above every screen, the app
/// behind dimmed (as it is without [dims]).
Future<T?> showDimmedSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  required BoxConstraints constraints,
  bool dims = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final from = SurfaceTheme.over(context, navigator.context);
  final words = FLocalizations.of(context) ?? FDefaultLocalizations();
  return navigator.push(
    _SheetRoute<T>(
      dims: dims,
      style: from.theme.modalSheetStyle.copyWith(barrierFilter: null),
      side: FLayout.btt,
      builder: builder,
      mainAxisMaxRatio: null,
      capturedFTheme: FTheme.capture(from: from, to: navigator.context),
      capturedThemes: InheritedTheme.capture(from: from, to: navigator.context),
      barrierLabel: words.barrierLabel,
      barrierOnTapHint: words.barrierOnTapHint(words.sheetSemanticsLabel),
      constraints: constraints,
      // Clear of the sides' safe area: the folded Duo's strip on the right stays free, an iPhone on
      // its side's island.
      useSafeArea: true,
    ),
  );
}
