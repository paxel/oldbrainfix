# Long Notes read in pages, split alike in both cores

Reading a very long Note meant endless scrolling (obf-1240, #573, Q25 and Q27 b of 2026-12-06). A Plain Note's own text now reads in Reading pages of about 25 lines on the phone's detailed card and, on the desktop, where the Note dialog shows it as it reads (a formatted text not being edited, a text this Device may not change) and in a Note window's reading view, with Back, "Page 2 of 5" and Next under it. Both apps are to show the same page by the same number, so the split is logic of the cores, not of the screens.

## The rule

- **Lines.** A line is a line of the text as stored, split at `\n`, `\r\n` and a lone `\r` as `Markdown.lineAt` (`markdown::line_at`) counts them. It counts as one line per 70 characters begun, at least one, its characters counted in code points: a paragraph pasted as one line counts as the lines it wraps to on a screen of about that width, whatever the Device's width, font or text size.
- **Pages.** A page takes lines up to 25. It ends after the last blank line it holds (nothing but spaces and tabs) or, in a formatted text, before a heading, when that leaves at least 13 lines on it; else after its last line that fits. In a formatted text it never ends inside a fenced code block or a table: one that does not fit ends the page after it, however long. A text whose rest fits into 30 lines stays on the page, so no page holds a few lines alone at the end, and a text of up to 30 lines is one page, shown as before without Back and Next. A Code text and a plain text are split by their lines alone.
- **What is paged.** Only a Plain Note's own text, where it reads: a plain text the Note dialog edits is a field and stays whole, and the desktop's cards, a glance beside the dialog, show it whole: its Sections, parts, Relations and Linked from follow on every page, and a Note of another Kind shows its Name and Description as before. Each app draws the part of the whole text from the page's first line to its last, so numbered items, code blocks and tables read as in the whole text.
- **Whole Note.** "Whole Note" under the page shows the whole text of every long Note instead, until "Read in pages": a local setting of each Device, `readWholeNote` ("true" while whole, nothing kept for pages), never synced (ADR 0008).
- **The page read.** Each app keeps the page read by Note in memory only, as its first line: a card scrolled away and back shows it again, and editing, which always shows the whole text, opens at that line. The current place of a search, on a card of the search on the phone and of the find bar on the desktop, turns to its page.
- **Cores.** `TextPages.of`, `span` and `at` (`text_pages::of`, `span`, `at`) give the pages as line ranges and where they lie in a text, the same in both cores; `text_pages.json` holds plain and formatted texts with the lines and the text of each page.

## Considered Options

- Lines as the screen wraps them (rejected: the phone and the desktop, a narrow and a wide window, a larger text size would each split differently, the same page number naming other words, and no fixture could hold it).
- Source lines alone (rejected: a long paragraph without line breaks, as a pasted mail or a Transcript, would be one line and never paged).
- Ending a page only at a blank line (rejected: a plain text with single line breaks, as most notes are, would never be paged).
- Keeping the page read in the log or as a setting (rejected: it is where one reader stopped on one Device, worth nothing after a restart; the editor needs it only right after reading).
- An AI port tool for Whole Note (rejected: it is a view switch on the screen, as a list's compact view, which the port neither reads nor sets).

## Consequences

- Nothing new is written to the log; the cross-core fixture `text_pages.json` keeps both cores' pages alike.
- A Note window's reading view and the Note dialog show Back and Next under a long text; existing tests that scroll a long text read it whole.
