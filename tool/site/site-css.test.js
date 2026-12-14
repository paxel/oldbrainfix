// The site's layout rules (obf-1293): the content column takes the window's
// width, prose keeps its reading measure, and a wide table scrolls sideways.
// Run with `node --test "tool/site/*.test.js"`.
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { test } from "node:test";
import { REPO_ROOT } from "./common.js";

const css = fs.readFileSync(path.join(REPO_ROOT, "site", "assets", "site.css"), "utf8");

/** The body of the top-level rule for exactly this selector. */
function rule(selector) {
  const m = new RegExp(`(?:^|\\n)${selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")} \\{([^}]*)\\}`).exec(css);
  assert.ok(m, `no rule for ${selector}`);
  return String(m[1]);
}

test("the column takes the window's width while prose keeps its measure and tables may scroll", () => {
  assert.doesNotMatch(rule(".layout"), /max-width/);
  assert.doesNotMatch(rule(".content"), /max-width/);
  assert.match(css, /--measure: 90ch;/);
  assert.match(css, /\.content p,[\s\S]*?\{\s*max-width: var\(--measure\);/);
  assert.match(css, /\.content td p,[\s\S]*?\{\s*max-width: none;/);
  assert.match(rule("table"), /width: max-content;/);
  assert.match(rule("table"), /min-width: 100%;/);
  assert.match(rule("th,\ntd"), /min-width: 9rem;/);
  assert.match(rule(".table-wrap"), /overflow-x: auto;/);
});

test("the lede keeps its own measure, and a desktop frame its size from before the wide column", () => {
  assert.match(rule(".content .lede"), /max-width: 60ch;/);
  assert.match(rule(".frame img"), /max-width: min\(100%, 40rem\);/);
  assert.match(rule(".box-panel .frame img"), /max-width: min\(100%, 40rem\);/);
  assert.match(rule(".box-panel .frame.phone img"), /max-height: 28rem;/);
});
