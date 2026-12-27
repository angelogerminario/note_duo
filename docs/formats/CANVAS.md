# Canvas

Canvas pages are standard [JSON Canvas 1.0](https://jsoncanvas.org) files (`.canvas`), the format
Obsidian uses. Note Duo adds pen drawing, stored inside the same file. The code is in
`packages/json_canvas` (model, codec, geometry, editing, ink, merge; no UI) and `app/lib/canvas` (the board and its bars).

## 1. What is on a canvas

| Object | JSON Canvas | Notes |
|---|---|---|
| Text card | `type: "text"` | Markdown, edited in place with the app's live-preview editor |
| Note / file card | `type: "file"` (+ `subpath`) | Notes are live and editable in place (selected: it scrolls, a tap types); images, PDFs and other files show a preview |
| Web card | `type: "link"` | Live page; selected, it takes touches (links browse in the card, ← ↻ in its strip; the file keeps the card's address), "Open in Browser" |
| Group | `type: "group"` (+ `label`, `background`, `backgroundStyle`) | Moving a group moves what is inside it |
| Arrow | `edges[]` with `fromSide`/`toSide`, `fromEnd`/`toEnd`, `color`, `label` | Sides are optional (nearest side is used, as in Obsidian) |
| Drawing | `type: "group"` + `"noteduo"` field | See §4 |

Colors are the six JSON Canvas presets (`"1"`…`"6"`) or `#RRGGBB`, on cards, groups, arrows and ink.

## 2. Layout

One page layout on every device; only the room changes (width, not device: the same rule as
the rest of the app, so folding or unfolding an iPhone Duo is just a resize).

```
┌ page header (app standard): sidebar · back/forward · path · undo · redo · ⋯                  ┐
│                                                                                              │
│                          the board: dot grid, cards, arrows, ink              ┌ map ───────┐ │
│                                                                               │ Whole Board│ │
│                                                                               └────────────┘ │
│                    ┌ selection bar (only with a selection): color · … · delete ┐             │
│                    └────────────────────────────────────────────────────────────┘            │
│  ┌ toolbar: Select · Lasso · Pen · Highlighter · Shapes · Eraser │ Text · Note · Web · Group ┐│ − 85 % +
└────────────────┴───────────────────────────────────────────────────────────────────────────┴─┘
```

- **Toolbar** — bottom center at first, floating, the app's toolbar surface (solid, hairline, soft
  shadow). Five tools, then what you can add, then ⚙ (the canvas's settings:
  Endless or Paper; a paper canvas's Page Size, Paper and Paper Color, an endless canvas's
  Background; Toolbar Position). Where they don't fit (a phone, the folded Duo) the add buttons
  fold into a ＋› page. **On any edge**: dragged by its
  bar it follows the finger, upright near a side (buttons in a column), and springs onto the
  nearest edge when let go; or ⚙ › Toolbar Position › Bottom, Top, Left, Right. The edge is
  kept on the device (not in the file); a phone has the choice in ⋯ › Canvas Settings and
  keeps an edge of its own. On a side, its panel and menus open beside it, toward
  the board; on the top, below it.
- **Find in page** — the header's 🔍 or ⌘F: a ring
  round each card, group or arrow label holding the text (a note card's note too), the shown
  one orange; ⌃ ⌄ glide the board to each, centered, zooming only when it doesn't fit or is
  too small to read.
  Tapping the active Pen/Highlighter/Shapes again opens its panel on the board's side of the bar: a tile per
  type, each with the line it draws (its own color and width; the Highlighter, which has no
  types, only its line), Default + the six colors + ＋ (a picker: shades over hues, a hex
  field; the colors picked are kept on the device, eight at most, newest first, under the six),
  and the width as a slider (to half a point; on paper in millimetres, below). A stroke
  stores a custom color as hex (§4). Esc, the tool again, another tool or a touch on the board
  closes it. **Pen types**: the Pen's panel starts with a row of five, each keeping its own color and
  width, the Pen button showing the one in use:
  - **Pen** (0.5–12 pt): the width follows the pressure.
  - **Fineliner** (0.5–12 pt): an even width, whatever the pressure.
  - **Fountain pen** (1–24 pt): a flat nib held at 45°: broad going down to the right,
    a hairline going up to the right; pressure widens it a little.
  - **Brush** (1–40 pt): led by the pressure, from a hairline to one and a half times the
    width, its ends tapered.
  - **Pencil** (0.5–12 pt): grainy graphite, 85 % opaque, the width following the pressure a
    little.

  **On paper** a pen is as wide as a real one on the page, in millimetres: Pen 0.5 (0.2–3.5),
  Fineliner 0.4, Pencil 0.5, Fountain pen 1 (0.3–5), Brush 2 (0.5–10), Highlighter 5 (2–20),
  Shapes 0.5; in steps of 0.05 (the highlighter 0.5). A stroke's `s` stays in points (§4).

  The **Highlighter** (4–100 pt) has a
  chisel tip: a flat nib standing upright, the width tall and a quarter of it thick, so a
  stroke across a line of text is a band of even height with square ends, and one going down
  the page is narrow. **Shapes**: its panel starts
  with Line, Arrow, Rectangle, Ellipse and Triangle; a drag draws the shape from where it
  starts to where it is (a line or an arrow) or in the box between them (the triangle's
  point at the top middle), with an even line in the tool's own color and width (0.5–12 pt).
  **Hold to straighten**: with the pen or the highlighter, a stroke held still for half a
  second at its end becomes a straight line from where it started; moving on moves its end.
- **Selection bar** — sits right above the toolbar, in the same place every time (reachable with
  a thumb on a phone, predictable with a mouse). It shows what applies to the selection: color,
  edit/open, arrow direction and label, group, align, order, duplicate, delete.
- **The corner** (bottom right) — while part of an endless board is out of
  view, a small map of it: its cards as blocks, the part in view outlined. A tap on it goes
  there at the same zoom, a drag moves the view along; **Whole Board** under it shows
  everything. It leaves when all is in view, while a tool draws and while something is typed.
  On wider windows (iPad, Mac) a **zoom pill** too, − · 85 % · +, the number clicked fits the
  board; on the toolbar's own line where both fit, else just over it. Phones pinch.
- **A named group's strip** (28 pt on the screen at any zoom, at most a third of the group)
  grows up from the group's frame, one outline round both, so it never covers the cards inside.
  Taps, the selection's box and its handles go by what is drawn; the file keeps the frame.
- Cards use the app's card surface, an outline and the theme's corners; a colored card gets a
  colored border and a light tint. The selection ring and handles use the accent color.
  Drawings in the default color follow the theme's text color (dark ink on light themes, light on dark).

## 3. Interaction model

Tools: **Select** (default), **Lasso**, **Pen** (five types), **Highlighter**, **Shapes**, **Eraser**.

### Lasso
Drawn around cards, groups and ink (any pointer, as the pen draws), it selects what is mostly
inside: a card or group when 6 of the 9 points of a 3 × 3 grid over its frame are, a stroke
when 6 in 10 of its points are (a drawing whose every stroke is, as the drawing). Arrows aren't
picked. The toolbar then shows the selection's page, as with Select. A drag started inside the
selection's box moves it (one undo step, no snapping); started outside, it draws a new lasso.
The same rule as a PDF's lasso, which picks on one page too. Key `L`.

On **paper**, a selection takes only what is on the page where it started (the lasso's first
point, the selection rectangle's corner; in the gap between two pages, the nearer one): a card,
group or stroke is on the page its middle is on; a drawing on two pages gives its strokes on
this one. Moving the selection then isn't held to the page.

### Eraser
The eraser, tapped again once picked, opens its panel (as the pen's): **Eraser** (the
default) takes away only the ink under its ring: a stroke it crosses is cut where the ring
meets it into the parts left, each a stroke of its own in the same drawing, with the same pen,
color, width and recording time (`eraseInk`); **Object Eraser** takes every stroke it touches
whole (`eraseStrokes`). A drawing left without strokes goes, with its arrows. One undo step per
touch. The same two on a PDF's pages (PDF.md: each part left is a new annotation).

### Finger (iPhone, iPad, Duo)
| Gesture | Select tool | Drawing tools |
|---|---|---|
| One-finger drag on the background | pan | draw* |
| Two-finger drag / pinch | pan / zoom | pan / zoom |
| Tap a card, arrow or drawing | select it (tap the background: deselect) | — |
| Drag a card | move it (a selected set moves together; groups carry their contents) | — |
| Selected note or web card (alone) | live: a drag in it scrolls the note or the page, a tap reaches it (a note: the caret goes there, typing); a drag on its title strip moves it, its corners resize it | — |
| Double-tap a card | edit it (text, note), rename (group), open it (other files) | — |
| Double-tap the background | new text card there, editing | — |
| Double-tap an arrow | edit its label | — |
| Long-press a card | add it to / remove it from the selection | — |
| Long-press the background, then drag | selection rectangle | — |
| Drag a corner handle | resize (one selected card/group/drawing) | — |
| Drag a side dot | pull an arrow out; drop on a card to connect (near a side: that side; in the middle: the best side), on the background to make a connected card | — |
| Drag an arrow's end dot | re-attach it to another card/side | — |

\* *The finger draws until an Apple Pencil is used. From then on, until the app is closed, the finger pans and the Pencil draws.
Two fingers always pan and zoom.*

### Apple Pencil
- With a drawing tool: draws (pressure changes the pen's width). The finger keeps panning and zooming, so you never switch tools to move around.
- With the Select tool: a precise pointer — tap, drag cards, drag the background for a selection rectangle.
- Double-tap on the Pencil: switch between the current drawing tool and the eraser.

### Mouse / trackpad (Mac, iPad with pointer)
- Scroll = pan. Pinch or ⌘-scroll = zoom around the pointer. Hold Space and drag = pan.
  Over a live card's body (the one selected note or web card) a scroll is the card's: it
  scrolls the note or the page, the board stays.
- Drag on the background = selection rectangle (desktop convention). Click selects; ⇧/⌘-click adds or removes; drag moves; ⌥-drag duplicates.
- Double-click: edit a card / new text card on the background / label an arrow.
- Hovering a card shows its side dots, so arrows can be pulled without selecting first.
- Right-click: context menu for the card, arrow, drawing or the background (add here, paste, zoom to fit).
- With a drawing tool, press and drag draws.

### Hardware keyboard
`⌫` delete · `⌘A` all · `⌘Z` / `⇧⌘Z` undo/redo · `⌘C` `⌘X` `⌘V` copy/cut/paste (pasted text becomes a text card, a URL a web card) ·
`⌘D` duplicate · arrows nudge (⇧: a grid step) · `↩` edit · `esc` stop editing → deselect → Select tool ·
`⌘+` `⌘−` zoom · `⌘0` 100% · `⇧1` zoom to fit · `⇧2` zoom to selection · `V` Select · `L` Lasso · `P` Pen · `H` Highlighter · `S` Shapes · `E` Eraser ·
`T` text card · `G` group the selection.

### Editing a card
Editing never changes the card's text inside the tap that started it (editor rule): the editor
takes focus on the next turn. The board glides (a spring) so the caret stays above the keyboard and the editor's toolbar as it moves, moving as little as it can; when editing begins on text smaller than 9 pt on the screen it zooms in to 11 pt, no more.
`esc`, tapping outside, or the keyboard's dismiss ends editing. Cards have thin margins all round.

### More text than room
A text or note card with more text than fits fades into its own color at its foot. A text card
then has **More** on its bottom edge (while the card is big enough on the screen and no tool
draws): a tap shows all of its text for now, over the cards under it, and **Less** takes it back.
Only the open board changes: the node's `height` and the file stay as they are, there is no undo
step, and a canvas opened again shows its cards at their own size. While a card shows all its text
it can be moved and edited; it has no corner handles or side dots. A note card has no More: selected, it scrolls.

### How a board opens
Where it was left in its tab. Else all of it, when that is still 60 % or more; else at its top
left corner under the title, at 60 % to 100 % (a card's text can be read), or at the card nearest
to that corner when the corner is empty. Paper opens with its first page as wide as the view, at
most at 200 % (about A4's real size on a Mac or an iPad), and a page as wide as the view stays so
when the window changes (a fold, a turn, a sidebar); left in its tab it comes back at least that
wide. Zoom to Fit (the zoom's number, ⇧1) on paper is that width again. Nothing about the view is
in the file.

### From far
Zoomed out, a card's text gives way to its name: between 40 % and 31 % one fades into the other,
below that each card is a box in its color with its name in the middle, at one size on the screen
(blank when it has no room), and a group's name stands over its frame. The name is a text card's
first line, a file's name, a web page's site. Pictures, ink and arrows (without their labels) stay.
A tap, a drag and the lasso work on the boxes as on the cards; what is inside a card (↗, ▶, More)
is there again from near. The same on every device and in a board embedded in a note; nothing of it
is in the file.

### Snapping, zoom
Moving and resizing snap to the other objects' edges and centers, else to the grid (20 pt). An endless board zooms from 2 % to
3000 %.

### Embedded in a note (`![[Board.canvas]]`)
A read-only board (`CanvasEmbed`). A change made in the canvas shows in the note at once. Two-finger pan and pinch (one finger scrolls the note), mouse
drag pans, ⌘-scroll zooms, double-tap fits. Editing happens in the canvas: the card's arrow
opens it. `![[x.canvas|500]]` sets the height.

## 4. File storage

The file is always valid JSON Canvas, written the way Obsidian writes it (tabs, one node per line),
so diffs and merges stay small.

- **Unknown data is kept.** Every key Note Duo doesn't know — on the file, a node or an edge
  (other apps' and plugins' data) — is read into the model and written back untouched, in place.
- **Drawings.** A drawing is a standard `group` node whose box is the drawing's bounds, plus one
  extra field that Obsidian ignores and keeps:

  ```json
  {"id":"…","type":"group","x":120,"y":80,"width":340,"height":210,"label":"Drawing",
   "noteduo":{"ink":{"v":1,"x":120,"y":80,"w":340,"h":210,"strokes":[
     {"t":"pen","c":"1","s":3,"p":"1300 950 128 3 -2 4 …"}]}}}
  ```

  - `x`/`y`/`w`/`h`: the box, in stroke coordinates, that the node's frame shows. If the node is
    moved (here or in Obsidian) the strokes move with it; if it is resized they scale with it.
    When a drawing grows, only this box changes: strokes already in the file are written back
    byte for byte, which is what lets sync merge ink stroke by stroke.
  - stroke: `t` tool (`pen`, `fineliner`, `fountain`, `brush`, `pencil`; `marker`, the
    highlighter; an unknown one draws as `pen`), `c` color (preset, hex, absent = theme text
    color), `s` width, `p` points — integers, tenths of a point: the first point absolute (`x y pressure`),
    the rest deltas. Pressure 0–255.
  - **Shapes** are strokes: one per shape, drawn as a `fineliner` with points along it (a
    closed shape ends where it starts; an arrow runs from its tail to its point, then along
    one barb and back to draw the other), so a shape is picked, moved, recolored, erased and
    merged as a stroke, and nothing new is written.
  - `text`: the handwriting read from the
    strokes, lines split by `\n`, so search finds it on every device (one without a
    recognizer too); `textOf`: the strokes it was read from, as 8 hex digits (FNV-1a, 32 bits,
    over each stroke's `p` text followed by `\n`). When the strokes change, `text` stays until
    a device that can read handwriting reads them again (`textOf` no longer matches). Both
    absent: never read. Written between `h` and `strokes`:
    `{"v":1,"x":…,"y":…,"w":…,"h":…,"text":"buy milk","textOf":"9f3a12c4","strokes":[…]}`.
  - Why a group: Obsidian keeps unknown fields on nodes it knows (unknown node *types* and
    top-level keys are not safe). In Obsidian a drawing shows as an empty group frame labelled
    "Drawing" (a name given there is kept) that can be moved, resized or deleted; nothing else.
    No separate files.
  - Strokes join the drawing they touch (or are near); a stroke away from every drawing starts a
    new one. So a diagram's annotations are small separate objects that can be selected, moved,
    recolored, resized and deleted like cards.
- **Paper.** A paper canvas is a
  stack of pages instead of an endless board: one `group` node holds the setup and its frame
  is the stack:

  ```json
  {"id":"…","type":"group","label":"Pages",
   "noteduo":{"pages":{"v":1,"size":"a4","w":595,"h":842,"style":"lined","rule":7,"tone":"cream"}},
   "x":0,"y":0,"width":595,"height":1708}
  ```

  - `x`/`y`: the first page's top-left; `width`: a page's width; `height`: the pages and the
    24-point gaps between them, so the page count is `round((height + 24) / (h + 24))`, at
    least 1.
  - `w`/`h`: a page in canvas points, the orientation applied (landscape: `w` > `h`). A
    canvas point on paper is 1/72 inch, so everything on a page has a real size (595 points
    are A4's 210 mm).
    `size` names it for the settings: `a4` (595 × 842), `a5` (420 × 595), `letter`
    (612 × 792), `legal` (612 × 1008), or `custom`; without `w`/`h`, `size` portrait.
  - `style`: `blank` (absent), `lined` (rules from 72 points down to 36 above the bottom),
    `grid` (squares), `dots`, `image` with `"image":
    "<vault path>"` (that image covers each page, cut to its shape; without `image`, blank),
    or `pdf` with `"pdf": "<vault path>"` (below; without `pdf`, blank). An app that doesn't
    know a style reads it as blank.
  - `rule`: how far apart the rules, the squares' sides or the dots are, in millimetres (1 to
    100). A style picked in the app writes it: 7 for `lined`, 5 for `grid` and `dots`, as
    printed paper has them. Absent (the files from before it, or an odd value): 24 points for
    `lined`, 20 for `grid` and `dots`, as they always were, so writing stays on its lines.
  - **A PDF's pages** (`"style":"pdf","pdf":"Papers/Lecture 3.pdf"`).
    Page *n* shows the PDF's page *n* as PDF readers show it (its crop box, its rotation
    applied), fitted inside the page keeping its shape and centred; a page past the PDF's last
    is blank. The PDF itself is never changed: the ink, cards and arrows are the canvas's, as
    on any paper. The board on these pages is drawn in light colours whatever the app's mode
    (the PDF's pages are white); `tone` is not used. The app no longer makes these canvases
    (ink on a PDF is saved in the PDF itself: PDF.md); the ones made before keep showing their PDF's pages, with
    ⚙ › Open PDF.
  - `tone`: the page's colour, `white`, `cream` or `dark`, the board on it drawn in that
    tone's light or dark colours; or `auto`, the app's own background, light or dark as it is.
    Absent: white, in dark mode too.
  - `v` 1; a newer version reads as a plain group. The pages are drawn under everything and
    can't be selected; cards and arrows go anywhere on them (or beside them). Ink stays on
    the paper: a stroke drawn off a page is cut at the page's edge as it
    is drawn (one crossing the gap between two pages becomes one stroke on each; one all off
    the pages draws nothing); strokes already beside the pages (from before) are kept.
  - It scrolls as a notebook, not as a board: the view stays on the pages (and anything beside
    them), centred across while a page fits (its sides reach the view's); zoomed out down to 10 %
    (a column of small pages; less only for a page wider than ten views); a pan let go glides
    on and slows as an iOS scroll view does.
  - The app keeps one empty page after the last page with something on it: as soon as
    anything reaches the last page, a page is added (in the same undo step). Pages aren't
    removed by themselves.
  - New Paper makes one A4, portrait, lined, `tone` absent. ⚙ › Convert to Endless… deletes
    the node after a warning (one undo step); an endless canvas never becomes paper.
  - In Obsidian the stack shows as one group frame "Pages" around the content (moving it there
    moves everything on it, as a group does). The page look is the app's.
- **Recordings.** Audio recorded while
  writing on a canvas, with the ink and the typed text in step with it:
  - The audio is a file of the vault, in the attachment folder like a pasted image:
    `Recording 20261126081500.m4a` (Obsidian's own recorder's name, the date it started),
    AAC in an M4A, mono. On the canvas it is a standard `file` node pointing to it: Obsidian
    plays it in its card. Several recordings on one canvas are several cards.
    In the app its card shows when it started (from the name: "26 Nov, 09:00"), ▶, the sound's
    shape, which fills as it plays, and its length; read from the file, nothing is stored. A
    sound the device can't read has a flat line.
  - A stroke written while recording says when, in its `strokes` entry: `"rec"`, the recording
    card's node `id`, and `"at"`, the milliseconds into the recording when the pen went down
    (`{"t":"pen","s":3,"rec":"6f1c…","at":12840,"p":"…"}`). A stroke moved, recolored, joined
    to another drawing or erased in part keeps them.
  - A text card typed while recording (made, or its text first changed, during it) keeps
    when in its own `"noteduo": {"rec": "<card id>", "at": <ms>}`; typed again during a later
    recording it keeps the first.
  - Playing a recording (its card's ▶): the strokes and text cards of that recording start
    faint and come to full strength as the audio reaches their `at`; a tap on one of them jumps
    the audio there. Everything else on the board stays as it is. A recording card deleted
    leaves the `rec`/`at` fields in place (nothing plays them); its audio file stays in the
    vault.
  - Obsidian ignores the fields and keeps them; nothing new shows there but the audio card.
- **Endless canvases' background** (dots, a grid or nothing) is a setting of the device, not
  in the file.
- **Sync.** `CanvasMerge` merges two versions of a canvas by node/edge id, field by field, ink
  stroke by stroke, on the raw JSON (so unknown fields merge too). A canvas that is open during
  a sync merges the same way, never as text; changes made on
  the page that weren't saved yet are merged in too.
