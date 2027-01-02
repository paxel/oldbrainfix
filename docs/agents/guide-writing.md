# Guide Writing

How AI coding agents write the user documentation: the website (`site/en/`, `site/de/`) and the README. Its readers range from people who know their way around every setting to people who need every step spelled out, who forget things and have short attention spans, ADHD included. The guide's boxes are the quickstart; most readers stop there. The compendium holds everything else.

## The voice

The general rules of writing for people outside the project, and the test every changed paragraph must pass, are in the `agent-skills:plain-docs` skill; the readers it tests for are in `docs/agents/readers.md`. Below is what is this project's own.

- **You and now**: talk to the reader as "you" (German "du"), in the active voice and the present tense. "Tap **Save**. The Note opens." Not "The Note can be saved by…".
- **One idea per sentence**: in a box's purpose and steps at most 20 words per sentence (the build counts them); in the compendium keep most sentences under 25.
- **The app's own words**: name buttons and fields exactly as the app shows them, in `<strong>`. The app's terms (Note, Area, Topic, Nudge, Frog …) are capitalised as the app does, and German uses the app's German terms (`lib/l10n/app_de.arb`, `site/glossary.de.md`).
- **Link the glossary**: the first time a page uses a glossary term in running text, it links to its entry, `<a href="../reference/glossary.html#area">Area</a>`; the anchor is the English term, lower case, words joined by "-", in both languages. Headings, button names in `<strong>`, code and a sentence's first word do not count. The build checks this on the guide's pages.
- **Hovers**: the build itself marks the first use of a glossary term in every box and section of every page, with a dotted underline, as a link to its entry whose hover is the entry's first sentence (obf-1415, `tool/site/glossary-terms.js`). Nothing is written for it on the page; `data-no-term` on an element switches it off where a term is meant as an ordinary word, and the terms in `ORDINARY` of that file are only marked where the page links them. A hover does not show on a phone, so it never replaces the explanation in the text.
- **Say what happens**: after an action that changes the screen, say what the reader sees next, where it helps them know they are right.
- **Technical details last**: formats, protocols, ports, file paths and other facts for the technical reader go at the end of a compendium section, under `<h3>Technical details</h3>` (German `<h3>Technische Details</h3>`), so others can stop before them.
- **No noise**: no sales voice, no jokes, no exclamation marks, no "simply", "just", "easy" or "of course", no blame ("you forgot"). Facts, friendly and calm.

## The box

On a page of boxes, every section (`<h2>`) starts with one box (#171). The build (`tool/site/build.js`) refuses a box that breaks a rule; `node --test "tool/site/*.test.js"` runs it.

```html
<guide-box name="start-new">
<h2>Start new</h2>
<p>Start with an empty app and the Areas you pick.</p>
<box-tab device="phone" alt="Pick your Areas on the phone">
<li>Tap <strong>New to Old Brain Fix</strong>.</li>
</box-tab>
<box-tab device="desktop" alt="Pick your Areas in the desktop app">
<li>Click <strong>New to Old Brain Fix</strong>.</li>
</box-tab>
</guide-box>
```

- **Heading**: the task in everyday words, as the reader would ask for it ("Import notes from Google Keep"). The guide's start page lists every box by its heading.
- **Purpose**: one line under the heading, what the box is for.
- **Tabs**: one `phone` and one `desktop`, each with at most 5 steps. A step is one action, starts with a verb, has at most 12 words and gives no reason: "Tap + ▸ Checklist." A word holds a letter or a digit, so `+` and `▸` are none. Name buttons as the app does, in `<strong>`.
- **Compendium** (obf-1334): the box holds no details. Reasons, exceptions, limits, what the screen says and worked examples go into the box's section of the compendium, `site/<lang>/compendium/<page>.html`, and the box links there by itself. The build refuses a `<box-more>`.
- **Frames**: each tab shows its frame beside the steps, from `site/assets/frames/<device>/<lang>/<theme>/<page>/<name>.png`, in English and German, light and dark. Add the scene with `boxFrame('<page>', '<name>', …)` in `test/screenshots/screenshots_test.dart` and `box_frame("<page>", "<name>")` in `desktop/crates/oldbrainfix-gui/tests/screenshots.rs`, then write the frames with `tool/guide-frames.sh` (see its header).
- The `name` is the same in both languages; the German page has the same boxes in the same order.
- **Tickets**: a box that explains a changelog's Added entry carries its ticket, `<guide-box name="…" data-tickets="obf-NNNN">`, several separated by spaces, in both languages. `tool/feature_help_check.py` fails while an Added entry of the current version has no box with its ticket, and What's new links the entry to that box (obf-1248, ADR 0070).

## The compendium

The guide's detailed twin (obf-1334): `site/<lang>/compendium/<page>.html` for every guide page with boxes, one section per box, under the box's name and in the boxes' order. The build refuses a box without its section and a section without its box.

```html
<compendium-section name="start-new">
<h2>Start new</h2>
<p>How it works, step by step, with everything the box leaves out.</p>
<h3>Example</h3>
<p>The exact input, and what the app does with it.</p>
</compendium-section>
```

- **Heading**: the box's heading; its anchor is the section's name, so the heading carries no `id`.
- **Content**: how it works, the limits, what the screen says, and at least one worked example: what the reader types or taps, exactly, and what the app does. Every label named is one the app shows (`lib/l10n/app_*.arb`, `desktop/l10n/desktop_*.arb`); nothing is described that the code does not do.
- **Frames**: only where text cannot show it, such as a chart, a layout or a dialog with many fields: the phone, English and German, the light theme.

## Updating with a feature

- A feature that changes what the reader does changes the steps of its box, on both tabs, in both languages; a changed screen regenerates its frames.
- Keep the box short: when a step needs a reason or an exception, the reason goes into the box's compendium section.
- The feature's compendium section says what changed, in both languages, with an example where the reader acts.
- Facts, serious, no sales voice. The German uses the app's terms (`lib/l10n/app_de.arb`, `site/glossary.de.md`).
