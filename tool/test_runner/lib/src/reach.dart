import 'import_graph.dart';

const _features = 'app/lib/features/';

/// The feature a file of the app belongs to (`calendar`), or null.
String? featureOf(String path) {
  if (!path.startsWith(_features)) return null;
  final slash = path.indexOf('/', _features.length);
  return slash < 0 ? null : path.substring(_features.length, slash);
}

/// The code a Flutter test is run again for. Nearly every widget test starts the whole app, so by
/// imports alone a change in the calendar would run the canvas's tests too. Features never import
/// each other (`tool/layer_check`), so a test follows the way into a feature only when it is about
/// it: the feature's own tests, a test that imports it, and the shell's, which open them all.
/// [everyday] lists the features any screen of the app shows, followed always. What this leaves out
/// is what `--all` is for, before a merge and in CI.
Set<String> reachOfTest(
  ImportGraph graph,
  String test, {
  Set<String> everyday = const {},
  Map<String, Set<String>> alsoOpens = const {},
}) {
  if (_opensEverything.any(test.startsWith)) return graph.reach(test);
  final own = {
    ...everyday,
    for (final MapEntry(key: folder, value: features) in alsoOpens.entries)
      if (test.startsWith(folder)) ...features,
  };
  final folder = RegExp(r'/test/features/([^/]+)/').firstMatch(test)?.group(1);
  if (folder != null) own.add(folder);
  bool isTestSide(String path) => !path.contains('/lib/');
  for (final file in graph.reach(test, follow: (_, to) => isTestSide(to))) {
    own.addAll([for (final used in graph.uses(file)) ?featureOf(used)]);
  }
  return graph.reach(
    test,
    follow: (from, to) {
      final feature = featureOf(to);
      return feature == null || own.contains(feature);
    },
  );
}

const _opensEverything = ['app/test/shell/', 'app/test/bootstrap/'];

/// The features any test that starts the app runs, whatever it is about: what the app shows at
/// once (Home, the Library, the vault's status, a note's outline) and the pickers and the command
/// palette many screens open. Found by coverage (internal 1298): run each test file with
/// `flutter test --coverage` and compare the features it hit (leaving out `const` constructors,
/// counted as hit when compiled) with [reachOfTest]'s.
const everydayFeatures = {'home', 'library', 'vaults', 'outline', 'search'};

/// The features the tests of a folder reach through what they open, found the same way.
const alsoOpens = {
  'app/test/canvas/': {'files'},
  'app/test/pdf/': {'files'},
  'app/test/git_ui/': {'settings'},
  'app/test/features/library/': {'terminal'},
  'app/test/features/calendar/': {'todo'},
};
