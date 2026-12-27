# File formats

Golden rule: **a vault written by Note Duo opens in Obsidian without damage.** App-only data is
stored where Obsidian ignores it. Every app-defined format carries a version number.

## Vault layout

```
<Vault>/
├── **/*.md                  notes (Obsidian-flavored Markdown)
├── **/*.canvas              canvas pages (JSON Canvas 1.0)
├── To-do.md                 the To-do screen's lists, the calendar's to-dos (The to-do list, below)
├── Events/                  the calendar: a folder per calendar, a note per event (Events, below)
├── **/attachments/          pasted images, PDFs, audio: next to the note or canvas they went
│                            into (vault.json's `attachmentFolder`, below)
├── **/*.pdf                 PDFs; the app's ink is in them as ink annotations (PDF.md)
├── **/.noteduo-folder.json  a folder's icon and colour in the app (Folder looks, below)
├── .noteduo/                app metadata that travels with the vault (like .obsidian/)
│   ├── vault.json           the vault's settings (formatVersion, folders, daily-note format, scratchpad;
│   │                        `"pdfs": "encrypted"`: an encrypted git vault keeps its PDFs encrypted, PDF.md)
│   │                        `"attachmentFolder"`: `./attachments` (the default) is an `attachments`
│   │                        folder next to each note, as Obsidian's "In subfolder under current
│   │                        folder"; `./` the note's own folder; a plain path is from the root.
│   │                        The old default `attachments` (one folder at the root) reads as
│   │                        `./attachments`; files already saved don't move.
│   │                        `"dailyNoteFolder"`, `"dailyNoteFormat"`: a day's note; the format takes
│   │                        `YYYY`, `MM`, `DD`, `dddd` (Monday), `ddd` (Mon), and a `/` makes folders.
│   │                        `"writingGuide": false`: no writing guide in this vault (missing: there is one).
│   ├── bookmarks.json       the pinned notes
│   ├── themes.json          themes imported into the vault (Themes, below); their fonts in fonts/
│   ├── appearance.json      the look picked in Settings › Appearance (Appearance, below)
│   └── subscriptions.json   calendars subscribed to by link (Subscriptions, below)
├── .agents/skills/note-duo/ SKILL.md: how to write files for the app (The writing guide, below)
├── .trash/                  deleted files (Obsidian-compatible "move to .trash"; Trash, below)
│   └── .noteduo-trash.json  where each of them was
└── .git/                    git vaults only: a normal git repository, plus
    └── noteduo/             per-device, never synced:
        ├── settings.json    this device's sync settings (remote, branch, account id, author, device name, timing)
        ├── scan-key.json    what git's index was last read with (rebuilt when missing)
        └── checkout.json    journal while a merge is being written (finished on next launch)
```

### Git vaults
- The folder is an ordinary git working copy (objects, packs v2 + idx v2, refs, packed-refs,
  `shallow`), readable by desktop git. `.git/config` names `origin` and the branch.
- Ignored even without a `.gitignore`: `.DS_Store`, `.trash/`, `.obsidian/workspace*.json`,
  `.obsidian/cache`. The repo's own `.gitignore` files apply too. `.noteduo/` is synced.
- Commits: `"<device>: edited A, B and 2 more"` + a blank line + `Device: <device>` trailer
  (shown in history and in conflict copy names). Merges: `"<device>: merged changes from <other>"`.
- Conflict copies sit next to the note: `Name (conflict, <device>, yyyy-MM-dd HH.mm).ext`
  (`ConflictCopy`). They are ordinary files, so they sync and Obsidian shows them; the app
  lists them as conflicts until resolved (resolving trashes the copy). No conflict markers
  are ever written into notes.
- A big upload on its way: `refs/noteduo/upload/<8 hex digits>` **on the remote**, a
  commit whose one flat folder names by id the files and folders that have arrived; deleted when the
  branch has moved. Other git clients don't fetch it. Safe to delete by hand: that upload starts again.
- The history before a file too big for GitHub was left out: `refs/noteduo/before-leaving-out-<date>`.
- Backups before "Reset to Remote": `refs/noteduo/before-reset-<date>` and copies in
  `.trash/Before reset <date>/`.
- Tokens are never in the vault: Keychain (service `app.noteduo.git-token`) + the account
  list in `Application Support/git-accounts.json`.
- Empty folders: git can't store them, so each one is committed as `<folder>/.gitkeep` (an
  empty hidden file; never written on this device, checked out as a real file elsewhere).
- New paths are committed in composed Unicode (NFC), like desktop git on a Mac.
- Encrypted vaults, git and local: [ENCRYPTION.md](ENCRYPTION.md).

Not in the vault (the app's own folder, never synced): the search index (`indexes/<id>.sqlite`), `git-accounts.json`,
the device's preferences, caches.

## The writing guide (`.agents/skills/note-duo/SKILL.md`)

A short text for programs that write files in the vault's folder: a working example of a note, flashcards, a board, the to-do
list, events and a canvas, and what to leave alone. The folder and the properties at its top (`name`, `description`,
`metadata`) follow the [open format](https://agentskills.io/specification) such programs look for by themselves. The folder is hidden, so
neither the app nor Obsidian lists it.

- **Written** when a vault that can be edited is opened: when the file is missing, or when it is an earlier version's text, byte for
  byte. `WritingGuide.versions` in `packages/vault` has the SHA-256 of every version (`\r\n` counts as `\n`).
- **Left alone** when its hash isn't known: somebody changed it or wrote their own, or a newer app did. So an older app never puts an older
  guide back.
- **Off** (Settings › Vault › Writing Guide, `writingGuide` in `vault.json`): the app's own text is deleted, with the folders that leaves
  empty. A changed file stays.
- **Links**: when any part of the path is a link or isn't what it should be, nothing is written or deleted.
- **Synced** as any file. Added or changed on two devices at once: a text the app doesn't know wins over one it knows, else the later
  version. Two unknown texts merge as notes do.
- **Encrypted** as any file. In an encrypted local vault only the app can read it, as with the notes.

## Trash (`.trash/`)

Deleting a file or folder moves it, whole, to `.trash/<name>`, as Obsidian does with "Move to Obsidian
trash": flat, under its own name, with a number at its end when that name is taken there (`Note 1.md`).
The app deletes from it only when asked to (Empty Trash, which names how many go for good and asks
first); hidden files in it stay. What Obsidian or another app puts there shows in the app's Trash too.

`.trash/.noteduo-trash.json` remembers where each item was, by its name in the trash. It sits in the trash
because it belongs to it: a git vault doesn't sync `.trash/`, so each device remembers its own. In an
encrypted local vault it is encrypted like every file.

```json
{
  "version": 1,
  "items": {
    "Packing.md": {
      "from": "Travel/Packing.md",
      "deleted": "2026-12-22T09:41:00.000Z",
      "modified": "2026-12-01T18:20:11.000Z"
    },
    "Spring trip": { "from": "Travel/Spring trip", "deleted": "2026-12-15T10:00:00.000Z" }
  }
}
```

- `from`: its path in the vault. `deleted`: when (UTC). `modified`: a file's modification date as it was
  deleted; a file there with another date (over two seconds apart) isn't the one remembered, and its place
  counts as unknown. A folder has no `modified`.
- Put Back moves it to `from`, making the folders that are gone again; never over anything: a name taken
  since gets a number (`Packing 1.md`). Without a place (deleted by another app, the record gone or not
  JSON, `from` hidden or outside the vault, a file where its folder was) it goes to the vault's root.
- An entry whose item is no longer in the trash is dropped the next time the file is written.

## Folder looks (`.noteduo-folder.json`)

A folder customized in the app (its icon, its colour) holds
a hidden file named `.noteduo-folder.json`, so the look travels with the folder wherever it is
renamed or moved (Finder, Obsidian, another device through sync). Obsidian doesn't show dot
files. Pretty-printed JSON, keys sorted (as `.noteduo/*.json`):

```json
{
  "color" : "blue",
  "icon" : "book-open",
  "version" : 1
}
```

- `version`: 1. A file with a higher version is shown as far as it is understood and kept.
- `icon` (optional): a Lucide icon's name as on lucide.dev (`book-open`, `folder-heart`); an
  unknown name shows the plain folder icon.
- `color` (optional): one of the app's named colours (`red`, `orange`, `yellow`, `green`,
  `teal`, `cyan`, `blue`, `purple`, `gray`: each with a light and a dark shade), or any colour
  as `#RRGGBB`. Anything else: the default colour.
- Other keys are kept as they are when the app writes the file. Resetting the look deletes
  the file (when it holds nothing else).
- Not a note: never listed, indexed or searched. It syncs, and is encrypted in an encrypted
  vault, like any other file. The vault's root has none.

## Appearance (`.noteduo/appearance.json`)

The look picked in Settings › Appearance. Every device that opens the
vault shows it; a vault without the file shows the default look, never another vault's;
the device's last look shows only before a vault opens and while its file is read. Written only
when the look is changed in the app (never on its own when a vault opens). Pretty-printed JSON, keys
sorted (as `.noteduo/*.json`):

```json
{
  "accent" : "custom",
  "accentColor" : "#0EA5E9",
  "contrast" : "high",
  "custom" : {
    "dark" : { "callout.warning" : "#FBBF24" },
    "fonts" : { "note" : "Lora" },
    "text" : { "lineHeight" : 1.8 }
  },
  "mode" : "system",
  "theme" : "builtin:manuscript",
  "version" : 2
}
```

- `version`: 2 (1 had only `mode`, `base` and `accent`; read the same). A file with a higher
  version is shown as far as it is understood and kept.
- `mode`: `system`, `light` or `dark`.
- `theme`: the theme the look starts from: absent or `default` for the app's own (Duo),
  `builtin:<id>` for one that comes with the app (`manuscript`, `greenhouse`, `fjord`, `plum`,
  `typewriter`, `dusk`, `cyberpunk`), `vault:<id>` for one imported into this vault
  ([Themes](#themes-noteduothemesjson-and-theme-files)). One that can't be found (a built-in the
  app no longer has: `modern-minimal`, `vintage-paper`, `ocean-breeze`, `kodama-grove`,
  `cosmic-night`) is the default; the file keeps its id until another is picked.
- `base`: in older files, the default theme's greys (`neutral`, `zinc` …): not read any more, and
  left in the file.
- `accent`: `base` (the theme's own), `red`, `rose`, `orange`, `green`, `blue`,
  `yellow`, `violet`, or `custom` with `accentColor` (`#RRGGBB`): the primary, its text the
  best that can be read on it. A named one has a shade for each mode, a custom one is the same in both.
- `contrast`: `soft` or `high`: how far text and lines stand from the page. Absent is the
  normal one (an app from before it leaves it alone).
- `noteText`: `sans` (the theme's note font, `fonts.note`) or `serif` (its serif,
  `fonts.serif`), from before a note font was picked by name: still read. `sans` is left out.
- `custom`: what the user changed on top (the Appearance panel's colours, corners, fonts and
  text): a partial [theme document](#the-theme-document), each value over the theme's.
- `kept` (optional): the changes made on themes not in use, so they come back with
  their theme: a theme's id (as in `theme`) → its `accent`, `accentColor` and `custom` as above.
  The note text's sizes (`custom.text`) aren't in it: they stay across themes.
- A missing or unknown value: that option's default. `theme`, `accentColor` and `custom` at
  their default are left out (a reset takes them out of the file).
- The size of controls and text (Default, Touch, Desktop) is not here: it belongs to the
  device (a touch screen or a mouse), kept in the app's preferences, as are haptics.
- Other keys are kept as they are when the app writes the file. A picked (read-only) folder's
  file is shown, never written: a change there is only the device's.

## Themes (`.noteduo/themes.json`) and theme files

Themes imported into a vault, so every device that opens it can pick them:

```json
{
  "themes" : {
    "sunset" : { "format" : "noteduo-theme", "name" : "Sunset", "version" : 1, … }
  },
  "version" : 1
}
```

Each id (lowercase letters, digits and `-`, from the name) holds a whole theme document; a
rename changes only its `name`. A theme's menu (Appearance) exports a theme (or the look
on screen) as one document, everything filled in, to `<Name>.theme.json`. Add reads such a document from
a file, pasted, or from an `https://` address serving it (downloaded once, at the import).

A font a theme names that the app doesn't bundle is downloaded from Google Fonts at the import
into the vault's `.noteduo/fonts/` (`<Family>-<weight>.ttf`, weights 400 to 700 as the family
has them), so every device that opens the vault draws it, unless it is a system font (`Georgia`, `Courier New`, `Menlo`). A
family that can't be downloaded draws in the bundled font of its kind (the default's).
Obsidian doesn't show `.noteduo/`.

### The theme document

```json
{
  "border" : 1,
  "dark" : { "background" : "#2D2621", "foreground" : "#ECE5D8", … },
  "darkShadow" : { "blur" : 8, "color" : "#000000", "opacity" : 0.3, "spread" : -1, "x" : 0, "y" : 2 },
  "fonts" : { "app" : "Libre Baskerville", "code" : "IBM Plex Mono", "note" : "Libre Baskerville", "serif" : "Lora" },
  "format" : "noteduo-theme",
  "light" : { "background" : "#F5F1E6", "callout.note" : "#2563EB", "canvas.1" : "#DC2626", … },
  "name" : "Vintage Paper",
  "radius" : 0.4,
  "shadow" : { "blur" : 8, "color" : "#000000", "opacity" : 0.12, "spread" : -1, "x" : 0, "y" : 2 },
  "source" : "https://example.com/vintage-paper.theme.json",
  "spacing" : 4,
  "text" : { "headingColor" : "text", "headingSize" : 1, "headingWeight" : 700, "lineHeight" : 1.6, "size" : 1 },
  "tracking" : 0,
  "version" : 1
}
```

- `format` `noteduo-theme`, `version` 1 (a higher one is read as far as it is understood).
  `name`: shown in the list. `source`: where it came from, if anywhere.
- `light`, `dark`: colours as `#RRGGBB` (or `#RRGGBBAA`). The app's, shadcn/ui's names and
  where it uses them, each missing one taken from the one in brackets:
  `background`, `foreground` (the page, and as shadcn/ui's dialogs and sheets: dialogs,
  sheets and floating windows; tooltips are `foreground` on `background`, inverted, as
  shadcn/ui's); `card`, `cardForeground` (`foreground`: cards, Home's tiles, canvas cards);
  `popover`, `popoverForeground` (`card`, `cardForeground`: menus, the command palette,
  pickers' lists, toasts); `primary`, `primaryForeground`
  (buttons, switches, the selection); `secondary`, `secondaryForeground` (secondary buttons,
  badges); `muted`, `mutedForeground` (quiet surfaces, secondary text); `accent`,
  `accentForeground` (`secondary`, `secondaryForeground`: a hovered or picked row in menus
  and lists); `destructive`, `destructiveForeground`; `border`; `input` (`border`: text
  fields' and pickers' borders, checkboxes' and radios' edges, a switch's off track); `ring`
  (`primary`: the focus outline, a focused field's border); the side columns'
  (the sidebar, the inspector, a phone's drawer): `sidebar` (`background`),
  `sidebarForeground` (`foreground`), `sidebarPrimary`, `sidebarPrimaryForeground`
  (`primary`, `primaryForeground`), `sidebarAccent`, `sidebarAccentForeground` (the
  open file's row; left out: a tint of `sidebarPrimary` over the `sidebar`), `sidebarBorder` (`border`), `sidebarRing`
  (`ring`). The note's: `highlight` (behind `==text==`, with its alpha), `link`;
  callouts `callout.<type>` for Obsidian's 13 (`note`, `abstract`, `info`, `todo`, `tip`,
  `success`, `question`, `warning`, `failure`, `danger`, `bug`, `example`, `quote`; their
  aliases take their colour); canvas colours `canvas.1` … `canvas.6` (JSON Canvas' presets:
  the colour a card shows; the file keeps `"1"`…`"6"`, so Obsidian shows its own); chart
  colours `chart.1` … `chart.5` (a table's chart: its series, or a pie's slices, in turn). Code's (an older app skips them):
  `code.keyword`, `code.string`, `code.number`, `code.function`, `code.type`; its comments are
  the `mutedForeground`.
  **What a theme leaves out is worked out from what it sets** (`deriveTheme` in `packages/theme_files`), and
  what can't be read is moved in lightness until it can: when drawing, never in the file. So a
  quiet ground (`secondary`, `muted`, `accent`, `sidebarAccent`) that is a loud colour isn't used
  as one. A colour in `appearance.json`'s `custom` is drawn as it is.
  The app's frame, each missing one made from the theme's `primary` over its
  `background` (the tints opaque, the rest see-through): `tab` (a tab, 7 % of the primary,
  14 % dark), `activeTab` (the open tab and the page's bar, 16 %, 30 % dark), `idleTab` (the
  open tab and bar of the side not focused: the theme's `muted`, a grey), `tabEdge` (their outline, 45 %),
  `dropTarget` (behind a folder a row is dragged over: the primary at 15 %), `dropZone`,
  `dropZoneEdge` (where a dragged tab would land: the primary at 10 % and 50 %), `overlay`
  (behind dialogs and windows: black at 20 %, 48 % dark), `scrim` (beside a phone's drawer:
  black at 28 %), `shade` (where a page's sticky parts meet what scrolls under: black at
  13 %). The Terminal's sixteen colours (programs name them by number):
  `terminal.black`, `terminal.red`, `terminal.green`, `terminal.yellow`, `terminal.blue`,
  `terminal.magenta`, `terminal.cyan`, `terminal.white` and their `terminal.bright…`
  (`terminal.brightBlack` …); the default theme's are VS Code's terminal's for light and dark
  backgrounds. Its text and cursor are `foreground`, its page `background`.
- `radius`: the corners, times forui's (1: a field's 10 pt; 0 square);
  each size as shadcn/ui's, from R = 10 × radius: 2xs R − 6, xs R − 4, sm R − 2, md R, lg
  R + 4, xl R + 8, 2xl R + 12, 3xl R + 16 (none under 0); pills stay round.
  `border`: the width of borders in points. `shadow`: under raised things: `"none"` or its
  colour, opacity, blur, spread and offset in points; the sizes are made
  from it (2xs and xs at half the opacity, sm and md to xl with a second layer, 2xl at 2.5
  times): cards sm, menus and popovers md, dialogs lg, windows 2xl. No `shadow` (the app's
  own): Tailwind's `shadow-*` sizes. `darkShadow`: dark mode's, where it differs.
- `tracking`: the letter spacing of all text in em; titles (24 pt and up) and a note's headings tight (0.025 em less), as
  shadcn/ui's `tracking-tight`; code none. `spacing`: the spacing unit in points: the app's gaps and padding scale with it (4 is the app's own), over the Size
  option.
- `fonts`: `app` (the controls), `note` (a note's text and headings), `code` (code and
  tables' raw text), `serif` (the theme's serif: a note's text when `noteText` is
  Serif; the default theme's is `Source Serif 4`): one of the families the app bundles, one
  in the vault's `.noteduo/fonts/`, or `System` (the device's own). An unknown name, or a
  vault font not there: the default's. The terminal keeps JetBrains Mono (its colours are
  the theme's `terminal.*`). `darkFonts`: dark mode's, where
  they differ.
- `text`: the note's `size` (times the body size), `lineHeight`, `headingSize` (times the
  heading sizes), `headingWeight` (400…900), `headingColor` (`text` or `accent`).
- Any key may be missing (a partial document, as `custom` in `appearance.json`): its value is
  the default theme's.

## Notes (`.md`)

CommonMark + GFM (tables, task lists, strikethrough, autolinks) + Obsidian syntax: wikilinks,
embeds, callouts, `#tags`, `==highlight==`, `%% comments %%`, `$math$`, `^block-ids`,
footnotes, YAML frontmatter properties. Tasks use the Obsidian Tasks emoji syntax for dates
and priority (`📅 2026-11-10`, `⏫`). Reference links (`[text][label]` with `[label]: url`
elsewhere) are read, a definition over more than one line too (its destination or title on
the next line, as CommonMark allows; up to 20 lines). HTML entities (`&amp;`, `&copy;`,
`&#35;`) stand for their character, outside code.

Inline HTML: safe subset only — `br u sub sup kbd mark details summary span[style=color]`.
Other tags render as literal text.

### Flashcards (a deck is a note)

A deck of flashcards is an ordinary note marked in its properties:

```markdown
---
noteduo: flashcards
---

# Greetings

> [!question]- Hello
> Hola

> [!question]- Good morning
> Buenos días
```

- `noteduo:` names the kind of Note Duo note (a text property, any case; only `flashcards` so
  far). Obsidian shows it as a property, nothing else. A note without it is a note.
- A card is a **foldable callout at the top level** (its `>` first on the line): the fold mark
  `-` or `+` after `[!type]` makes it one. Its title is the front, its body (one level of `>`
  taken off) the back, both Markdown. Obsidian shows each card as a callout with the back
  folded away: a click opens it. Callouts that can't fold (`> [!info]`), and everything that
  isn't a callout, are the deck's text around the cards, not cards.
- The app writes new cards as `> [!question]- Front` with the back's lines quoted (`>` alone on
  a blank one) and a blank line between cards; an edited card keeps its type and fold mark.
  Any type works (`faq`, `tip`…).
- The nearest heading above a card is its section. A card added to a section goes right after the
  section's last card, a blank line around it; a new section is a heading at the note's end, as
  deep as the last card's, with its first card under it. A heading without cards is only text.
- What studying learns is written into the card itself, as its record line below.

#### A card's record: a comment among its lines

Every answer given while studying (Wrong, Almost, Right) moves the card's record
on; the app keeps it as the card's last quoted line, an HTML comment:

```markdown
> [!question]- Hello
> Hola
> <!--noteduo answers=wwar at=2026-12-17T14:02:11Z due=2026-12-19T14:02:11Z phase=review stability=2.3065 difficulty=6.4133-->
```

- The record is a quoted line (one `>`) of the card that is only `<!--noteduo …-->`; the last
  such line counts and none of them is part of the back. A card without one is new. The app
  writes it as the card's last line, changes it in place after each answer and takes it out on
  Forget My Answers; an edited card keeps it.
- Inside: `key=value` fields split by spaces, in any order; values have no spaces. Fields the app
  doesn't know are kept as they are. `answers`: the card's last 12 answers, oldest first, a
  letter each: `w` Wrong, `a` Almost, `r` Right. `at`: when the last one came (UTC, ISO 8601, to
  the second). Unknown letters are skipped.
- When the card is due again, from FSRS (the Free Spaced Repetition Scheduler,
  `package:fsrs`), moved on by every answer: `due` (UTC); `phase`: `learning` (new, or missed
  while new), `review` (known) or `relearning` (missed after it was known); `step`: the learning
  step it is on (only while learning or relearning); `stability`: days until it is 90% likely to
  be forgotten; `difficulty`: 1 (easy) to 10 (hard). Both rounded to four places. A record
  without `due` and `phase` is answered but not scheduled (a card answered in an
  early version): due now.
- Obsidian hides the comment in Reading view and in a folded callout in Live Preview; Source
  mode shows it. GitHub and other Markdown readers hide it too. The record follows the card: a
  deck moved, renamed or copied takes its records along, and so does a card moved by hand with
  its lines. A front edited by hand keeps its record (it is the card's line, not its name).
- The note is synced as any note: answers to different cards on two devices merge;
  the same card answered on both is a conflict like any other (a conflict copy).
- A note that can't be written (a read-only folder) keeps its answers while the deck is open.

#### `.noteduo/flashcards.json`: the old records

Earlier versions kept the records in this file, per deck (its note's path) and card (its
front, trimmed). The app now only reads it: a deck opened that has records there gets them
written into its cards that have none (one change, outside undo), and its records leave the
file; the file goes once it holds none. Its shape:

Every answer given while studying, per deck and card:

```json
{
  "version": 1,
  "decks": {
    "Spanish/Greetings.md": {
      "Hello": {
        "answers": "wwar",
        "at": "2026-12-17T14:02:11.000Z",
        "schedule": {
          "due": "2026-12-19T14:02:11.000Z",
          "phase": "review",
          "stability": 2.3065,
          "difficulty": 6.4133
        }
      },
      "Good morning": { "answers": "r", "at": "2026-12-17T14:03:40.000Z" }
    }
  }
}
```

- The fields are the record line's (`answers`, `at`, and `schedule` holding `due`, `phase`,
  `step`, `stability`, `difficulty`). Two cards with the same front shared a record: each gets
  a copy. A deck moved or renamed while the file still held it takes its records along.
- Two devices' copies merge card by card: the one answered last wins (`at`); a deck or card on
  one side only is kept. Sync does this, not "ours wins" as for the folder's other files.

### Kanban boards (Obsidian's Kanban plugin)

A board is a note in the Kanban plugin's own Markdown (mgmeyers' `obsidian-kanban` 2.0.x: its
parser and writer were read for this; the plugin is GPL-3.0, only its format is matched), so a
board opens as a board in Obsidian with the plugin and in Note Duo, and as plain tasks without
it:

````markdown
---

kanban-plugin: board

---

## To Do

- [ ] Write the spec
- [ ] A card over
    two lines ^card1


## Done

**Complete**
- [x] Set up the project


***

## Archive

- [x] An old card

%% kanban:settings
```
{"kanban-plugin":"board","lane-width":272}
```
%%
````

- **The mark**: the property `kanban-plugin` with `board` (the plugin writes it; `basic`, an
  older value, and `list`, `table`, its other views, are boards too).
- **Lanes**: each `## ` heading (level 2) after the frontmatter starts a lane; its title is the
  heading's text (`<br>` a line break). A title ending in ` (N)` sets the lane's most cards
  (`maxItems`), not shown in its name. A `**Complete**` line under the heading marks a lane whose
  cards are done.
- **Cards**: the task items of a lane, `- [ ] Text` (`- [x]` checked, any check mark kept).
  More lines of a card are indented by 4 spaces (or a tab); `<br>` inside reads as a line
  break. A block id (` ^id`) ends its last line (or its first) and is kept there. The text is Markdown (links,
  tags, the plugin's dates `@{2026-11-27}`, shown as written).
- **The archive**: a `***` line, then `## Archive`; its cards are archived ones. Not a lane.
- **Settings**: the plugin's `%% kanban:settings` comment at the end (one line of JSON in a
  fence) is kept byte for byte; the app reads `lane-width` (272 when unset) and
  `new-card-insertion-method` (`append`, the default, or `prepend`/`prepend-compact`: a new
  card goes first).
- Anything else (text before the first lane, between cards) is kept as it is and shown only in
  the text.
- **Edits** are slices of the text, as the plugin writes them: a new card `- [ ] Text` (its
  more lines indented 4 spaces) after the lane's last card (or under its heading and blank
  line); a moved card's lines cut and put where it goes (one edit); checked by its mark; a new
  lane `## Title` followed by blank lines, after the last lane (before the archive or the
  settings). A card moved into a lane marked Complete is checked, one moved out unchecked. An
  archived card goes under `## Archive` (after a `***` line, both made when missing). A new
  board from the app (Done marked Complete):
  `---\n\nkanban-plugin: board\n\n---\n\n## To Do\n\n\n\n## Doing\n\n\n\n## Done\n\n**Complete**\n\n\n`.

### Charts from tables (Obsidian Charts)

A table drawn as a chart is written in the Obsidian Charts plugin's "chart from a table" form (phibr0's
`obsidian-charts`, MIT; its renderer was read for this): the table stays plain Markdown and
holds the data; its block id follows it on a line of its own; a ```` ```chart ```` fence names
that id. Obsidian shows the table and, with the plugin, the chart under it; without the plugin
a short fence of settings. Note Duo draws the chart in the table's place.

````markdown
| Month | Sales |
| ----- | ----- |
| Jan   | 120   |
| Feb   | 90    |

^sales

```chart
type: bar
id: sales
layout: columns
beginAtZero: true
```
````

- **Found** as: a table outside a quote, then (blank lines between) a line that is only
  `^id`, then a closed ```` ```chart ```` fence whose `id:` is that id. The blank line before
  the id is Obsidian's rule for a structured block's id. A fence elsewhere, or one with its
  data inline (`labels:`, `series:`), stays a code block.
- **The data**: `layout: columns` (the plugin's default): the labels are the first column's
  cells, each further column a series named by its header; `layout: rows` the other way. A
  cell's label is its plain text (syntax gone, a link's display text); its value is the first
  number in it, read leniently (`1,234.5`, `1.234,5`, `12 %`, `$5`; none: a gap).
- **Settings read** (the plugin's keys, flat `key: value` lines; others and nested YAML are
  kept, not read): `type` (`bar`, `line`, `pie`, `doughnut`; others drawn as bars),
  `indexAxis: y` (bars across), `fill: true` (a line's area), `tension` (above 0: a smooth
  line), `beginAtZero`, `labelColors: true` (a colour per label: pies and doughnuts),
  `legend: false`.
- **Made** from a table of two columns: after the table, a blank line, `^id` (the table's own
  when it has one; else six random letters and digits, as "Copy Link to Block"), a blank line
  and `type: bar`, `id`, `layout: columns`, `beginAtZero: true`, then a blank line before any
  text under it. **Settings changed** one line each: a line replaced, added before the closing
  marker, or taken out. **Taken away**: the fence and the blank lines before it go; the `^id`
  stays (a link may name it).

### The to-do list (`To-do.md`)

The To-do screen's lists and the calendar's to-dos: one note at the
vault's root, `To-do.md`, in plain Markdown that Obsidian shows as a checklist and the Tasks
plugin reads as tasks:

```markdown
## Inbox

- [ ] Call the bank 📅 2026-12-04 ⏫
- [ ] Book the dentist

## Groceries

- [ ] Milk
- [x] Bread ✅ 2026-11-28
- [ ] Pick up the parcel 📅 2026-12-01
    Ask at the desk, ticket 4471
    📍 Mill Street 12, Springfield
    https://track.example.com/4471
```

- **Lists**: each `## ` heading is a list, named by its text. The note is read with the Kanban
  board's code (above) without being a board (no `kanban-plugin` mark: Obsidian shows a note).
  Text before the first list, between to-dos, and any other heading are kept as they are and
  shown only in the text; a `***` line with `## Archive` is the Kanban archive, not a list.
- **To-dos**: a list's task items, `- [ ] Text` (`- [x]` done; any other check mark is kept
  and reads as done). The end of the first line holds the Tasks plugin's fields (its emoji
  format, as in any note): `📅 YYYY-MM-DD` the day it is due; a priority (`🔺` highest, `⏫`
  high, `🔼` medium, `🔽` low, `⏬` lowest; the app's flag writes `⏫`, its Urgent `🔺`, and any
  priority above normal shows flagged); `✅ YYYY-MM-DD` the day it was ticked;
  `⏰ YYYY-MM-DD HH:mm` when to be reminded, as Obsidian's Reminder plugin writes it beside the
  Tasks plugin (a local time with no zone; no time: the morning's). **`⏰` goes right after the
  words, before the Tasks fields, the day next to it**: the Tasks plugin reads its fields from
  the line's end and stops at one it doesn't know. Other fields (`⏳` scheduled,
  `🛫` start, `🔁` repeat, `➕` created, `❌` cancelled) are kept as written, not used yet.
- **More lines** (indented 4 spaces, as a Kanban card's): a line starting with `📍 ` is the
  to-do's place, a line that is only a link (`https://…`) its link, the others its notes, in
  order. Obsidian shows them under the to-do.
- **Late**: a to-do not done whose day has gone by shows on today too (Upcoming's Late, the
  calendar's Expired); its date is not rewritten.
- **Edits** are slices of the text, as the board's: ticking writes the mark and adds
  ` ✅ <today>` at the first line's end (unticking takes it out); a new day replaces `📅 …` or
  is added at the end (no day: taken out); a new name keeps the fields after the words; a new
  to-do `- [ ] Text[ ⏫][ 📅 day]` (with a reminder `- [ ] Text ⏰ day time[ 📅 day][ ⏫]`) goes
  after its list's last one; a reminder set on an older one goes after its words (a priority
  between them and the day moves behind the day); moving to another list cuts
  its lines and puts them after that list's last; a new list `## Name` goes after the last
  list. A to-do entered without a list goes to the first list. A vault without `To-do.md` gets
  it with its first to-do: `## Inbox\n\n- [ ] Text\n`.
- Only this note's to-dos show, not the tasks in other notes.

### Events (`Events/`)

The calendar's events: a note per event in the "Full Note" calendar
format of Obsidian's Full Calendar plugin (`obsidian-full-calendar`, MIT, archived in 2026; its
source was read for this), so the same folders show as calendars in Obsidian with that plugin,
and as notes with properties without it.

```markdown
---
title: Dentist
allDay: false
type: single
date: 2026-11-28
startTime: 09:30
endTime: 10:15
location: Mill Street 12, Springfield
reminder: 30
---

Bring the X-rays.
```

- **Calendars**: each folder in `Events/` is a calendar named by the folder (`Events/Work/`,
  `Events/Personal/`); notes right in `Events/` make a calendar named Events. Only a folder's
  own notes are events (the plugin reads one folder per calendar; deeper folders' notes are
  only notes). A calendar's colour is its folder's look (`.noteduo-folder.json`, above), blue
  when it has none. A new calendar is a new folder, its look written with the colour picked.
- **The note's name**, as the plugin names it: `2026-11-28 Dentist.md` for one event,
  `(Every M,W) Gym.md` for a `recurring` one, `(Every 2 weeks on Tuesday) Standup.md` for an
  `rrule` one (the rule in words). Characters a file name can't hold are left out of it (the
  title keeps them); a name already taken gets ` 2`; a long one is cut at 120 characters.
  Changing the title, the day or the repeat renames the note, as the plugin does, and links
  to it are updated (a single's `series:` too); other changes keep a name the user gave it.
- **Properties** (YAML frontmatter):
  - `title`: the event's name. Missing: the note's name without its date or `(Every …)`.
  - `allDay`: `true` or `false` (missing: false).
  - `type`: `single` (missing: single), `recurring` or `rrule`.
  - `date` (`YYYY-MM-DD`): a single event's day.
  - `startTime`, `endTime` (`HH:mm`, 24 hours): local times with no time zone, as the plugin
    keeps them; only on events that aren't all day. No `endTime`: an hour long.
  - `endDate` (`YYYY-MM-DD`, single events): for one over days, written only then (the plugin
    may write `endDate: null`: none). **All day, it is the day after the last day**, as the
    plugin passes it to FullCalendar, whose ends are exclusive: 1–3 December is
    `date: 2026-12-01`, `endDate: 2026-12-04`. Timed, it is the day the end falls on:
    `date: 2026-12-01`, `startTime: 22:00`, `endDate: 2026-12-02`, `endTime: 01:30`.
  - **Repeating, `type: recurring`**: `daysOfWeek`, a list of the letters `U M T W R F S`
    (Sunday to Saturday: `U` Sunday, `R` Thursday); `startRecur` (`YYYY-MM-DD`, the first
    day); `endRecur`, **the day after the last** (exclusive, as FullCalendar's; missing:
    forever). The app writes this type for every day (all seven letters), every weekday
    (`[M, T, W, R, F]`) and every week (the first day's letter).
  - **Repeating, `type: rrule`**: `startDate` (`YYYY-MM-DD`; with `startTime`, the first
    start); `rrule`, an RFC 5545 rule without `DTSTART` (`FREQ=WEEKLY;INTERVAL=2;BYDAY=TU`,
    `FREQ=MONTHLY;BYMONTHDAY=28`, `FREQ=YEARLY;BYMONTH=11;BYMONTHDAY=28`; `UNTIL=20270630`,
    the last day, inclusive as RFC 5545's); `skipDates`, a list of `YYYY-MM-DD`, the days left
    out (`[]` when none: the plugin needs the key). The app writes this type for every 2
    weeks, every month and every year, and for any repeat with a day left out: `recurring`
    can't leave days out, so the first one rewrites its keys as the same rule in `rrule`.
  - **This time only**: a day of a series changed on its own is added to the series'
    `skipDates` and becomes a single event's note of its own with `series: "[[<the series'
    note>]]"`, so it keeps the series' colour and "all days" changes reach it.
    A day deleted on its own is only added to `skipDates`.
  - The app's own keys (the plugin drops them when it reads and keeps them when it edits;
    Obsidian shows them as properties): `color` (a named colour or `#RRGGBB`, as a folder
    look's: the event's own, on a series every day's, instead of its calendar's); `location`;
    `link` (a call's or an invitation's address); `reminder` (minutes before the start, a
    number; of an event all day, whole days before it, `1440` the day before, told in the
    morning); `urgency` (`urgent`, `normal`, `quiet` or `off`: how its notification comes,
    instead of its calendar's way; another value reads as none); `series` (above).
  - `completed` (the plugin's events that are tasks: a date, `false` or `null`) is kept; the
    app shows such a note as an event (its to-dos are `To-do.md`'s).
- **The text** after the frontmatter is the event's notes.
- **Reading**: a note in a calendar's folder is an event when its frontmatter has `date`
  (`single`), `daysOfWeek` (`recurring`) or `startDate` and `rrule` (`rrule`); other notes
  there are only notes. A value that can't be read leaves that event out and its note alone.
- **Edits** change only the keys that changed (a slice of the frontmatter, every other line
  byte for byte, as the plugin's edits). A new event's keys go in the order of the list above
  (`title`, `allDay`, `type`, then its days and times, then the app's own), each written as
  the plugin writes it: dates and times unquoted, `true`/`false`, lists in brackets
  (`daysOfWeek: [M, W]`); a title is quoted only when YAML needs it (`: `, a leading symbol).
  Deleting an event moves its note to the trash, as any note's.
- **On the device, not in the vault**: which calendars and to-do lists are
  hidden, the holidays' country and region (the device's region at first), the screen and
  the view last open, To-do's Show Done; the notifications' settings (on or off, the morning's
  time, how each calendar notifies). The holidays are a table in the app,
  never in the vault.

### Subscriptions (`.noteduo/subscriptions.json`)

Calendars subscribed to by link: an iCalendar feed (RFC 5545,
`webcal://` or `https://`, a university's timetable, a calendar's "secret address in iCal
format"), read-only. The list travels with the vault, so every device that opens it has the
same subscriptions; **the events never do**: each device fetches the feed and keeps it in the
app's own storage. Pretty-printed JSON, keys sorted (as `.noteduo/*.json`):

```json
{
  "calendars" : [
    {
      "color" : "orange",
      "id" : "q8f3k2",
      "name" : "University",
      "url" : "webcal://example.edu/timetable.ics"
    }
  ],
  "version" : 1
}
```

- `version`: 1. A file with a higher version is shown as far as it is understood and kept.
- `calendars`, in the sidebar's order: `id`, a short random name of `[a-z0-9]` that names the
  calendar on every device (the calendar's id is `feed:<id>`: what a device keeps hidden, its
  copy of the feed); `url` as it was pasted (`webcal://` is fetched over https); `name`, the
  one given when subscribing (else the feed's `X-WR-CALNAME`, else the link's host); `color`
  (a named colour or `#RRGGBB`, as a folder look's). An entry without `id` or `url` is left
  out and kept.
- **The link may be a secret** (Google's and iCloud's private addresses read the whole
  calendar): anyone who can read the vault can read that calendar. An encrypted vault keeps
  it encrypted, as any file.
- **Reading a feed**: each `VEVENT` an event, its times on the device's clock (a `TZID`'s
  zone, IANA's or Windows', or UTC; a time with neither as written); all-day `DTEND`
  exclusive; `RRULE` with `EXDATE`s; a `RECURRENCE-ID` a day of its series changed on its own;
  `STATUS:CANCELLED` left out. Alarms, attendees and to-dos (`VTODO`) are not read.
- **On the device, not in the vault**: the feed's last copy (`<support>/feeds/<id>.ics`) and
  when it was fetched; which subscriptions are hidden (as any calendar).

## Drawings (`.svg`)

An SVG is shown as a picture. Early versions of the app saved drawings as SVG files with a picture of the ink inside. Those still
show, but can't be edited. New drawings are made on canvases.

## Canvas pages (`.canvas`)

JSON Canvas 1.0 (jsoncanvas.org) — the format Obsidian Canvas uses: `text`, `file` (with
optional `subpath` `#Heading`), `link` and `group` nodes (label, `background`,
`backgroundStyle` cover/ratio/repeat), edges with sides, ends, color and label.
Unknown keys and node types are preserved on round-trip.

- **Ink** (full description in `CANVAS.md` §4): each drawing is a standard
  `group` node labelled "Drawing" with one extra field, `"noteduo": {"ink": {"v": 1, "x", "y",
  "w", "h", "strokes": [{"t", "c", "s", "p"}]}}` — plain JSON, points as integer deltas in
  tenths of a point. Obsidian shows the group frame and keeps the field. Git sync merges it
  stroke by stroke.
- **Handwriting's text** (`CANVAS.md` §4 "Drawings"): a
  drawing's `noteduo.ink` may hold `"text"` (the writing read from its strokes) and `"textOf"`
  (a hash of the strokes it was read from), so every device searches handwriting.
- **Recordings** (`CANVAS.md` §4 "Recordings"): audio
  recorded on a canvas is a `Recording <yyyyMMddHHmmss>.m4a` file in the attachment folder,
  shown as a standard `file` node; strokes written meanwhile carry `"rec"` (that node's id)
  and `"at"` (milliseconds into it), a text card typed meanwhile `"noteduo": {"rec", "at"}`.
- **Paper** (full description in `CANVAS.md` §4): a
  canvas made of pages has one `group` node labelled "Pages" whose frame is the stack of pages,
  with one extra field, `"noteduo": {"pages": {"v": 1, "size": "a4", "w": 595, "h": 842,
  "style": "lined", "tone": "cream"}}` (`"style": "image"` adds `"image": "<vault path>"`). Not the top-level key: Obsidian drops top-level keys
  it doesn't know when it saves a canvas, and keeps a node's.
  *Older pages*: ink written by early versions sits under a top-level `noteduo` key
  (`"ink": {"version": 1, "encoding": "base64+zlib", …}`, plus `background`/`paper` for the
  page look). The current app keeps that key in the file untouched but does not show or
  convert it.

## Versioning

- `formatVersion` in `.noteduo/vault.json` is the vault's version, now 1. `migrateConfig` in `packages/vault` upgrades older ones.
  A vault with a higher number isn't opened.
- Ink, paper, themes, folder looks and the other files the app defines have a version of their own, described with each.
