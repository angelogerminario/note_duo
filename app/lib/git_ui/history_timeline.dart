import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sync/sync.dart';

import '../services/services.dart';
import 'history_sessions.dart';
import 'text_compare.dart';

/// One stop in a note's history: a session of saves, one save of an opened session, or the note as
/// it is now. It covers the versions `newest` to `oldest` (places in the list, newest first; −1 is
/// the note now), and is compared with the one before them.
@immutable
final class HistoryStep {
  const HistoryStep(this.newest, this.oldest, {this.session});

  static const now = HistoryStep(-1, -1);

  final int newest, oldest;

  /// The session it is, or is a save of; null for the note now.
  final HistorySession? session;

  bool get isNow => newest < 0;

  @override
  bool operator ==(Object other) => other is HistoryStep && other.newest == newest && other.oldest == oldest;

  @override
  int get hashCode => Object.hash(newest, oldest);
}

/// How much a step changed, in words; `other`: something else did (a to-do ticked, spacing).
typedef ChangeAmount = ({int added, int removed, bool other});

/// A step's note with what it changed: no `changes` when it isn’t text.
@immutable
final class ShownVersion {
  const ShownVersion(this.step, {this.changes, this.compared = true, this.error});

  final HistoryStep step;
  final TextChanges? changes;

  /// Whether there was a version before it to compare with (not when older ones weren't downloaded).
  final bool compared;
  final Object? error;
}

/// A note's versions, the step chosen and its text compared with the version before, and how much
/// each step changed (filled in one after the other). Reading is the git worker's, comparing
/// [TextCompare]'s: nothing heavy runs here.
class HistoryTimeline extends ChangeNotifier {
  HistoryTimeline({required this.sync, required this.compare, required this.path});

  final VaultSync sync;
  final TextCompare compare;
  final String path;

  /// As many as [VaultSync.versions] gives: there may be older ones.
  static const _mostVersions = 200;

  var _versions = const <FileVersion>[];
  List<(DateTime, List<HistorySession>)>? days;
  bool shallow = false;
  Object? error;
  Uint8List? _now;

  /// The session shown save by save.
  HistorySession? opened;

  /// Newest first.
  List<HistoryStep> steps = const [];
  HistoryStep? selected;

  /// What is on the page: [selected]'s, or the last one's until that is read.
  ShownVersion? shown;
  final _amounts = <HistoryStep, ChangeAmount>{};
  final _bytes = <int, Future<Uint8List>>{};
  var _gone = false, _showing = false, _counting = false;

  ChangeAmount? amountOf(HistoryStep step) => _amounts[step];

  /// The most words a step changed so far.
  int get mostWords =>
      _amounts.values.fold(0, (most, a) => a.added + a.removed > most ? a.added + a.removed : most);

  FileVersion? versionOf(HistoryStep step) => step.isNow ? null : _versions[step.newest];

  /// Whether the save before a step isn't here to compare with.
  bool _cutOff(HistoryStep step) =>
      step.oldest + 1 == _versions.length && (shallow || _versions.length >= _mostVersions);

  Future<void> load() async {
    try {
      final versions = await sync.versions(path);
      final shallow = await sync.isShallow();
      final now = versions.isEmpty ? null : await sync.textAt(path);
      if (_gone) return;
      _versions = versions;
      this.shallow = shallow;
      _now = now == null ? null : utf8.encode(now);
      days = historyByDay(versions);
      _makeSteps();
      // The last save, not the note as it is: what was changed last is what one comes for.
      selected = steps.where((s) => !s.isNow).firstOrNull;
    } on Object catch (e) {
      if (_gone) return;
      error = e;
    }
    notifyListeners();
    unawaited(_show());
    unawaited(_count());
  }

  void _makeSteps() {
    final place = {for (final (i, v) in _versions.indexed) v: i};
    steps = [
      if (_now != null) HistoryStep.now,
      for (final (_, sessions) in days!)
        for (final session in sessions)
          if (session == opened)
            for (final v in session.versions) HistoryStep(place[v]!, place[v]!, session: session)
          else
            HistoryStep(place[session.versions.first]!, place[session.versions.last]!, session: session),
    ];
  }

  void select(HistoryStep step) {
    if (step == selected) return;
    selected = step;
    notifyListeners();
    unawaited(_show());
  }

  /// To the step [by] places older (newer when negative), staying on the list; whether it moved.
  bool move(int by) {
    final at = steps.indexWhere((s) => s == selected);
    if (at < 0) return false;
    final to = (at + by).clamp(0, steps.length - 1);
    if (to == at) return false;
    select(steps[to]);
    return true;
  }

  /// Shows [session] save by save, or as one again, and goes to it.
  void toggle(HistorySession session) {
    opened = opened == session ? null : session;
    _makeSteps();
    selected = steps.firstWhere((s) => s.session == session);
    notifyListeners();
    unawaited(_show());
    unawaited(_count());
  }

  /// Reads the step chosen; sliding past many reads only the one it stands on by then.
  Future<void> _show() async {
    if (_showing) return;
    _showing = true;
    while (!_gone && selected != null && shown?.step != selected) {
      final step = selected!;
      ShownVersion next;
      try {
        next = await _compare(step);
      } on Object catch (e) {
        next = ShownVersion(step, error: e);
      }
      if (_gone) return;
      // Kept only when it's still the one asked for: the last one stays on the page meanwhile.
      if (step == selected) {
        shown = next;
        notifyListeners();
      }
    }
    _showing = false;
  }

  /// How much each step changed, the newest first.
  Future<void> _count() async {
    if (_counting) return;
    _counting = true;
    final failed = <HistoryStep>{};
    while (!_gone) {
      final step = steps.where((s) => !_amounts.containsKey(s) && !failed.contains(s)).firstOrNull;
      if (step == null) break;
      try {
        await _compare(step);
        if (!_amounts.containsKey(step)) failed.add(step);
      } on Object {
        failed.add(step); // its own page says why
      }
      if (_gone) return;
      notifyListeners();
    }
    _counting = false;
  }

  Future<ShownVersion> _compare(HistoryStep step) async {
    final cutOff = _cutOff(step);
    final after = step.isNow ? _now! : await _read(step.newest);
    final older = step.oldest + 1;
    final before = cutOff ? null : (older < _versions.length ? await _read(older) : Uint8List(0));
    final changes = await compare.versions(before, after);
    if (changes != null && !cutOff) {
      _amounts[step] = (
        added: changes.added,
        removed: changes.removed,
        other: changes.added + changes.removed == 0 && !changes.isEmpty,
      );
    }
    return ShownVersion(step, changes: changes, compared: !cutOff);
  }

  /// A version's bytes; the last few stay, a version being one step's note and the next one's past.
  Future<Uint8List> _read(int version) {
    final known = _bytes.remove(version);
    if (known != null) return _bytes[version] = known;
    if (_bytes.length >= 4) _bytes.remove(_bytes.keys.first)?.ignore();
    final read = sync.content(_versions[version]);
    _bytes[version] = read;
    read.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_bytes[version], read)) _bytes.remove(version);
      },
    );
    return read;
  }

  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}
