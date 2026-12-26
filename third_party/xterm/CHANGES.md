# What this copy changes

A copy of [xterm](https://pub.dev/packages/xterm) 4.0.0 (TerminalStudio, MIT: `LICENSE`) with the
faults mended that Note Duo's terminal showed. The reference is xterm.js 6.1, the engine of VS
Code's and Obsidian's terminals: `test/xterm_js_test.dart` replays sessions recorded from it.
The files keep upstream's style, so that a later version can be compared with them.

## Left out
Zmodem, suggestions, the debugger view (with their packages: `zmodem`, `quiver`), upstream's golden and mock
tests, and Material and Cupertino.

## Resizing
- Re-wrapping started from a ring buffer whose first line wasn't at its start, so after a `clear`,
  or with the scrollback full, deleted lines came back and the prompt was gone. `CircularBuffer`
  and `reflow` are mended and rewritten; the crashes (a line detached twice, ranges past the end) are gone.
- The cursor, the saved cursor and the selection stay with their text. The line with the cursor
  isn't wrapped again: a shell draws it anew itself.
- Cut-off cells are emptied; a wide character isn't cut in half.
- The program is told the size after the buffers have it. Scrolled up, the top line stays at the top.

## What programs send
- `CSI 22 m` ends bold (text stayed bold); sequences with a prefix (`CSI > 4 ; 2 m`, keyboard modes)
  aren't read as text styles; sub-numbers with colons (`4:3`, `38:2::r:g:b`) are read.
- DCS, APC, PM and SOS strings are skipped, not printed.
- Added: synchronized output (mode 2026, no half-drawn frames), mode queries (`CSI ? n $ p`), the
  full reset (`ESC c`), tabs back and forth, the cursor's shape (`CSI n SP q`), `CSI a e s u`.
- The cursor report counts from 1. Erased and scrolled-in cells take the background colour.
- Letters with combining accents are one cell; insert mode; tab stops.
- Strings (titles, pictures) are read as they come instead of again from their start with every chunk;
  another escape, CAN or SUB ends one, a title past 64 K is dropped, a sequence past 4 K too.
- `CSI 8 t` doesn't resize: the view owns the size. A repeat writes a screen at most. Tab stops past the
  last known column are left out instead of failing.

## Typing
- Control characters are taken out of a paste: `ESC [201~` in it ended the bracketed paste, and the rest
  ran. `onLinesPasted` asks before several lines go to a program without bracketed paste.
- Pasted lines end with a carriage return, whatever they were copied from (CRLF ran twice on Windows).
- Alt and a letter sends the letter as typed (`ESC b`, with Shift `ESC B`): it was always upper case,
  which shells don't know.
- The IME is told where the caret is (`setComposingRect`): on Windows and Linux its window opened in a corner.

## Drawing
- Rows, cursor and selection start on whole device pixels and use the same rounding.
- Backgrounds first, a run of one colour in one piece; then the selection; then the text (it was
  under the selection); then the cursor with its character in the background's colour.
- Characters of different looks no longer share one cached picture (a 29-bit hash collided).
- Invisible and struck-out text; the underline and bar cursors are at their cell; a character of
  another font wider than its cells is made to fit.

## Where it differs from xterm.js on purpose
Its own test lists the sessions.
- Text wrapping again under the cursor doesn't move the cursor, and no text under it is lost.
- A wide character at the edge keeps both halves when lines are wrapped again.
- `ESC 7` saves a place on the screen; restoring a cursor that was never saved goes to the top left.
- The full screen (`?1049`) has no scrollback.
- The empty end of a line takes no background when two rows are joined.
