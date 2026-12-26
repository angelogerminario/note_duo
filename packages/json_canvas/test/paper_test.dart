// Paper canvases (CANVAS.md §4 "Paper"): the pages are a "Pages" group node with a
// `noteduo.pages` field, read into `CanvasDoc.paper` (never one of its nodes) and written back
// where it was; pages are added as content reaches the last one.
import 'package:json_canvas/json_canvas.dart';
import 'package:test/test.dart';

const _paper =
    '{\n'
    '\t"nodes":[\n'
    '\t\t{"id":"t1","type":"text","text":"Hello","x":40,"y":60,"width":200,"height":80},\n'
    '\t\t{"id":"p1","type":"group","label":"Pages","noteduo":{"pages":{"v":1,"size":"a4","w":595,"h":842,'
    '"style":"lined","tone":"cream","later":true},"other":1},"x":0,"y":0,"width":595,"height":1708,"color":"2"},\n'
    '\t\t{"id":"t2","type":"text","text":"Below","x":40,"y":900,"width":200,"height":80}\n'
    '\t],\n'
    '\t"edges":[]\n'
    '}';

CanvasNode _text(String id, double top, {double height = 80}) =>
    CanvasNode(id: id, content: const TextContent('x'), frame: CanvasRect(40, top, 200, height));

void main() {
  group('the file', () {
    test('reads the pages node into the paper, not the nodes, and writes it back as read', () {
      final doc = CanvasDoc.decode(_paper);
      expect(doc.nodes.map((n) => n.id), ['t1', 't2']);
      final paper = doc.paper!;
      expect(doc.isPaper, isTrue);
      expect(doc.paperIndex, 1);
      expect((paper.id, paper.size, paper.width, paper.height), ('p1', PaperSize.a4, 595, 842));
      expect(
        (paper.count, paper.style, paper.tone, paper.isLandscape),
        (2, PaperStyle.lined, PaperTone.cream, false),
      );
      expect(paper.frame, const CanvasRect(0, 0, 595, 1708));
      expect(paper.page(1), const CanvasRect(0, 866, 595, 842));
      expect(
        doc.encode(),
        _paper,
        reason: 'unknown keys (in pages, noteduo and the node) and the place kept',
      );
    });

    test('a new paper canvas is written as a group Obsidian shows as "Pages"', () {
      final doc = CanvasDoc(
        paper: CanvasPaper(id: 'p', style: PaperStyle.dots),
      );
      final text = doc.encode();
      expect(
        text,
        contains('"type":"group","label":"Pages","noteduo":{"pages":{"v":1,"size":"a4","w":595,"h":842,'),
      );
      expect(text, contains('"style":"dots"'));
      expect(text, isNot(contains('"tone"')), reason: 'absent: follows the app');
      expect(CanvasDoc.decode(text).encode(), text);
      expect(CanvasDoc.decode(text).paper!.style, PaperStyle.dots);
    });

    test('anything else stays a group; a newer version too', () {
      for (final pages in ['"x"', '{"v":2,"size":"a4"}']) {
        final doc = CanvasDoc.decode(
          '{"nodes":[{"id":"g","type":"group","noteduo":{"pages":$pages},"x":0,"y":0,"width":10,"height":10}]}',
        );
        expect(doc.paper, isNull, reason: pages);
        expect(doc.nodes.single.isGroup, isTrue);
      }
      final two = CanvasDoc.decode(
        '{"nodes":[{"id":"a","type":"group","noteduo":{"pages":{}},"x":0,"y":0,"width":595,"height":842},'
        '{"id":"b","type":"group","noteduo":{"pages":{}},"x":0,"y":0,"width":595,"height":842}]}',
      );
      expect((two.paper?.id, two.nodes.single.id), ('a', 'b'), reason: 'one stack; a second is a group');
    });

    test('missing or odd values: the named size, one page at least, an image style needs its image', () {
      final doc = CanvasDoc.decode(
        '{"nodes":[{"id":"p","type":"group","noteduo":{"pages":{"size":"letter","style":"image","tone":"sepia"}},'
        '"x":10,"y":20,"width":612,"height":3}]}',
      );
      final paper = doc.paper!;
      expect((paper.width, paper.height, paper.count), (612, 792, 1));
      expect((paper.style, paper.tone, paper.left, paper.top), (PaperStyle.blank, null, 10, 20));
      final custom = CanvasDoc.decode(
        '{"nodes":[{"id":"p","type":"group","noteduo":{"pages":{"w":1,"h":500,"style":"image","image":"Paper.png"}},'
        '"x":0,"y":0,"width":72,"height":1024}]}',
      ).paper!;
      expect((custom.size, custom.width, custom.height, custom.count), (PaperSize.custom, 72, 500, 2));
      expect((custom.style, custom.image), (PaperStyle.image, 'Paper.png'));
    });

    test("a PDF's pages: the PDF's path kept; without it, blank; an old app's file reads", () {
      final paper = CanvasPaper.ofPdf('Papers/Lecture 3.pdf', count: 12, width: 612, height: 792);
      expect(
        (paper.style, paper.pdf, paper.size, paper.count),
        (PaperStyle.pdf, 'Papers/Lecture 3.pdf', PaperSize.letter, 12),
      );
      final slides = CanvasPaper.ofPdf('Slides.pdf', count: 3, width: 960.4, height: 540);
      expect(
        (slides.size, slides.width, slides.height, slides.isLandscape),
        (PaperSize.custom, 960, 540, true),
      );
      final text = CanvasDoc(paper: paper).encode();
      expect(text, contains('"style":"pdf","pdf":"Papers/Lecture 3.pdf"'));
      final read = CanvasDoc.decode(text).paper!;
      expect((read.pdf, read.count, read.style), ('Papers/Lecture 3.pdf', 12, PaperStyle.pdf));
      final none = CanvasDoc.decode(
        '{"nodes":[{"id":"p","type":"group","noteduo":{"pages":{"style":"pdf"}},"x":0,"y":0,"width":595,"height":842}]}',
      ).paper!;
      expect((none.style, none.pdf), (PaperStyle.blank, null));
      expect(paper.withStyle(PaperStyle.lined).pdf, isNull, reason: 'another style lets the PDF go');
      expect(paper.withTone(PaperTone.cream).pdf, 'Papers/Lecture 3.pdf');
    });

    test('the ruling: millimetres in the file; an old file keeps the lines it was written on', () {
      final old = CanvasDoc.decode(_paper).paper!;
      expect((old.rule, old.spacing), (null, 24));
      expect(old.withStyle(PaperStyle.lined).rule, isNull, reason: 'the same style picked again');
      expect(old.withTone(null).copyWith(count: 3).withLandscape(true).spacing, 24);
      final grid = old.withStyle(PaperStyle.grid);
      expect(grid.rule, 5);
      expect(grid.spacing, closeTo(14.17, 0.01));
      expect(CanvasPaper(style: PaperStyle.dots).spacing, 20, reason: 'an old file with dots');

      final text = CanvasDoc(paper: CanvasPaper(id: 'p').withStyle(PaperStyle.lined)).encode();
      expect(text, contains('"style":"lined","rule":7'));
      final read = CanvasDoc.decode(text).paper!;
      expect(read.rule, 7);
      expect(read.withTone(PaperTone.cream).withSize(PaperSize.a5).rule, 7);
      expect(CanvasDoc(paper: read.withStyle(PaperStyle.blank)).encode(), isNot(contains('"rule"')));
      for (final odd in ['0', '1000', '"x"']) {
        final paper = CanvasDoc.decode(text.replaceFirst('"rule":7', '"rule":$odd')).paper!;
        expect(paper.spacing, 24, reason: odd);
      }
    });

    test('merges as a node: pages added on one side, a style picked on the other', () {
      final base = CanvasDoc(paper: CanvasPaper(id: 'p')).encode();
      final ours = CanvasDoc.decode(base);
      final oursText = ours.withPaper(ours.paper!.copyWith(count: 3)).encode();
      final theirsText = ours.withPaper(ours.paper!.withStyle(PaperStyle.grid)).encode();
      final merged = CanvasDoc.decode(
        CanvasMerge.merge(base: base, ours: oursText, theirs: theirsText)!.text,
      );
      expect((merged.paper!.count, merged.paper!.style), (3, PaperStyle.grid));
    });
  });

  group('the pages', () {
    test('one empty page is kept after the last one with something on it', () {
      final paper = CanvasPaper(id: 'p');
      expect(paper.grownFor(const []), same(paper));
      expect(paper.grownFor([_text('a', 100)]).count, 2, reason: 'something on the last page');
      expect(paper.grownFor([_text('a', 900)]).count, 3, reason: 'on the second page');
      expect(paper.grownFor([_text('a', -500)]), same(paper), reason: 'above the pages');
      final three = paper.copyWith(count: 3);
      expect(three.grownFor([_text('a', 100)]), same(three), reason: 'never removed');
      expect(paper.grownFor([_text('a', 1e9)]).count, CanvasPaper.maxPages);

      final doc = CanvasDoc(nodes: [_text('a', 100)], paper: paper);
      expect(doc.grown().paper!.count, 2);
      expect(CanvasDoc(nodes: [_text('a', 100)]).grown().paper, isNull, reason: 'an endless canvas');
    });

    test('pageAt: a gap counts with the page above; clamped to the stack', () {
      final paper = CanvasPaper(count: 3);
      expect(
        [
          for (final y in [-10.0, 0.0, 841.0, 850.0, 866.0, 5000.0]) paper.pageAt(y),
        ],
        [0, 0, 0, 0, 1, 2],
      );
    });

    test('sizes, orientation, custom sizes, style and tone', () {
      final paper = CanvasPaper(id: 'p', count: 2);
      final landscape = paper.withLandscape(true);
      expect((landscape.width, landscape.height, landscape.isLandscape), (842, 595, true));
      expect(landscape.withLandscape(true), same(landscape));
      final letter = landscape.withSize(PaperSize.letter);
      expect((letter.size, letter.width, letter.height, letter.count), (PaperSize.letter, 792, 612, 2));
      final custom = paper.withCustomSize(300.4, 20);
      expect((custom.size, custom.width, custom.height), (PaperSize.custom, 300, CanvasPaper.minSide));
      expect(paper.withCustomSize(612, 792).size, PaperSize.letter, reason: 'a named size is named');
      expect(paper.withCustomSize(842, 595).size, PaperSize.a4);
      final image = paper.withStyle(PaperStyle.image, image: 'A/Page.png');
      expect((image.style, image.image), (PaperStyle.image, 'A/Page.png'));
      expect(image.withStyle(PaperStyle.dots).image, isNull);
      expect(image.withTone(PaperTone.dark).tone, PaperTone.dark);
      expect(image.withTone(PaperTone.dark).withTone(null).tone, isNull);
    });

    test("a PDF's pages don't grow: the PDF has the pages", () {
      final paper = CanvasPaper.ofPdf('A.pdf', count: 2, width: 595, height: 842);
      expect(paper.grownFor([_text('a', 900)]).count, 2);
      expect(CanvasPaper(count: 2).grownFor([_text('a', 900)]).count, 3);
    });

    test('pages around an endless canvas content', () {
      expect(CanvasPaper.around(null).frame, const CanvasRect(0, 0, 595, 842));
      final paper = CanvasPaper.around(const CanvasRect(100, 200, 900, 1000));
      expect((paper.left, paper.top, paper.count), (52, 152, 3));
    });

    test('a doc keeps its paper through edits', () {
      final doc = CanvasDoc(
        nodes: [_text('a', 0), _text('b', 100)],
        paper: CanvasPaper(id: 'p'),
        paperIndex: 1,
      );
      expect(doc.copyWith(nodes: [_text('a', 0)]).paper, doc.paper);
      expect(doc.setColor(CanvasColor.preset(1), nodes: {'a'}).paper, doc.paper);
      expect(doc.remove(nodes: {'a'}).paperIndex, 1);
      expect(doc.withPaper(null).isPaper, isFalse);
      expect(doc.withPaper(null) == doc, isFalse);
    });
  });
}
