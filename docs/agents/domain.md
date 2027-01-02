# Domain Docs

How AI coding agents use this repo's domain documentation. The repo has one context.

## Where it lives

- **`CONTEXT.md`** at the repo root holds the terms: each one defined, with the words to avoid for it. The first sentence of an entry is what the site shows when the pointer rests on the term (obf-1415): it says in plain words what the thing is, for someone who has never seen the app, in at most 25 words and without a ticket or decision number; the exact definition follows it. `site/glossary.de.md` holds the same in German. The site's tests check the length; the wording is tested with the `agent-skills:plain-docs` skill.
- **`docs/adr/`** holds the decisions, one file each, numbered `NNNN-title.md` (see `docs/adr/README.md`). A later change to a decision is added to its file as an amendment section; a decision that replaces another says so at its top.

## How to use them

- Before working on an area, read `CONTEXT.md` and the ADRs that touch it.
- Name domain concepts (in issues, code, tests, commit messages) with the terms of `CONTEXT.md`, not with the words it lists to avoid. A concept that is missing there is either a word the project doesn't use or a gap to name in the result.
- If a change contradicts an ADR, say so and name the ADR instead of overriding it silently.
