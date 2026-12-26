import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../platform/system_words.dart';
import '../services/services.dart';
import 'conflict_place.dart';
import 'git_words.dart';
import 'sync_words.dart';
import 'text_compare.dart';

/// A conflict's two versions, in a panel of its own (over the sync panel, or a note).
void openConflict(BuildContext context, ConflictItem conflict) => unawaited(
  openPanel<void>(
    context,
    title: noteName(conflict.notePath),
    size: const Size(720, 660),
    (panel) => ConflictResolver(
      conflict: conflict,
      onDone: PanelScope.maybeOf(panel)?.close ?? () => Navigator.of(panel).pop(),
    ),
  ),
);

/// A conflict copy resolved: each place where the note and its copy differ shows both, side by side
/// where there is room, with the words that differ tinted; a tap keeps one, its box ticks it beside
/// the other. Saving writes the note (the open one in place) and moves the copy to the vault's trash.
/// A file that isn't text, or a canvas (parts of two would not be one): keep yours, use theirs, or
/// keep both files. Later leaves it as it is.
class ConflictResolver extends ConsumerStatefulWidget {
  const ConflictResolver({super.key, required this.conflict, required this.onDone});

  final ConflictItem conflict;
  final VoidCallback onDone;

  @override
  ConsumerState<ConflictResolver> createState() => _ConflictResolverState();
}

class _ConflictResolverState extends ConsumerState<ConflictResolver> with BusyState {
  static const _textual = {'md', 'markdown', 'txt'};

  late final VaultSync? _sync = ref.read(vaultSyncProvider);

  /// Both texts as they were compared, and their parts; null when they aren't text.
  (String mine, String theirs)? _texts;
  ConflictParts? _parts;
  var _loaded = false;

  /// What to keep where they differ, by the part's place; mine where nothing was picked.
  final _choices = <int, ConflictKeep>{};

  ConflictItem get _conflict => widget.conflict;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<(String, String)?> _read(VaultSync sync) async {
    final path = _conflict.notePath;
    final ext = path.contains('.') ? path.split('.').last.toLowerCase() : '';
    if (!_textual.contains(ext)) return null;
    final mine = await sync.textAt(path), theirs = await sync.textAt(_conflict.copyPath);
    return mine == null || theirs == null ? null : (mine, theirs);
  }

  Future<void> _load() async {
    final sync = _sync;
    final texts = sync == null ? null : await _read(sync);
    if (!mounted) return;
    final parts = texts == null ? null : await ref.read(textCompareProvider).conflict(texts.$1, texts.$2);
    if (!mounted) return;
    setState(() {
      _loaded = true;
      _texts = texts;
      _parts = parts;
      _choices.clear();
    });
  }

  List<int> get _places => [
    for (final (i, (_, changes)) in (_parts ?? const <(DiffBlock, TextChanges?)>[]).indexed)
      if (changes != null) i,
  ];

  ConflictKeep _choice(int i) => _choices[i] ?? ConflictKeep.mine;

  void _keepAll(ConflictKeep keep) => setState(() {
    for (final i in _places) {
      _choices[i] = keep;
    }
  });

  Future<void> _finish(Future<void> Function() work) => runBusy(() async {
    await work();
    widget.onDone();
  }, describe: describeGitError);

  /// Writes what was chosen, unless either version changed since it was shown (typed in, or synced):
  /// then both are shown again as they are now.
  Future<void> _save(VaultSync sync) async {
    var stale = false;
    final saved = await runBusy(() async {
      stale = await _read(sync) != _texts;
      if (stale) return;
      final blocks = [for (final (block, _) in _parts!) block];
      await sync.resolve(_conflict, text: resolvedText(blocks, _choice));
    }, describe: describeGitError);
    if (!saved || !mounted) return;
    if (!stale) return widget.onDone();
    await _load();
    if (!mounted) return;
    setState(() => problem = 'The note has changed. These are the latest versions.');
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.tokens.padding, gap = context.tokens.gap;
    final sync = _sync;
    final Widget page;
    Widget? footer;
    if (!_loaded || sync == null) {
      page = const Row(children: [ButtonSpinner()]);
    } else if (_parts case final parts?) {
      page = _versions(context, parts);
      footer = _footer(context, sync);
    } else {
      page = _files(context, sync);
    }
    return Column(
      key: const Key('conflict-resolver'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelTitle(noteName(_conflict.notePath), onBack: widget.onDone),
        Flexible(
          child: SingleChildScrollView(padding: EdgeInsets.all(pad), child: page),
        ),
        if (problem case final error?)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, gap * 1.5),
            child: ErrorAlert(title: 'Not saved', message: error),
          ),
        if (footer != null) ...[
          const Rule(),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad, vertical: gap * 1.5),
            child: footer,
          ),
        ],
      ],
    );
  }

  Widget _versions(BuildContext context, ConflictParts parts) {
    final places = _places;
    if (places.isEmpty) {
      return Text('The two versions are now the same. Saving removes the copy.', style: context.text.mutedSm);
    }
    final here = 'This ${SystemWords.here.deviceName}', there = _conflict.device;
    final press = context.isTouch ? 'Tap' : 'Click';
    final gap = context.tokens.gap;
    return LayoutBuilder(
      builder: (context, room) {
        final beside = room.maxWidth >= 440 * context.tokens.scaling;
        return Column(
          key: Key(beside ? 'conflict-beside' : 'conflict-stacked'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            Text(
              'Changed in ${places.length == 1 ? 'one place' : '${places.length} places'}. $press the one '
              'to keep, or tick both.',
              style: context.text.mutedSm.copyWith(height: 1.4),
            ),
            ConflictHeads(
              beside: beside,
              here: here,
              there: there,
              arrived: _arrived(context),
              onKeepAll: _keepAll,
            ),
            for (final (i, (block, changes)) in parts.indexed)
              if (changes != null)
                ConflictPlace(
                  key: Key('conflict-place-$i'),
                  id: '$i',
                  changes: changes,
                  beside: beside,
                  here: here,
                  there: there,
                  keep: _choice(i),
                  onKeep: (keep) => setState(() => _choices[i] = keep),
                )
              else if (block case SameBlock(:final text))
                LinesAround(text, before: i > 0, after: i < parts.length - 1),
          ],
        );
      },
    );
  }

  /// When their version came here (the time in the copy's name).
  String? _arrived(BuildContext context) {
    final at = DateTime.tryParse(_conflict.date.replaceFirst('.', ':'));
    if (at == null) return null;
    final when = dayAndTime(at, DateTime.now(), use24Hour: MediaQuery.alwaysUse24HourFormatOf(context));
    return 'arrived ${when.replaceFirst('Today', 'today').replaceFirst('Yesterday', 'yesterday')}';
  }

  Widget _footer(BuildContext context, VaultSync sync) => OverflowBar(
    alignment: MainAxisAlignment.spaceBetween,
    overflowAlignment: OverflowBarAlignment.end,
    spacing: context.tokens.gap * 2,
    overflowSpacing: context.tokens.gap,
    children: [
      Text(
        'Their version moves to the trash. Yours stays in the history.',
        style: context.text.mutedXs.copyWith(height: 1.4),
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        spacing: context.tokens.gap,
        children: [
          FButton(
            key: const Key('conflict-later'),
            variant: .outline,
            mainAxisSize: .min,
            onPress: widget.onDone,
            child: const Text('Later'),
          ),
          FButton(
            key: const Key('conflict-save'),
            mainAxisSize: .min,
            prefix: busy ? const ButtonSpinner() : null,
            onPress: busy ? null : () => _save(sync),
            child: const Text('Save'),
          ),
        ],
      ),
    ],
  );

  Widget _files(BuildContext context, VaultSync sync) {
    Widget wide(String key, String label, VoidCallback? onPress) =>
        FButton(key: Key(key), variant: .outline, onPress: onPress, child: Text(label));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: context.tokens.gap * 1.5,
      children: [
        Text(
          'This file was changed here and on ${_conflict.device}. Both versions are in the vault. '
          '“${noteName(_conflict.notePath)}” is yours and the copy is theirs.',
          style: context.text.sm.copyWith(height: 1.4),
        ),
        wide(
          'conflict-keep-mine',
          'Keep Mine (Delete the Copy)',
          busy ? null : () => _finish(() => sync.resolve(_conflict)),
        ),
        wide(
          'conflict-use-theirs',
          'Use Theirs',
          busy ? null : () => _finish(() => sync.resolveTakingCopy(_conflict)),
        ),
        wide('conflict-keep-both', 'Keep Both Files', widget.onDone),
      ],
    );
  }
}
