import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/home/home_page.dart';
import '../features/library/library.dart';
import '../features/search/search.dart';
import '../services/services.dart';
import '../workspace/workspace.dart';
import 'app_menus.dart';
import 'home_new.dart';
import 'library_sections.dart';
import 'sidebar_update.dart';

/// A phone's Home: Home and the sidebar in one page (internal 1079). At its top the vault ([VaultHeader]) in
/// the top bar, as on every screen ([TopBand]), sync and a gear for Settings beside it (internal 1184: no ⋯,
/// no tabs, Commands off the phone), and search under it ([HomeSearch]), both staying as the page scrolls;
/// then the recent notes and the library's sections ([NotesLibrarySections]), each a rounded group on a quiet
/// ground ([PageGroups]). + is beside the bar of screens, under the thumb (`home_new.dart`).
///
/// One edge: the vault's picture, the titles and the groups start on one line, the gear and the
/// groups end on one, [DuoTokens.padding] from the screen's sides.
class PhoneHome extends ConsumerStatefulWidget {
  const PhoneHome({
    super.key,
    required this.session,
    required this.controller,
    required this.back,
    this.footer,
  });

  final VaultSession session;
  final ScrollController controller;

  /// The page's step back (`pageBackProvider`): out of the search.
  final PageBack back;
  final Widget? footer;

  @override
  ConsumerState<PhoneHome> createState() => _PhoneHomeState();
}

class _PhoneHomeState extends ConsumerState<PhoneHome> {
  /// The sidebar's own search words: they stay across a fold and a pick, and another vault clears them.
  late final _text = TextEditingController(text: ref.read(libraryFilterProvider))..addListener(_typed);

  void _typed() {
    ref.read(libraryFilterProvider.notifier).set(_text.text);
    _backClears();
  }

  void _backClears() =>
      _text.text.isEmpty ? widget.back.clear(this) : widget.back.set(this, back: _text.clear);

  @override
  void initState() {
    super.initState();
    _backClears();
  }

  @override
  void dispose() {
    widget.back.clear(this);
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(libraryFilterProvider, (_, filter) {
      if (filter != _text.text) _text.text = filter;
    });
    final session = widget.session, controller = widget.controller, footer = widget.footer;
    final gap = context.tokens.gap, edge = context.tokens.padding;
    const size = TopBand.rowButton;
    final icon = TopBand.iconFor(size);
    final screen = MediaQuery.viewPaddingOf(context), camera = TopBand.cameraRoomOf(context);
    final caption = TopBand.captionRoomOf(context);
    final page = HomePage(
      controller: controller,
      footer: footer,
      phone: true,
      actions: homeActions(context, ref, session),
      around: (page) => HomeSearch(
        session: session,
        frame: (field) => HomeSearchFrame(key: const Key('home-search'), field: field),
        fieldPadding: EdgeInsets.fromLTRB(edge, gap / 2, edge, gap),
        controller: _text,
        page: LibraryDropArea(child: page),
      ),
      header: VaultHeader(
        session: session,
        height: TopBand.rowHeightOf(context),
        // The row keeps clear of the camera and of the screen's safe area (the folded Duo's
        // strip: the page itself runs into it, its padding's sides dropped, and Home is the
        // whole screen on a phone).
        rowPadding: EdgeInsets.only(
          left: math.max(edge - gap, screen.left + camera.left + caption.left),
          right: math.max(edge - (size - icon) / 2, screen.right + camera.right + caption.right),
        ),
        rowsPadding: EdgeInsets.symmetric(horizontal: edge),
        buttonPadding: EdgeInsets.symmetric(horizontal: gap, vertical: gap / 2),
        trailing: [
          toolbarTip('Settings', FButton.icon(
            key: const Key('open-settings'),
            variant: .ghost,
            style: TopBand.buttonStyle(size),
            semanticsLabel: 'Settings',
            onPress: () => openAppSettings(context),
            child: Icon(AppIcons.settings, size: icon),
          )),
        ],
      ),
      sections: [
        // The sidebar's row, which a phone has nowhere else (Android's app tells of a new version).
        if (ref.watch(appUpdateProvider.select((u) => SidebarUpdateRow.shows(u.report))))
          Builder(
            builder: (context) => FBasicTheme(
              data: sidebarInGroups(context.theme, edge),
              child: const SidebarSection(
                grouped: true,
                sliver: SliverToBoxAdapter(child: SidebarUpdateRow()),
              ),
            ),
          ),
        // The frame's theme, not this page's own context's.
        Builder(
          builder: (context) => FBasicTheme(
            data: sidebarInGroups(context.theme, edge),
            child: NotesLibrarySections(
              canWrite: !session.readOnly,
              onHome: true,
              destination: Destination.home,
              // An open folder's row stays under the search field.
              band: StuckBand(color: PageGroups.fill(context)),
            ),
          ),
        ),
      ],
    );
    return ColoredBox(
      color: PageGroups.ground(context),
      child: SurfaceTheme(ThemeSurface.frame, child: page),
    );
  }
}
