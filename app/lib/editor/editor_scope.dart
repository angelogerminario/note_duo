import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../services/device_preferences.dart';
import 'view/editor_bar.dart';

/// Whether the editing toolbar is over the note in a wide window, and on a computer in any
/// (Settings › Editor, View › Toolbar, a right click on it). A phone's is always on its keyboard:
/// there is no other way to its actions.
enum ToolbarShown {
  always('Always'),
  never('Never');

  const ToolbarShown(this.label);
  final String label;

  static const preference = Preference<ToolbarShown>('editor.toolbar', _saved, encode: Saved.name);

  static ToolbarShown _saved(Object? name) =>
      values.firstWhere((v) => v.name == Saved.text(name), orElse: () => always);

  /// Whether the choice says anything in this window.
  static bool counts(BuildContext context) =>
      !context.isTouch || !ShellMetrics.isCompact(MediaQuery.sizeOf(context).width);
}

/// Shows the editing toolbar, or hides it.
void toggleToolbar(WidgetRef ref) => ref
    .read(devicePreferencesProvider.notifier)
    .change(
      (p) => p.withValue(
        ToolbarShown.preference,
        p.get(ToolbarShown.preference) == ToolbarShown.always ? ToolbarShown.never : ToolbarShown.always,
      ),
    )
    .ignore();

/// What the editors under it share with the window: whether their toolbar shows, what hides it, and
/// which of them was typed in last (the menu bar's Format acts on it).
class EditorScope extends ConsumerStatefulWidget {
  const EditorScope({super.key, required this.child});

  final Widget child;

  /// Whether the editing toolbar shows in this window ([ToolbarShown]).
  static bool showsToolbar(BuildContext context) =>
      !ToolbarShown.counts(context) ||
      (context.dependOnInheritedWidgetOfExactType<_Shared>()?.shown ?? ToolbarShown.always) ==
          ToolbarShown.always;

  /// Hides the toolbar; null where nothing keeps the choice.
  static VoidCallback? hideToolbar(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Shared>()?.hide;

  /// The toolbar of the editor typed in last, while it is there.
  static ValueNotifier<EditorBar?>? lastOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Shared>()?.last;

  @override
  ConsumerState<EditorScope> createState() => _EditorScopeState();
}

class _EditorScopeState extends ConsumerState<EditorScope> {
  final _last = ValueNotifier<EditorBar?>(null);

  @override
  void dispose() {
    _last.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _Shared(
    shown: ref.watch(ToolbarShown.preference.provider),
    hide: () => toggleToolbar(ref),
    last: _last,
    child: widget.child,
  );
}

class _Shared extends InheritedWidget {
  const _Shared({required this.shown, required this.hide, required this.last, required super.child});

  final ToolbarShown shown;
  final VoidCallback hide;
  final ValueNotifier<EditorBar?> last;

  @override
  bool updateShouldNotify(_Shared old) => shown != old.shown;
}

/// Builds with what [pick] finds in the toolbar of the editor typed in last (null: none), again only
/// when that is another value: typing rarely changes it.
class LastEditorBuilder<T> extends StatefulWidget {
  const LastEditorBuilder({super.key, required this.pick, required this.builder});

  final T Function(EditorBar? bar) pick;
  final Widget Function(BuildContext context, EditorBar? bar, T value) builder;

  @override
  State<LastEditorBuilder<T>> createState() => _LastEditorBuilderState<T>();
}

class _LastEditorBuilderState<T> extends State<LastEditorBuilder<T>> {
  ValueNotifier<EditorBar?>? _last;
  EditorBar? _bar;
  late T _value = widget.pick(_bar);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final last = EditorScope.lastOf(context);
    if (last == _last) return;
    _last?.removeListener(_barChanged);
    _last = last?..addListener(_barChanged);
    _barChanged();
  }

  @override
  void dispose() {
    _last?.removeListener(_barChanged);
    _bar?.look.removeListener(_changed);
    super.dispose();
  }

  void _barChanged() {
    final bar = _last?.value;
    if (bar == _bar) return;
    _bar?.look.removeListener(_changed);
    _bar = bar?..look.addListener(_changed);
    _changed();
  }

  void _changed() {
    final value = widget.pick(_bar);
    if (value == _value) return;
    _value = value;
    // An editor may change or go while the page is being built: then after it.
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      return setState(() {});
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _bar, _value);
}
