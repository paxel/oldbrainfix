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

Covered text is hidden on the screen only, wherever the text shows: the Note, its card, the preview, the reading view and the editor (Q25, Q26). That is the apps' drawing, not the cores': a tap uncovers it, in the editor it stays readable and editable until the cursor leaves it, and it is covered again on a second tap, on leaving the page or when the app goes into the background, whichever comes first (Q27).

Search, Copy, Share, the AI and the sync take it as plain text (Q25). The visible text (`Markdown.plain`, `TextFormats.visible`) has its words without the marks, so search finds them and the AI's read tools (ADR 0051, ADR 0058) read them; nothing of it is a field, so the AI port has no tool for it. The HTML beside a formatted text (#129, obf-1175) writes it as its words in a `<span>` without attributes, not covered, its formats kept inside; nothing marks it as covered there, as a copy takes it as text. Tags, Boxes and web addresses in its words count as anywhere else. `Markdown.escape` writes every `|` as `\|` already, so a Transcript or Photo Text taken over never holds covered text.

## Editing

The format bars put it on and take it off with `Markdown.toggle` (`markdown::toggle`) and the kind `covered`, as bold and underline: at a cursor the covered text whose words hold the cursor loses its marks, else the word at the cursor gets them, and without a word `||||` goes in with the cursor in the middle; a selection is taken line by line without the spaces at its ends, and when every piece lies in covered text those lose their marks, else every other piece gets them. The closing `||` typed is a shortcut that makes a plain text formatted (`Markdown.shortcutAt`).

## Sync, copies and other apps

Covered text is part of the text, so it syncs, conflicts, is restored and travels in a Sent Item, a Pack, a Bundle, a Backup, a Markdown folder (ADR 0050) and the Markdown handed to another app with it, its words readable to anyone who reads the text as Markdown. Covering is a protection from looks at the screen, not encryption. A Device of 0.11 and other Markdown apps show the marks as written around the words; Discord and some chat apps show it as a spoiler.

## Considered Options

- A bracketed span, `[secret]{.covered}` (rejected: the ticket chose `||secret||`, which is short to type and what Discord, and people who know it, write).
- Covered text read inside a table's cells, written `\|\|x\|\|` there, as GFM takes a cell's escaped bars out before reading it (rejected for now: each core would read a mark of four characters in cells only, the format bar would have to write it differently in a cell, and a selection over several cells would break the row; a table keeps reading as it does).
- Ending a table at a line holding covered text (rejected: every table that reads today must read the same).
- The words hidden in the visible text as well, `•••` for search, previews and the AI (rejected by the ticket, Q25: search and the AI find what the person wrote; covering is for the screen).
- An attribute on the HTML's `<span>`, such as `class="spoiler"` (rejected: a copy takes it as plain text, and another app would draw it as nothing it knows).

## Consequences

- A formatted text holding a pair of `||` that flank reads as covered from obf-1190 on, such as `x||y and y||z` on one line or a line of Jira's table syntax, `||a||b||`; nothing of it is lost, and `\|` or a code span keeps it as written.
- A line typed right under a table is one of its rows, so `||secret||` there shows in cells and is not covered until a line that is no row, a blank line for one, separates it from the table.
- A half-typed table row, before its delimiter row is there, may read as covered text for a moment.
- Covering a word on the line above a delimiter row with as many cells as the line then has, `x` above `|---|---|---|`, makes that line a table's header row, its words shown in a cell; the format bar's edit does not look ahead for it.
- A plain text is never changed by it; putting it on is a format, so the editors make the text formatted first, as for any format (ADR 0033).
- The fixture `markdown.json` holds covered text and what is none, in tables too, and its toggles, a table's lines left as they are.

## Changes to earlier decisions

- ADR 0033: the subset grows by covered text; a table's lines are split into cells before they are read for it.
- ADR 0059: two bars join two `+` and two `=` as a mark read by the flanking rules of `*`.

## Logins (ADR 0064)

Amended by ADR 0064 (obf-1195): a Login keeps its password and one-time code in fields of its Note, not as covered text, so search and the AI never read them. A Login turned back into a Plain Note writes them into a formatted text as covered text, `pass: ||…||`, which this ADR then applies to as to any.
