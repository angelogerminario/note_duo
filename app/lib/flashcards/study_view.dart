import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:obsidian_md/obsidian_md.dart';
import 'package:study/study.dart';

import '../design/design.dart';
import 'study_buttons.dart';
import 'study_card.dart';
import 'study_done.dart';
import 'study_marks.dart';
import 'study_pile.dart';

/// A deck studied a card at a time (internal 1313, 1371): ✕, how far it has come and how many are left, then
/// the card ([StudyCard]) on the pile of those to come ([StudyPile]). Show Answer (a tap on the card, Space,
/// Enter) flips it over to its answer; then Wrong (1, ←), Almost (2) or Right (3, →), each saying when the
/// card comes back, or a swipe of the card: right Right, left Wrong. Each answer goes to [onAnswer] with the
/// card's record after it. A Wrong card comes back in the round; Almost and Right are done for it
/// ([StudySession]). Then the round's end ([StudyDone]): practice the ones missed, or back to the deck
/// ([onExit], also ✕ and Escape). The arrow by the bar (⌘Z, Ctrl+Z) brings the last card back, turned:
/// answered anew, that answer takes the place of the first in its record; left, the first stands. The buttons
/// carry their keys where there is a keyboard. [records] are the cards' records when it starts, in order;
/// It stands on the frame's quiet ground, so the card stands out (internal 1954).
/// [dueLeft] counts the deck's cards still due today.
class StudyView extends StatefulWidget {
  const StudyView({
    super.key,
    required this.cards,
    required this.records,
    required this.order,
    required this.answerFirst,
    required this.dueLeft,
    required this.onAnswer,
    required this.onExit,
  });

  final List<Flashcard> cards;
  final List<CardRecord> records;
  final StudyOrder order;
  final bool answerFirst;
  final int Function() dueLeft;
  final void Function(Flashcard card, CardRecord record) onAnswer;
  final VoidCallback onExit;

  @override
  State<StudyView> createState() => _StudyViewState();
}

class _StudyViewState extends State<StudyView> {
  late var _cards = widget.cards;
  late var _session = StudySession(records: widget.records, order: widget.order);
  var _turned = false;

  /// Takes the keys from the page around it (a sidebar, a tab's editor) while studying:
  /// `autofocus` alone leaves them where they were.
  final _focus = FocusNode(debugLabel: 'study');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Whether the buttons show their keys: where the app is pointed at, and on a phone or a tablet
  /// once a key of a keyboard was pressed.
  var _keyboard = false;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // A key that types: not Android's Back or a volume button.
    if (!_keyboard && event.character != null) setState(() => _keyboard = true);
    return KeyEventResult.ignored;
  }

  /// Grows with each new round, so its first card comes in afresh.
  var _round = 0;

  bool get _over => _session.isDone;

  void _turn() {
    if (_over) return;
    setState(() => _turned = !_turned);
  }

  void _answer(StudyAnswer answer) {
    final card = _session.current;
    if (!_turned || _over || card == null) return;
    context.theme.hapticFeedback.selectionClick().ignore();
    setState(() {
      _session.answer(answer, DateTime.now());
      _turned = false;
    });
    widget.onAnswer(_cards[card], _session.recordOf(card));
  }

  /// The last card in front again, turned, to be answered anew. What it was answered stays in its
  /// record until then.
  void _goBack() {
    if (!_session.canGoBack) return;
    context.theme.hapticFeedback.selectionClick().ignore();
    setState(() {
      _session.goBack();
      _turned = true;
    });
  }

  /// The cards missed this round again, the weakest first, with what was learnt.
  void _practiceMissed() {
    final picks = _session.missed;
    if (picks.isEmpty) return;
    setState(() {
      final records = [for (final i in picks) _session.recordOf(i)];
      _cards = [for (final i in picks) _cards[i]];
      _session = StudySession(records: records, order: StudyOrder.weakFirst);
      _turned = false;
      _round++;
    });
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: PageGroups.ground(context),
    child: SurfaceTheme(ThemeSurface.frame, child: Builder(builder: _page)),
  );

  Widget _page(BuildContext context) {
    final pad = context.tokens.padding;
    void answer(StudyAnswer a) => _answer(a);
    return CallbackShortcuts(
      bindings: withCtrlToo({
        const SingleActivator(LogicalKeyboardKey.space): _turn,
        const SingleActivator(LogicalKeyboardKey.enter): _turn,
        const SingleActivator(LogicalKeyboardKey.digit1): () => answer(StudyAnswer.wrong),
        const SingleActivator(LogicalKeyboardKey.digit2): () => answer(StudyAnswer.almost),
        const SingleActivator(LogicalKeyboardKey.digit3): () => answer(StudyAnswer.right),
        const SingleActivator(LogicalKeyboardKey.numpad1): () => answer(StudyAnswer.wrong),
        const SingleActivator(LogicalKeyboardKey.numpad2): () => answer(StudyAnswer.almost),
        const SingleActivator(LogicalKeyboardKey.numpad3): () => answer(StudyAnswer.right),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => answer(StudyAnswer.wrong),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => answer(StudyAnswer.right),
        const SingleActivator(LogicalKeyboardKey.escape): widget.onExit,
        mainKey(LogicalKeyboardKey.keyZ): _goBack,
      }),
      // An iPad's menu bar takes ⌘Z first and sends it as this.
      child: Actions(
        actions: {UndoTextIntent: CallbackAction<UndoTextIntent>(onInvoke: (_) => _goBack())},
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          autofocus: true,
          // Below a phone's ‹ ⋯ (its padding's top), clear of the bar of screens.
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(pad),
              child: Column(
                key: const Key('study-view'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: pad,
                children: [
                  _top(context),
                  Expanded(
                    child: _over
                        ? StudyDone(
                            session: _session,
                            cards: _cards,
                            dueLeft: widget.dueLeft(),
                            onMissed: _practiceMissed,
                            onBack: widget.onExit,
                          )
                        : _card(context),
                  ),
                  if (!_over)
                    StudyButtons(
                      turned: _turned,
                      answerFirst: widget.answerFirst,
                      keys: _keyboard || !context.isTouch,
                      when: _when,
                      onTurn: _turn,
                      onAnswer: _answer,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// ✕, the arrow back to the last card (once one is answered), how far the round has come, and how
  /// many cards are left. A phone has no ✕: its ‹ and a swipe from the left edge go back to the deck
  /// (internal 1384).
  Widget _top(BuildContext context) {
    final total = _cards.length;
    return SizedBox(
      height: context.tokens.metrics.headerHeight,
      child: Row(
        spacing: context.tokens.padding,
        children: [
          if (!PageToolbar.shows(context))
            ChromeButton(
              key: const Key('study-close'),
              icon: AppIcons.close,
              semanticsLabel: 'Stop Studying',
              onPress: widget.onExit,
            ),
          if (_session.canGoBack)
            ChromeButton(
              key: const Key('study-undo'),
              icon: AppIcons.undo,
              semanticsLabel: 'Back to the Last Card',
              onPress: _goBack,
            ),
          Expanded(child: FDeterminateProgress(value: (total - _session.left) / total)),
          Text(
            _over ? 'Done' : '${_session.left} left',
            key: const Key('study-count'),
            style: context.text.mutedSm,
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context) {
    final index = _session.current!, step = _session.step;
    return StudyPile(
      behind: _session.left - 1,
      card: FadeNew(
        child: StudyCard(
          key: ValueKey((_round, step)),
          card: _cards[index],
          record: _session.recordOf(index),
          turned: _turned,
          answerFirst: widget.answerFirst,
          onTap: _turn,
          onSwipe: _answer,
        ),
      ),
    );
  }

  /// When the card in front comes back after [answer]: Wrong in this round, the others when the
  /// schedule says ("tomorrow", "in 3 days").
  String _when(StudyAnswer answer) {
    if (answer == StudyAnswer.wrong) return 'again soon';
    final now = DateTime.now();
    final due = _session.preview(answer, now).schedule?.due;
    return due == null ? '' : dueWhen(due, now);
  }
}
