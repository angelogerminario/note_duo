/// Runs the workspace's tests fast (internal 1297): the Flutter tests compiled once into one
/// program and shared out among several test engines, the pure packages side by side, and only the
/// tests whose code changed since they last passed.
library;

export 'src/engine_run.dart';
export 'src/green_list.dart';
export 'src/import_graph.dart';
export 'src/package_run.dart';
export 'src/reach.dart';
export 'src/report.dart';
export 'src/workspace.dart';
