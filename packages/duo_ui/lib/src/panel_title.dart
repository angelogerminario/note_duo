import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart' show FLucideIcons;

import 'chrome_button.dart';
import 'light_morph.dart' show LightMorphPages;
import 'text_styles.dart';

/// The title of a panel's page (`openScrollingPanel`) and its way back to the page it was opened
/// from. In a panel ([PanelScope]) it shows in the panel's header, the window's title bar or the
/// sheet's top row, one title at a time: the page in front's, its back chevron beside it; a back
/// that closes the panel is its ×. In a [PanelHost] (a screen that shows its pages in its own frame)
/// it shows in the screen's bar the same way. Elsewhere it is drawn in the page, in [style] (the
/// heading's by default), after a back chevron.
///
/// A form's page gives the header its [cancel] and [done] in place of the back and the ×. A page
/// about one thing gives a [mark] (its colour): a sheet's header then has a bar of it and the title, on as
/// many lines as it takes, from the start.
class PanelTitle extends StatefulWidget {
  const PanelTitle(this.title, {super.key, this.onBack, this.style, this.cancel, this.done, this.mark});

  final String title;

  /// Back to the page this one was opened from; null on a panel's first page.
  final VoidCallback? onBack;

  /// Its look where it is drawn in the page.
  final TextStyle? style;

  final PanelAction? cancel, done;
  final Color? mark;

  /// Whether a [PanelTitle] here is drawn in the page (not in a panel's header or a host's).
  static bool drawnHere(BuildContext context) => _headingsOf(context) == null;

  static PanelHeadings? _headingsOf(BuildContext context) =>
      PanelScope.maybeOf(context) ?? PanelHost.maybeOf(context)?.headings;

  @override
  State<PanelTitle> createState() => _PanelTitleState();
}

class _PanelTitleState extends State<PanelTitle> {
  PanelHeadings? _panel;
  bool _shown = false;

  PanelHeading get _heading =>
      (title: widget.title, back: widget.onBack, cancel: widget.cancel, done: widget.done, mark: widget.mark);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final panel = PanelTitle._headingsOf(context);
    // A page leaving gives the header to the one coming in.
    final shown = panel != null && !LightMorphPages.isLeaving(context);
    if (panel != _panel) {
      if (_shown) _panel?._remove(this);
      _panel = panel;
      _shown = false;
    }
    if (panel == null || shown == _shown) return;
    _shown = shown;
    shown ? panel._add(this, _heading) : panel._remove(this);
  }

  @override
  void didUpdateWidget(PanelTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_shown &&
        (widget.title != oldWidget.title ||
            widget.onBack != oldWidget.onBack ||
            widget.cancel != oldWidget.cancel ||
            widget.done != oldWidget.done ||
            widget.mark != oldWidget.mark)) {
      _panel!._update(this, _heading);
    }
  }

  @override
  void dispose() {
    if (_shown) _panel?._remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!PanelTitle.drawnHere(context)) return const SizedBox.shrink();
    final text = Text(widget.title, style: widget.style ?? context.text.heading);
    final back = widget.onBack;
    if (back == null) return text;
    return Row(
      children: [
        // The chevron itself, not its button's room, in line with what is under it.
        Transform.translate(
          offset: const Offset(-10, 0),
          child: ChromeButton(
            key: const Key('panel-back'),
            icon: FLucideIcons.chevronLeft,
            semanticsLabel: 'Back',
            onPress: back,
          ),
        ),
        Flexible(child: text),
      ],
    );
  }
}

/// A word in a panel's header that does something (a form's Cancel, Add): [onPress] with the
/// button's own context (a menu opens at it), null while it can't.
@immutable
class PanelAction {
  const PanelAction(this.label, this.onPress, {this.key});

  final String label;
  final void Function(BuildContext button)? onPress;
  final Key? key;

  @override
  bool operator ==(Object other) =>
      other is PanelAction && other.label == label && other.onPress == onPress && other.key == key;

  @override
  int get hashCode => Object.hash(label, onPress, key);
}

/// A page's title and its way back, a form's two actions, the mark before a title.
typedef PanelHeading = ({
  String title,
  VoidCallback? back,
  PanelAction? cancel,
  PanelAction? done,
  Color? mark,
});

/// What a panel's header shows: the title of its page in front (the last [PanelTitle] that
/// came in and hasn't left) and its way back; the panel's [title] until a page gives one.
/// Pages come and go while the tree builds: the header hears of it after the frame.
class PanelHeadings extends ChangeNotifier {
  PanelHeadings({required this.title, required this.close});

  /// The panel's own title.
  final String title;

  /// Closes the panel. A page's back that is this is the header's × instead.
  final VoidCallback close;

  final _pages = <(Object, PanelHeading)>[];
  var _notifying = false;
  var _disposed = false;

  /// The page in front's title, and its back unless that closes the panel.
  PanelHeading get current {
    if (_pages.isEmpty) return (title: title, back: null, cancel: null, done: null, mark: null);
    final (_, heading) = _pages.last;
    return (
      title: heading.title,
      back: heading.back == close ? null : heading.back,
      cancel: heading.cancel,
      done: heading.done,
      mark: heading.mark,
    );
  }

  /// The heading of an inner page (a step opened inside the page): null while the page in front is
  /// the panel's own first, whose back closes it.
  PanelHeading? get inner => switch (_pages.lastOrNull) {
    (_, final heading) when heading.back != close => heading,
    _ => null,
  };

  void _add(Object page, PanelHeading heading) {
    _pages
      ..removeWhere((p) => p.$1 == page)
      ..add((page, heading));
    _changed();
  }

  void _update(Object page, PanelHeading heading) {
    final i = _pages.indexWhere((p) => p.$1 == page);
    if (i < 0) return;
    _pages[i] = (page, heading);
    _changed();
  }

  void _remove(Object page) {
    _pages.removeWhere((p) => p.$1 == page);
    _changed();
  }

  void _changed() {
    if (_notifying) return;
    _notifying = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _notifying = false;
        if (!_disposed) notifyListeners();
      })
      ..ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A panel (`openPanel`): a window on a big screen, a sheet on a phone. Its header (built
/// inside) shows its pages' titles ([PanelHeadings]); its pages close it with
/// [PanelHeadings.close].
class PanelScope extends StatefulWidget {
  const PanelScope({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  static PanelHeadings? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_PanelScopeData>()?.headings;

  @override
  State<PanelScope> createState() => _PanelScopeState();
}

class _PanelScopeState extends State<PanelScope> {
  late final _headings = PanelHeadings(title: widget.title, close: _close);

  void _close() => Navigator.of(context).pop();

  @override
  void dispose() {
    _headings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _PanelScopeData(headings: _headings, child: widget.child);
}

class _PanelScopeData extends InheritedWidget {
  const _PanelScopeData({required this.headings, required super.child});

  final PanelHeadings headings;

  @override
  bool updateShouldNotify(_PanelScopeData oldWidget) => headings != oldWidget.headings;
}

/// A page of a screen that shows its pages in its own frame (Settings): the screen's bar has the
/// title and the way back of the page in front ([headings], one per page of the screen), its inner
/// pages' too (Add a Token in Git Accounts), so a [PanelTitle] in it draws nothing.
class PanelHost extends InheritedWidget {
  const PanelHost({super.key, required this.headings, required super.child});

  /// The page's: its own title, and what the screen gives it as its way back
  /// ([PanelHeadings.close], the same callback each time).
  final PanelHeadings headings;

  static PanelHost? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PanelHost>();

  @override
  bool updateShouldNotify(PanelHost oldWidget) => headings != oldWidget.headings;
}
