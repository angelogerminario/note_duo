import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../appearance/appearance.dart';
import '../../design/design.dart';

/// What the look keeps for this device alone: the size, the scale, haptics where it is touched.
class DeviceSection extends ConsumerWidget {
  const DeviceSection({super.key, this.title, required this.compact});

  final String? title;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final options = ref.watch(appearanceProvider);
    void change(ThemeOptions Function(ThemeOptions) f) => ref.read(appearanceProvider.notifier).change(f);
    return SettingsSection(
      title: title,
      children: [
        StepsRow<SizeChoice>(
          compact: compact,
          id: 'theme-size',
          icon: FLucideIcons.scaling,
          title: 'Size',
          value: options.size,
          values: SizeChoice.values,
          label: (s) => s.label,
          onChanged: (s) => change((o) => o.copyWith(size: s)),
        ),
        StepsRow<ScaleChoice>(
          compact: compact,
          id: 'theme-scale',
          icon: FLucideIcons.zoomIn,
          title: 'Scale',
          value: options.scale,
          values: ScaleChoice.values,
          label: (s) => s.label,
          onChanged: (s) => change((o) => o.copyWith(scale: s)),
        ),
        if (context.isTouch)
          SettingsSwitch(
            switchKey: const Key('theme-haptics'),
            icon: FLucideIcons.vibrate,
            title: 'Haptic Feedback',
            value: options.haptics,
            onChanged: (on) => change((o) => o.copyWith(haptics: on)),
          ),
      ],
    );
  }
}
