// Simulator only (scripts/test-ui.sh) — never run against a real vault (mock files only).
//
// Every flow in one entry, so the app builds and launches once (internal 1023): each file under
// `flows/` was its own Xcode build and launch before, most of the suite's 20 minutes. One flow
// alone: `flutter test integration_test/app_test.dart -d $SIM_ID --plain-name calendar` (its
// group's name). Each flow starts its own app in its own temporary folder.
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'flows/app_launch.dart' as app_launch;
import 'flows/calendar.dart' as calendar;
import 'flows/canvas.dart' as canvas;
import 'flows/elements.dart' as elements;
import 'flows/find.dart' as find_flow;
import 'flows/flashcards.dart' as flashcards;
import 'flows/handwriting.dart' as handwriting;
import 'flows/kanban.dart' as kanban;
import 'flows/library.dart' as library_flow;
import 'flows/menu_keyboard.dart' as menu_keyboard;
import 'flows/mermaid.dart' as mermaid;
import 'flows/notifications.dart' as notifications;
import 'flows/pdf_writing.dart' as pdf_writing;
import 'flows/recording.dart' as recording;
import 'flows/screens.dart' as screens;
import 'flows/settings.dart' as settings;
import 'flows/setup.dart' as setup;
import 'flows/shell.dart' as shell;
import 'flows/split.dart' as split;
import 'flows/table.dart' as table;
import 'flows/todo.dart' as todo;
import 'flows/toolbar.dart' as toolbar;
import 'flows/vault_keys.dart' as vault_keys;
import 'flows/walk.dart' as walk;
import 'flows/workspace.dart' as workspace;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // The app as a user meets it: first launch, the walk through every screen, then each part.
  group('app_launch', app_launch.main);
  group('setup', setup.main);
  group('walk', walk.main);
  group('library', library_flow.main);
  group('settings', settings.main);
  group('screens', screens.main);
  group('shell', shell.main);
  group('split', split.main);
  group('workspace', workspace.main);
  group('todo', todo.main);
  group('calendar', calendar.main);
  group('flashcards', flashcards.main);
  group('kanban', kanban.main);
  // The editor and the canvas, in the widget tests' harness on the real engine.
  group('find', find_flow.main);
  group('table', table.main);
  group('elements', elements.main);
  group('toolbar', toolbar.main);
  group('vault_keys', vault_keys.main);
  group('menu_keyboard', menu_keyboard.main);
  group('canvas', canvas.main);
  // What only a device does: Vision, PDFium, audio, the web view, notifications.
  group('handwriting', handwriting.main);
  group('pdf_writing', pdf_writing.main);
  group('recording', recording.main);
  group('mermaid', mermaid.main);
  group('notifications', notifications.main);
}
