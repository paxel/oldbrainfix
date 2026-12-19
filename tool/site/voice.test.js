// The quickstart's voice (obf-1335): a sentence of a box's purpose or steps
// has at most 20 words, and the first use of a glossary term links to its
// entry. Run with `node --test "tool/site/*.test.js"`.
import assert from "node:assert/strict";
import { test } from "node:test";
import { MAX_SENTENCE_WORDS, glossaryTerms, voiceProblems } from "./voice.js";

const TERMS = {
  en: [
    { term: "Plain Note", anchor: "plain-note" },
    { term: "Area", anchor: "area" },
    { term: "Note", anchor: "note" },
  ],
};

/** A guide page of one box with this purpose and these steps, in English. */
function page(purpose, steps = ["Tap <strong>New</strong>."], intro = "") {
  const tab = (device) => `<box-tab device="${device}" alt="x">\n${steps.map((s) => `<li>${s}</li>`).join("\n")}\n</box-tab>`;
  return {
    lang: "en",
    body: `${intro}<guide-box name="a">\n<h2 id="a">Make a Note</h2>\n<p>${purpose}</p>\n${tab("phone")}\n${tab("desktop")}\n</guide-box>`,
  };
}

const link = (anchor, text) => `<a href="../reference/glossary.html#${anchor}">${text}</a>`;

test("a page without boxes is not checked", () => {
  assert.deepEqual(voiceProblems({ lang: "en", body: "<p>A Note with one two three.</p>" }, TERMS), []);
});

test("a sentence of a purpose or a step has at most 20 words", () => {
  const twenty = Array.from({ length: MAX_SENTENCE_WORDS }, (_, i) => `w${i}`).join(" ");
  assert.deepEqual(voiceProblems(page(`${twenty}. Short one.`), TERMS), []);
  const problems = voiceProblems(page(`${twenty} more.`), TERMS);
  assert.equal(problems.length, 1);
  assert.match(problems[0], /a sentence has 21 words, more than 20: "w0 w1/);
  // A step counts the same; signs such as + are no words.
  assert.match(voiceProblems(page("Short.", [`${twenty} + more.`]), TERMS).join("\n"), /21 words/);
});

test("the first use of a glossary term links to its entry; later ones need not", () => {
  assert.deepEqual(voiceProblems(page(`Write a ${link("note", "Note")} into an ${link("area", "Area")}, then another Note.`), TERMS), []);
  assert.deepEqual(voiceProblems(page(`It makes a Note.`), TERMS), [`the first use of "Note" ("Note") links no glossary entry #note`]);
  // A plural counts, and a link to the wrong entry is no link.
  assert.deepEqual(voiceProblems(page(`It sorts ${link("area", "Notes")} well.`), TERMS), [`the first use of "Note" ("Notes") links no glossary entry #note`]);
});

test("a longer term holds its place, so a Plain Note is no Note", () => {
  assert.deepEqual(voiceProblems(page(`It makes a ${link("plain-note", "Plain Note")}.`), TERMS), []);
  // Every later Plain Note holds its place too, not only the first.
  assert.deepEqual(voiceProblems(page(`It makes a ${link("plain-note", "Plain Note")} and a Plain Note.`), TERMS), []);
});

test("headings, button names, alt texts and a sentence's first word do not count", () => {
  assert.deepEqual(voiceProblems(page("Areas sort things.", ["Tap <strong>Note</strong>."]), TERMS), []);
  assert.deepEqual(voiceProblems(page("It works. Areas sort things."), TERMS), []);
  // The page's own text outside the boxes counts as well.
  assert.deepEqual(voiceProblems(page("It works.", undefined, "<p>Your Areas live here.</p>\n"), TERMS), [
    `the first use of "Area" ("Areas") links no glossary entry #area`,
  ]);
});

test("the repository's glossary gives every term an anchor, in both languages", () => {
  const terms = glossaryTerms();
  for (const lang of ["en", "de"]) {
    assert.ok(terms[lang].length > 50, lang);
    for (const { term, anchor } of terms[lang]) assert.match(anchor, /^[a-z0-9]+(-[a-z0-9]+)*$/, `${lang}: ${term}`);
  }
  assert.ok(terms.de.some((t) => t.anchor === "area"), "a German term keeps its English anchor");
});
