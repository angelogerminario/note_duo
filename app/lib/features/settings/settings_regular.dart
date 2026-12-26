import 'package:flutter/widgets.dart';

import '../../design/design.dart';
import 'settings_pages.dart';
import 'settings_scroll.dart';

/// Settings in a regular window (internal 1037): a title bar split as the window is, "Settings"
/// over the sidebar of pages and the page's title over the page (its ‹ there for a page opened from
/// another, × at the end in a window), then the sidebar beside the page. In a window the window's
/// own bar is this one ([FloatingWindow.ownTitleBar]). On a screen of its own (a regular window too
/// short for a window) the sidebar's ‹ closes Settings, under the status bar.
class SettingsRegular extends StatelessWidget {
  const SettingsRegular({
    super.key,
    required this.page,
    required this.title,
    required this.headings,
    required this.hasVault,
    required this.open,
    required this.back,
    required this.close,
    required this.body,
  });

  /// How wide the sidebar is, before the size scaling:
  /// its longest name, Git Accounts, with its icon.
  static const sidebarWidth = 180.0;

  final SettingsPage page;
  final String title;

  /// The page's inner page in front, whose title and way back the bar shows.
  final PanelHeadings headings;

  final bool hasVault;
  final ValueChanged<SettingsPage> open;

  /// To the page this one was opened from.
  final VoidCallback back;

  /// Closes Settings (a screen's ‹).
  final VoidCallback close;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final inWindow = FloatingWindow.contains(context);
    final scaling = context.tokens.scaling;
    final sidebar = sidebarWidth * scaling;
    final bar = Padding(
      padding: EdgeInsets.only(top: inWindow ? 0 : MediaQuery.paddingOf(context).top),
      child: SizedBox(
        key: const Key('settings-title-bar'),
        height: FloatingWindow.titleBarHeight(context),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: sidebar,
              // The head of the pages' column: on the frame with it.
              child: ColoredBox(
                color: context.tokens.sidebarBackground,
                child: SurfaceTheme(
                  ThemeSurface.frame,
                  child: WindowTitleBar(
                    title: 'Settings',
                    back: inWindow ? null : close,
                    backKey: const Key('settings-back'),
                    close: false,
                  ),
                ),
              ),
            ),
            const Rule(vertical: true),
            Expanded(
              child: ListenableBuilder(
                listenable: headings,
                builder: (context, _) => WindowTitleBar(
                  key: const Key('settings-page-title'),
                  title: headings.inner?.title ?? title,
                  back: headings.inner?.back ?? (page.parent == null ? null : back),
                  backKey: const Key('settings-page-back'),
                  close: inWindow,
                  header: true,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final layout = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        bar,
        const Rule(),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: sidebar,
                child: SurfaceTheme(
                  ThemeSurface.frame,
                  child: _Sidebar(selected: page.top, hasVault: hasVault, open: open),
                ),
              ),
              const Rule(vertical: true),
              Expanded(child: FadeNew(child: _page(context))),
            ],
          ),
        ),
      ],
    );
    return inWindow ? layout : FScaffold(childPad: false, child: layout);
  }

  Widget _page(BuildContext context) => KeyedSubtree(
    key: ValueKey(page),
    child: page.isList
        ? body
        : SettingsPageScroll(
            id: 'settings-${page.name}',
            beside: true,
            roomy: page.top == SettingsPage.appearance,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: context.tokens.gap * 3,
              children: [body],
            ),
          ),
  );
}

/// The pages in their groups: forui's sidebar, the page shown selected.
class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.selected, required this.hasVault, required this.open});

  final SettingsPage selected;
  final bool hasVault;
  final ValueChanged<SettingsPage> open;

  @override
  Widget build(BuildContext context) {
    Widget item(SettingsPage page) => FSidebarItem(
      key: Key('settings-nav-${page.name}'),
      icon: Icon(page.icon),
      label: Text(page.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      selected: page == selected,
      onPress: () => open(page),
    );
    Widget group(String title, List<SettingsPage> pages) => FSidebarGroup(
      label: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      children: [for (final page in pages) item(page)],
    );
    final pad = context.tokens.padding;
    return FSidebar(
      key: const Key('settings-sidebar'),
      // As wide as its column, no line at its end (the column's rule draws it); its first
      // group level with the page's first line.
      style: .delta(
        constraints: const BoxConstraints(),
        decoration: const .boxDelta(border: Border()),
        contentPadding: .value(EdgeInsets.fromLTRB(0, pad, 0, pad)),
      ),
      children: [
        if (hasVault) group('Current Vault', SettingsPage.vaultPages),
        group('App', SettingsPage.appPages(hasVault: hasVault)),
      ],
    );
  }
}
