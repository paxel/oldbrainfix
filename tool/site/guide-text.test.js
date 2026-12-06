// The guide as Ask reads it (obf-1223): the bundle both cores read is the
// guide as it stands, and a page reads as lines. Run with
// `node --test "tool/site/*.test.js"`.
import assert from "node:assert/strict";
import fs from "node:fs";
import { test } from "node:test";
import { GUIDE_TEXT, HEAD, TAIL, guideBundle, guideFile, textLines } from "./guide-text.js";

test("the bundled guide is current: run node tool/site/guide-text.js after a guide page changed", () => {
  assert.equal(fs.readFileSync(GUIDE_TEXT, "utf8"), guideFile());
});

test("the bundle is JSON between the head and the tail, which the desktop core cuts", () => {
  const file = fs.readFileSync(GUIDE_TEXT, "utf8");
  assert.ok(file.startsWith(HEAD));
  assert.ok(file.endsWith(TAIL));
  const json = JSON.parse(file.slice(HEAD.length, file.length - TAIL.length));
  assert.deepEqual(Object.keys(json), ["en", "de"]);
});

test("both languages hold the same pages and boxes in the same order, the start page left out", () => {
  const bundle = guideBundle();
  const pages = (lang) => bundle[lang].map((p) => [p.page, p.boxes.length]);
  assert.deepEqual(pages("de"), pages("en"));
  assert.ok(!pages("en").some(([page]) => page === "index"));
  const start = bundle.en.find((p) => p.page === "getting-started");
  assert.equal(start.title, "Getting started");
  assert.equal(start.summary, undefined);
  const box = start.boxes.find((b) => b.box === "start-new");
  assert.equal(box.lines[0], "## Start new (oldbrainfix://guide/getting-started#start-new)");
  assert.equal(box.lines[1], "Start with an empty app and the Areas you pick.");
  assert.ok(box.lines.includes("Phone:") && box.lines.includes("Desktop:") && box.lines.includes("More details:"));
  assert.equal(box.lines[box.lines.indexOf("Phone:") + 1], "1. Tap New to Old Brain Fix.");
  const neu = bundle.de.find((p) => p.page === "getting-started").boxes[0];
  assert.equal(neu.lines[0], "## Neu anfangen (oldbrainfix://guide/getting-started#neu-anfangen)");
  assert.ok(neu.lines.includes("Handy:") && neu.lines.includes("Mehr Details:"));
});

test("a fragment reads as lines: paragraphs, headings and items, inline tags and pictures gone", () => {
  assert.deepEqual(
    textLines(
      '<p class="lede">\n  One <strong>bold</strong> &amp; <a href="x.html">linked</a>\n  word.\n</p>\n' +
        "<h3>Deeper</h3><ul><li>First</li>\n<li>Second</li></ul><ol><li>Step</li><li>Next</li></ol>" +
        '<figure><img src="a.png" alt="A picture"><figcaption>Caption.</figcaption></figure><!-- a note -->',
    ),
    ["One bold & linked word.", "### Deeper", "- First", "- Second", "1. Step", "2. Next", "Caption."],
  );
});
