# Every new feature has its tips and its guide box, linked from What's new

Amends ADR 0042 and 0055. New features reached the user through tips, help Notes and What's new, but nothing made sure each one had them: the calendar was never explained in the app (obf-1248, #560, Q18 of 2026-12-06).

## The rule

- Every entry under `### Added` in the changelog's current version has a tip (Spotlight) on its screen, on the phone and on the desktop, and a box in the user guide, in English and in German.
- Each is named by the entry's ticket, the `obf-NNNN` of its link:
  - a tip carries a comment line `// tip for obf-NNNN`, written right above its item, in `spotlightManifest` (`lib/src/spotlight.dart`) and in `MANIFEST` (`desktop/crates/oldbrainfix-gui/src/spotlight.rs`); one comment may name several tickets, `// tip for obf-1248, obf-1250`. The check reads such lines anywhere inside the manifest and nowhere else; a ticket mentioned in passing (`// obf-1214: …`) does not count;
  - a box carries the attribute `data-tickets="obf-NNNN"`, several separated by spaces, on its `<guide-box>` in `site/en/guide/` and `site/de/guide/`.
- `tool/feature_help_check.py` fails when an Added entry has no ticket, or its ticket lacks the phone's tip, the desktop's tip or a box in either language. It reads only the current version, so released versions are never held to it. CI's Tools job runs it on every change, and the release workflow before it publishes.
- What's new links each entry to its boxes (Q18):
  - `tool/whats_new.py --bundle` writes beside a version's notes in `assets/help/whats_new.json`, under `guide:en` and `guide:de`, one line `<page>#<anchor> <heading>` for each box whose tickets hold a ticket of that version's Added entries, read from `CHANGELOG.md` and `OLDER_CHANGES.md`. The anchor is the one the site gives the box (its heading's slug, or its `<h2 id>`). The notes under `en` and `de` stay the Play notes word for word, as the stores take them; an app that knows no `guide:` key reads them alone.
  - Both cores (`HelpNotes.whatsNewText`, `help_notes::whats_new_text`) make a version with links a formatted Note, which ADR 0042 had plain: its title and notes escaped (`Markdown.escape`), so they read line for line as before, a blank line, "In the guide" ("In der Anleitung", the app's string), and a line `• [heading](oldbrainfix://guide/<page>#<anchor>)` per box, written as `Markdown.link` writes a label. The links are those of the language the notes are taken in, English where a version has no notes in the Device's language. A version without links stays plain, as before. The fixture `help` holds a linked version, so both cores write the same bytes.

## Considered Options

- Name tips and boxes by the ticket (chosen): every entry already ends with its ticket, and one ticket may bring several tips and boxes.
- A field for the ticket on each tip: every tip of both manifests would change, for what a comment says as well.
- Map Play notes lines to boxes: the Play notes are shortened and not one line per entry.
- Require one tip on either app only: a feature on one app alone then passes unexplained on the other; the "Everywhere" rule of the tickets asks for both. How a feature that exists on one app only passes (1.0.1's desktop watchdog, obf-1218, would not have) is open.
- Links written into the bundle's text as Markdown: the What's new Note is plain, which shows no links (ADR 0046), and Python would have to escape the notes as `Markdown.escape` does.

## Consequences

- A ticket that adds an Added entry writes its tips and its boxes with it, or the build is red.
- The calendar got its tips now (obf-1248): on the phone's Calendar page, on the switch that shows the calendar's appointments on the Agenda; on the desktop, which has no Calendar page, on Export of All Routines and Reminders. Its boxes are those of "Calendar apps like FamilyWall", which 1.1.0's What's new links.
- A What's new Note already made keeps its text; the links reach the versions made from now on.
