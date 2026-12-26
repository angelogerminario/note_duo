import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../app_switch.dart';
import '../plain_groups.dart';
import '../search_box.dart';
import '../settings_rows.dart';
import '../sidebar_sections.dart';
import '../text_styles.dart';
import 'catalog_part.dart';

/// Lists and their rows: settings, items, a sidebar.
final catalogRows = <CatalogPart>[
  CatalogPart(
    id: 'settings',
    title: 'Settings rows',
    shows: const {
      SettingsSection,
      SettingsBlock,
      HeadingLink,
      SettingsLink,
      SettingsValue,
      SettingsSwitch,
      SettingsChoice,
      SettingsText,
      SettingsLater,
    },
    builder: (_) => const _Settings(),
  ),
  CatalogPart(
    id: 'groups',
    title: 'Groups',
    about: 'Tiles share a frame; items don’t. Neither scrolls: the page does.',
    shows: const {TileGroup, ItemGroup, FTile, FItem},
    builder: (_) => CatalogColumn([
      TileGroup(
        label: const Text('Tiles'),
        description: const Text('A note under the group.'),
        children: [
          FTile(
            prefix: const Icon(FLucideIcons.folder),
            title: const Text('Projects'),
            details: const Text('12'),
            suffix: const Icon(FLucideIcons.chevronRight),
            onPress: catalogPress,
          ),
          FTile(title: const Text('Selected'), selected: true, onPress: catalogPress),
          FTile(variant: .destructive, title: const Text('Remove the vault'), onPress: catalogPress),
        ],
      ),
      CatalogState(
        'Off',
        off: true,
        TileGroup(
          enabled: false,
          children: [FTile(title: const Text('Can’t be opened'), onPress: catalogPress)],
        ),
      ),
      ItemGroup(
        children: [
          FItem(
            prefix: const Icon(FLucideIcons.fileText),
            title: const Text('Roadmap'),
            subtitle: const Text('Projects · 5 min ago'),
            suffix: FBadge(variant: .secondary, child: const Text('Pinned')),
            onPress: catalogPress,
          ),
          FItem(title: const Text('Selected'), selected: true, onPress: catalogPress),
          FItem(
            variant: .destructive,
            prefix: const Icon(FLucideIcons.trash2),
            title: const Text('Delete'),
            onPress: catalogPress,
          ),
        ],
      ),
    ]),
  ),
  CatalogPart(
    id: 'sidebar',
    title: 'Sidebar',
    shows: const {
      SidebarSearch,
      SidebarSection,
      SidebarHeader,
      SidebarRowSlot,
      SidebarChevron,
      SidebarHint,
      FSidebarItem,
    },
    builder: (_) => const _Sidebar(),
  ),
];

class _Settings extends StatefulWidget {
  const _Settings();

  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  var _on = true, _width = 'Medium';

  @override
  Widget build(BuildContext context) => CatalogColumn([
    SettingsSection(
      title: 'A group',
      action: FButton(
        variant: .ghost,
        size: .sm,
        mainAxisSize: .min,
        onPress: catalogPress,
        child: const Text('Reset'),
      ),
      footer: 'A footnote under the group: what the rows above do, in a sentence or two.',
      children: [
        const SettingsLink(
          icon: FLucideIcons.palette,
          title: 'A link',
          value: 'System',
          onPressed: catalogPress,
        ),
        const SettingsLink(
          icon: FLucideIcons.folder,
          title: 'A menu',
          value: 'Notes',
          opensMenu: true,
          onPressed: catalogPress,
        ),
        const SettingsValue(icon: FLucideIcons.hardDrive, title: 'A value', detail: 'Its detail', value: '3'),
        SettingsSwitch(
          icon: FLucideIcons.refreshCw,
          title: 'A switch',
          value: _on,
          onChanged: (on) => setState(() => _on = on),
        ),
        SettingsChoice<String>(
          id: 'gallery-choice',
          icon: FLucideIcons.moveHorizontal,
          title: 'A choice',
          value: _width,
          values: const ['Small', 'Medium', 'Wide'],
          label: (w) => w,
          onChanged: (w) => setState(() => _width = w),
        ),
        const SettingsText(
          icon: FLucideIcons.fileText,
          text: 'Words that wrap: Projects/Duo/A very long note name that runs over two lines.md',
          detail: 'Deleted 2 hours ago on iPad',
        ),
      ],
    ),
    CatalogState(
      'Off',
      off: true,
      SettingsSection(
        children: [
          const SettingsLink(icon: FLucideIcons.palette, title: 'A link', onPressed: null),
          const SettingsSwitch(icon: FLucideIcons.refreshCw, title: 'A switch', value: true, onChanged: null),
          SettingsChoice<String>(
            id: 'gallery-choice-off',
            icon: FLucideIcons.moveHorizontal,
            title: 'A choice',
            value: 'Small',
            values: const ['Small', 'Medium'],
            label: (w) => w,
            onChanged: null,
          ),
          const SettingsLater(
            icon: FLucideIcons.sparkles,
            title: 'A later setting',
            detail: 'Shown, not there yet',
          ),
        ],
      ),
    ),
    SettingsBlock(
      title: 'A group that isn’t rows',
      action: const HeadingLink(label: 'All of them', onPress: catalogPress),
      footer: 'Its footnote.',
      child: Text('A grid, a strip of cards.', style: context.text.mutedSm),
    ),
  ]);
}

class _Sidebar extends StatefulWidget {
  const _Sidebar();

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  var _open = true, _folder = true, _shown = true;
  var _selected = 'Roadmap';

  Widget _row(String name, {int depth = 0, IconData icon = FLucideIcons.fileText}) => SidebarRowSlot(
    depth: depth,
    child: FSidebarItem(
      icon: Icon(icon),
      label: Text(name),
      selected: _selected == name,
      onPress: () => setState(() => _selected = name),
    ),
  );

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SidebarSearch(child: SearchBox(hint: 'Search notes', inRows: true)),
          CustomScrollView(
            shrinkWrap: true,
            primary: false,
            physics: const NeverScrollableScrollPhysics(),
            slivers: [
              SidebarSection(
                header: SidebarHeader(
                  label: 'Folds',
                  open: _open,
                  onToggle: () => setState(() => _open = !_open),
                  action: const Icon(FLucideIcons.plus, semanticLabel: 'New Note'),
                  onAction: catalogPress,
                ),
                sliver: SliverList.list(
                  children: [
                    if (_open) ...[
                      SidebarRowSlot(
                        child: FSidebarItem(
                          icon: const Icon(FLucideIcons.folder),
                          label: Row(
                            children: [
                              const Expanded(child: Text('Projects')),
                              SidebarChevron(open: _folder),
                            ],
                          ),
                          onPress: () => setState(() => _folder = !_folder),
                        ),
                      ),
                      if (_folder) ...[_row('Roadmap', depth: 1), _row('Ideas', depth: 1)],
                      _row('Inbox'),
                    ],
                  ],
                ),
              ),
              SidebarSection(
                header: const SidebarHeader(label: 'With an icon', icon: FLucideIcons.calendar),
                sliver: SliverList.list(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: AppSwitch(
                        label: const Text('A calendar shown'),
                        value: _shown,
                        onChange: (on) => setState(() => _shown = on),
                      ),
                    ),
                  ],
                ),
              ),
              const SidebarSection(
                header: SidebarHeader(label: 'Empty'),
                sliver: SliverToBoxAdapter(child: SidebarHint('Pinned notes show here.')),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
