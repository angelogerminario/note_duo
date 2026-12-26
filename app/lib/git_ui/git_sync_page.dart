import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/services.dart';
import 'git_setup.dart';
import 'sync_panel.dart';

/// Settings › Git Sync: a git vault's Sync (its panel's pages), else the setup that connects
/// the vault. The setup stays to its last step, though the vault became a git vault under
/// it; done, Settings goes back to its list ([onBack]).
class GitSyncPage extends ConsumerStatefulWidget {
  const GitSyncPage({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  ConsumerState<GitSyncPage> createState() => _GitSyncPageState();
}

class _GitSyncPageState extends ConsumerState<GitSyncPage> {
  var _settingUp = false;

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(syncStateProvider.select((s) => s.value != null))) _settingUp = true;
    if (_settingUp) return GitSetup(mode: GitSetupMode.connect, onDone: widget.onBack);
    return SyncPanel(onBack: widget.onBack);
  }
}
