// Glossary hovers (obf-1415): the build marks the first use of a glossary
// term in every h2 section as a link to its entry, with the entry's first
// sentence as its title. Run with `node --test "tool/site/*.test.js"`.
import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { test } from "node:test";
import { buildSite } from "./build.js";
import { generatedPages } from "./generated.js";
import { ORDINARY, firstSentence, glossaryHovers, hoverProblems, markTerms } from "./glossary-terms.js";

const TERMS = [
  { term: "Plain Note", anchor: "plain-note", hover: "A Note that is only text.", ordinary: false },
  { term: "Note", anchor: "note", hover: 'Anything you wrote down, "quoted" & kept.', ordinary: false },
  { term: "Area", anchor: "area", hover: "A group for your Notes.", ordinary: false },
  { term: "Done", anchor: "done", hover: "Finished.", ordinary: true },
];
const HREF = "../reference/glossary.html";
const mark = (anchor, text, hover) => `<a class="term" href="${HREF}#${anchor}" title="${hover}">${text}</a>`;

test("the first sentence of an entry ends at its first full stop before a new sentence", () => {
  assert.equal(firstSentence("A group for your Notes. Every Note has one."), "A group for your Notes.");
  assert.equal(firstSentence("Eine Gruppe für deine Notizen. „Zuhause“ ist eine."), "Eine Gruppe für deine Notizen.");
  assert.equal(firstSentence("Rings at 10.30 for 5 min. Then it stops."), "Rings at 10.30 for 5 min.");
  assert.equal(firstSentence("No full stop"), "No full stop");
});

test("the first use of a term in a section is marked with its hover, later ones are not", () => {
  const html = markTerms(`<p>You file a Note in an Area. The Note stays in its Area.</p>`, TERMS, HREF);
  assert.equal(
    html,
    `<p>You file a ${mark("note", "Note", "Anything you wrote down, &quot;quoted&quot; &amp; kept.")} in an ` +
      `${mark("area", "Area", "A group for your Notes.")}. The Note stays in its Area.</p>`,
  );
});

test("every h2 section marks its terms anew, and an inflected form is marked whole", () => {
  const html = markTerms(`<p>Sort your Notes.</p><h2>More Notes</h2><p>Open the Notes.</p>`, TERMS, HREF);
  assert.equal(html.match(/class="term"/g)?.length, 2);
  assert.match(html, />Notes<\/a>\.<\/p><h2>More Notes<\/h2>/);
});

test("the longer term holds its place, and a sentence's first word is left alone", () => {
  const html = markTerms(`<p>Area is a word. Write a Plain Note first.</p>`, TERMS, HREF);
  assert.equal(html, `<p>Area is a word. Write a ${mark("plain-note", "Plain Note", "A Note that is only text.")} first.</p>`);
});

test("headings, button names, code, links and data-no-term are never marked", () => {
  for (const html of [
    `<h3>The Note</h3>`,
    `<p>Tap <strong>Note</strong>.</p>`,
    `<p>Type <code>a Note</code>.</p>`,
    `<p>See <a href="x.html">the Note</a>.</p>`,
    `<p data-no-term>Take a Note of it.</p>`,
  ]) {
    assert.equal(markTerms(html, TERMS, HREF), html);
  }
});

test("an ordinary word is not marked by the build, but the author's link to it gets the hover", () => {
  assert.equal(markTerms(`<p>It is Done now.</p>`, TERMS, HREF), `<p>It is Done now.</p>`);
  assert.equal(
    markTerms(`<p>It is <a href="${HREF}#done">Done</a> now, what is <a href="${HREF}#note">kept</a> is a Note too.</p>`, TERMS, HREF),
    `<p>It is <a href="${HREF}#done" title="Finished.">Done</a> now, what is ` +
      `<a href="${HREF}#note" title="Anything you wrote down, &quot;quoted&quot; &amp; kept.">kept</a> is a Note too.</p>`,
  );
});

test("a hover is short, ends, and names no ticket or decision", () => {
  assert.deepEqual(hoverProblems({ term: "Area", hover: "A group for your Notes." }), []);
  assert.equal(hoverProblems({ term: "Area", hover: `${"word ".repeat(26)}end.` }).length, 1);
  assert.equal(hoverProblems({ term: "Area", hover: "A group (obf-1276)." }).length, 1);
  assert.equal(hoverProblems({ term: "Area", hover: "A group, as ADR 0074 says." }).length, 1);
  assert.equal(hoverProblems({ term: "Area", hover: "A group, e.g" }).length, 1);
});

test("every entry of the repository's glossaries has a hover that passes, in both languages", () => {
  const hovers = glossaryHovers();
  for (const lang of ["en", "de"]) {
    const problems = hovers[lang].flatMap(hoverProblems);
    assert.deepEqual(problems, [], `${lang}: ${problems.length} entries`);
    const terms = new Set(hovers[lang].map((t) => t.term));
    for (const word of ORDINARY[lang]) assert.ok(terms.has(word), `${lang}: "${word}" is no glossary term`);
  }
});

test("the built guide carries the hovers, and the glossary page itself has none", () => {
  const out = fs.mkdtempSync(path.join(os.tmpdir(), "obf-site-hover-"));
  try {
    buildSite({ outDir: out, generated: generatedPages() });
    const page = fs.readFileSync(path.join(out, "en", "guide", "getting-started.html"), "utf8");
    assert.match(page, /<a class="term" href="\.\.\/\.\.\/en\/reference\/glossary\.html#[a-z-]+" title="[^"]+">/);
    assert.match(page, /<a href="\.\.\/reference\/glossary\.html#note" title="[^"]+">Note<\/a>/);
    const glossary = fs.readFileSync(path.join(out, "en", "reference", "glossary.html"), "utf8");
    assert.doesNotMatch(glossary, /class="term"/);
  } finally {
    fs.rmSync(out, { recursive: true, force: true });
  }
});
