import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../editor/editor.dart';
import '../workspace/workspace.dart';
import 'history_button.dart';
import 'page_note_text.dart';

/// The top of a page on a phone (no blur, no big circles): one plain bar on the page's own ground, a line
/// under it once the page went under it ([lined]). ‹ with the name of the page it goes back to
/// ([Workspace.phoneBack]; inside a page's own step, a deck's study round, the page's), Undo while the
/// note has something to take back, and ⋯.
///
/// [titled]: the page's name is in the bar's middle and the back's words are gone (its large one
/// scrolled away, or it has none); a tap on it is [onTitle]. As high as [TopBand.bottomOf], its buttons on
/// [TopBand.middleOf], clear of the camera, the safe area's sides and, in a narrow window on a computer,
/// the window's own buttons ([TopBand.captionRoomOf]).
class PageTop extends ConsumerWidget {
  const PageTop({
    super.key,
    required this.workspace,
    required this.tab,
    required this.titled,
    required this.lined,
    this.away = false,
    required this.onTitle,
    required this.onMore,
  });

  /// The workspace with [tab] shown: where ‹ leads is its next step back.
  final Workspace workspace;
  final WorkspaceTab tab;
  final bool titled, lined;

  /// Faded out: the page shows alone (`pageBareProvider`).
  final bool away;
  final VoidCallback onTitle;

  /// Opens the page's menu by the button's context.
  final void Function(BuildContext anchor) onMore;

  static const _button = TopBand.rowButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final padding = MediaQuery.paddingOf(context), camera = TopBand.cameraRoomOf(context);
    final caption = TopBand.captionRoomOf(context);
    final height = TopBand.bottomOf(context), side = context.tokens.gap / 2;
    final step = ref.watch(pageBackProvider(tab.current.id));
    final destination = tab.destination;
    return Positioned(
      left: 0,
      right: 0,
      top: 0,
      height: height,
      child: IgnorePointer(
        ignoring: away,
        child: ExcludeSemantics(
          excluding: away,
          child: AnimatedOpacity(
            opacity: away ? 0 : 1,
            duration: context.motion(Motion.appearTouch),
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: context.theme.colors.background)),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: AnimatedOpacity(
                    key: const Key('page-top-line'),
                    opacity: lined ? 1 : 0,
                    duration: Motion.light,
                    child: const Rule(),
                  ),
                ),
                Positioned(
                  key: const Key('phone-buttons'),
                  left: side + padding.left + camera.left + caption.left,
                  right: side + padding.right + camera.right + caption.right,
                  top: TopBand.middleOf(context) - _button / 2,
                  height: _button,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        // Beside ‹, clear of Undo and ⋯.
                        left: _button,
                        right: 2 * _button,
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _words(
                            shown: !titled,
                            near: true,
                            child: ListenableBuilder(
                              listenable: step,
                              builder: (context, _) => FTappable(
                                key: const Key('back-to'),
                                // ‹ beside it says it.
                                excludeSemantics: true,
                                onPress: () => goBackOnPhone(ref, tab),
                                child: _line(
                                  Text(
                                    step.has ? destination.title : _backTo(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.md.copyWith(
                                      color: context.theme.colors.mutedForeground,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // The name in the bar's middle; a long one between the buttons.
                      NavigationToolbar(
                        middleSpacing: context.tokens.gap,
                        leading: PageBackButton(tab: tab, size: _button),
                        middle: _words(
                          shown: titled,
                          child: FTappable(
                            key: const Key('phone-title'),
                            semanticsLabel: destination.title,
                            onPress: onTitle,
                            child: _line(
                              // The page's own words (a PDF's page) under its name.
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    destination.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.text.md.semiBold.copyWith(height: 1.3),
                                  ),
                                  PageNoteText(note: ref.watch(pageNoteProvider(tab.current.id))),
                                ],
                              ),
                            ),
                          ),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (destination case NoteDestination(:final path))
                              _Undo(document: ref.watch(noteDocumentProvider(path)).value),
                            Builder(
                              builder: (context) => ChromeButton(
                                key: const Key('phone-more'),
                                icon: AppIcons.more,
                                semanticsLabel: 'More',
                                size: _button,
                                onPress: () => onMore(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _backTo() => workspace.phoneBack().activeTab.destination.title;

  /// [near] ‹: its button has room round its icon.
  static Widget _words({required bool shown, required Widget child, bool near = false}) =>
      Transform.translate(
        offset: Offset(near ? -8 : 0, 0),
        child: IgnorePointer(
          ignoring: !shown,
          child: AnimatedOpacity(opacity: shown ? 1 : 0, duration: Motion.appearTouch, child: child),
        ),
      );

  /// As high as the buttons, to be hit; as wide as its words.
  static Widget _line(Widget words) => SizedBox(
    height: _button,
    child: Center(widthFactor: 1, child: words),
  );
}

/// Undo at the top of a note, there while there is something to take back; the note keeps its caret
/// and its keyboard.
class _Undo extends StatelessWidget {
  const _Undo({required this.document});

  final NoteDocument? document;

  @override
  Widget build(BuildContext context) {
    final document = this.document;
    if (document == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: document,
      builder: (context, _) => Appear(
        visible: document.canEdit && document.history.canUndo,
        child: ExcludeFocus(
          child: ChromeButton(
            key: const Key('page-undo'),
            icon: AppIcons.undo,
            semanticsLabel: 'Undo',
            size: PageTop._button,
            onPress: document.undo,
          ),
        ),
      ),
    );
  }
}

/// ‹ on a phone: to the page [tab]'s was opened from, or Home (internal 1218): one step back,
/// which on a phone is [Workspace.phoneBack] (a step back, as before, not a page request). A step
/// back inside the page comes first (a deck's study round: `PageBack`, internal 1384).
void goBackOnPhone(WidgetRef ref, WorkspaceTab tab) {
  if (ref.read(pageBackProvider(tab.current.id)).back()) return;
  ref.read(workspaceProvider.notifier).goBack(1, tab.id);
}

/// ‹ on a phone: to the page [tab]'s was opened from (a hold lists the pages back that way,
/// [HistoryButton]), or Home where it was opened another way (internal 1079, 1218).
class PageBackButton extends ConsumerWidget {
  const PageBackButton({super.key, required this.tab, this.size});

  final WorkspaceTab tab;

  /// The top band's size ([ChromeButton.size]); the phone bar's without.
  final double? size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tab.current.from != null || tab.destination is HomeDestination) {
      return HistoryButton(tab: tab, forward: false, phone: true, large: true, size: size);
    }
    return ChromeButton(
      key: const Key('tab-back'),
      icon: FLucideIcons.chevronLeft,
      semanticsLabel: 'Home',
      large: true,
      size: size,
      onPress: () => goBackOnPhone(ref, tab),
    );
  }
}
