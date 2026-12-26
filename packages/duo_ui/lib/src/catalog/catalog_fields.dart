import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../app_switch.dart';
import '../color_pad.dart';
import '../search_box.dart';
import 'catalog_part.dart';

const _widths = {'Small': 'small', 'Medium': 'medium', 'Wide': 'wide'};

/// What is typed in, picked or switched.
final catalogFields = <CatalogPart>[
  CatalogPart(
    id: 'text-field',
    title: 'Text field',
    shows: const {FTextField},
    builder: (_) => CatalogColumn([
      FTextField(
        label: const Text('With an icon and a note'),
        hint: 'Roadmap',
        description: const Text('Saved as Roadmap.md'),
        prefixBuilder: (context, style, variants) =>
            FTextField.prefixIconBuilder(context, style, variants, const Icon(FLucideIcons.fileText)),
      ),
      FTextField(
        label: const Text('Wrong'),
        control: .managed(initial: const TextEditingValue(text: 'a/b')),
        error: const Text('A name can’t have a slash.'),
      ),
      CatalogState(
        'Off',
        off: true,
        FTextField(
          enabled: false,
          label: const Text('Vault'),
          control: .managed(initial: const TextEditingValue(text: 'Can’t be changed here')),
        ),
      ),
      const FTextField(label: Text('More than one line'), hint: 'Notes', minLines: 2, maxLines: 4),
    ]),
  ),
  CatalogPart(
    id: 'search-box',
    title: 'Search',
    shows: const {SearchBox},
    builder: (_) => CatalogColumn([
      const CatalogState('Empty', SearchBox(hint: 'Search notes')),
      CatalogState(
        'With words: a clear button',
        SearchBox(
          control: .managed(initial: const TextEditingValue(text: 'meeting')),
        ),
      ),
      const CatalogState('Small', SearchBox(size: .sm)),
      const CatalogState(
        'With a count',
        SearchBox(
          clearable: false,
          suffix: Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: Text('4')),
        ),
      ),
      const CatalogState('Bare, in a bar', SearchBox(bare: true)),
    ]),
  ),
  CatalogPart(
    id: 'select',
    title: 'Select, date and time',
    shows: const {},
    builder: (_) => CatalogColumn([
      FSelect<String>(
        label: const Text('Page width'),
        items: _widths,
        control: const .managed(initial: 'small'),
      ),
      FSelect<String>(label: const Text('Nothing picked'), hint: 'Pick one', items: _widths),
      CatalogState(
        'Off',
        off: true,
        FSelect<String>(
          enabled: false,
          label: const Text('Page width'),
          items: _widths,
          control: const .managed(initial: 'wide'),
        ),
      ),
      FDateField.calendar(label: const Text('Date'), hint: 'Pick a date'),
      const FTimeField.picker(label: Text('Time'), hint: 'Pick a time'),
    ]),
  ),
  CatalogPart(
    id: 'switches',
    title: 'Switch, checkbox, radio',
    shows: const {AppSwitch, FCheckbox, FRadio},
    builder: (_) => const _Switches(),
  ),
  CatalogPart(
    id: 'slider',
    title: 'Slider',
    shows: const {FSlider},
    builder: (_) => CatalogColumn([
      FSlider(
        label: const Text('Any value'),
        control: .managedContinuous(initial: FSliderValue(max: 0.4)),
      ),
      FSlider(
        label: const Text('Steps'),
        control: .managedDiscrete(initial: FSliderValue(max: 0.5)),
        marks: const [
          .mark(value: 0, label: Text('S')),
          .mark(value: 0.5, label: Text('M')),
          .mark(value: 1, label: Text('L')),
        ],
      ),
      CatalogState(
        'Off',
        off: true,
        FSlider(
          enabled: false,
          label: const Text('Text size'),
          control: .managedContinuous(initial: FSliderValue(max: 0.4)),
        ),
      ),
    ]),
  ),
  CatalogPart(id: 'color-pad', title: 'Color pad', shows: const {ColorPad}, builder: (_) => const _Pad()),
];

class _Switches extends StatefulWidget {
  const _Switches();

  @override
  State<_Switches> createState() => _SwitchesState();
}

class _SwitchesState extends State<_Switches> {
  var _spellCheck = true, _wrapLines = false, _mode = 'System';

  @override
  Widget build(BuildContext context) => CatalogColumn([
    AppSwitch(
      label: const Text('Spell check'),
      value: _spellCheck,
      onChange: (on) => setState(() => _spellCheck = on),
    ),
    FCheckbox(
      label: const Text('Wrap long lines'),
      description: const Text('In the source view'),
      value: _wrapLines,
      onChange: (on) => setState(() => _wrapLines = on),
    ),
    FCheckbox(
      label: const Text('I have saved the phrase'),
      error: const Text('Tick this to go on.'),
      value: _wrapLines,
      onChange: (on) => setState(() => _wrapLines = on),
    ),
    for (final mode in const ['Light', 'Dark', 'System'])
      FRadio(label: Text(mode), value: _mode == mode, onChange: (_) => setState(() => _mode = mode)),
    const CatalogState(
      'Off',
      off: true,
      CatalogStates([
        AppSwitch(value: false, enabled: false, semanticsLabel: 'A switch'),
        AppSwitch(value: true, enabled: false, semanticsLabel: 'A switch'),
        FCheckbox(enabled: false, semanticsLabel: 'A checkbox'),
        FCheckbox(value: true, enabled: false, semanticsLabel: 'A checkbox'),
        FRadio(enabled: false, semanticsLabel: 'A radio'),
        FRadio(value: true, enabled: false, semanticsLabel: 'A radio'),
      ]),
    ),
  ]);
}

class _Pad extends StatefulWidget {
  const _Pad();

  @override
  State<_Pad> createState() => _PadState();
}

class _PadState extends State<_Pad> {
  var _color = HSVColor.fromColor(const Color(0xFF3B82F6));

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 360),
    child: ColorPad(color: _color, onChanged: (color) => setState(() => _color = color)),
  );
}
