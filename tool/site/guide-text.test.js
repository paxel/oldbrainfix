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
  assert.equal(box.lines[1], "Begin with an empty app. It offers the Starter Set, a list of ready-made Areas. Areas are groups for your Notes; you keep the ones you want. Simple shows the basics, Advanced adds the rest; you can change that later.");
  assert.ok(box.lines.includes("Phone:") && box.lines.includes("Desktop:"));
  assert.equal(box.lines[box.lines.indexOf("Phone:") + 1], "1. Tap New to Old Brain Fix on the first screen.");
  assert.match(box.lines.at(-1), /^\d+\. /, "the desktop's last step ends the box");
  const neu = bundle.de.find((p) => p.page === "getting-started").boxes[0];
  assert.equal(neu.lines[0], "## Neu anfangen (oldbrainfix://guide/getting-started#neu-anfangen)");
  assert.ok(neu.lines.includes("Handy:") && neu.lines.includes("Desktop:"));
  // Its compendium section by its name, which the anchor need not be (obf-1336).
  assert.equal(neu.name, "start-new");
  assert.equal(start.boxes.find((b) => b.box === "add-a-device-of-mine").name, "add-device");
});

test("every box holds its steps on each Device apart from its compendium section, which is never empty", () => {
  const devices = { en: ["Phone:", "Desktop:"], de: ["Handy:", "Desktop:"] };
  for (const [lang, pages] of Object.entries(guideBundle())) {
    for (const page of pages) {
      for (const box of page.boxes) {
        const where = `${lang} ${page.page}#${box.box}`;
        assert.ok(devices[lang].every((d) => box.lines.includes(d)), where);
        assert.ok(box.deep.length > 0 && box.deep.every((l) => l.trim()), where);
        assert.match(box.name, /^[a-z0-9-]+$/, where);
      }
    }
  }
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
