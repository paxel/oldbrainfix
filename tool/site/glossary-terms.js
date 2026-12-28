// Glossary hovers (obf-1415), as SanshainService has them: the build marks
// the first use of each glossary term in every h2 section of a page, so in
// every box of the guide, as a link to its entry whose title is the entry's
// first sentence. A reader who lands in the middle of a page gets the word
// explained where it stands; on a phone, where nothing hovers, a tap opens
// the entry, which starts with that sentence.
//
// The terms are those of CONTEXT.md and site/glossary.de.md, found as the
// guide's voice check finds them (voice.js): with up to two letters of an
// ending, the longest term first, and not as the first word of a sentence,
// where a term may be an ordinary word. Headings, button names, code and
// links are never marked, and an element with `data-no-term` switches the
// marking off for what it holds.

import fs from "node:fs";
import path from "node:path";
import { REPO_ROOT, decodeEntities, escapeHtml, slugify } from "./common.js";
import { parseGlossary } from "./generated.js";

/** At most this many words in the first sentence of a glossary entry, which is its hover. */
export const MAX_HOVER_WORDS = 25;

/** Elements whose text is never marked. */
const SKIP = new Set([
  "a", "abbr", "button", "code", "figcaption", "h1", "h2", "h3", "h4", "h5", "h6", "kbd", "pre",
  "samp", "script", "strong", "style", "summary", "svg", "title", "var",
]);

/** Elements that have no closing tag. */
const VOID = new Set(["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]);

/** Elements that start a new sentence for what follows them. */
const BLOCK = new Set([
  "address", "article", "aside", "blockquote", "br", "dd", "details", "div", "dl", "dt", "figure", "footer",
  "header", "hr", "li", "main", "nav", "ol", "p", "section", "table", "tbody", "td", "th", "thead", "tr", "ul",
]);

/**
 * Terms that are also ordinary words, most of them German, where every noun
 * has a capital: the build does not mark them on its own. A link the author
 * wrote to such a term still gets its hover.
 */
export const ORDINARY = {
  en: new Set([
    "Block", "Box", "Done", "Import", "Mail", "Member", "Mine", "Name", "Paste", "Pause", "People", "Ring", "Set",
    "Skip", "Table", "Transfer",
  ]),
  de: new Set([
    "Abschnitt", "Anhang", "Art", "Aufräumen", "Auslassen", "Beschreibung", "Browser", "Buchung", "Einfügen",
    "Einhaltung", "Einheit", "Eintrag", "Erfassen", "Ergänzen", "Erledigt", "Favorit", "Import", "Kategorie",
    "Klingeln", "Konto", "Koppeln", "Mail", "Meins", "Menschen", "Mitglied", "Nachlass", "Name", "Paket", "Pause",
    "Person", "Postfach", "Satz", "Serie", "Tabelle", "Tipp", "Umbuchung", "Verpasst", "Zeile", "Zugang",
    "Zusammenführen",
  ]),
};

/** A glossary description as plain text: without the marks of `code`, **bold**, _em_ and [links](…). */
function plain(markdown) {
  return markdown
    .replace(/\[([^\]]+)\]\((https?:[^)]+)\)/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/(^|\s)_([^_]+)_(?=[\s.,;:]|$)/g, "$1$2")
    .replace(/\s+/g, " ")
    .trim();
}

/**
 * The first sentence of a glossary entry: up to the first `.`, `!` or `?`
 * that ends the text or is followed by a space and a capital letter, a
 * bracket or an opening quote.
 */
export function firstSentence(text) {
  const m = /^.*?[.!?](?=\s+[A-ZÄÖÜ(„“"]|$)/s.exec(text);
  return m ? m[0] : text;
}

/** The glossary's terms by language: the term, the anchor of its entry and its hover; longest first. */
export function glossaryHovers(repoRoot = REPO_ROOT, srcDir = path.join(REPO_ROOT, "site")) {
  const read = (lang, file, name) =>
    parseGlossary(fs.readFileSync(file, "utf8"), name)
      .map((e) => ({
        term: e.term,
        anchor: slugify(e.english),
        hover: firstSentence(plain(e.description)),
        ordinary: ORDINARY[lang].has(e.term),
      }))
      .sort((a, b) => b.term.length - a.term.length);
  return {
    en: read("en", path.join(repoRoot, "CONTEXT.md"), "CONTEXT.md"),
    de: read("de", path.join(srcDir, "glossary.de.md"), "site/glossary.de.md"),
  };
}

/** What is wrong with a hover: too long, or with a ticket or decision number in it. */
export function hoverProblems({ term, hover }) {
  const problems = [];
  const words = hover.split(/\s+/).filter((w) => /[\p{L}\p{N}]/u.test(w)).length;
  if (words > MAX_HOVER_WORDS) problems.push(`"${term}": the first sentence has ${words} words, more than ${MAX_HOVER_WORDS}`);
  if (/\bobf-\d|\bADR \d|#\d/.test(hover)) problems.push(`"${term}": the first sentence names a ticket or a decision`);
  if (!/[.!?]$/.test(hover)) problems.push(`"${term}": the first sentence does not end`);
  return problems;
}

const escapeRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");

/** Every place a term stands in a text node; a longer term holds its place against a shorter one. */
function places(text, terms) {
  const found = [];
  for (const term of terms) {
    const re = new RegExp(`(?<![\\p{L}\\p{N}-])${escapeRe(escapeHtml(term.term))}(?:[a-zäöüß]{0,2})(?![\\p{L}\\p{N}-])`, "gu");
    for (const m of text.matchAll(re)) {
      const start = m.index;
      const end = start + m[0].length;
      if (!found.some((f) => start < f.end && end > f.start)) found.push({ start, end, term });
    }
  }
  return found.sort((a, b) => a.start - b.start);
}

/**
 * Marks the terms in one text node. `used` holds the anchors already marked
 * in this section and grows; `before` is the text of the sentence so far.
 */
function markText(text, terms, used, href, before) {
  let out = "";
  let cursor = 0;
  for (const place of places(text, terms)) {
    const { anchor, hover } = place.term;
    if (place.term.ordinary || used.has(anchor)) continue;
    const lead = decodeEntities(before + text.slice(0, place.start)).trimEnd();
    if (!lead || /[.!?:]$/.test(lead)) continue;
    used.add(anchor);
    out +=
      text.slice(cursor, place.start) +
      `<a class="term" href="${href}#${anchor}" title="${escapeHtml(hover)}">${text.slice(place.start, place.end)}</a>`;
    cursor = place.end;
  }
  return out + text.slice(cursor);
}

/** A link the author wrote to a glossary entry counts as the term's use in its section and gets its hover. */
function authoredLink(token, byAnchor, used) {
  const target = /\shref="[^"#]*glossary\.html#([^"]+)"/.exec(token);
  const term = target ? byAnchor.get(target[1]) : undefined;
  if (!term) return token;
  used.add(term.anchor);
  if (/\stitle=/.test(token)) return token;
  return token.replace(/>$/, ` title="${escapeHtml(term.hover)}">`);
}

/**
 * Marks the first use of each glossary term in every h2 section of a page
 * body; the part before the first h2 is a section of its own.
 * `href` is the glossary page, relative to the page being built.
 */
export function markTerms(body, terms, href) {
  if (!terms.length) return body;
  const byAnchor = new Map(terms.map((t) => [t.anchor, t]));
  let used = new Set();
  const skipping = [];
  let before = "";
  let out = "";
  for (const m of body.matchAll(/<!--[\s\S]*?-->|<[^>]*>|[^<]+/g)) {
    const token = m[0];
    if (!token.startsWith("<")) {
      out += skipping.length ? token : markText(token, terms, used, href, before);
      before = (before + token).slice(-200);
      continue;
    }
    const tag = token.startsWith("<!--") ? null : /^<\/?([a-zA-Z][\w-]*)/.exec(token);
    if (!tag) {
      out += token;
      continue;
    }
    const name = tag[1].toLowerCase();
    const closing = token.startsWith("</");
    out += name === "a" && !closing ? authoredLink(token, byAnchor, used) : token;
    if (BLOCK.has(name) || /^h[1-6]$/.test(name) || name.includes("-")) before = "";
    if (closing) {
      if (skipping.length && skipping[skipping.length - 1] === name) skipping.pop();
      continue;
    }
    if (name === "h2") used = new Set();
    if (VOID.has(name) || token.endsWith("/>")) continue;
    if (skipping.length || SKIP.has(name) || /\sdata-no-term[\s=>]/.test(token)) skipping.push(name);
  }
  return out;
}
