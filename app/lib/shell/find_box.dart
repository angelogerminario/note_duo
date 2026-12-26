import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../editor/document/note_document.dart';
import '../editor/document/note_document_provider.dart';
import '../editor/editor_scope.dart';
import '../editor/note_mode.dart';
import '../editor/view/note_strip.dart';
import '../workspace/workspace.dart';
import 'find_replace.dart';
import 'find_typing.dart';
import 'page_kind.dart';

/// A wide page with find over its top right corner ([FindBox]), under the editing toolbar where there
/// is one. The page stays as it is.
class FindOver extends ConsumerWidget {
  const FindOver({super.key, required this.tab, required this.child});

  final WorkspaceTab tab;
  final Widget child;

  static const _margin = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final destination = tab.destination;
    final find = PageKind.of(destination).finds ? ref.watch(pageFindProvider(tab.current.id)) : null;
    final path = destination is NoteDestination ? destination.path : null;
    final document = path == null ? null : ref.watch(noteDocumentProvider(path)).value;
    final edits =
        path != null &&
        document != null &&
        document.canEdit &&
        ref.watch(noteModeProvider(path)) != NoteMode.reading;
    final strip = edits && NoteStrip.fits(context) && EditorScope.showsToolbar(context);
    // Always the stack: the page keeps its state as the find comes and goes.
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (find != null)
          Positioned(
            top: MediaQuery.paddingOf(context).top + (strip ? NoteStrip.height : 0) + _margin,
            left: _margin,
            right: _margin,
            child: Align(
              alignment: Alignment.topRight,
              child: ListenableBuilder(
                listenable: find,
                builder: (context, child) =>
                    Appear(visible: find.isOpen, alignment: Alignment.topRight, child: child!),
                child: FindBox(key: ObjectKey(find), find: find, document: edits ? document : null),
              ),
            ),
          ),
      ],
    );
  }
}

/// Find in the page on a wide one: the field with "2 of 7" in it, ↑ and ↓ for the previous and the next
/// match, and ×. In a note that can be edited, › at its left opens a second row to replace the match
/// shown or all of them.
class FindBox extends StatefulWidget {
  const FindBox({super.key, required this.find, required this.document});

  final PageFind find;

  /// The note to replace in; null where nothing can be.
  final NoteDocument? document;

  static const width = 400.0;

  @override
  State<FindBox> createState() => _FindBoxState();
}

class _FindBoxState extends State<FindBox> with FindTyping, SingleTickerProviderStateMixin {
  final _with = TextEditingController();
  late final _open = AnimationController(vsync: this);
  late final _opened = CurvedAnimation(parent: _open, curve: Motion.ease, reverseCurve: Motion.ease.flipped);
  bool _replaces = false;

  @override
  PageFind get find => widget.find;

  @override
  void dispose() {
    _opened.dispose();
    _open.dispose();
    _with.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _replaces = !_replaces);
    _open.duration = context.motion(Motion.move);
    (_replaces ? _open.forward() : _open.reverse()).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: FindBox.width * context.tokens.scaling),
      child: ToolbarPill(
        key: const Key('page-find'),
        fill: context.tokens.ui.popover,
        shadows: context.tokens.shadow(ShadowSize.md),
        child: findKeys(
          ListenableBuilder(
            listenable: Listenable.merge([find, document]),
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _findRow(context, replaces: document != null),
                if (document != null)
                  AnimatedBuilder(
                    animation: _opened,
                    builder: (context, child) => _open.isDismissed
                        ? const SizedBox.shrink()
                        : FCollapsible(value: _opened.value, child: child!),
                    child: Padding(
                      padding: const EdgeInsets.only(top: ToolbarMetrics.inset),
                      child: _replaceRow(context, document),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static const _button = 34.0, _gap = 4.0;

  Widget _findRow(BuildContext context, {required bool replaces}) => Row(
    children: [
      if (replaces) ...[
        _icon(
          'page-find-more',
          _replaces ? FLucideIcons.chevronDown : FLucideIcons.chevronRight,
          _replaces ? 'Hide Replace' : 'Replace',
          _toggle,
        ),
        const SizedBox(width: _gap),
      ],
      Expanded(child: findField(suffix: _count(context))),
      const SizedBox(width: _gap),
      _icon('page-find-previous', FLucideIcons.arrowUp, 'Previous Match', _some(find.previous)),
      _icon('page-find-next', FLucideIcons.arrowDown, 'Next Match', _some(find.next)),
      _icon('page-find-done', AppIcons.close, 'Close Find', closeFind),
    ],
  );

  Widget _replaceRow(BuildContext context, NoteDocument document) => Row(
    children: [
      const SizedBox(width: _button + _gap),
      Expanded(
        child: FTextField(
          key: const Key('page-find-with'),
          control: .managed(controller: _with),
          hint: 'Replace with',
          onEditingComplete: () => replaceMatch(find, document, _with.text),
        ),
      ),
      const SizedBox(width: _gap),
      _icon(
        'page-find-replace',
        FLucideIcons.replace,
        'Replace',
        _some(() => replaceMatch(find, document, _with.text)),
      ),
      _icon(
        'page-find-replace-all',
        FLucideIcons.replaceAll,
        'Replace All',
        _some(() => replaceMatches(find, document, _with.text)),
      ),
      const SizedBox(width: _button),
    ],
  );

  /// [action], or none without a match.
  VoidCallback? _some(VoidCallback action) => find.count == 0 ? null : action;

  Widget _icon(String key, IconData icon, String label, VoidCallback? onPress) => SizedBox.square(
    dimension: _button,
    child: Center(
      child: ChromeButton(key: Key(key), icon: icon, semanticsLabel: label, onPress: onPress),
    ),
  );

  Widget? _count(BuildContext context) {
    if (find.query.trim().isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Text(
        find.count == 0 ? 'No results' : '${find.current + 1} of ${find.count}',
        key: const Key('page-find-count'),
        style: context.text.mutedXs.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}
