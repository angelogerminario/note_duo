import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FScaffold;

import 'motion.dart';
import 'rule.dart';
import 'tokens.dart';
import 'top_band.dart';

/// A page with a [picture] and its words ([child]): beside each other in a wide window, the picture on
/// top in a narrow one. The words scroll; [actions], the page's buttons, stay in view under them where
/// there is height for it. The picture makes way for a keyboard, and goes where it would be too small.
class ScenePage extends StatefulWidget {
  const ScenePage({
    super.key,
    required this.picture,
    this.pictureShare = 0.44,
    this.actions,
    required this.child,
  });

  final Widget picture;

  /// How much of the height the picture takes on top.
  final double pictureShare;
  final Widget? actions;
  final Widget child;

  /// The words' width (with [actions], beside the picture: a setting's choices beside its name), and
  /// the least a picture is worth showing in.
  static const maxWidth = 420.0, _besideWidth = 460.0, _leastPicture = 130.0;

  /// The least height with [actions] kept in view, and the one a picture on top leaves for the words
  /// and them, times the text's size.
  static const _roomForActions = 460.0, _wordsAndActions = 370.0;

  /// Whether the picture is beside the words in a window of [size].
  static bool isBeside(Size size) =>
      size.width >= 760 || (size.width >= 600 && size.width > size.height * 1.3);

  @override
  State<ScenePage> createState() => _ScenePageState();
}

class _ScenePageState extends State<ScenePage> {
  /// Whether words are left under the fold: a line then parts them from the buttons.
  final _more = ValueNotifier(false);

  @override
  void dispose() {
    _more.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollMetrics metrics) {
    _more.value = metrics.axis == Axis.vertical && metrics.extentAfter > 1;
    return false;
  }

  /// How much larger than usual the device's text is.
  static double _textOf(BuildContext context) => math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

  @override
  Widget build(BuildContext context) => FScaffold(
    childPad: false,
    resizeToAvoidBottomInset: false,
    child: LayoutBuilder(builder: (context, box) => _page(context, box.biggest)),
  );

  Widget _page(BuildContext context, Size size) {
    final safe = MediaQuery.paddingOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final height = size.height - keyboard;
    if (ScenePage.isBeside(size)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: widget.picture),
          Expanded(child: _words(context, height, beside: true)),
        ],
      );
    }
    var picture = safe.top + math.min(height * widget.pictureShare - safe.top, size.width * 0.85);
    if (widget.actions != null) {
      picture = math.min(picture, height - ScenePage._wordsAndActions * _textOf(context));
    }
    final shown = keyboard == 0 && picture - safe.top >= ScenePage._leastPicture;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedContainer(
          duration: context.motion(Motion.move),
          curve: Motion.ease,
          height: shown ? picture : TopBand.bottomOf(context),
          child: shown || keyboard == 0 ? widget.picture : const SizedBox(),
        ),
        Expanded(child: _words(context, height, beside: false)),
      ],
    );
  }

  /// The words and the buttons in [height], the window's without the keyboard.
  Widget _words(BuildContext context, double height, {required bool beside}) {
    final safe = MediaQuery.paddingOf(context);
    final under = math.max(safe.bottom, MediaQuery.viewInsetsOf(context).bottom);
    final pad = context.tokens.padding * 1.5;
    final top = beside ? TopBand.bottomOf(context) : pad;
    // Under the picture there is no camera to stay clear of.
    final left = pad + (beside ? 0 : safe.left), right = pad + (beside ? safe.right : 0);
    final actions = widget.actions;
    final pinned = actions != null && height >= ScenePage._roomForActions * _textOf(context);

    Widget column(Widget child) => Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: beside && actions != null ? ScenePage._besideWidth : ScenePage.maxWidth,
        ),
        child: child,
      ),
    );
    final words = pinned || actions == null
        ? widget.child
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: pad,
            children: [widget.child, actions],
          );
    final scroll = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(left, top, right, pad + (pinned ? 0 : under)),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: beside && !pinned ? math.max(0, height - top * 2) : 0),
        child: column(words),
      ),
    );
    if (!pinned) return scroll;
    // Beside the picture the buttons follow the words, both in the middle of the height.
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          fit: beside ? FlexFit.loose : FlexFit.tight,
          child: NotificationListener<ScrollMetricsNotification>(
            onNotification: (n) => _scrolled(n.metrics),
            child: NotificationListener<ScrollUpdateNotification>(
              onNotification: (n) => _scrolled(n.metrics),
              child: scroll,
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: _more,
          builder: (context, more, line) =>
              AnimatedOpacity(opacity: more ? 1 : 0, duration: context.motion(Motion.light), child: line),
          child: const Rule(),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(left, pad * 0.75, right, math.max(under, pad)),
          child: column(actions),
        ),
      ],
    );
  }
}
