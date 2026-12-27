/// The writing guide's text (`WritingGuide`). After changing it: raise its version here, and add the new
/// text's hash to `WritingGuide.versions`. A test reads every example with the app's own parsers.
const writingGuideText = r'''
---
name: note-duo
description: How to write files for the notes app Note Duo. Read it before adding or changing notes, canvases, boards, flashcards, calendar events or to-dos in this folder.
metadata:
  version: "1"
---

# Writing files for Note Duo

This folder is a vault: plain files that Note Duo and Obsidian both open.
Change only the lines you need. Leave everything else in a file as it is, also what you don't know.
The app shows a changed file by itself.
If the person has written instructions of their own in this folder, those come first.

## Leave alone

- `.git`, `.noteduo`, `.obsidian`, `.trash` and any file starting with `.noteduo`
- Comments that start with `<!--noteduo` (what studying a flashcard saved)
- `noteduo` fields in a canvas (drawings and pages)
- Files ending in `.pdf`, and everything in an `attachments` folder that a note still uses

## Notes

A note is a `.md` file in UTF-8. Its name is its title.
Names can't have `\ / : * ? " < > |` in them or start with a dot.
Markdown works as on GitHub, with Obsidian's additions.
Properties go at the very top, between two `---` lines.
Pictures and other files go in a folder called `attachments` next to the note.

`Trips/Lisbon.md`:

```markdown
---
tags: [travel, summer]
rating: 4
visited: 2027-05-14
---

# Lisbon

See [[Packing list]] and [[Packing list#Clothes|the clothes]]. #portugal

![[tram.jpg|300]]

> [!tip] Tram 28
> Go before nine.

- [ ] Book the hotel 📅 2027-04-02 ⏫
- [x] Buy the tickets ✅ 2027-03-20

| Day | Plan   |
| --- | ------ |
| Fri | Alfama |

Some ==marked text==, a formula $a^2 + b^2$ and a footnote.[^1]

[^1]: The footnote's text.
```

`📅` is the day a task is due, `✅` the day it was done, `⏫` means important. Dates are always `YYYY-MM-DD`.

## Flashcards

A deck is a note with the property `noteduo: flashcards`.
Each card is a callout with a `-` after its type. The first line is the front, the lines under it are the back.
Put an empty line between two cards. A heading starts a section.

`Spanish/Greetings.md`:

```markdown
---
noteduo: flashcards
---

# Greetings

> [!question]- Hello
> Hola

> [!question]- Good morning
> Buenos días
>
> Until about noon.
```

## Boards

A board is a note with the property `kanban-plugin: board`.
Each `##` heading is a column and each task under it a card.
More lines of a card are indented by four spaces.
A `**Complete**` line under a heading marks the column for finished cards.
If the file ends with a `%% kanban:settings` part, keep it.

`Garden.md`:

```markdown
---

kanban-plugin: board

---

## To Do

- [ ] Order seeds
- [ ] Fix the fence
    The part by the gate


## Doing

- [ ] Paint the bench


## Done

**Complete**
- [x] Clean the shed
```

## To-dos

The to-do list is one note at the top of the vault, `To-do.md`. Only tasks in this note show on the To-do page.
Each `##` heading is a list. Add a new to-do after the last one of its list.
The order in a line is: the words, `⏰` a reminder, `📅` the day, `⏫` important.
Lines under a to-do are indented by four spaces: `📍` a place, a link on its own, or notes.
To tick one off, write `[x]` and add `✅` with today's date at the end of the line.

`To-do.md`:

```markdown
## Inbox

- [ ] Call the bank ⏰ 2027-03-04 09:00 📅 2027-03-04 ⏫
- [ ] Pick up the parcel 📅 2027-03-05
    📍 Mill Street 12, Springfield
    https://example.com/parcel
    Ask at the desk

## Groceries

- [ ] Milk
- [x] Bread ✅ 2027-03-01
```

## Calendar events

Each event is a note in a folder of `Events`. The folder is the calendar, so `Events/Work` is the calendar Work.
Use the calendars that are there. The file's name is the date and the title.
Times are local, with 24 hours and no time zone. The text under the properties is the event's notes.

`Events/Personal/2027-03-12 Dentist.md`:

```markdown
---
title: Dentist
allDay: false
type: single
date: 2027-03-12
startTime: 09:30
endTime: 10:15
location: Mill Street 12, Springfield
reminder: 30
---

Bring the X-rays.
```

`reminder` is in minutes before the start. Leave out `location` and `reminder` when there are none.

An event of whole days has no times. `endDate` is the day after the last one, so this is 1 to 3 July.

`Events/Personal/2027-07-01 Lake.md`:

```markdown
---
title: Lake
allDay: true
type: single
date: 2027-07-01
endDate: 2027-07-04
---
```

One that repeats every week names its days with the letters `U M T W R F S`, from Sunday to Saturday.
`endRecur` is the day after the last one. Without it the event goes on for good.

`Events/Work/(Every M,R) Team call.md`:

```markdown
---
title: Team call
allDay: false
type: recurring
daysOfWeek: [M, R]
startRecur: 2027-03-01
endRecur: 2027-07-01
startTime: 14:00
endTime: 14:30
---
```

Other repeats use `type: rrule` with `startDate`, an iCalendar `rrule` and `skipDates`, the days left out.

`Events/Personal/(Every month on the 28th) Rent.md`:

```markdown
---
title: Rent
allDay: true
type: rrule
startDate: 2027-03-28
rrule: FREQ=MONTHLY;BYMONTHDAY=28
skipDates: []
---
```

## Canvases

A canvas is a `.canvas` file in the JSON Canvas 1.0 format (jsoncanvas.org).
Cards are `nodes` of the type `text`, `file`, `link` or `group`. Arrows are `edges`.
Every card and arrow needs an `id` of its own. Sizes are in points, and `y` grows downwards.
Leave at least 40 points between cards. A card 260 wide and 120 high holds about four short lines.
Colors are `"1"` to `"6"` (red, orange, yellow, green, cyan, purple) or `"#RRGGBB"`.
A group holds the cards that lie inside its frame. List it before them.
A `file` is the path from the top of the vault.

`Trips/Plan.canvas`:

```json
{
	"nodes":[
		{"id":"g1","type":"group","x":-40,"y":-60,"width":640,"height":220,"label":"Before the trip"},
		{"id":"a1","type":"text","text":"# Tickets\nFriday, back on **Monday**","x":0,"y":0,"width":260,"height":120,"color":"4"},
		{"id":"a2","type":"file","file":"Trips/Lisbon.md","x":320,"y":0,"width":240,"height":120},
		{"id":"a3","type":"link","url":"https://example.com/trams","x":0,"y":220,"width":400,"height":300}
	],
	"edges":[
		{"id":"e1","fromNode":"a1","fromSide":"right","toNode":"a2","toSide":"left","label":"then"}
	]
}
```
''';
