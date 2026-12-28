import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../drop_label.dart';
import '../empty_page.dart';
import '../icon_badge.dart';
import '../matched_text.dart';
import '../page_layout.dart';
import '../plain_groups.dart';
import '../scene_page.dart';
import '../status_labels.dart';
import '../text_styles.dart';
import 'catalog_frame.dart';
import 'catalog_part.dart';

/// What tells the user something, and what folds content away.
final catalogFeedback = <CatalogPart>[
  CatalogPart(
    id: 'alerts',
    title: 'Alerts',
    shows: const {FAlert, ErrorAlert},
    builder: (_) => const CatalogColumn([
      FAlert(
        icon: Icon(FLucideIcons.info),
        title: Text('Read-only vault'),
        subtitle: Text('This folder is shared; edits stay on this device.'),
      ),
      ErrorAlert(title: 'That didn’t work', message: 'The repository refused the token.'),
    ]),
  ),
  CatalogPart(
    id: 'badges',
    title: 'Badges and progress',
    shows: const {FBadge, IconBadge, ReadOnlyBadge, LaterBadge, FDeterminateProgress, FAvatar},
    builder: (_) => CatalogColumn([
      CatalogStates([
        FBadge(child: const Text('Primary')),
        FBadge(variant: .secondary, child: const Text('#project')),
        FBadge(variant: .outline, child: const Text('Outline')),
        FBadge(variant: .destructive, child: const Text('Conflict')),
        const IconBadge(icon: FLucideIcons.lock, label: 'Encrypted'),
        const IconBadge(icon: FLucideIcons.circleAlert, label: 'Overdue', variant: .destructive),
        const ReadOnlyBadge(),
        const LaterBadge(),
        FAvatar.raw(child: const Text('AG')),
      ]),
      const CatalogState('Nothing yet', FDeterminateProgress(value: 0)),
      const CatalogState('More than half', FDeterminateProgress(value: 0.6)),
      const CatalogState('Done', FDeterminateProgress(value: 1)),
    ]),
  ),
  CatalogPart(
    id: 'drop-label',
    title: 'Beside a drag from another app',
    shows: const {DropLabel},
    builder: (_) => const CatalogColumn([
      CatalogStates([
        DropLabel('Add to Travel'),
        DropLabel('Add 3 files to the vault'),
        DropLabel('This vault is read-only', refused: true),
      ]),
    ]),
  ),
  CatalogPart(
    id: 'messages',
    title: 'In place of a page; matches',
    shows: const {PageMessage, MatchedText},
    builder: (_) => CatalogColumn([
      const CatalogState(
        'A search’s match in its line',
        MatchedText('Notes of the weekly meeting, and who was there', matches: [(20, 27)]),
      ),
      SizedBox(
        height: 320,
        child: PageMessage(
          icon: FLucideIcons.fileX,
          title: 'This note is gone',
          message: 'It was moved or deleted on another device.',
          action: FButton(
            variant: .outline,
            mainAxisSize: .min,
            onPress: catalogPress,
            child: const Text('Go Home'),
          ),
        ),
      ),
    ]),
  ),
  CatalogPart(
    id: 'empty',
    title: 'Empty pages',
    shows: const {EmptyPage, EmptySliver},
    builder: (context) {
      final picture = Icon(FLucideIcons.cat, size: 58, color: context.theme.colors.border);
      return CatalogColumn([
        SizedBox(
          height: 180,
          child: EmptyPage(picture: picture, title: 'Trash is empty'),
        ),
        SizedBox(
          height: 220,
          child: CustomScrollView(
            primary: false,
            slivers: [
              EmptySliver(
                EmptyPage(
                  picture: picture,
                  title: 'No notes yet',
                  action: FButton(mainAxisSize: .min, onPress: catalogPress, child: const Text('New Note')),
                ),
              ),
            ],
          ),
        ),
      ]);
    },
  ),
  CatalogPart(
    id: 'scene',
    title: 'A picture and its words',
    about: 'Beside each other in a wide window. The buttons stay in view where there is room.',
    shows: const {ScenePage},
    builder: (_) => const CatalogColumn([
      CatalogState('Buttons under the words', _Scene(buttons: true)),
      CatalogState('Words alone', _Scene(buttons: false)),
    ]),
  ),
  CatalogPart(
    id: 'disclosure',
    title: 'Tabs, accordion, card, breadcrumb',
    shows: const {FTabs, FAccordion, FCard, FBreadcrumb},
    builder: (_) => const _Disclosure(),
  ),
];

class _Disclosure extends StatefulWidget {
  const _Disclosure();

  @override
  State<_Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<_Disclosure> {
  var _tab = 0;

  @override
  Widget build(BuildContext context) => CatalogColumn([
    FTabs(
      control: .lifted(index: _tab, onChange: (i) => setState(() => _tab = i)),
      children: const [
        FTabEntry(label: Text('Mine'), child: SizedBox.shrink()),
        FTabEntry(label: Text('Theirs'), child: SizedBox.shrink()),
        FTabEntry(label: Text('Both'), child: SizedBox.shrink()),
      ],
    ),
    const FAccordion(
      children: [
        FAccordionItem(title: Text('Today, 10:42 · this iPhone'), child: Text('Added the table of phases.')),
        FAccordionItem(title: Text('Yesterday · the Mac'), child: Text('Rewrote the goals.')),
      ],
    ),
    FCard(
      child: ItemGroup(
        children: [FItem(title: const Text('An item in a card'), onPress: catalogPress)],
      ),
    ),
    // One line: a path longer than its room scrolls.
    const SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: FBreadcrumb(
        children: [
          FBreadcrumbItem(onPress: catalogPress, child: Text('Projects')),
          FBreadcrumbItem(onPress: catalogPress, child: Text('Duo')),
          FBreadcrumbItem(current: true, child: Text('Roadmap')),
        ],
      ),
    ),
  ]);
}

class _Scene extends StatelessWidget {
  const _Scene({required this.buttons});

  final bool buttons;

  @override
  Widget build(BuildContext context) {
    final colors = context.theme.colors;
    return CatalogFrame(
      height: buttons ? 520 : 360,
      words: false,
      child: ScenePage(
        picture: ColoredBox(
          color: colors.secondary,
          child: Center(child: Icon(FLucideIcons.bell, size: 48, color: colors.primary)),
        ),
        actions: buttons ? FButton(onPress: catalogPress, child: const Text('Continue')) : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text('Notifications', style: context.text.title),
            const Text('Reminders of events and to-dos.'),
          ],
        ),
      ),
    );
  }
}
