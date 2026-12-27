import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SelectionChangedCause;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/design.dart';
import '../features/library/library.dart' show noteRowMenu;
import '../platform/external_drop.dart';
import '../services/services.dart';
import '../shell/camera_corner.dart';
import 'vault_gate.dart';
import 'vault_lock_guard.dart';

export '../services/app_build.dart' show buildStamp;

/// The app root (internal FORUI §4): a `WidgetsApp` under forui's theme in the user's colours, mode and
/// size ([LookFade]: they fade over as they change), with the size scale beside it ([SizeScale]), the icons' default colour and size, how lists
/// scroll ([AppScrollBehavior]), forui's toasts and tooltips, the app's own overlay ([overlayRoot]:
/// sheets and panels open over the whole app), drops from other apps ([ExternalDropHost]), the
/// vault lock's cover over all of it ([VaultLockLayer]), the open vault's decks and boards for
/// their icons ([NoteKinds]), and the open vault's screens ([VaultGate]).
class NoteDuoApp extends ConsumerWidget {
  const NoteDuoApp({super.key, this.home = const VaultGate()});

  /// The first screen (tests show one screen alone, e.g. the design gallery).
  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    final doc = ref.watch(themeDocProvider);
    ref.watch(vaultAccentKeeperProvider);
    final platform = defaultTargetPlatform;
    return WidgetsApp(
      title: 'Note Duo',
      color: themeColors(doc, Brightness.light).primary,
      debugShowCheckedModeBanner: false,
      // The app speaks English: forui's own words (its menus' and fields' labels) too, and the
      // Cupertino and Material ones its fields' copy-and-paste bar asks for (iOS and macOS show
      // Cupertino's, the others Material's: without them it fails to build).
      localizationsDelegates: FLocalizations.localizationsDelegates,
      supportedLocales: const [Locale('en', 'US')],
      // Flutter knows only Ctrl+Shift+Z.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        if (usesCtrlKeys(platform))
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): const RedoTextIntent(
            SelectionChangedCause.keyboard,
          ),
      },
      pageRouteBuilder: <T>(settings, builder) =>
          PageRouteBuilder<T>(settings: settings, pageBuilder: (context, _, _) => builder(context)),
      builder: (context, child) {
        final theme = appTheme(
          options,
          appBrightness(options.mode, MediaQuery.platformBrightnessOf(context)),
          platform,
          doc: doc,
        );
        final scaling = sizeScaling(options, platform);
        return _NoteKindsScope(
          child: LookFade(
            look: (doc, options, theme.colors.brightness),
            child: FBasicTheme(
              data: theme,
              child: ThemeLook(
                doc: doc,
                child: SizeScale(
                  scaling: scaling,
                  child: IconTheme(
                    data: IconThemeData(color: theme.colors.foreground, size: 20 * scaling),
                    child: ScrollConfiguration(
                      behavior: const AppScrollBehavior(),
                      child: FToaster(
                        child: _SaveProblemToasts(
                          child: FTooltipGroup(
                            child: WindowCaptionHost(
                              child: ExternalDropHost(
                                label: (_, hint, at) => DropLabel.beside(
                                  at,
                                  child: DropLabel(hint.label, refused: !hint.accepts),
                                ),
                                onTarget: (context) => context.theme.hapticFeedback.selectionClick().ignore(),
                                onRefused: (context, hint) => Notices.of(
                                  context,
                                ).say(hint?.label ?? 'Drop it on a note, a canvas or the file list'),
                                child: CameraCornerBand(
                                  child: VaultLockLayer(child: overlayRoot(context, child)),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      home: home,
    );
  }
}

/// The open vault's flashcards, Kanban boards and paper for their icons ([NoteKinds]), over
/// every screen and overlay; only it rebuilds when they change.
class _NoteKindsScope extends ConsumerWidget {
  const _NoteKindsScope({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => NoteKinds(
    kinds: KindPaths(
      notes: ref.watch(noteKindsProvider),
      papers: ref.watch(papersProvider).value ?? const {},
    ),
    child: RowMenus(menu: (context, path) => noteRowMenu(context, ref, path), child: child),
  );
}

/// A toast when something couldn't be saved and no page says so ([saveProblemsProvider]).
class _SaveProblemToasts extends ConsumerWidget {
  const _SaveProblemToasts({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(saveProblemsProvider, (_, problem) {
      if (problem == null) return;
      Notices.of(context).say(problem.words, icon: AppIcons.warning, key: const Key('save-problem'));
    });
    return child;
  }
}
