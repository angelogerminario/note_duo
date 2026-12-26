import 'dart:math';

import 'package:flutter/widgets.dart';

import '../design/design.dart';

/// The 24 words, numbered, in two columns.
class PhraseGrid extends StatelessWidget {
  const PhraseGrid({super.key, required this.words});

  final List<String> words;

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final half = (words.length / 2).ceil();
    Widget column(int from, int to) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: gap / 2,
        children: [
          for (var i = from; i < to; i++)
            Row(
              children: [
                SizedBox(
                  width: gap * 3,
                  child: Text('${i + 1}', style: context.text.mutedSm),
                ),
                Text(
                  words[i],
                  key: Key('phrase-word-$i'),
                  style: context.text.mono.copyWith(fontSize: context.text.sm.fontSize),
                ),
              ],
            ),
        ],
      ),
    );
    return FCard(
      key: const Key('phrase-grid'),
      child: Padding(
        padding: EdgeInsets.all(gap * 1.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [column(0, half), column(half, words.length)],
        ),
      ),
    );
  }
}

/// Three of the words, asked back from the user's copy: [onChanged] says whether all three match.
class PhraseCheck extends StatefulWidget {
  const PhraseCheck({super.key, required this.words, required this.onChanged, this.random});

  final List<String> words;
  final ValueChanged<bool> onChanged;

  /// Picks the positions (tests pass a seeded one).
  final Random? random;

  @override
  State<PhraseCheck> createState() => _PhraseCheckState();
}

class _PhraseCheckState extends State<PhraseCheck> {
  late final List<int> _positions = ([
    for (var i = 0; i < widget.words.length; i++) i,
  ]..shuffle(widget.random ?? Random.secure())).take(3).toList()..sort();
  late final _answers = List.filled(_positions.length, '');

  void _answer(int slot, String text) {
    _answers[slot] = text.trim().toLowerCase();
    widget.onChanged(
      [for (final (i, p) in _positions.indexed) _answers[i] == widget.words[p]].every((ok) => ok),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        Text(
          'Type these words from what you wrote down, to make sure your copy is right.',
          style: context.text.mutedSm,
        ),
        for (final (slot, position) in _positions.indexed)
          FTextField(
            key: Key('phrase-check-$position'),
            control: .managed(onChange: (value) => _answer(slot, value.text)),
            label: Text('Word ${position + 1}'),
            autocorrect: false,
            enableSuggestions: false,
          ),
      ],
    );
  }
}
