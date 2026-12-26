import 'dart:async';
import 'dart:ui' show Rect;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault/vault.dart';

import '../services/services.dart';
import 'destination.dart';
import 'editor_view_state.dart';
import 'page_requests.dart';
import 'phone_history.dart';
import 'two_sides.dart';
import 'workspace_state.dart';
import 'workspace_store.dart';
import 'workspace_tab.dart';

/// The open vault's tabs. A switch to another vault saves this one's tabs and restores the
/// next one's (each vault keeps its own, on the device). Features open pages through it:
/// `ref.read(workspaceProvider.notifier).open(destination)`.
final workspaceProvider = AsyncNotifierProvider<WorkspaceNotifier, Workspace>(
  WorkspaceNotifier.new,
  retry: noRetry,
);

class WorkspaceNotifier extends AsyncNotifier<Workspace> {
  /// How long changes wait before they are written (a burst of tab switches is one write).
  static const saveDelay = Duration(milliseconds: 400);

  Timer? _saveTimer;
  late SaveProblems _problems;
  var _failing = false;
  ({WorkspaceStore store, String vaultId, Workspace workspace})? _pending;

  /// Counts builds: entry ids start again with each load (another vault, a relaunch).
  var _generation = 0;

  @override
  Future<Workspace> build() async {
    _generation++;
    _problems = ref.read(saveProblemsProvider.notifier);
    _latest = null;
    final session = ref.watch(openVaultProvider.select((s) => s.value));
    if (session == null) return _latest = Workspace();
    final vaultId = session.record.id;
    final storeReady = ref.watch(workspaceStoreProvider.future);
    // A switch away (or the app going) writes what is still waiting.
    ref.onDispose(flush);

    WorkspaceStore? store;
    var workspace = Workspace();
    try {
      store = await storeReady;
      workspace = Workspace.fromJson(await store.load(vaultId));
      final list = await ref.read(vaultRegistryProvider.future);
      unawaited(store.removeOthers(list.vaults.map((v) => v.id)).catchError((Object _) {}));
    } catch (_) {
      // Unreadable or no store: the tabs start on Home.
    }
    if (!ref.mounted) return workspace;
    _store = store;
    _vaultId = vaultId;
    _latest = workspace;

    final changes = session.vault.changes.listen(_vaultChanged);
    ref.onDispose(() => unawaited(changes.cancel()));
    return workspace;
  }

  WorkspaceStore? _store;
  String? _vaultId;

  /// The state with where its pages were left since ([setView]): what is saved and what the next
  /// change starts from. The state itself doesn't change for a scroll that ends, or everything
  /// drawn from it would be built again.
  Workspace? _latest;

  void _vaultChanged(VaultChange change) {
    if (change is VaultMoved) _update((w) => w.applying(PathMove(change.from, change.to)));
  }

  void _update(Workspace Function(Workspace) change) {
    if (!ref.mounted || state.isLoading) return;
    final now = _latest;
    if (now == null) return;
    final next = change(now);
    if (identical(next, now)) return;
    _keep(next);
    state = AsyncData(next);
  }

  void _keep(Workspace next) {
    _latest = next;
    final store = _store, vaultId = _vaultId;
    if (store == null || vaultId == null) return;
    _pending = (store: store, vaultId: vaultId, workspace: next);
    _saveTimer?.cancel();
    _saveTimer = Timer(saveDelay, flush);
  }

  /// Writes the tabs now if a change is waiting (the app going to the background). A failure is only
  /// logged, once (no work is lost with the tabs); they wait for the next try.
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    final pending = _pending;
    _pending = null;
    if (pending == null) return;
    final generation = _generation;
    try {
      await pending.store.save(pending.vaultId, pending.workspace.toJson());
      _failing = false;
    } on Object catch (error, stack) {
      if (!_failing) _problems.log('the tabs', error, stack);
      _failing = true;
      if (generation == _generation) _pending ??= pending;
    }
  }

  // Opening.

  /// Shows [destination] in the active tab, or in a new tab after it when [newTab]. Like
  /// every way of picking a page or a tab, it asks for the page to be on screen
  /// ([pageRequestProvider]), even when it is the page already shown.
  /// On a phone ([phoneHistoryProvider]) every page opens in the active tab, stacked.
  /// [from]: the page it is opened from (a link in it, an embed, a backlink…), where a phone's
  /// ‹ goes back to (internal 1218).
  void open(Destination destination, {bool newTab = false, Destination? from}) {
    _update(
      (w) => _phone
          ? w.openStacked(destination, from: from)
          : newTab
          ? w.openInNewTab(destination, from)
          : w.open(destination, from: from),
    );
    _showPage();
  }

  /// Shows [destination] on the other side ([Workspace.openBeside]); where only one side has room,
  /// in a new tab, and on a phone in the page's place. [link]: where the link it is opened from is
  /// on the screen, for the line that shows the way ([besideLinkProvider]).
  void openBeside(Destination destination, {Destination? from, Rect? Function()? link}) {
    if (_phone || !ref.read(twoSidesProvider).room) return open(destination, newTab: true, from: from);
    _update((w) => w.openBeside(destination, from: from));
    _showPage();
    if (link != null && ref.mounted) ref.read(besideLinkProvider.notifier).show(link);
  }

  /// A new tab after the active one, on side [pane] when given (its strip's `+`); on a phone,
  /// the page in the active tab.
  void openInNewTab([Destination destination = Destination.home, int? pane]) {
    if (_phone) return open(destination);
    _update((w) => (pane == null ? w : w.focusPane(pane)).openInNewTab(destination));
    _showPage();
  }

  bool get _phone => ref.read(phoneHistoryProvider);

  void _showPage() {
    if (ref.mounted) ref.read(pageRequestProvider.notifier).request();
  }

  /// [steps] pages back in the active tab, or in tab [tab] (its side focused: its header's ←).
  /// On a phone one step back is [Workspace.phoneBack]: where the page was opened from, else Home.
  void goBack([int steps = 1, int? tab]) => _update((w) {
    final shown = tab == null ? w : w.activate(tab);
    return _phone && steps == 1 ? shown.phoneBack() : shown.goBack(steps);
  });

  void goForward([int steps = 1, int? tab]) =>
      _update((w) => (tab == null ? w : w.activate(tab)).goForward(steps));

  void goHome() => open(Destination.home);

  // Tabs.

  void activate(int tabId) {
    _update((w) => w.activate(tabId));
    _showPage();
  }

  void activateTab(int number) {
    _update((w) => w.activateTab(number));
    _showPage();
  }

  void activateAdjacentTab(int offset) {
    _update((w) => w.activateAdjacentTab(offset));
    _showPage();
  }

  void close(int tabId) => _update((w) => w.close(tabId));

  void closeActiveTab() => _update((w) => w.closeActiveTab());

  void closeOthers(int tabId, {bool everywhere = false}) =>
      _update((w) => w.closeOthers(tabId, everywhere: everywhere));

  void reopenClosedTab() {
    _update((w) => w.reopenClosedTab());
    _showPage();
  }

  void reorder(List<int> tabIds) => _update((w) => w.reorder(tabIds));

  /// Tab [tabId] to [index] in its strip, shown (a tab dragged out and dropped back in).
  void moveTab(int tabId, int index) {
    _update((w) => w.moveTab(tabId, index).activate(tabId));
    _showPage();
  }

  /// Tab [tabId] to [index] in the one strip of both sides' tabs (a page too narrow for two),
  /// shown ([show]; a phone's tabs overview leaves the open one as it is).
  void moveInAll(int tabId, int index, {bool show = true}) => _update((w) {
    final moved = w.moveInAll(tabId, index);
    return show ? moved.activate(tabId) : moved;
  });

  // Two sides.

  /// Tab [tabId] to a new side, on the right ([right]) or the left (a tab dragged out of the
  /// strip and dropped at that edge).
  void splitOff(int tabId, {bool right = true}) {
    _update((w) => w.splitOff(tabId, right: right));
    _showPage();
  }

  /// Tab [tabId] to side [pane], at [index] in its strip (else after its active tab).
  void moveToPane(int tabId, int pane, {int? index}) {
    _update((w) => w.moveToPane(tabId, pane, index: index));
    _showPage();
  }

  /// Side [pane] closed, its tabs moved to the other (the divider dragged to its edge).
  void closePane(int pane) => _update((w) => w.closePane(pane));

  /// Side [pane] is the one the app acts on (a tap in it).
  void focusPane(int pane) => _update((w) => w.focusPane(pane));

  /// The left side's share of the width (the divider dragged).
  void resizeSplit(double share) => _update((w) => w.resizeSplit(share));

  /// Records where page [entryId] was left ([viewOf]); the state stays as it is.
  void setView(int entryId, EditorViewState view) {
    final now = _latest;
    if (!ref.mounted || state.isLoading || now == null) return;
    final next = now.setView(entryId, view);
    if (!identical(next, now)) _keep(next);
  }

  /// Where the page of [entry] was left last: newer than the [HistoryEntry.view] it was built with.
  EditorViewState viewOf(HistoryEntry entry) {
    for (final tab in _latest?.allTabs ?? const <WorkspaceTab>[]) {
      for (final e in tab.history.followedBy(tab.forward)) {
        if (e.id == entry.id) return e.view;
      }
    }
    return entry.view;
  }

  /// Page [entryId] shows [destination] from now on ([Workspace.showIn]).
  void showIn(int entryId, Destination destination) => _update((w) => w.showIn(entryId, destination));

  /// [setView] for the tabs as loaded now: after a reload (a vault switch) it does nothing, so
  /// a page going away never writes into another vault's tabs (entry ids start again).
  void Function(int entryId, EditorViewState view) viewSetter() {
    final generation = _generation;
    return (entryId, view) {
      if (generation == _generation) setView(entryId, view);
    };
  }
}
