import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:git_crypt/git_crypt.dart';
import 'package:sync/sync.dart' show EncryptionHistory;

import '../design/design.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import 'encryption_explained.dart';
import 'encryption_target.dart';
import 'encryption_words.dart';
import 'git_words.dart' show gitProgressLabel;
import 'key_entry.dart';
import 'recovery_phrase_views.dart';
import 'transfer_progress.dart';

enum _Step { intro, newPhrase, checkPhrase, existingKey, history, working, done, failed }

/// Turning encryption on, pages of the Encryption page: what it does, a new key (its phrase written
/// down and checked) or one the user has, what happens to a git vault's history, then the work (a
/// local vault's with its progress). Without a target, only the key (a new repository's, internal
/// 1170): the key chosen goes to [onKey].
class TurnOnEncryption extends StatefulWidget {
  const TurnOnEncryption({
    super.key,
    required EncryptionTarget this.target,
    required this.vaultName,
    required this.onClose,
  }) : onKey = null;

  /// Only the key, for a new repository encrypted from its first commit: [onKey] gets it.
  const TurnOnEncryption.keyOnly({
    super.key,
    required this.vaultName,
    required this.onClose,
    required this.onKey,
  }) : target = null;

  final EncryptionTarget? target;
  final String vaultName;

  /// The key chosen, in [TurnOnEncryption.keyOnly].
  final void Function(VaultKeyRecord record)? onKey;

  /// Back to the Encryption page (cancelled, or done).
  final VoidCallback onClose;

  @override
  State<TurnOnEncryption> createState() => _TurnOnEncryptionState();
}

class _TurnOnEncryptionState extends State<TurnOnEncryption> {
  var _step = _Step.intro;
  final _back = <_Step>[];
  RecoveryPhrase? _phrase;
  var _checked = false;
  VaultKeyRecord? _record;
  var _history = EncryptionHistory.keepHistory;
  String? _error;

  void _go(_Step step) => setState(() {
    _back.add(_step);
    _step = step;
  });

  void _goBack() => _back.isEmpty ? widget.onClose() : setState(() => _step = _back.removeLast());

  bool get _git => widget.target?.isGit ?? true;

  /// After the key: a git vault's history choice, or a local vault's work at once (only the
  /// key: to [TurnOnEncryption.onKey]).
  void _keyChosen() {
    if (widget.onKey case final onKey?) return onKey(_record!);
    _git ? _go(_Step.history) : unawaited(_start());
  }

  Future<void> _start() async {
    setState(() => _step = _Step.working);
    try {
      await widget.target!.turnOn(_record!, _history);
      if (mounted) setState(() => _step = _Step.done);
    } on Object catch (e) {
      if (mounted) {
        setState(() {
          _error = describeKeyError(e);
          _step = _Step.failed;
        });
      }
    }
  }

  String get _title => switch (_step) {
    _Step.intro => 'Encrypt “${widget.vaultName}”',
    _Step.newPhrase => 'New Key',
    _Step.checkPhrase => 'Check Your Phrase',
    _Step.existingKey => 'Use a Key',
    _Step.history => 'Older Versions',
    _Step.working || _Step.done || _Step.failed => 'Encryption',
  };

  @override
  Widget build(BuildContext context) {
    final gap = context.tokens.gap;
    final busy = _step == _Step.working;
    final muted = context.text.mutedSm;
    return KeyedSubtree(
      key: Key('encrypt-${_step.name}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap * 1.5,
        children: [
          PanelTitle(_title, onBack: busy || _step == _Step.done ? null : _goBack),
          ...switch (_step) {
            _Step.intro => _intro(),
            _Step.newPhrase => _newPhrase(),
            _Step.checkPhrase => _checkPhrase(),
            _Step.existingKey => [
              KeyEntry(
                submitTitle: _git ? 'Continue' : 'Encrypt Vault',
                onKey: (record) async {
                  _record = record;
                  _keyChosen();
                },
              ),
            ],
            _Step.history => _historyChoice(),
            _Step.working => [
              if (widget.target?.progress case final progress?)
                ConversionProgress(progress)
              else
                const _GitWork(),
              Text('Keep Note Duo open until this finishes.', style: muted),
            ],
            _Step.done => [
              Text('“${widget.vaultName}” Is Encrypted', style: context.text.heading),
              Text(
                _git
                    ? 'From now on notes are encrypted before they leave this device. Your key is in ${SystemWords.here.vaultKeyStore}.'
                    : 'Every file in this vault is now encrypted. Your key is in ${SystemWords.here.vaultKeyStore}.',
                style: muted,
              ),
              FButton(
                key: const Key('encrypt-done-close'),
                onPress: widget.onClose,
                child: const Text('Done'),
              ),
            ],
            _Step.failed => [
              Text('Encryption Didn’t Finish', style: context.text.heading),
              if (!_git)
                Text(
                  'Files already encrypted stay encrypted and still open. It continues the next time the '
                  'vault opens, or try again now.',
                  style: muted,
                ),
              if (_error case final error?) ErrorAlert(title: 'What happened', message: error),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  FButton(
                    variant: .outline,
                    mainAxisSize: .min,
                    onPress: widget.onClose,
                    child: const Text('Close'),
                  ),
                  FButton(
                    key: const Key('encrypt-retry'),
                    mainAxisSize: .min,
                    onPress: _start,
                    child: const Text('Try Again'),
                  ),
                ],
              ),
            ],
          },
        ],
      ),
    );
  }

  List<Widget> _intro() => [
    EncryptionExplained(git: _git),
    FButton(
      key: const Key('encrypt-new-key'),
      prefix: const Icon(FLucideIcons.keyRound),
      onPress: () {
        _phrase ??= RecoveryPhrase.generate();
        _go(_Step.newPhrase);
      },
      child: const Text('Create a New Key'),
    ),
    Column(
      children: [
        FButton(
          key: const Key('encrypt-existing-key'),
          variant: .ghost,
          mainAxisSize: .min,
          onPress: () => _go(_Step.existingKey),
          child: const Text('I already have a key'),
        ),
        Text(
          'The recovery phrase of another vault, or a git-crypt key file from a computer.',
          textAlign: TextAlign.center,
          style: context.text.mutedSm,
        ),
      ],
    ),
  ];

  List<Widget> _newPhrase() => [
    Text('Your Recovery Phrase', style: context.text.sm.semiBold),
    PhraseGrid(words: _phrase!.words),
    Text(
      'Write these 24 words on paper, in order, and keep them somewhere safe. They are the only way to '
      'open this vault on a new device${SystemWords.here.syncsKeys ? ' if iCloud Keychain isn’t available' : ''}. Anyone with them can read '
      'your notes. Note Duo can’t recover them for you.',
      style: context.text.mutedSm,
    ),
    FButton(
      key: const Key('encrypt-written-down'),
      onPress: () {
        _checked = false;
        _go(_Step.checkPhrase);
      },
      child: const Text('I’ve Written Them Down'),
    ),
  ];

  List<Widget> _checkPhrase() => [
    PhraseCheck(words: _phrase!.words, onChanged: (ok) => setState(() => _checked = ok)),
    FButton(
      key: const Key('encrypt-phrase-checked'),
      onPress: _checked
          ? () {
              _record = VaultKeyRecord.fromPhrase(_phrase!);
              _keyChosen();
            }
          : null,
      child: Text(_git ? 'Continue' : 'Encrypt Vault'),
    ),
  ];

  /// Forui's select tiles as radio cards: a tap on another adds it to the set, one on the
  /// chosen tile empties it (as `SettingsChoice`).
  List<Widget> _historyChoice() => [
    FSelectTileGroup<EncryptionHistory>(
      key: const Key('encrypt-history'),
      control: .lifted(
        value: {_history},
        onChange: (chosen) {
          final picked = chosen.difference({_history});
          if (picked.isNotEmpty) setState(() => _history = picked.first);
        },
      ),
      children: [
        for (final (value, title, detail) in const [
          (
            EncryptionHistory.keepHistory,
            'Encrypt From Now On',
            'New changes are uploaded encrypted. Versions already on the server stay readable there.',
          ),
          (
            EncryptionHistory.startFresh,
            'Start a Fresh History',
            'Replaces the repository’s history with one encrypted version. Other devices download the '
                'vault again. Version history before today is kept only on this device.',
          ),
        ])
          FSelectTile<EncryptionHistory>(
            key: Key('encrypt-history-${value.name}'),
            value: value,
            title: Text(title),
            subtitle: Text(detail, maxLines: 6, style: const TextStyle(height: 1.4)),
          ),
      ],
    ),
    Text(
      'Git hosts can keep replaced history for a while. For a completely clean start, connect this '
      'vault to a new, empty repository instead.',
      style: context.text.mutedSm,
    ),
    FButton(key: const Key('encrypt-start'), onPress: _start, child: const Text('Encrypt Vault')),
  ];
}

/// A local vault's files being encrypted or decrypted: a bar and how many files.
class ConversionProgress extends StatelessWidget {
  const ConversionProgress(this.state, {super.key});

  final ValueListenable<LocalEncryptionState> state;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: state,
    builder: (context, s, _) {
      final verb = s.phase == LocalEncryptionPhase.decrypting ? 'Decrypting' : 'Encrypting';
      final fraction = s.total == 0 ? null : (s.done / s.total).clamp(0.0, 1.0);
      return Column(
        key: const Key('encryption-progress'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: context.tokens.gap,
        children: [
          ShareBar(fraction),
          Text(s.total == 0 ? '$verb…' : '$verb… ${s.done} of ${s.total} files', style: context.text.mutedSm),
        ],
      );
    },
  );
}

/// A git vault's work: its files encrypted, then, with a fresh history, all of them uploaded.
class _GitWork extends ConsumerWidget {
  const _GitWork();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(syncStateProvider).value?.progress;
    return Column(
      key: const Key('encrypt-git-work'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap,
      children: [
        ShareBar(progress?.fraction),
        Text(progress == null ? 'Encrypting…' : gitProgressLabel(progress), style: context.text.sm),
      ],
    );
  }
}
