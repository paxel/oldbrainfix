# Covered text is two bars of the Markdown subset

Amends ADR 0033 and ADR 0059. A formatted text can hold covered text (obf-1190, #514): words that stay covered on the screen until they are tapped, such as a password kept in a Note, out of sight of someone looking over the person's shoulder. It is written `||secret||` (Q28), as Discord writes a spoiler. Both apps and both cores read, show and edit it alike, in the same version; as for every format, the marks are characters of the text and nothing else is stored (ADR 0033).

## In the text

- Covered text is a run of exactly two `|` on both sides, `||secret||`, by the flanking rules of `*`, as underline is two `+` and a highlight two `=` (ADR 0059). A run of one `|` or of three or more is text, and so is a pair that does not flank, as in `a || b`.
- It holds any format of a line, links, spans, highlights and doodles' spans included, and bold, italic, strike-through, underline, a bracketed span, a highlight, a doodle's span and a link's label hold it. It is a part of its own (`MarkdownSpanKind.covered`, `SpanKind::Covered`), its words its children; it has no field beside them.
- Like every format it is not read in code, a code block or an image's line, and `\|` writes a bar that is no mark.

## Tables

A `|` is a table's cell separator (ADR 0033). A line of a table is split into its cells first, at every `|` without a `\` before it, before any cell is read for formats, as GFM does; so two bars in a row always end a cell and start an empty one, and a cell never holds a pair of `||` unescaped. Covered text is therefore not read in a table: a row holding `||x||` reads as the cells it always did, a `\|\|x\|\|` in a cell shows `||x||` as written, and a line right under a table, which is a row of it until a line that is no row, such as a blank line, a heading or an item, shows `||x||` as cells too. No table that reads today reads differently.

Putting covered text on, the format bar leaves the lines of a table as they are, at a cursor and in a selection, as its `||` would split a cell there: `Markdown.toggle` (`markdown::toggle`) changes nothing on a table's line for `covered`, while the other formats still go into a cell as before. A cell edited on its own (`MarkdownTables.cell`, `table::cell`) is no place for it either: its source is written back with every `|` escaped, so `||x||` typed there shows as written.

## Reading

Covered text is hidden on the screen only, wherever the text shows: the Note, its card, the preview, the reading view and the editor (Q25, Q26). Where the formatted text is drawn, that is the apps' drawing, not the cores': a tap uncovers it, in the editor it stays readable and editable until the cursor leaves it, and it is covered again on a second tap, on leaving the page or when the app goes into the background, whichever comes first (Q27). Where a text shows as a plain string, which no tap uncovers, the cores cover it (below).

Search, Copy, Share, the AI and the sync take it as plain text (Q25). The visible text (`Markdown.plain`, `TextFormats.visible`) has its words without the marks, so search finds them and the AI's read tools (ADR 0051, ADR 0058) read them; nothing of it is a field, so the AI port has no tool for it. The HTML beside a formatted text (#129, obf-1175) writes it as its words in a `<span>` without attributes, not covered, its formats kept inside; nothing marks it as covered there, as a copy takes it as text. Tags, Boxes and web addresses in its words count as anywhere else. `Markdown.escape` writes every `|` as `\|` already, so a Transcript or Photo Text taken over never holds covered text.

## Texts the core builds for the screen

Where a text shows as a plain string, nothing uncovers it, so its covered text reads as `•••`, the same three dots for any words, so their length tells nothing either (`Markdown.coveredMask`, `markdown::COVERED_MASK`). The cores give that text, the same in both: `Markdown.screenText` (`markdown::screen_text`) reads a formatted text as `Markdown.plain` does, each covered text, the outermost of any inside each other, as the three dots; `TextFormats.screen` (`text_format::screen`) does so for a text in its format, a plain text and code as their visible text; and a Note's `screenText` (`screen_text`) is its text as it shows so.

- A Note's name where only its words fit, `Note.shownName` (`shown_name`), is its text as it shows so while that has any (obf-1049), and so are the alarms and Heads-ups built from it (`PlannedAlarm.text`, `PlannedHeadsUp.text`), which a lock screen and a notification show, the Agenda's rows, the Trash's and every other list that names a Note by it. A Note named by a Transcript or a Photo Text holds none, as they are never formatted.
- A calendar entry, `Note.calendarText` (`calendar_text`), reads so too: the system calendar shows it on the screen and on the lock screen, where nothing uncovers it, and the phone's calendar mirror only writes there, never reading an entry back into a Note. A calendar file that Export or Share writes takes the same text, as it is one more calendar's entry; the words stay in the Note.
- A search finding's context (`Finding.context`) is the line as it shows so: search still finds the words of covered text, as it takes the visible text (Q25), and the place it marks in the context is all three dots when it lies in covered text, beginning or ending there; a long line is cut around it as it shows, so the cut tells nothing of the words' length either. Where the place lies in the text (`start`, `end`, the line and the cell) is as before.
- Both apps' own plain strings of a text, a window's title, a sent item's lines, a home screen widget, take `TextFormats.screen` (`text_format::screen`) and `Note.shownName`; a text shown as written, such as a crash copy's name on the desktop, covers the marks with the words, which stays the desktop's.

Search, Copy, Share, the sync, an export to AXT or a Markdown folder, and the AI's read tools still take the visible text with the words (Q25).

## Editing

The format bars put it on and take it off with `Markdown.toggle` (`markdown::toggle`) and the kind `covered`, as bold and underline: at a cursor the covered text whose words hold the cursor loses its marks, else the word at the cursor gets them, and without a word `||||` goes in with the cursor in the middle; a selection is taken line by line without the spaces at its ends, and when every piece lies in covered text those lose their marks, else every other piece gets them. The closing `||` typed is a shortcut that makes a plain text formatted (`Markdown.shortcutAt`).

## Sync, copies and other apps

Covered text is part of the text, so it syncs, conflicts, is restored and travels in a Sent Item, a Pack, a Bundle, a Backup, a Markdown folder (ADR 0050) and the Markdown handed to another app with it, its words readable to anyone who reads the text as Markdown. Covering is a protection from looks at the screen, not encryption. A Device of 0.11 and other Markdown apps show the marks as written around the words; Discord and some chat apps show it as a spoiler.

## Considered Options

- A bracketed span, `[secret]{.covered}` (rejected: the ticket chose `||secret||`, which is short to type and what Discord, and people who know it, write).
- Covered text read inside a table's cells, written `\|\|x\|\|` there, as GFM takes a cell's escaped bars out before reading it (rejected for now: each core would read a mark of four characters in cells only, the format bar would have to write it differently in a cell, and a selection over several cells would break the row; a table keeps reading as it does).
- Ending a table at a line holding covered text (rejected: every table that reads today must read the same).
- The words hidden in the visible text as well, `•••` for search and the AI (rejected by the ticket, Q25: search and the AI find what the person wrote; covering is for the screen, and the cores' screen text does it there).
- A calendar entry with the words, as Share takes plain text (rejected: the system calendar and its reminders show the entry on the screen and the lock screen, where nothing uncovers it).
- Each app covering its own plain strings (rejected: alarms, Heads-ups, calendar entries and search findings are built in the cores, and the two apps covered alike only by copying the same rule).
- An attribute on the HTML's `<span>`, such as `class="spoiler"` (rejected: a copy takes it as plain text, and another app would draw it as nothing it knows).

## Consequences

- A formatted text holding a pair of `||` that flank reads as covered from obf-1190 on, such as `x||y and y||z` on one line or a line of Jira's table syntax, `||a||b||`; nothing of it is lost, and `\|` or a code span keeps it as written.
- A line typed right under a table is one of its rows, so `||secret||` there shows in cells and is not covered until a line that is no row, a blank line for one, separates it from the table.
- A half-typed table row, before its delimiter row is there, may read as covered text for a moment.
- Covering a word on the line above a delimiter row with as many cells as the line then has, `x` above `|---|---|---|`, makes that line a table's header row, its words shown in a cell; the format bar's edit does not look ahead for it.
- A plain text is never changed by it; putting it on is a format, so the editors make the text formatted first, as for any format (ADR 0033).
- The fixture `markdown.json` holds covered text and what is none, in tables too, each text as it shows (`screen`), and its toggles, a table's lines left as they are. `findings.json` holds places in covered text and their contexts, and `covered.json` formatted Notes with covered text and their name, calendar entry, alarm and Heads-up texts.
- A Note whose text holds covered text is named by the dots in a notification, an alarm, a calendar entry and a row from obf-1190 on; an entry the phone mirrored into the system calendar before is written again with them.

## Changes to earlier decisions

- ADR 0033: the subset grows by covered text; a table's lines are split into cells before they are read for it.
- ADR 0059: two bars join two `+` and two `=` as a mark read by the flanking rules of `*`.

## Logins (ADR 0064)

Amended by ADR 0064 (obf-1195): a Login keeps its password and one-time code in fields of its Note, not as covered text, so search and the AI never read them. A Login turned back into a Plain Note writes them into a formatted text as covered text, `pass: ||…||`, which this ADR then applies to as to any.
