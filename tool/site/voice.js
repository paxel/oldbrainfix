#!/usr/bin/env node
// The quickstart's voice (obf-1335, docs/agents/guide-writing.md): on a
// guide page of boxes, a sentence in a box's purpose or steps has at most
// 20 words, and the first use of a glossary term on the page, outside
// headings, button names and code, and not as a sentence's first word,
// links to its entry in the glossary. The build refuses a page that
// breaks either rule; this file also checks pages on its own.
// Zero dependencies; Node 22+. Usage: node tool/site/voice.js [site/en/guide/page.html …]

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { REPO_ROOT, decodeEntities, slugify, stripTags } from "./common.js";
import { parseGlossary } from "./generated.js";

/** At most this many words in a sentence of a box's purpose or steps. */
export const MAX_SENTENCE_WORDS = 20;

/** The glossary's terms by language, each with the anchor of its entry; longest first. */
export function glossaryTerms(repoRoot = REPO_ROOT, srcDir = path.join(REPO_ROOT, "site")) {
  const en = parseGlossary(fs.readFileSync(path.join(repoRoot, "CONTEXT.md"), "utf8"), "CONTEXT.md");
  const de = parseGlossary(fs.readFileSync(path.join(srcDir, "glossary.de.md"), "utf8"), "site/glossary.de.md");
  const terms = (entries) =>
    entries
      .map((e) => ({ term: e.term, anchor: slugify(e.english) }))
      .sort((a, b) => b.term.length - a.term.length);
  return { en: terms(en), de: terms(de) };
}

/** Words of a sentence: the tokens with a letter or a digit. */
function words(text) {
  return text.split(/\s+/).filter((w) => /[\p{L}\p{N}]/u.test(w)).length;
}

/** The sentences of a fragment's text. */
function sentences(html) {
  return decodeEntities(stripTags(html))
    .replace(/\s+/g, " ")
    .split(/(?<=[.!?])\s+(?=[^\s])/)
    .map((s) => s.trim())
    .filter(Boolean);
}

/** The purposes and steps of the boxes of a page body, authored form. */
function boxTexts(body) {
  const out = [];
  for (const box of body.matchAll(/<guide-box\b[^>]*>([\s\S]*?)<\/guide-box>/g)) {
    const inner = box[1];
    const purpose = /<\/h2>\s*<p>([\s\S]*?)<\/p>/.exec(inner);
    if (purpose) out.push(purpose[1]);
    for (const step of inner.matchAll(/<li>([\s\S]*?)<\/li>/g)) out.push(step[1]);
  }
  return out;
}

/**
 * The page body with what does not count for the glossary rule blanked:
 * comments, headings, button names, code and the boxes' alt texts. Links
 * stay, marked, so a term inside a glossary link counts as linked.
 */
function glossaryText(body) {
  return body
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/<!-- page:[\s\S]*?-->/, " ")
    .replace(/<(h[1-6]|strong|code|figcaption)\b[^>]*>[\s\S]*?<\/\1>/g, " ")
    .replace(/\salt="[^"]*"/g, "");
}

/** Where the first use of each glossary term is, and whether it is linked to its entry. */
function glossaryProblems(body, terms) {
  const text = glossaryText(body);
  // The positions inside a link to the glossary, by anchor.
  const linked = [];
  for (const a of text.matchAll(/<a\b[^>]*href="[^"]*glossary\.html#([^"]+)"[^>]*>([\s\S]*?)<\/a>/g)) {
    linked.push({ start: a.index, end: a.index + a[0].length, anchor: a[1] });
  }
  const inTag = (at) => text.lastIndexOf("<", at) > text.lastIndexOf(">", at);
  const taken = [];
  const problems = [];
  for (const { term, anchor } of terms) {
    const re = new RegExp(`(?<![\\p{L}\\p{N}-])${term.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?:[a-zäöüß]{0,2})(?![\\p{L}\\p{N}-])`, "gu");
    // A longer term holds every place it stands, such as "Plain Note" over "Note".
    const free = [...text.matchAll(re)].filter((m) => !inTag(m.index) && !taken.some((t) => m.index >= t.start && m.index < t.end));
    for (const m of free) taken.push({ start: m.index, end: m.index + m[0].length });
    for (const m of free) {
      const at = m.index;
      // The first word of a sentence may be an ordinary word: "Join the Pack".
      const before = decodeEntities(stripTags(text.slice(Math.max(0, at - 200), at))).trimEnd();
      if (!before || /[.!?:>]$/.test(before) || /<(p|li|td|th|dd|dt)\b[^>]*>\s*$/.test(text.slice(0, at))) continue;
      const link = linked.find((l) => at >= l.start && at < l.end);
      if (!link || link.anchor !== anchor) {
        problems.push(`the first use of "${term}" ("${m[0]}") links no glossary entry #${anchor}`);
      }
      break;
    }
  }
  return problems;
}

/** The voice problems of a guide page in its authored form: [] for a page without boxes. */
export function voiceProblems(page, terms) {
  if (!/<guide-box\b/.test(page.body)) return [];
  const problems = [];
  for (const text of boxTexts(page.body)) {
    for (const sentence of sentences(text)) {
      const n = words(sentence);
      if (n > MAX_SENTENCE_WORDS) problems.push(`a sentence has ${n} words, more than ${MAX_SENTENCE_WORDS}: "${sentence}"`);
    }
  }
  problems.push(...glossaryProblems(page.body, terms[page.lang] ?? []));
  return problems;
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const files = process.argv.slice(2);
  const all = files.length
    ? files
    : ["en", "de"].flatMap((lang) =>
        fs.readdirSync(path.join(REPO_ROOT, "site", lang, "guide")).map((f) => path.join("site", lang, "guide", f)),
      );
  const terms = glossaryTerms();
  let bad = 0;
  for (const file of all) {
    const source = fs.readFileSync(path.resolve(REPO_ROOT, file), "utf8");
    const lang = /site\/(en|de)\//.exec(path.resolve(REPO_ROOT, file))?.[1] ?? "en";
    for (const problem of voiceProblems({ body: source, lang }, terms)) {
      console.log(`${file}: ${problem}`);
      bad++;
    }
  }
  process.exit(bad ? 1 : 0);
}
