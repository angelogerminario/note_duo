import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../chrome_button.dart';
import '../delete_button.dart';
import '../key_cap.dart';
import '../link_action.dart';
import '../pick_pill.dart';
import '../round_button.dart';
import '../row_press.dart';
import '../screen_header.dart';
import '../status_labels.dart';
import 'catalog_part.dart';

const _variants = <(String, FButtonVariant)>[
  ('Primary', .primary),
  ('Secondary', .secondary),
  ('Outline', .outline),
  ('Ghost', .ghost),
  ('Delete', .destructive),
];

/// The buttons: forui's, and the app's own made of them.
final catalogButtons = <CatalogPart>[
  CatalogPart(
    id: 'buttons',
    title: 'Button',
    about: 'Point at one, hold it, or reach it with Tab for its other looks.',
    shows: const {FButton},
    builder: (_) => CatalogColumn([
      CatalogState(
        'Every variant',
        CatalogStates([
          for (final (label, variant) in _variants)
            FButton(variant: variant, mainAxisSize: .min, onPress: catalogPress, child: Text(label)),
        ]),
      ),
      CatalogState(
        'Selected',
        CatalogStates([
          for (final (label, variant) in _variants)
            FButton(
              variant: variant,
              mainAxisSize: .min,
              selected: true,
              onPress: catalogPress,
              child: Text(label),
            ),
        ]),
      ),
      CatalogState(
        'Off',
        off: true,
        CatalogStates([
          for (final (label, variant) in _variants)
            FButton(variant: variant, mainAxisSize: .min, onPress: null, child: Text(label)),
        ]),
      ),
      CatalogStates([
        for (final (name, size) in const <(String, FButtonSizeVariant)>[
          ('Extra small', .xs),
          ('Small', .sm),
          ('Medium', .md),
          ('Large', .lg),
        ])
          CatalogState(
            name,
            FButton(
              size: size,
              variant: .outline,
              mainAxisSize: .min,
              onPress: catalogPress,
              child: const Text('Size'),
            ),
          ),
        CatalogState(
          'With an icon',
          FButton(
            mainAxisSize: .min,
            prefix: const Icon(FLucideIcons.plus),
            onPress: catalogPress,
            child: const Text('New Note'),
          ),
        ),
        CatalogState(
          'An icon alone',
          FButton.icon(
            semanticsLabel: 'Refresh',
            onPress: catalogPress,
            child: const Icon(FLucideIcons.refreshCw),
          ),
        ),
      ]),
    ]),
  ),
  CatalogPart(
    id: 'icon-buttons',
    title: 'Icon buttons',
    about: 'The header’s and the sidebar’s (chrome), a screen’s, and round ones over content.',
    shows: const {ChromeButton, HeaderButton, RoundButton},
    builder: (_) => CatalogStates([
      const CatalogState(
        'Chrome',
        ChromeButton(icon: FLucideIcons.ellipsis, onPress: catalogPress, semanticsLabel: 'More'),
      ),
      const CatalogState(
        'Chrome, large',
        ChromeButton(icon: FLucideIcons.ellipsis, onPress: catalogPress, semanticsLabel: 'More', large: true),
      ),
      const CatalogState(
        'Chrome, off',
        off: true,
        ChromeButton(icon: FLucideIcons.ellipsis, onPress: null, semanticsLabel: 'More'),
      ),
      const CatalogState(
        'A screen’s',
        HeaderButton(icon: FLucideIcons.plus, label: 'New Event', onPress: catalogPress),
      ),
      const CatalogState(
        'A screen’s, off',
        off: true,
        HeaderButton(icon: FLucideIcons.plus, label: 'New Event', onPress: null),
      ),
      const CatalogState(
        'Round',
        RoundButton(icon: FLucideIcons.x, onPress: catalogPress, semanticsLabel: 'Close'),
      ),
      const CatalogState(
        'Round, floating',
        RoundButton(icon: FLucideIcons.pencil, onPress: catalogPress, semanticsLabel: 'Edit', floating: true),
      ),
      const CatalogState(
        'Round, with a count',
        RoundButton(icon: FLucideIcons.bell, onPress: catalogPress, semanticsLabel: 'News', badge: '3'),
      ),
      const CatalogState(
        'Round, off',
        off: true,
        RoundButton(icon: FLucideIcons.x, onPress: null, semanticsLabel: 'Close'),
      ),
    ]),
  ),
  CatalogPart(
    id: 'key-cap',
    title: 'Key',
    about: 'The key that presses a button, on it, where there is a keyboard.',
    shows: const {KeyCap},
    builder: (_) => CatalogStates([
      const CatalogState('A key', KeyCap('1')),
      CatalogState(
        'On a button',
        FButton(
          variant: .outline,
          mainAxisSize: .min,
          suffix: const KeyCap('1'),
          onPress: catalogPress,
          child: const Flexible(child: Text('Wrong')),
        ),
      ),
      CatalogState(
        'On the main button',
        FButton(
          mainAxisSize: .min,
          suffix: const KeyCap('Space'),
          onPress: catalogPress,
          child: const Flexible(child: Text('Show Answer')),
        ),
      ),
    ]),
  ),
  CatalogPart(
    id: 'links',
    title: 'Link',
    shows: const {LinkAction},
    builder: (_) => const CatalogColumn([
      CatalogState('A link', LinkAction(label: 'What is this?', onPress: catalogPress)),
      CatalogState(
        'Long, its words wrap',
        LinkAction(
          label: 'Create a token on github.com, with access to this repository’s contents and nothing else',
          icon: FLucideIcons.externalLink,
          onPress: catalogPress,
        ),
      ),
      CatalogState('Off', off: true, LinkAction(label: 'What is this?', onPress: null)),
    ]),
  ),
  CatalogPart(
    id: 'busy',
    title: 'Busy',
    about: 'A button whose action runs is off, a spinner before its words.',
    shows: const {},
    opens: const {ButtonSpinner, FCircularProgress, FProgress},
    builder: (_) => const _Busy(),
  ),
  CatalogPart(
    id: 'pick-pill',
    title: 'Pick pill',
    shows: const {PickPill},
    builder: (_) => const CatalogColumn([
      CatalogState(
        'One picked',
        CatalogStates([
          PickPill(label: 'All', picked: true, onPress: catalogPress),
          PickPill(label: 'Notes', count: '12', onPress: catalogPress),
          PickPill(label: 'New List', icon: FLucideIcons.plus, onPress: catalogPress),
          PickPill(icon: FLucideIcons.plus, semanticsLabel: 'New Section', onPress: catalogPress),
        ]),
      ),
      CatalogState('Off', off: true, PickPill(label: 'All', onPress: null)),
    ]),
  ),
  CatalogPart(
    id: 'delete-button',
    title: 'Delete button',
    shows: const {DeleteButton},
    builder: (_) => const CatalogColumn([
      CatalogState('On', DeleteButton(onPress: catalogPress)),
      CatalogState('Off', off: true, DeleteButton(onPress: null)),
    ]),
  ),
  CatalogPart(
    id: 'row-press',
    title: 'Row under the pointer',
    shows: const {RowPress},
    builder: (_) => CatalogColumn([
      const RowPress({}, side: 8, child: Padding(padding: EdgeInsets.all(8), child: Text('Plain'))),
      RowPress({FTappableVariant.hovered}, side: 8, child: const Padding(padding: EdgeInsets.all(8), child: Text('Hovered'))),
    ]),
  ),
];

/// The spinners never stop, so they show on demand (a test's `pumpAndSettle` would never settle).
class _Busy extends StatefulWidget {
  const _Busy();

  @override
  State<_Busy> createState() => _BusyState();
}

class _BusyState extends State<_Busy> {
  var _on = false;

  @override
  Widget build(BuildContext context) => CatalogColumn([
    CatalogStates([
      FButton(
        key: const Key('gallery-spinners'),
        variant: .outline,
        mainAxisSize: .min,
        onPress: () => setState(() => _on = !_on),
        child: Text(_on ? 'Stop' : 'Show spinners'),
      ),
      if (_on)
        FButton(
          mainAxisSize: .min,
          prefix: const ButtonSpinner(),
          onPress: null,
          child: const Text('Syncing'),
        ),
      if (_on) const FCircularProgress(),
    ]),
    if (_on) const FProgress(),
  ]);
}
