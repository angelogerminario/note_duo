import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart';

import '../design/design.dart';
import '../platform/key_files.dart';
import 'encryption_words.dart';

/// A vault key the user has: the 24-word recovery phrase typed in, or a git-crypt key file. [onKey]
/// uses it (it throws when the key doesn't fit, said here).
class KeyEntry extends ConsumerStatefulWidget {
  const KeyEntry({super.key, required this.submitTitle, required this.onKey});

  final String submitTitle;
  final Future<void> Function(VaultKeyRecord record) onKey;

  @override
  ConsumerState<KeyEntry> createState() => _KeyEntryState();
}

class _KeyEntryState extends ConsumerState<KeyEntry> with BusyState {
  var _tab = 0;
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<String> get _words => _text.text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// The phrase typed so far, or why it isn't one yet (no words for a whole one).
  (RecoveryPhrase?, String, bool wrong) get _status {
    final count = _words.length;
    if (count == 0) return (null, 'The words you wrote down when you turned on encryption, in order.', false);
    try {
      return (RecoveryPhrase.parse(_text.text), '', false);
    } on UnknownWords catch (e) {
      return (null, 'Not in the word list: word ${e.positions.map((p) => p + 1).join(', ')}.', true);
    } on BadChecksum {
      return (
        null,
        'All words are valid, but they don’t form a phrase. Check for a wrong word or the order.',
        true,
      );
    } on WrongWordCount {
      return (null, '$count of 24 words.', count > 24);
    }
  }

  /// Words of the list that start like the last one typed, while it isn't a word yet or is shorter
  /// than four letters (several words start with it then).
  List<String> get _suggestions {
    if (_text.text.endsWith(' ') || _words.isEmpty) return const [];
    final last = _words.last.toLowerCase();
    return RecoveryPhrase.isValidWord(last) && last.length >= 4 ? const [] : RecoveryPhrase.suggestions(last);
  }

  void _complete(String word) {
    final words = _words..removeLast();
    _text.text = '${[...words, word].join(' ')} ';
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    setState(() {});
  }

  Future<void> _use(Future<VaultKeyRecord?> Function() record) => runBusy(() async {
    if (await record() case final r?) await widget.onKey(r);
  }, describe: describeKeyError);

  Future<VaultKeyRecord?> _fromFile() async {
    final bytes = await ref.read(keyFilesProvider).open();
    return bytes == null ? null : VaultKeyRecord.fromKey(GitCryptKey.fromKeyFile(bytes));
  }

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final (phrase, status, wrong) = _status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: gap * 1.5,
      children: [
        // The tabs pick the source; what each needs is drawn under them (as the inspector's).
        FTabs(
          key: const Key('key-source'),
          control: .lifted(
            motion: tabsMotion,
            index: _tab,
            onChange: (i) => setState(() {
              _tab = i;
              problem = null;
            }),
          ),
          children: const [
            FTabEntry(label: Text('Recovery Phrase'), child: SizedBox.shrink()),
            FTabEntry(label: Text('Key File'), child: SizedBox.shrink()),
          ],
        ),
        if (_tab == 0) ...[
          FTextField.multiline(
            key: const Key('phrase-input'),
            control: .managed(controller: _text, onChange: (_) => setState(() => problem = null)),
            hint: 'Type or paste the 24 words',
            description: status.isEmpty
                ? null
                : Text(
                    status,
                    key: const Key('phrase-status'),
                    style: wrong ? TextStyle(color: context.theme.colors.destructive) : null,
                  ),
            minLines: 5,
            autocorrect: false,
            enableSuggestions: false,
          ),
          if (_suggestions case final words when words.isNotEmpty)
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final word in words)
                  FButton(
                    key: Key('phrase-suggestion-$word'),
                    variant: .outline,
                    size: .sm,
                    mainAxisSize: .min,
                    onPress: () => _complete(word),
                    child: Text(word),
                  ),
              ],
            ),
          FButton(
            key: const Key('key-submit'),
            prefix: busy ? const ButtonSpinner() : null,
            onPress: phrase == null || busy
                ? null
                : () => _use(() async => VaultKeyRecord.fromPhrase(phrase)),
            child: Text(widget.submitTitle),
          ),
        ] else ...[
          Text(
            'A key file exported from Note Duo, or made with “git-crypt export-key <file>”.',
            style: context.text.mutedSm,
          ),
          FButton(
            key: const Key('key-file-choose'),
            prefix: busy ? const ButtonSpinner() : const Icon(FLucideIcons.fileKey),
            onPress: busy ? null : () => _use(_fromFile),
            child: const Text('Choose Key File…'),
          ),
        ],
        if (problem case final error?) ErrorAlert(title: 'That key can’t be used', message: error),
      ],
    );
  }
}
