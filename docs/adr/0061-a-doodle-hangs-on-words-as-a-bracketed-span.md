# A doodle hangs on words as a bracketed span

Amends ADR 0033 and ADR 0059. A formatted text can hold doodles (obf-1184, #508): an arrow from some words to others and a ring around some words. A doodle hangs on its words: when the text wraps otherwise, on another screen or at another window width, it goes with them (Q7). There is no free hand. Both apps and both cores read, show and edit doodles alike, in the same version (Q5). The text stays Markdown kept as written (ADR 0033): a doodle is characters of the text, nothing else is stored, and a text that holds none reads as before.

## In the text

A doodle hangs on the words of a bracketed span of ADR 0059 whose braces hold only the names of doodles, a doodle's span (`MarkdownSpanKind.doodle`, `SpanKind::Doodle`):

- `[words]{.ring}` is a ring around the words;
- `[words]{.from-1}` is the start of the arrow numbered 1, `[other words]{.to-1}` its end.

A number is 1 to 9999, written without a leading 0. The names follow ADR 0059's rules: each is `.` and the name, the names apart by spaces or tabs, spaces and tabs allowed inside the braces, matched byte for byte. A span may hold several names, each once, so one word can be ringed and start or end several arrows, `[Mama]{.ring .from-1 .to-2}`. Braces holding a doodle's name and a colour or a size, a name twice, a name in another case, `from-0`, `from-01` or a number of five digits make no span, and the whole shows as written. A doodle's span holds any format of a line, links and other spans included, and stands in any: in bold, a highlight, a bracketed span, a link's label, a heading, a quote, an item and a table's cell. Like any bracketed span it is not read in code, a code block, an image's line or after a `!`.

## Which doodles a text holds

`MarkdownDoodles.all` (`markdown::doodle::all`) lists the doodles in the order a walk of the lines from the top meets them, a span before the spans inside it: a ring at its span, an arrow at the later of its two ends. Each tells where it hangs (`MarkdownAnchor`, `markdown::doodle::Anchor`): its span from `[` to `}` with its line, and its words between `[` and `]`. The apps draw a ring around, and an arrow from and to, the laid-out characters of those words, so a doodle follows its words wherever the lines wrap; an arrow's ends may lie on different lines and in different cells of a table.

A doodle's span that shows nothing but spaces hangs nothing. Of each number the first span holding its start and the first holding its end are the arrow; both in one span are none, and so is a later span of the same name, as a copy pasted into the same text brings. An arrow one of whose ends is gone, deleted with its words, is none: its other span stays in the text and shows its words as they are. Nothing is dropped from the text for it; deleting its marks is one edit (below), and Undo or a restore brings the arrow back with its words.

## Reading

A doodle is drawing only. The visible text (`Markdown.plain`, `TextFormats.visible`) has the span's words and no marks, so search, previews, alarms and the AI's read tools (ADR 0051, ADR 0058) see the words alone; nothing of a doodle is a field, so the AI port has no tool for it. The HTML beside a formatted text (#129, obf-1175) writes a doodle's span as its words alone. Tags, Boxes and web addresses in its words count as anywhere else. `Markdown.escape` writes every `[` as `\[` already, so a Transcript or Photo Text taken over never holds a doodle.

## Editing

The editors put doodles on and take them off with the cores' edits, which change the text and nothing else:

- `MarkdownDoodles.ring` (`ring`) puts a ring around a selection or the word at the cursor.
- `MarkdownDoodles.arrow` (`arrow`) puts an arrow from one selection or word to another. It takes the lowest number no doodle's span of the text names, counting spans that hang nothing, so a new arrow never pairs with an end left over or pasted in.
- `MarkdownDoodles.remove` (`remove`) takes a doodle off, found again by its number or, a ring, by where its span starts: its name goes from the braces of each span it hangs on, and a span left with no name loses its marks, its words staying as they are.

A selection is taken without the spaces at its ends, within one line's content and one table cell. It may not cut a part, code, a web address, a tag or a Box, and it may not lie in a code block, an image or a table's delimiter row; otherwise nothing changes. Words that are already a doodle's span, its words or the whole span, get the new name in its braces, written anew as `{.name .name}`; any other words become a span of their own, `[words]{.ring}`.

The format bars' edits leave doodles in place: a format at a cursor in a doodle's words formats the word inside the span, a selection of the whole span puts the format around it, a colour or a size puts a span of its own inside it, `[[Mama]{.red}]{.ring}`, as the two kinds of span never share braces. A selection that cuts a doodle's span's marks breaks it as it breaks any bracketed span (ADR 0059), and the words show with the marks as written.

## Sync, copies and other apps

A doodle is part of the text, so it syncs, conflicts and is restored with it (ADR 0011, ADR 0018): two Devices that change a text at once make a Conflict as before, and the version picked keeps its doodles. Putting one on, or taking it off, is an edit of the text: in a Shared Area the author's and the Managers', as for adding a Box (ADR 0035). A Sent Item, a Pack, a Bundle, a Backup, a Markdown folder (ADR 0050) and the Markdown handed to another app (#129) carry the text with its doodles' spans. Another Markdown app shows the words with `[`, `]` and `{.ring}` around them, as ADR 0059's spans; Pandoc, Quarto and markdown-it's attributes read them as spans of that class.

A doodle hangs on words another person may have written; it is drawn over them and does nothing else: nothing is opened, fetched or kept for it, and its names come only from the fixed set above.

## Considered Options

- Invisible tag characters around the words, as a Box keeps its id (ADR 0035) (rejected: an anchor would sit inside Markdown's delimiters, so the flanking rules, the web addresses and code would each need a rule for it, the desktop's text renderer draws tag characters as replacement glyphs, and a mark deleted with a letter would take the doodle without a trace; the span is read by the parser that is already there, and a person reading the source sees what it is).
- Character offsets beside the text (rejected: every edit moves them, and a sync of two edits moves them twice).
- The list of doodles in a field of the Note or Section, the anchors in the text (rejected: a second Conflict unit beside the text, which a pick of one version would leave out of step, a field to carry in every file format and to judge by who wrote it, and a copy of the words would lose its doodle).
- The list in an invisible line at the end of the text, as the table's comment line (rejected: an Amend, an append or a paste puts text after it, a copy of some words leaves it behind, and every reader of the text would have to hide it).
- Pandoc's ids, `[word]{#a1}` (rejected: ADR 0059 makes an id no span, `{#a1}` reads as a Tag, and an arrow needs both ends named anyway).
- Doodle names in the braces of a coloured span, `[x]{.red .ring}` (rejected: taking the colour off unwraps the span with the doodle; two spans, one inside the other, keep each edit to its own).
- Ids drawn at random, as a Box's (rejected: the lowest free number is the same in both cores without the store, short to read, and a copy in the same text needs no id of its own to be harmless).
- Dropping a doodle's marks from the text when one of its words is deleted (rejected: the edit that deletes the words is the person's, and the marks left show the words as written; nothing is lost).
- Free hand drawing (rejected by the ticket: a stroke has no words to hang on, and its place would break with every wrap).

## Consequences

- A formatted text holding `[x]{.ring}`, `[x]{.from-1}` or `[x]{.to-1}` reads as a doodle from obf-1184 on; nothing of it is lost, and `\[` or a code span keeps it as written.
- A Device of an earlier version and other Markdown apps show the words with the marks as written around them.
- A plain text is never changed by doodles; putting one on is a format, so the editors make the text formatted first, as for any format (ADR 0033).
- The fixture `markdown.json` holds every text's doodles with where they hang, the rings and arrows put on and taken off, and the format bar's edits on words that hang doodles.

## Changes to earlier decisions

- ADR 0033: a bracketed span may be a doodle's span; its words are what the visible text, search and the HTML hold of it.
- ADR 0059: braces may hold the names of doodles instead of a colour and a size; they never hold both.
