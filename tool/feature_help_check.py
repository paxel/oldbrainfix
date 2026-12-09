#!/usr/bin/env python3
"""Checks that every new feature is explained (obf-1248, ADR 0070).

Each entry under `### Added` in the current section of CHANGELOG.md (the
first `## [x.y.z]`) names its ticket, `[obf-NNNN](…)`, and that ticket has

- a tip (Spotlight) on the phone: a `// tip for obf-NNNN` comment line,
  written above its item, inside `spotlightManifest`
  (lib/src/spotlight.dart); a mention elsewhere does not count;
- a tip on the desktop: the same inside `MANIFEST`
  (desktop/crates/oldbrainfix-gui/src/spotlight.rs);
- a box of the user guide in English and in German:
  `<guide-box name="…" data-tickets="obf-NNNN">` in site/<lang>/guide/.

    python3 tool/feature_help_check.py

Exits 1 and names each entry and what it lacks. What's new links each
entry to its boxes with the same tickets (tool/whats_new.py --bundle,
then both cores' What's new).
"""

import html
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PHONE = os.path.join("lib", "src", "spotlight.dart")
DESKTOP = os.path.join("desktop", "crates", "oldbrainfix-gui", "src", "spotlight.rs")
GUIDE_LANGS = ("en", "de")

TICKET = re.compile(r"\[(obf-\d+)\]\(")
TIP_MARK = re.compile(r"^\s*//\s*tip for ((?:obf-\d+)(?:\s*,\s*obf-\d+)*)\b")
BOX = re.compile(r"<guide-box\b([^>]*)>([\s\S]*?)</guide-box>")
HEADING = re.compile(r"<h2\b([^>]*)>([\s\S]*?)</h2>")
# Tags inside a line of text that join their words without a space, as
# tool/site/common.js has them.
INLINE_TAG = re.compile(
    r"^</?(a|code|em|strong|kbd|span|b|i|abbr|sup|sub|mark|small|var)\b[^>]*>$",
    re.IGNORECASE,
)


def added_entries(lines):
    """The entries under `### Added` of the lines of one version section,
    each joined to one line."""
    entries = []
    inside = False
    for line in lines:
        if line.startswith("### "):
            inside = line.strip() == "### Added"
            continue
        if not inside:
            continue
        if line.startswith("- "):
            entries.append(line[2:].strip())
        elif line.startswith("  ") and entries and line.strip():
            entries[-1] += " " + line.strip()
    return entries


def current_section(text):
    """The lines of the first version section, without its heading."""
    out = []
    inside = False
    for line in text.splitlines():
        if line.startswith("## "):
            if inside:
                break
            inside = True
            continue
        if inside and line.startswith("---"):
            break
        if inside:
            out.append(line)
    return out


def tickets_of(entry):
    """The tickets an entry links, in order."""
    return TICKET.findall(entry)


def marked_tips(source, start, end):
    """The tickets marked `// tip for obf-NNNN` between the line that
    starts with `start` and the next line that is `end` after it: one
    manifest, nothing else of the file."""
    found = set()
    inside = False
    for line in source.splitlines():
        if not inside:
            inside = line.startswith(start)
            continue
        if line.rstrip() == end:
            break
        m = TIP_MARK.match(line)
        if m:
            found.update(t.strip() for t in m.group(1).split(","))
    return found


def phone_tips(root):
    with open(os.path.join(root, PHONE), encoding="utf-8") as f:
        return marked_tips(f.read(), "final Map<String, List<SpotlightItem>> spotlightManifest", "};")


def desktop_tips(root):
    with open(os.path.join(root, DESKTOP), encoding="utf-8") as f:
        return marked_tips(f.read(), "pub const MANIFEST: &[Screen]", "];")


def attr(attrs, name):
    m = re.search(r"\s" + name + r'\s*=\s*"([^"]*)"', attrs)
    return m.group(1) if m else None


def strip_tags(text):
    text = re.sub(r"<[^>]*>", lambda m: "" if INLINE_TAG.match(m.group(0)) else " ", text)
    return re.sub(r"\s+", " ", html.unescape(text)).strip()


def slugify(text):
    """A heading's anchor, as tool/site/common.js makes it."""
    slug = strip_tags(text).lower()
    for a, b in (("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss")):
        slug = slug.replace(a, b)
    slug = re.sub(r"[^a-z0-9\s-]", "", slug).strip()
    return re.sub(r"[\s-]+", "-", slug) or "section"


def guide_boxes(root, lang):
    """Every box of the guide in `lang` with tickets: (ticket, page slug,
    anchor, heading), page by page in file order."""
    folder = os.path.join(root, "site", lang, "guide")
    out = []
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".html"):
            continue
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            body = f.read()
        for m in BOX.finditer(body):
            tickets = (attr(m.group(1), "data-tickets") or "").split()
            heading = HEADING.search(m.group(2))
            if not tickets or not heading:
                continue
            authored = attr(heading.group(1), "id")
            anchor = authored if authored else slugify(heading.group(2))
            for ticket in tickets:
                out.append((ticket, name[: -len(".html")], anchor, strip_tags(heading.group(2))))
    return out


def check(root=ROOT):
    """What is missing, one line per entry and lack."""
    with open(os.path.join(root, "CHANGELOG.md"), encoding="utf-8") as f:
        entries = added_entries(current_section(f.read()))
    phone, desktop = phone_tips(root), desktop_tips(root)
    boxes = {lang: {b[0] for b in guide_boxes(root, lang)} for lang in GUIDE_LANGS}
    failures = []
    for entry in entries:
        short = entry[:80]
        tickets = tickets_of(entry)
        if not tickets:
            failures.append(f"CHANGELOG.md: an Added entry without its ticket: {short}…")
            continue
        lacks = []
        if not phone.intersection(tickets):
            lacks.append(f"a tip on the phone (// tip for {tickets[0]} in {PHONE})")
        if not desktop.intersection(tickets):
            lacks.append(f"a tip on the desktop (// tip for {tickets[0]} in {DESKTOP})")
        for lang in GUIDE_LANGS:
            if not boxes[lang].intersection(tickets):
                lacks.append(f'a box in site/{lang}/guide/ with data-tickets="{tickets[0]}"')
        for lack in lacks:
            failures.append(f"CHANGELOG.md: {', '.join(tickets)} lacks {lack}")
    return failures


def main(args):
    if args:
        print("usage: feature_help_check.py", file=sys.stderr)
        return 2
    failures = check()
    for failure in failures:
        print(f"::error::{failure}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
