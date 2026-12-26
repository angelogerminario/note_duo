import 'package:duo_ui/duo_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The morph's look now of the nearest piece around [of]: how opaque, how big.
MorphLookNow morphLookAround(WidgetTester tester, Finder of) =>
    tester.renderObject<RenderMorphLook>(find.ancestor(of: of, matching: find.byType(MorphLook)).first).look;

/// The looks now of every piece around [of], nearest first (a menu's page inside its bloom).
List<MorphLookNow> morphLooksAround(WidgetTester tester, Finder of) => [
  for (final r in tester.renderObjectList<RenderMorphLook>(
    find.ancestor(of: of, matching: find.byType(MorphLook)),
  ))
    r.look,
];

/// The morph's pieces moving now (on their way in or out).
final movingPieces = find.byElementPredicate(
  (e) =>
      e.renderObject is RenderMorphLook &&
      (e.renderObject! as RenderMorphLook).look.opacity > 0 &&
      (e.renderObject! as RenderMorphLook).look.opacity < 1,
  description: 'a moving morph piece',
);
