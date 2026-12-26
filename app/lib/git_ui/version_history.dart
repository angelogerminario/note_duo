import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sync/sync.dart';

import '../design/design.dart';
import '../services/services.dart';
import 'git_words.dart';
import 'history_list.dart';
import 'history_slider.dart';
import 'history_timeline.dart';
import 'sync_words.dart';
import 'text_compare.dart';
import 'version_note.dart';

/// A note's version history in a panel of the open git vault.
void openVersionHistory(BuildContext context, String path) => unawaited(
  openPanel<void>(
    context,
    title: 'Version History',
    size: const Size(960, 640),
    (panel) => VersionHistory(
      path: path,
      onClose: PanelScope.maybeOf(panel)?.close ?? () => Navigator.of(panel).pop(),
    ),
  ),
);

/// What a note was, and what each version changed: the versions in a list beside the note where there
/// is room, a slider through time under it on a phone. The arrow keys go through them. Restore asks
/// first; the current text stays in the history.
class VersionHistory extends ConsumerStatefulWidget {
  const VersionHistory({super.key, required this.path, required this.onClose});

  final String path;
  final VoidCallback onClose;

  @override
  ConsumerState<VersionHistory> createState() => _VersionHistoryState();
}

class _VersionHistoryState extends ConsumerState<VersionHistory> with BusyState {
  HistoryTimeline? _timeline;
  var _marks = true;

  @override
  void initState() {
    super.initState();
    final sync = ref.read(vaultSyncProvider);
    if (sync == null) return;
    _timeline = HistoryTimeline(sync: sync, compare: ref.read(textCompareProvider), path: widget.path)
      ..addListener(_changed);
    unawaited(_timeline!.load());
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _timeline?.dispose();
    super.dispose();
  }

  /// The version Restore would put back: the one chosen, once its text is on the page.
  FileVersion? get _restorable {
    final timeline = _timeline, step = timeline?.selected, shown = timeline?.shown;
    if (step == null || shown == null || shown.step != step || shown.changes == null) return null;
    return timeline!.versionOf(step);
  }

  Future<void> _restore(FileVersion version) async {
    final sure = await askConfirm(
      context,
      id: 'version-restore',
      title: 'Restore this version?',
      message:
          'This replaces the current text of “${noteName(widget.path)}”. It stays in the history, '
          'so you can go back to it.',
      action: 'Restore',
    );
    if (!sure || !mounted) return;
    final done = await runBusy(
      () => _timeline!.sync.restoreVersion(version, widget.path),
      describe: describeGitError,
    );
    if (done && mounted) widget.onClose();
  }

  /// Down and left go back in time, up and right forward, as the list and the marks lie.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown || LogicalKeyboardKey.arrowLeft => 1,
      LogicalKeyboardKey.arrowUp || LogicalKeyboardKey.arrowRight => -1,
      _ => 0,
    };
    if (by == 0) return KeyEventResult.ignored;
    _timeline?.move(by);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final timeline = _timeline, pad = context.tokens.padding, muted = context.text.mutedSm;
    final title = PanelTitle('Version History', onBack: widget.onClose);
    if (timeline == null || timeline.error != null || (timeline.days?.isEmpty ?? true)) {
      return Padding(
        key: const Key('version-history'),
        padding: EdgeInsets.all(pad),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: context.tokens.gap * 2,
          children: [
            title,
            if (timeline?.error case final error?)
              ErrorAlert(title: 'Couldn’t load the history', message: describeGitError(error))
            else if (timeline != null && timeline.days == null)
              const Row(children: [ButtonSpinner()])
            else
              Text('No saved versions yet. Versions appear after changes are synced.', style: muted),
            if (timeline?.shallow ?? false)
              Text('Older versions weren’t downloaded with this vault.', style: muted),
          ],
        ),
      );
    }
    return Focus(
      key: const Key('version-history'),
      autofocus: true,
      onKeyEvent: _key,
      child: LayoutBuilder(
        builder: (context, room) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            title,
            Expanded(
              // A phone on its side has no height for the slider under the note.
              child: room.maxWidth >= (room.maxHeight < 440 ? 480 : 600 * context.tokens.scaling)
                  ? _beside(context, timeline, low: room.maxHeight < 440)
                  : _sliding(context, timeline),
            ),
          ],
        ),
      ),
    );
  }

  Widget _note(HistoryTimeline timeline) => VersionNote(
    key: const Key('version-preview'),
    shown: timeline.shown,
    loading: timeline.shown?.step != timeline.selected,
    marks: _marks,
  );

  /// [low]: no height for what went wrong over the note, so it takes the note's place.
  Widget _beside(BuildContext context, HistoryTimeline timeline, {required bool low}) {
    final pad = context.tokens.padding, gap = context.tokens.gap, step = timeline.selected!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 270 * context.tokens.scaling,
          child: HistoryList(timeline: timeline),
        ),
        const Rule(vertical: true),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(pad, gap * 1.25, pad, 0),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: gap * 2,
                  runSpacing: gap,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: stepTitle(context, timeline, step), style: context.text.sm.semiBold),
                          TextSpan(text: '  ${stepDetail(timeline, step)}', style: context.text.mutedSm),
                        ],
                      ),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: gap * 1.5,
                      runSpacing: gap,
                      children: [_marksSwitch(context), if (!step.isNow) _restoreButton('Restore')],
                    ),
                  ],
                ),
              ),
              if (!low) ..._below(context),
              Expanded(
                child: low && problem != null
                    ? SingleChildScrollView(child: Column(children: _below(context)))
                    : _note(timeline),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sliding(BuildContext context, HistoryTimeline timeline) {
    final pad = context.tokens.padding, gap = context.tokens.gap, step = timeline.selected!;
    final amount = timeline.amountOf(step), shown = timeline.shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(pad, gap, pad, 0),
          child: Row(
            spacing: gap,
            children: [
              Expanded(
                child: Text(
                  amount != null
                      ? amountWords(amount)
                      : (shown != null && !shown.compared ? _noOlder(timeline) : ''),
                  key: const Key('version-amount'),
                  style: context.text.mutedSm,
                ),
              ),
              _marksSwitch(context),
            ],
          ),
        ),
        Expanded(child: _note(timeline)),
        const Rule(),
        ..._below(context),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, gap, pad, gap * 1.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [
              HistorySlider(timeline: timeline),
              _restoreButton('Restore This Version'),
            ],
          ),
        ),
      ],
    );
  }

  /// Why the oldest one shows no changes.
  static String _noOlder(HistoryTimeline timeline) =>
      timeline.shallow ? 'Older versions weren’t downloaded' : 'The oldest one listed';

  Widget _marksSwitch(BuildContext context) => AppSwitch(
    key: const Key('version-marks'),
    value: _marks,
    label: Text('Changes', style: context.text.mutedSm),
    onChange: (on) => setState(() => _marks = on),
  );

  Widget _restoreButton(String label) {
    final version = _restorable;
    return FButton(
      key: const Key('version-restore'),
      mainAxisSize: label == 'Restore' ? .min : .max,
      prefix: busy ? const ButtonSpinner() : const Icon(FLucideIcons.rotateCcw),
      onPress: version == null || busy ? null : () => _restore(version),
      child: Text(label),
    );
  }

  /// What went wrong.
  List<Widget> _below(BuildContext context) {
    final pad = context.tokens.padding, gap = context.tokens.gap;
    return [
      if (problem case final error?)
        Padding(
          padding: EdgeInsets.fromLTRB(pad, gap * 1.5, pad, 0),
          child: ErrorAlert(title: 'That didn’t work', message: error),
        ),
    ];
  }
}
