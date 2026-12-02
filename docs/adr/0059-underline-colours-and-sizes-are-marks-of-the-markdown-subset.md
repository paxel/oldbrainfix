# Underline, colours and sizes are marks of the Markdown subset

Amends ADR 0033. Formatted text gets underline, a text colour and a font size (obf-1181, Q17 to Q19): the colours a fixed set of their own, readable as type on the card in the light and the dark theme, the sizes fixed steps from the text size of the Device. Both apps and both cores read, show and edit them alike, in the same version (Q5). The text stays Markdown kept as written (ADR 0033): the new marks are characters of the text, nothing else is stored, and a text that does not use them reads as before.

## The marks

- Underline is a run of exactly two `+` on both sides, `++text++`, by the flanking rules of `*`, as a run of exactly two `~` is strike-through. A run of one or of three or more `+` is text, and so is a pair that does not flank, as in `C++ and C++` or `a ++ b`.
- A colour and a size are a bracketed span, Pandoc's syntax: `[text]{.red}`, `[text]{.large}`, `[text]{.red .large}`. The `{` follows the `]` right away; inside the braces each name is a `.` and the name, the names apart by spaces or tabs, spaces and tabs allowed inside the braces. A span names one colour, one size, or one of each, the colour written first. Any other `{…}`, an unknown name, a name in another case, two colours, two sizes, an id, a key and value, or none, makes no span, so the whole shows as written. A `[` right after a `!` is no span, as it is no link.
- The colours are `red`, `orange`, `green`, `blue`, `purple` and `grey`; the sizes `small`, `large` and `x-large` (very large), the normal size having no name. The names are matched byte for byte (`MarkdownColour`, `MarkdownSize`, `markdown::Colour`, `markdown::Size`).

A span holds any format of a line, links included, and other spans; a link's label holds spans but no link, as before. `[x](u){.red}` is a link and the text `{.red}`. A span inside another shows its own colour and size, the innermost winning, and the size is a factor of the size the text has where it stands: in a heading, of the heading's. Underline and the span are parts of their own (`MarkdownSpanKind.underline` and `.styled`, `SpanKind::Underline` and `Styled`), the span's `colour` and `size` beside its children.

## Colours and sizes

The stored text holds only the name; the cores hold one shade per theme, the same in both, and each app draws the one of its theme. Each shade stands at least 4.5:1 (WCAG, as for text) from the ground, the question marks and the cards of its theme, the lowest of the three given:

| Name | Light | Dark |
|---|---|---|
| red | `#A31515`, 5.4:1 | `#FF9A9A`, 4.8:1 |
| orange | `#9A4000`, 4.7:1 | `#FFB74D`, 5.6:1 |
| green | `#1B5E20`, 5.4:1 | `#81C784`, 4.8:1 |
| blue | `#0D47A1`, 6.0:1 | `#90CAF9`, 5.6:1 |
| purple | `#7B1FA2`, 5.7:1 | `#DBA8E5`, 5.0:1 |
| grey | `#455A64`, 5.0:1 | `#B0BEC5`, 5.1:1 |

A size is a step from the text size of the Device, which a card and an editor already grow by: small 0.85, large 1.25, very large 1.5 times the size around it. The fixture `markdown.json` holds both tables, and a test in each core checks the contrast.

## Reading and editing

The visible text (`Markdown.plain`, `TextFormats.visible`) has the marks gone, so search, previews, alarms and the AI's read tools see the words only. `Markdown.escape` writes a `\` before a `+` next to another, as before a `~`, and every `[` already, so a Transcript taken over reads as itself. Tags and Boxes in a span count as anywhere else; a web address in a span is a link.

The HTML beside a formatted text (#129, obf-1175) writes underline as `<u>` and a span as `<span style="…">` holding `color:` the light shade and `font-size:` the step in `em`, for example `<span style="color:#a31515;font-size:1.25em">`. Both come only from the tables above, never from a character of the text, which may be another person's.

The format bars put them on with the cores' edits. Underline toggles as bold does (`Markdown.toggle`, `markdown::toggle`). A colour and a size are set, changed and taken off (`Markdown.colour` and `Markdown.size`, `markdown::colour` and `markdown::size`, null or `None` taking off): at a cursor the innermost span around it that has one changes, else a span whose `]{…}` holds the cursor gets it, else the word at the cursor, and without a word an empty span goes in with the cursor in it; a selection is taken line by line without the spaces at its ends, a piece that is a span, with or without its marks, changing that span, any other piece becoming a span, the spans within a piece losing theirs. Taking one off a piece that holds no span with it takes it off the innermost span around the piece, as a span is not split. A span left with neither loses its marks; a span is written anew as `{.colour .size}`. `Markdown.styleAt` (`markdown::style_at`) tells the colour and the size a selection shows. A closing `++` or `}` typed is a shortcut that makes a plain text formatted (`Markdown.shortcutAt`).

## Reserved for obf-1182

Highlights come next, in colours of their own: `==text==` a highlight in the first of them, `==text=={.name}` one in a named colour, the names to be set there. Today both read as text, and a span naming a highlight's colour is no span, so a text written by a later version shows as written here and nothing of it is lost.

## Considered Options

- Inline HTML, `<u>text</u>` and `<span style="color:…">` (rejected: ADR 0033 shows raw HTML as written and escapes it, and reading tags and CSS from a text another person wrote would be a second language with its own risks; GitHub drops `style` anyway, and the text would show tags in a Device that does not read them).
- Underline as Pandoc's `[text]{.underline}` (rejected: longer to type and to read than `++text++`, which markdown-it's insert plugin, Joplin and HedgeDoc show as underlined), as `__text__` (rejected: CommonMark's bold) or as `<ins>` (rejected: HTML, above).
- Free colours, `{color=#…}` or CSS names (rejected: a colour chosen on one theme may not read on the other; the set is fixed and each name has a shade per theme).
- Sizes in points or as heading-like lines (rejected: the steps follow the Device's text size, and a size belongs to words, not only to lines).
- An invisible mark, as ADR 0033 chose an HTML comment for a table's first column (rejected: a comment cannot hold words; ADR 0033 refused `{.headings}` as other apps show it as text, and here the words still read in any app, only `[`, `]` and `{.red}` showing, while Pandoc, Quarto and markdown-it's attributes read the span as one).
- Keeping unknown names as a span without that name (rejected: the source is never rewritten and a later name would be dropped by an edit; it shows as written instead).
- Splitting a span when its colour is taken off part of it (rejected for now: a span may hold formats that a split would cut; the whole span's colour goes, and nothing of the text).

## Consequences

- A formatted text holding a pair of `++` that flank, such as `++i; j++`, or `[x]{.red}` reads as underlined or coloured at this version; nothing of it is lost, and `\+` or a code span keeps it as written.
- Other Markdown apps and a Device of an earlier version show the marks as written around the words.
- A plain text is never changed by them; it becomes formatted when one is applied or typed, as for any format.
