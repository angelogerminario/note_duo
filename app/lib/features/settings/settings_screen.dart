import 'dart:async';

import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';
import '../../services/services.dart';
import 'licenses_page.dart';
import 'settings_pages.dart';
import 'settings_regular.dart';
import 'settings_scroll.dart';

/// What Settings opens outside itself: other features' screens, which the shell passes in
/// (features don't import each other).
class SettingsLinks {
  const SettingsLinks({this.openGallery});

  /// The design gallery, a screen of its own over Settings.
  final VoidCallback? openGallery;
}

/// Opens Settings at [page] if given: a window inside the app's on a big screen (an iPad, a
/// Mac: [showFloatingWindow]), a screen of its own over the vault on a phone (internal DESIGN §6);
/// nothing when Settings is already the top screen (⌘, or Settings… in the menu bar again).
void openSettings(BuildContext context, [SettingsLinks links = const SettingsLinks(), SettingsPage? page]) {
  final navigator = Navigator.of(context);
  var open = false;
  navigator.popUntil((route) {
    open = route.settings.name == SettingsScreen.routeName;
    return true; // only looks at the top route
  });
  if (open) return;
  Widget settings(BuildContext _) => SettingsScreen(links: links, initialPage: page);
  if (fitsFloatingWindow(context)) {
    unawaited(
      showFloatingWindow<void>(
        context: context,
        title: 'Settings',
        name: SettingsScreen.routeName,
        ownTitleBar: true,
        builder: settings,
      ),
    );
  } else {
    unawaited(navigator.push(screenRoute<void>(name: SettingsScreen.routeName, builder: settings)));
  }
}

/// Settings: in a compact window, a list of the open vault's rows, the app's and About, each
/// pushing its page as a screen (iOS's push, and a swipe from the edge back a page); in a regular
/// one, a sidebar of the pages beside the page shown ([SettingsRegular]). The page stays open across a fold.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key, this.links = const SettingsLinks(), this.initialPage});

  static const routeName = 'settings';

  final SettingsLinks links;
  final SettingsPage? initialPage;

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late SettingsPage? _page = widget.initialPage;
  var _compact = true;

  /// What each page's bar shows while an inner page is in front ([PanelHost]).
  final _headings = <SettingsPage, PanelHeadings>{};

  PanelHeadings _headingsOf(SettingsPage page) =>
      _headings[page] ??= PanelHeadings(title: page.title, close: _leavePage);

  @override
  void dispose() {
    for (final headings in _headings.values) {
      headings.dispose();
    }
    super.dispose();
  }

  /// The colour [SettingsPage.color] shows, by its key.
  var _color = accentKey;

  /// The licenses [SettingsPage.license] shows.
  var _license = LicenseGroup.own;

  void _open(SettingsPage page) => setState(() => _page = page);

  void _openColor(String key) => setState(() {
    _color = key;
    _page = SettingsPage.color;
  });

  void _openLicense(LicenseGroup group) => setState(() {
    _license = group;
    _page = SettingsPage.license;
  });

  String _titleOf(SettingsPage page) => switch (page) {
    SettingsPage.color => colorName(_color),
    SettingsPage.license => _license.title,
    _ => page.title,
  };

  /// A page's way back ([PanelHost]): to the page it was opened from (the Error Log to About);
  /// else on a phone to the list, and in a regular window a sidebar's page stays (after
  /// Connect to Git, its page shows the sync settings).
  void _leavePage() => setState(() => _page = _page?.parent ?? (_compact ? null : _page));

  /// The open page's inner page's way back (Add a Token's to Git Accounts), when one is in front.
  VoidCallback? get _innerBack => _headings[_page]?.inner?.back;

  /// The app bar's back button and Escape: an inner page goes back to the page it is in, a phone's
  /// page to the list, a page opened from another to that one (the Error Log to About); otherwise
  /// Settings closes.
  void _back() {
    if (_innerBack case final back?) return back();
    final page = _page;
    if (page != null && (_compact || page.parent != null)) {
      _leavePage();
    } else {
      unawaited(Navigator.of(context).maybePop());
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: _build);

  /// Settings in the room [box] gives it: its own width (a window's, the screen's) decides
  /// between the phone's list and the sidebar.
  Widget _build(BuildContext context, BoxConstraints box) {
    final hasVault = ref.watch(openVaultProvider.select((s) => s.value != null));
    _compact = ShellMetrics.isCompact(box.maxWidth);
    var page = _page;
    if (page != null && page.ofVault && !hasVault) page = null;
    if (!_compact) page ??= hasVault ? SettingsPage.vault : SettingsPage.appearance;
    Widget body(SettingsPage page) => PanelHost(
      headings: _headingsOf(page),
      child: SettingsPageBody(
        page: page,
        compact: _compact,
        open: _open,
        openColor: _openColor,
        color: _color,
        openLicense: _openLicense,
        license: _license,
        back: _leavePage,
        openGallery: widget.links.openGallery,
      ),
    );
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): _back},
      child: Focus(
        autofocus: true,
        child: KeyedSubtree(
          key: const Key('settings-screen'),
          child: _compact
              ? _compactPages(page, body)
              : SettingsRegular(
                  page: page!,
                  title: _titleOf(page),
                  headings: _headingsOf(page),
                  hasVault: hasVault,
                  open: _open,
                  back: _leavePage,
                  close: () => unawaited(Navigator.of(context).maybePop()),
                  body: body(page),
                ),
        ),
      ),
    );
  }

  /// A phone's Settings: the list, then the open page's parents if it has any (About under the Error Log), then the page, each a screen pushed over the one before. A swipe back (or its
  /// ‹) takes the top one away; then the list's ‹ closes Settings. While a page is open the
  /// swipe is the pages' (Settings' own route takes none: internal 1037), as Android's back is.
  Widget _compactPages(SettingsPage? page, Widget Function(SettingsPage) body) {
    ValueKey<String> keyOf(SettingsPage page) => ValueKey('settings-page-${page.name}');
    Page<void> pageOf(SettingsPage page) => screenPage<void>(
      key: keyOf(page),
      child: _Screen(
        title: _titleOf(page),
        onBack: _leavePage,
        headings: _headingsOf(page),
        child: page.isList ? body(page) : SettingsPageScroll(id: 'settings-${page.name}', child: body(page)),
      ),
    );
    return PopScope(
      canPop: page == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) (_innerBack ?? _leavePage)();
      },
      child: HeroControllerScope.none(
        child: Navigator(
          pages: [
            screenPage<void>(
              key: const ValueKey('settings-list'),
              child: _Screen(
                title: 'Settings',
                onBack: _back,
                child: SettingsPageScroll(
                  id: 'settings-root',
                  child: SettingsRoot(open: _open, openGallery: widget.links.openGallery),
                ),
              ),
            ),
            for (final open in page?.path ?? const <SettingsPage>[]) pageOf(open),
          ],
          onDidRemovePage: (removed) {
            // A swipe back: the page is gone (a page left by ‹ is already its parent here).
            // Removed while this builds (the vault closed under a vault page): this build left
            // it out.
            if (_page case final open? when removed.key == keyOf(open)) {
              if (WidgetsBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
                _page = open.parent;
              } else {
                setState(() => _page = open.parent);
              }
            }
          },
        ),
      ),
    );
  }
}

/// A screen of Settings: its header (‹ and the title; beside the Duo's camera), then [child]. While
/// an inner page is in front ([headings]) the header is its, and the swipe from the edge is off: it
/// would leave the page with what was typed in it.
class _Screen extends StatelessWidget {
  const _Screen({required this.title, required this.onBack, this.headings, required this.child});

  final String title;
  final VoidCallback onBack;
  final PanelHeadings? headings;
  final Widget child;

  @override
  Widget build(BuildContext context) => switch (headings) {
    null => _scaffold(null, child),
    final headings => ListenableBuilder(
      listenable: headings,
      child: child,
      builder: (context, child) =>
          PopScope(canPop: headings.inner?.back == null, child: _scaffold(headings.inner, child!)),
    ),
  };

  Widget _scaffold(PanelHeading? inner, Widget child) => FScaffold(
    childPad: false,
    header: BandHeader(
      title: inner?.title ?? title,
      backKey: const Key('settings-back'),
      onBack: inner?.back ?? onBack,
    ),
    child: child,
  );
}
