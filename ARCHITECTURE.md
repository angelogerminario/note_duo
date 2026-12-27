# Architecture

This is a quick tour of the code. Note Duo is one Flutter app plus a bunch of Dart packages, all in one
[pub workspace](https://dart.dev/tools/pub/workspaces).

```
app/            the app
  lib/          its code
  test/         tests that need no device
  integration_test/   tests on an iOS simulator
  ios/ macos/ android/ windows/ linux/   the code of each system
packages/       the parts that don't need the app
third_party/    other people's code that we changed
tool/           the check on imports and the test runner
scripts/        building, testing, packaging
docs/formats/   the files the app writes
```

## Packages

Only `duo_ui` needs Flutter. The others are plain Dart, so you can test them without it.

| Package | What it does | Uses |
|---|---|---|
| `obsidian_md` | Splits Markdown into blocks, finds links and styles in a line, edits the text | |
| `vault` | Files and folders of a vault, its settings, the trash | |
| `vault_index` | Search, links, backlinks, tags and tasks in SQLite | `vault`, `obsidian_md` |
| `json_canvas` | Canvas files, ink, merging two versions of a canvas | |
| `git_crypt` | Encryption in git-crypt's format, the recovery phrase | |
| `study` | Flashcards: answers and when a card is due | |
| `planner` | To-dos, events, repeats, holidays | `obsidian_md` |
| `caldav` | Calendars on a CalDAV server | |
| `pdf_ink` | PDFs through PDFium, and the ink written on them | `json_canvas` |
| `theme_files` | Themes: the built-in ones, reading and writing theme files | |
| `self_update` | Updates of the Windows and Linux app: a signed feed, the download, swapping the app's folder | |
| `terminal_pty` | A shell on a terminal | |
| `sync` | Git, the sync loop, merging, conflicts | `git_crypt`, `vault`, `json_canvas`, `obsidian_md`, `study` |
| `duo_ui` | Buttons, menus, sheets and the theme, built on [forui](https://forui.dev) | `theme_files` |

`duo_ui` has nothing about notes in it. If you need something from forui in the app, export it from `duo_ui`.

## The app

The folders in `app/lib` are in layers, and each one can only import from the layers below it. Some folders in the same layer have an
order too.

1. `bootstrap` starts the app and opens a vault. `shell` is the window: the sidebar, the tabs, a phone's bars.
2. `features` has a folder per screen: library, search, calendar, to-do, settings, terminal and others. Features never import each
   other.
3. `editor`, `canvas`, `pdf`, `ink`, `surface`, `flashcards`, `kanban`, `planner_data`, `git_ui`, `renderers` and `appearance` are the
   parts that screens are made of.
4. `services` holds the open vault, its index and sync. `workspace` holds the tabs and their history. `design` has the app's own theme parts.
   `platform` is the Dart side of what each system does differently.

`tool/layer_check` checks all the imports. If you add a package or a folder, add it to the rules in
`tool/layer_check/lib/layer_check.dart` too.

State lives in [Riverpod](https://riverpod.dev) providers, and there are no globals. In a test you swap what you need with
`ProviderScope(overrides: …)`.

## What happens when you open a note

The workspace gets the path, and `noteDocumentProvider` reads the file through the vault. `obsidian_md` splits the text into blocks, and
the editor only builds the blocks you can see. If the same note is open in two tabs, they share one document.

When you type, only the blocks around the change are split again. After a short pause the note is saved and the index reads it again.

If the file changes on disk or through sync while it's open, the new text is merged into what you have open. You keep your cursor and
what you were typing.

## The editor

The file's text is what counts, and the blocks are only pieces of it. Put them one after the other and you get the file back. An edit
replaces a piece of that text, so nothing else in the file changes, odd syntax and line endings included.

The block with the cursor shows its Markdown and the others are drawn. Marks like `**` are only hidden, and each block knows which
position on the screen belongs to which position in the text. Positions are UTF-16 offsets, the same as in Dart strings.

The whole note uses one keyboard connection, and the app draws the cursor and the selection itself. That way you can select across
blocks, and the keyboard doesn't close when you move to another one.

What Return does in a list, or Backspace at the start of a line, is in `obsidian_md`, so you can test it without a screen.

## Canvases, ink and PDFs

Moving, zooming and the toolbar are the same for canvases and PDFs, and they're in `surface`. `ink` makes strokes from what your pen or
finger does. A canvas saves them in its own file, a PDF saves them as annotations.

PDFium can only do one thing at a time, so everything it does runs in one isolate. It draws the pages in tiles.

## Sync

Each device commits its changes, downloads, merges and uploads. Notes are merged word by word. Canvases are merged by card and by
stroke. For app settings, the version on this device wins. If something can't be merged, you get a second file next to the first one,
so there are never conflict marks in your notes.

Git is the Dart library `git_dart`, behind an interface of ours called `GitBackend`.

## Slow work

Splitting big files, search, git, encryption and PDFs all run in other isolates, or the app would stutter. Send the work as a closure
from a top-level function. If you write the closure somewhere else, it can drag along things that can't be sent.

## Code for one system

Things like picking folders, the clipboard, reading handwriting and the window's buttons are different on every system. Each has an
interface in `app/lib/platform`. If a system can't do something, the interface says so and the app hides the button.
