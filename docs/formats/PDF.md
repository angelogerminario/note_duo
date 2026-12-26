# Writing on PDFs (`.pdf`)

The ink is saved inside the PDF as standard ink annotations, so Preview, Acrobat, Obsidian's PDF view
and others show it. The PDF's own content is never rewritten. The code is in `packages/pdf_ink` and
`app/lib/pdf`.

## The ink: one annotation per stroke

Each stroke is an ink annotation (PDF 32000-1 §12.5.6.13) on the page it was written on:

| Key | Value |
|---|---|
| `/Subtype /Ink` | |
| `/NM` | `(nd-<id>)`: the stroke's id (8+ random base-36 characters after `nd-`), unique in the PDF |
| `/Rect` | the stroke's outline's bounds in user space, 1 pt more on each side |
| `/InkList` | one path: the stroke's centreline in user space, thinned to 0.25 pt (Douglas–Peucker) |
| `/C` | its color, RGB 0–1 (a preset or the default as on a white page: the light palette's) |
| `/CA` | its opacity: 1; the pencil 0.85; the highlighter 0.38 |
| `/Border` | `[0 0 w]`, its width (readers that redraw the stroke use it) |
| `/F` | 4 (Print) |
| `/M` | when it was written (`D:YYYYMMDDHHmmSSZ`) |
| `/AP /N` | its look: a form XObject (BBox = Rect) filling the stroke's exact outline |

Other readers show `/AP`. The app reads its own strokes back from the appearance stream's first
two lines, PDF comments (readers skip them):

```
%NoteDuo-Ink 1 {"t":"pen","c":"3","w":3}
%NoteDuo-Points 72.10 700.25 0.512 72.60 701.00 0.530 …
/GS gs                       ← only when the opacity is under 1 (PDFium adds the ExtGState)
0.85 0.20 0.18 rg
x y m x y l … h  x y m … h   ← the outline's polygons
f
```

- `t`: the tool as in canvases (`pen`, `fineliner`, `fountain`, `brush`, `pencil`, `marker`;
  an unknown one reads as `pen`). `c`: the color as a canvas writes it (`"1"`–`"6"`, `"#rrggbb"`;
  absent: the default, black-ish on the white page). `w`: the width in points.
- Points: `x y pressure` triples in **user space** (so a crop box changed later doesn't move the
  ink), two decimals, the pressure three.
- A stroke's annotation whose appearance doesn't start with `%NoteDuo-Ink 1` (another app
  redrew it, or it is another app's ink) is not the app's: PDFium draws it with the page,
  and the app doesn't change it.
- Only one stroke per annotation: other apps (Preview) erase and move them one by one too.
- The Eraser (CANVAS.md §3 "Eraser") cuts a stroke into the parts left: the stroke's
  annotation is removed and each part is a new one (a new `/NM`); the Object Eraser removes
  the whole annotation.

## Saving: incremental updates, appended

- A save is a PDF incremental update (§7.5.6): the changed page objects (PDFium keeps the
  annotations inline in the page's `/Annots`), the new appearance streams, a cross-reference
  section and a trailer pointing back (`/Prev`). The bytes before are never touched. Git then
  stores only what was added (its pack deltas), a few KB per save.
- What a save writes is the difference since the last one, per annotation (by `/NM`): new
  strokes added, erased ones removed, a changed one (moved, recolored) removed and added again
  with the same `/NM`.
- The app appends the update to the file in place (it doesn't write the whole PDF again); the
  file must still be as long as when the save started, else the PDF changed elsewhere: the
  app reads it again, and the strokes it hadn't saved yet go onto the new file (an addition,
  a removal by `/NM`; one removed elsewhere stays removed).
- An update cut short (the app stopped while appending) leaves bytes after the last `%%EOF`
  that start with an object (`N G obj`) and hold a `/NM` of Note Duo's: the next open cuts them
  off, back to the last complete save. Bytes another app left stay; opening a PDF doesn't change it.
- In an encrypted local vault (its files are ciphertext on disk) the PDF is written whole,
  encrypted, at each save; Note Duo reads a decrypted copy.
- Saves wait for a pause in the writing (1.5 s), and happen when the PDF's tab closes and the
  app goes to the background.

## Drawing the pages

PDFium draws the pages with their annotations, except the app's own strokes (hidden in the
drawing's copy of the document, in memory only), which the app draws over the pages itself so
they change at once. A PDF that needs a password to open asks for it (kept in memory until the
vault closes, never written) and opens to read only; one
encrypted without an open password, or whose permissions don't allow annotations (bit 6),
opens to read only (an encrypted PDF's update would have to be encrypted too).

## Git and encryption

- Encrypted git vaults keep PDFs unencrypted, so a save stays a small delta (git-crypt changes
  every byte of a file that changes): Note Duo's `.gitattributes` block has the lines
  `*.pdf !filter !diff` and `*.PDF !filter !diff` (ENCRYPTION.md). Turning encryption on says
  so ("PDFs stay unencrypted").
- A vault encrypted before (the block without those lines) asks once, at the first stroke on
  a PDF: **Stop Encrypting PDFs** adds the lines at the end of `.gitattributes` and commits
  them (`<device>: stopped encrypting PDFs`); PDFs already in the history stay encrypted there.
  **Keep Them Encrypted** writes `"pdfs": "encrypted"` in `.noteduo/vault.json` and doesn't ask
  again (each save of a PDF then stores the whole PDF again in git). Closing the question
  without either asks again in the next session.
- An encrypted local vault keeps its PDFs encrypted (above: written whole at each save).

## The view (not a format)

The pages one under the other, 12 pt apart, centred on the widest; drawn by PDFium on a worker
isolate in 512-px tiles at power-of-2 sharpness levels (a page whole while it is ≤ 1024 px,
a small drawing of it first), at most 2 at a time, the middle of the view first, kept in a
96 MB cache. A page's strokes are read when it comes near the view. Strokes drawn across pages
are cut at the page edges (a part per page).

The contents are the PDF's own bookmarks; find reads each page's text on the same worker, page
after page. Neither writes anything into the PDF. The page a PDF was left on is kept on the
device (`pdf.pages` in `preferences.json`), not in the PDF or the vault.
