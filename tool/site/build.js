#!/usr/bin/env node
// Builds the documentation site (#44), as Catlog builds its own:
// site/<lang>/**/*.html fragments with a front-matter comment -> site-dist/
// with full pages, the assets, a search index per language, a 404 page and
// the root redirect. Two trees, en and de, authored page for page; a page
// without its twin in the other tree fails the build. One version only:
// the site describes the release it was built from.
// Zero dependencies; Node 22+. Usage:
//   node tool/site/build.js [--src site] [--out site-dist] [--base /] [--serve [port]]

import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import http from "node:http";
import { fileURLToPath } from "node:url";
import { REPO_ROOT, decodeEntities, escapeHtml, readVersion, slugify, stripTags } from "./common.js";
import { glossaryTerms, voiceProblems } from "./voice.js";
import { glossaryHovers, markTerms } from "./glossary-terms.js";
import { generatedPages } from "./generated.js";
export const REPO_URL = "https://github.com/paxel/oldbrainfix";
export const SITE_URL = "https://paxel.github.io/oldbrainfix/";

/** The two trees, and what the header calls them. */
export const LANGS = [
  { id: "en", label: "English", switchLabel: "Deutsch", switchTo: "de" },
  { id: "de", label: "Deutsch", switchLabel: "English", switchTo: "en" },
];

/** The sections of the navigation, labelled per language. */
export const TRACKS = [
  { id: "guide", label: { en: "Guide", de: "Anleitung" } },
  { id: "compendium", label: { en: "Compendium", de: "Kompendium" } },
  { id: "reference", label: { en: "Reference", de: "Nachschlagen" } },
];

/** The chrome's words per language; the pages carry their own. */
export const UI = {
  en: {
    overview: "Overview",
    noChapters: "No chapters yet",
    onThisPage: "On this page",
    search: "Search the docs",
    searchLabel: "Search the documentation",
    searchResults: "Search results",
    skip: "Skip to content",
    openNav: "Open navigation",
    switchTheme: "Switch theme",
    toDark: "Switch to dark theme",
    copyLink: "Copy link to",
    copyLinkTitle: "Copy link to this section",
    notFound: "Page not found",
    notFoundLede: "There is nothing at this address. The page may have moved, or the link is older than the site.",
    notFoundHelp: "Try the search box above (press /) or start from the",
    overviewLink: "overview",
    versionTitle: "Old Brain Fix version",
    projectLinks: "Project links",
    whatsNew: "What's new",
    language: "Language",
    noMatches: "No matches",
    searchUnavailable: "Search unavailable",
    results: "results",
    result: "result",
    linkCopied: "Link copied",
    copyFailed: "Could not copy automatically; the heading is selected",
    device: "Device",
    phone: "Phone",
    desktop: "Desktop",
    moreDetails: "More details",
    inDepth: "All about it, with examples",
  },
  de: {
    overview: "Übersicht",
    noChapters: "Noch keine Kapitel",
    onThisPage: "Auf dieser Seite",
    search: "Doku durchsuchen",
    searchLabel: "Die Dokumentation durchsuchen",
    searchResults: "Suchergebnisse",
    skip: "Zum Inhalt springen",
    openNav: "Navigation öffnen",
    switchTheme: "Farbschema wechseln",
    toDark: "Zum dunklen Farbschema wechseln",
    copyLink: "Link kopieren zu",
    copyLinkTitle: "Link zu diesem Abschnitt kopieren",
    notFound: "Seite nicht gefunden",
    notFoundLede: "Unter dieser Adresse gibt es nichts. Die Seite ist umgezogen, oder der Link ist älter als die Seite.",
    notFoundHelp: "Versuch die Suche oben (Taste /) oder fang bei der",
    overviewLink: "Übersicht an",
    versionTitle: "Version von Old Brain Fix",
    projectLinks: "Projektlinks",
    whatsNew: "Was ist neu",
    language: "Sprache",
    noMatches: "Keine Treffer",
    searchUnavailable: "Suche nicht verfügbar",
    results: "Treffer",
    result: "Treffer",
    linkCopied: "Link kopiert",
    copyFailed: "Konnte nicht automatisch kopieren; die Überschrift ist markiert",
    device: "Gerät",
    phone: "Handy",
    desktop: "Desktop",
    moreDetails: "Mehr Details",
    inDepth: "Alles dazu, mit Beispielen",
  },
};

const FRONT_MATTER_KEYS = ["title", "track", "order", "summary", "alias"];

// No web fonts: the site loads nothing from anyone but GitHub Pages, as the
// privacy policy it carries promises; the system's own fonts are used.

// ---------------------------------------------------------------------------
// Small helpers live in common.js, shared with the generated pages.

export { REPO_ROOT, escapeHtml, decodeEntities, stripTags, slugify, readVersion };

function collectIds(html) {
  const ids = new Set();
  const re = /\sid\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>"']+))/g;
  let m;
  while ((m = re.exec(html)) !== null) ids.add(m[1] ?? m[2] ?? m[3]);
  return ids;
}

// ---------------------------------------------------------------------------
// Front matter: <!-- page: title="…" track="start" order=1 summary="…" alias="privacy-policy.html" -->

export function parseFrontMatter(source, file = "page") {
  const match = /^\s*<!--\s*page:([\s\S]*?)-->/.exec(source);
  if (!match) throw new Error(`${file}: missing front matter (<!-- page: … -->)`);
  const meta = {};
  const pair = /^([a-z]+)\s*=\s*(?:"([^"]*)"|([^\s"]+))(?:\s+|$)/;
  let rest = match[1].trim();
  while (rest.length) {
    const m = pair.exec(rest);
    if (!m) {
      throw new Error(
        `${file}: cannot read front matter at "${rest.slice(0, 40)}": expected key="value" ` +
          `pairs; a bare value is a single token, values with spaces must be quoted`,
      );
    }
    if (!FRONT_MATTER_KEYS.includes(m[1])) {
      throw new Error(`${file}: unknown front-matter key "${m[1]}"`);
    }
    meta[m[1]] = m[2] !== undefined ? m[2] : m[3];
    rest = rest.slice(m[0].length);
  }
  if (!meta.title) throw new Error(`${file}: front matter has no title`);
  if (meta.track && !TRACKS.some((t) => t.id === meta.track)) {
    throw new Error(`${file}: unknown track "${meta.track}"`);
  }
  const order = meta.order === undefined ? 0 : Number(meta.order);
  if (Number.isNaN(order)) throw new Error(`${file}: order "${meta.order}" is not a number`);
  return {
    meta: {
      title: meta.title,
      track: meta.track || "",
      order,
      summary: meta.summary || "",
      alias: meta.alias || "",
    },
    body: source.slice(match[0].length).trim(),
  };
}

// ---------------------------------------------------------------------------
// Headings: ids, copy-link anchors, table of contents, section text.

export function processHeadings(body, ui = UI.en) {
  const used = collectIds(body);
  const emitted = new Set();
  const headings = [];
  const matches = [];
  const re = /<(h[23])(\s[^>]*)?>([\s\S]*?)<\/\1>/g;
  let m;
  while ((m = re.exec(body)) !== null) {
    const [whole, tag, attrs = "", inner] = m;
    const text = stripTags(inner);
    const authored = /\sid\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+))/.exec(attrs);
    const base = authored ? (authored[1] ?? authored[2] ?? authored[3]) : slugify(text);
    let id = base;
    let n = 1;
    while (authored ? emitted.has(id) : used.has(id)) id = `${base}-${++n}`;
    emitted.add(id);
    used.add(id);
    headings.push({ level: Number(tag[1]), id, text });
    const rest = attrs.replace(/\sid\s*=\s*(?:"[^"]*"|'[^']*'|[^\s>"']+)/, "");
    const anchor =
      `<a class="anchor" href="#${id}" aria-label="${escapeHtml(ui.copyLink)} ${escapeHtml(text)}" ` +
      `title="${escapeHtml(ui.copyLinkTitle)}">#</a>`;
    matches.push({
      start: m.index,
      end: m.index + whole.length,
      html: `<${tag} id="${id}"${rest}>${inner}${anchor}</${tag}>`,
    });
  }
  let html = "";
  let cursor = 0;
  const sections = [];
  for (let i = 0; i < matches.length; i++) {
    html += body.slice(cursor, matches[i].start) + matches[i].html;
    cursor = matches[i].end;
    const next = i + 1 < matches.length ? matches[i + 1].start : body.length;
    sections.push(stripTags(body.slice(cursor, next)));
  }
  html += body.slice(cursor);
  const intro = stripTags(body.slice(0, matches.length ? matches[0].start : body.length));
  return { html, headings, intro, sections };
}

// ---------------------------------------------------------------------------
// The guide's boxes (#171, docs/agents/guide-writing.md). A section of a guide
// page starts with a short box, authored as
//
//   <guide-box name="start-new">
//   <h2>Start new</h2>
//   <p>What it is for, in one line.</p>
//   <box-tab device="phone" alt="…"><li>Tap <strong>New</strong>.</li>…</box-tab>
//   <box-tab device="desktop" alt="…"><li>…</li></box-tab>
//   </guide-box>
//
// and built into a section with Phone and Desktop tabs, each tab with its
// steps and its frame, light and dark, under
// assets/frames/<device>/<lang>/<theme>/<page>/<name>.png, and a link to
// the box's section in the compendium (obf-1334), which holds everything
// else: reasons, exceptions, examples. The rules hold only on pages with a
// box; the others are left as they are.

export const BOX_DEVICES = ["phone", "desktop"];
export const BOX_MAX_STEPS = 5;
export const BOX_MAX_WORDS = 12;

const BOX = /<guide-box\b([^>]*)>([\s\S]*?)<\/guide-box>/g;

function attr(attrs, name) {
  const m = new RegExp(`\\s${name}\\s*=\\s*"([^"]*)"`).exec(attrs);
  return m ? m[1] : undefined;
}

/** Words of a step: the tokens with a letter or a digit, so "+" and "▸" are none. */
export function countWords(html) {
  return stripTags(html)
    .split(/\s+/)
    .filter((w) => /[\p{L}\p{N}]/u.test(w)).length;
}

/** Width and height from a PNG's header. */
function pngSize(file) {
  const head = Buffer.alloc(24);
  const fd = fs.openSync(file, "r");
  try {
    fs.readSync(fd, head, 0, 24, 0);
  } finally {
    fs.closeSync(fd);
  }
  return { width: head.readUInt32BE(16), height: head.readUInt32BE(20) };
}

/** The boxes of a page in the authored form, checked against the rules; [] for a page without one. */
export function parseBoxes(page, srcDir) {
  const where = page.url;
  const pageName = path.posix.basename(page.path, ".html");
  const boxes = [];
  for (const m of page.body.matchAll(BOX)) {
    const name = attr(m[1], "name");
    if (!name || !/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name)) {
      throw new Error(`${where}: a box needs a name of lower-case words joined by "-", got "${name ?? ""}"`);
    }
    const fail = (why) => new Error(`${where}: box "${name}": ${why}`);
    if (boxes.some((b) => b.name === name)) throw new Error(`${where}: two boxes named "${name}"`);
    let rest = m[2];
    const heading = /<h2\b([^>]*)>([\s\S]*?)<\/h2>/.exec(rest);
    if (!heading) throw fail("no <h2> heading");
    rest = rest.replace(heading[0], "");
    const tabs = [];
    rest = rest.replace(/<box-tab\b([^>]*)>([\s\S]*?)<\/box-tab>/g, (_, attrs, inner) => {
      tabs.push({ device: attr(attrs, "device"), alt: attr(attrs, "alt"), inner });
      return "";
    });
    if (/<box-more>/.test(rest)) throw fail(`details go into its section of compendium/${pageName}.html, not into <box-more>`);
    rest = rest.trim();
    const purpose = /^<p>([\s\S]*?)<\/p>/.exec(rest);
    if (!purpose) {
      if (!rest) throw fail("no purpose, the one line <p> under the heading");
      throw fail(`unexpected content "${rest.slice(0, 60)}"`);
    }
    const left = rest.slice(purpose[0].length).trim();
    if (left) throw fail(`unexpected content "${left.slice(0, 60)}"`);
    for (const tab of tabs) {
      if (!BOX_DEVICES.includes(tab.device)) throw fail(`a tab for "${tab.device}", not phone or desktop`);
    }
    const panels = BOX_DEVICES.map((device) => {
      const found = tabs.filter((t) => t.device === device);
      if (found.length === 0) throw fail(`no ${device} tab`);
      if (found.length > 1) throw fail(`two ${device} tabs`);
      const tab = found[0];
      if (!tab.alt) throw fail(`the ${device} tab has no alt text for its frame`);
      const items = [...tab.inner.matchAll(/<li>([\s\S]*?)<\/li>/g)].map((s) => s[1].trim());
      const loose = tab.inner.replace(/<li>[\s\S]*?<\/li>/g, "").trim();
      if (loose) throw fail(`the ${device} tab holds more than its steps: "${loose.slice(0, 60)}"`);
      if (items.length === 0) throw fail(`the ${device} tab has no steps`);
      if (items.length > BOX_MAX_STEPS) {
        throw fail(`the ${device} tab has ${items.length} steps, more than ${BOX_MAX_STEPS}`);
      }
      for (const item of items) {
        const words = countWords(item);
        if (words > BOX_MAX_WORDS) {
          throw fail(`a ${device} step has ${words} words, more than ${BOX_MAX_WORDS}: "${stripTags(item)}"`);
        }
      }
      let size = null;
      for (const lang of LANGS.map((l) => l.id)) {
        for (const theme of ["light", "dark"]) {
          const rel = `assets/frames/${device}/${lang}/${theme}/${pageName}/${name}.png`;
          const file = path.join(srcDir, ...rel.split("/"));
          if (!fs.existsSync(file)) throw fail(`the ${device} tab has no frame ${rel}`);
          if (lang === page.lang && theme === "light") size = pngSize(file);
        }
      }
      return { device, alt: tab.alt, items, size };
    });
    const authored = /\sid\s*=\s*"([^"]*)"/.exec(heading[1]);
    boxes.push({
      name,
      id: authored ? authored[1] : slugify(heading[2]),
      heading: heading[2].trim(),
      purpose: purpose[1].trim(),
      panels,
      whole: m[0],
    });
  }
  if (boxes.length) {
    const outside = page.body.replace(BOX, "");
    const loose = /<h2\b[^>]*>([\s\S]*?)<\/h2>/.exec(outside);
    if (loose) throw new Error(`${where}: the section "${stripTags(loose[1])}" is not a box; on a page of boxes every section starts with one`);
  }
  return boxes;
}

/** The built form of a box: its section with the tabs, the panels and the details. */
export function renderBox(box, page) {
  const ui = UI[page.lang];
  const rel = relPrefix(page.url);
  const pageName = path.posix.basename(page.path, ".html");
  const id = box.id;
  const tabs = box.panels
    .map(
      (p, i) =>
        `<button type="button" role="tab" id="${id}-${p.device}-tab" aria-controls="${id}-${p.device}" ` +
        `aria-selected="${i === 0}" tabindex="${i === 0 ? 0 : -1}" data-device="${p.device}">${escapeHtml(ui[p.device])}</button>`,
    )
    .join("\n");
  const panels = box.panels
    .map((p) => {
      const shot = (theme) =>
        `<img class="shot-${theme}" src="${rel}assets/frames/${p.device}/${page.lang}/${theme}/${pageName}/${box.name}.png" ` +
        `alt="${escapeHtml(p.alt)}" width="${p.size.width}" height="${p.size.height}" loading="lazy">`;
      return (
        `<div class="box-panel" role="tabpanel" id="${id}-${p.device}" aria-labelledby="${id}-${p.device}-tab" data-device="${p.device}" tabindex="0">\n` +
        `<p class="box-device">${escapeHtml(ui[p.device])}</p>\n` +
        `<ol class="box-steps">\n${p.items.map((i) => `<li>${i}</li>`).join("\n")}\n</ol>\n` +
        `<figure class="frame${p.device === "phone" ? " phone" : ""}">\n${shot("light")}\n${shot("dark")}\n</figure>\n` +
        `</div>`
      );
    })
    .join("\n");
  const more = `\n<p class="box-deep"><a href="../compendium/${pageName}.html#${box.name}">${escapeHtml(ui.inDepth)}</a></p>`;
  return (
    `<section class="box" aria-labelledby="${id}">\n<h2 id="${id}">${box.heading}</h2>\n` +
    `<p class="box-purpose">${box.purpose}</p>\n` +
    `<div class="box-tabs" role="tablist" aria-label="${escapeHtml(ui.device)}" hidden>\n${tabs}\n</div>\n` +
    `${panels}${more}\n</section>`
  );
}

// ---------------------------------------------------------------------------
// The compendium (obf-1334): the guide's detailed twin. Each guide page with
// boxes has a page of the same name under compendium/, with one section per
// box, named as the box, in the boxes' order:
//
//   <compendium-section name="start-new">
//   <h2>Start new</h2>
//   <p>Everything about it, with examples.</p>
//   </compendium-section>
//
// Its heading's anchor is the box's name, which the box links to.

const SECTION = /<compendium-section\b([^>]*)>([\s\S]*?)<\/compendium-section>/g;

/** The sections of a compendium page, checked; each with its name, heading and body. */
export function parseSections(page) {
  const where = page.url;
  const sections = [];
  for (const m of page.body.matchAll(SECTION)) {
    const name = attr(m[1], "name");
    if (!name) throw new Error(`${where}: a compendium section needs a name`);
    const fail = (why) => new Error(`${where}: section "${name}": ${why}`);
    if (sections.some((s) => s.name === name)) throw new Error(`${where}: two sections named "${name}"`);
    const inner = m[2].trim();
    const heading = /^<h2\b([^>]*)>([\s\S]*?)<\/h2>/.exec(inner);
    if (!heading) throw fail("it starts with no <h2> heading");
    if (/\sid\s*=/.test(heading[1])) throw fail("its heading's anchor is the section's name; give it no id");
    const body = inner.slice(heading[0].length).trim();
    if (!stripTags(body).trim()) throw fail("it says nothing under its heading");
    sections.push({ name, heading: heading[2].trim(), body, whole: m[0] });
  }
  const outside = page.body.replace(SECTION, "");
  const loose = /<h2\b[^>]*>([\s\S]*?)<\/h2>/.exec(outside);
  if (loose) throw new Error(`${where}: the heading "${stripTags(loose[1])}" is outside a compendium section`);
  return sections;
}

/** The built form of a compendium section. */
function renderSection(section) {
  return `<section class="deep" aria-labelledby="${section.name}">\n<h2 id="${section.name}">${section.heading}</h2>\n${section.body}\n</section>`;
}

// A picture in a compendium section (obf-1344), light and dark like a box's:
//
//   <compendium-frame device="phone" frame="capture-and-sort/edit" alt="…">Caption</compendium-frame>
//
// `frame` is the path under assets/frames/<device>/<lang>/<theme>/ without
// .png: a guide box's frame, or one drawn for the compendium under
// compendium/<page>/. Every language and theme must have it.

const FRAME = /<compendium-frame\b([^>]*)>([\s\S]*?)<\/compendium-frame>/g;

/** The page's body with each <compendium-frame> built, checked against the files. */
export function renderFrames(page, srcDir) {
  const rel = relPrefix(page.url);
  return page.body.replace(FRAME, (_, attrs, caption) => {
    const device = attr(attrs, "device");
    const frame = attr(attrs, "frame");
    const alt = attr(attrs, "alt");
    const fail = (why) => new Error(`${page.url}: compendium frame "${frame}": ${why}`);
    if (!BOX_DEVICES.includes(device)) throw fail(`device "${device}", not phone or desktop`);
    if (!frame || !/^[a-z0-9-]+(\/[a-z0-9-]+)+$/.test(frame)) throw fail("no frame path such as page/name");
    if (!alt) throw fail("no alt text");
    let size = null;
    for (const lang of LANGS.map((l) => l.id)) {
      for (const theme of ["light", "dark"]) {
        const file = path.join(srcDir, "assets", "frames", device, lang, theme, ...frame.split("/")) + ".png";
        if (!fs.existsSync(file)) throw fail(`no file assets/frames/${device}/${lang}/${theme}/${frame}.png`);
        if (lang === page.lang && theme === "light") size = pngSize(file);
      }
    }
    const shot = (theme) =>
      `<img class="shot-${theme}" src="${rel}assets/frames/${device}/${page.lang}/${theme}/${frame}.png" ` +
      `alt="${escapeHtml(alt)}" width="${size.width}" height="${size.height}" loading="lazy">`;
    const text = caption.trim();
    return (
      `<figure class="frame${device === "phone" ? " phone" : ""}">\n${shot("light")}\n${shot("dark")}\n` +
      (text ? `<figcaption>${text}</figcaption>\n` : "") +
      `</figure>`
    );
  });
}

/**
 * Checks that every guide page with boxes has its compendium page, with one
 * section per box in the same order, and none for a box that is not there.
 */
function expandCompendium(pages, boxesOf, srcDir) {
  const compendium = pages.filter((p) => p.track === "compendium" || p.path.startsWith("compendium/"));
  const sectionsOf = new Map(compendium.map((p) => [p, parseSections(p)]));
  for (const [page, boxes] of boxesOf) {
    if (!boxes.length || page.track !== "guide") continue;
    const name = path.posix.basename(page.path);
    const twin = compendium.find((p) => p.lang === page.lang && p.path === `compendium/${name}`);
    if (!twin) throw new Error(`${page.url}: no ${page.lang}/compendium/${name} for its boxes`);
    const want = boxes.map((b) => b.name);
    const have = sectionsOf.get(twin).map((s) => s.name);
    if (want.join() !== have.join()) {
      throw new Error(`${twin.url}: sections ${have.join(", ")} differ from the boxes of ${page.url}: ${want.join(", ")}`);
    }
  }
  for (const [page, sections] of sectionsOf) {
    const guide = pages.find((p) => p.lang === page.lang && p.path === `guide/${path.posix.basename(page.path)}`);
    if (sections.length && !guide) throw new Error(`${page.url}: no guide page of the same name for its sections`);
    for (const section of sections) page.body = page.body.replace(section.whole, () => renderSection(section));
    page.body = renderFrames(page, srcDir);
  }
}

/**
 * Checks and builds the boxes of every page, twins holding the same boxes in
 * the same order, and fills each guide start page's <guide-questions> with
 * every box of its language as a link: none can be missed.
 */
export function expandGuide(pages, srcDir) {
  const boxesOf = new Map();
  for (const page of pages) boxesOf.set(page, parseBoxes(page, srcDir));
  const [first, ...others] = LANGS.map((l) => l.id);
  for (const page of pages.filter((p) => others.includes(p.lang))) {
    const twin = pages.find((p) => p.lang === first && p.path === page.path);
    const mine = boxesOf.get(page).map((b) => b.name);
    const theirs = twin ? boxesOf.get(twin).map((b) => b.name) : mine;
    if (mine.join() !== theirs.join()) {
      throw new Error(`${page.url}: boxes ${mine.join(", ")} differ from ${twin.url}: ${theirs.join(", ")}`);
    }
  }
  expandCompendium(pages, boxesOf, srcDir);
  for (const [page, boxes] of boxesOf) {
    for (const box of boxes) page.body = page.body.replace(box.whole, () => renderBox(box, page));
  }
  const QUESTIONS = /<guide-questions><\/guide-questions>/;
  for (const lang of LANGS.map((l) => l.id)) {
    const withBoxes = pages.filter((p) => p.lang === lang && p.track === "guide" && boxesOf.get(p).length);
    const index = pages.find((p) => p.url === `${lang}/guide/index.html`);
    if (!index || !QUESTIONS.test(index.body)) {
      if (withBoxes.length) throw new Error(`${lang}/guide/index.html: no <guide-questions> for the boxes of the guide`);
      continue;
    }
    const groups = withBoxes
      .map((p) => {
        const href = path.posix.relative(path.posix.dirname(index.path), p.path);
        const items = boxesOf
          .get(p)
          .map((b) => `<li><a href="${href}#${b.id}">${escapeHtml(stripTags(b.heading))}</a></li>`)
          .join("\n");
        return `<p class="questions-page">${escapeHtml(p.title)}</p>\n<ul>\n${items}\n</ul>`;
      })
      .join("\n");
    index.body = index.body.replace(QUESTIONS, () => `<div class="questions">\n${groups}\n</div>`);
  }
  return pages;
}

// ---------------------------------------------------------------------------
// Pages, nav and search index. A page's url is `<lang>/<track>/<name>.html`;
// `path` is the part after the language, the same in both trees.

export function loadPages(srcDir) {
  const pages = [];
  for (const lang of LANGS) {
    const root = path.join(srcDir, lang.id);
    if (!fs.existsSync(root)) throw new Error(`${srcDir}: no ${lang.id}/ tree`);
    const walk = (dir) => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(full);
        else if (entry.name.endsWith(".html")) {
          const rel = path.relative(root, full).split(path.sep).join("/");
          const url = `${lang.id}/${rel}`;
          const { meta, body } = parseFrontMatter(fs.readFileSync(full, "utf8"), url);
          pages.push({ ...meta, lang: lang.id, path: rel, url, body });
        }
      }
    };
    walk(root);
  }
  return sortPages(pages);
}

/** Language, then landing page, then tracks in order, then page order. */
export function sortPages(pages) {
  const langNo = (id) => LANGS.findIndex((l) => l.id === id);
  const trackNo = (id) => (id ? TRACKS.findIndex((t) => t.id === id) : -1);
  return pages.sort(
    (a, b) =>
      langNo(a.lang) - langNo(b.lang) ||
      trackNo(a.track) - trackNo(b.track) ||
      a.order - b.order ||
      a.url.localeCompare(b.url),
  );
}

/** Every page of one language has its sibling in the other; the trees never drift apart. */
export function checkSiblings(pages) {
  for (const lang of LANGS) {
    const other = LANGS.find((l) => l.id === lang.switchTo);
    const theirs = new Set(pages.filter((p) => p.lang === other.id).map((p) => p.path));
    for (const page of pages.filter((p) => p.lang === lang.id)) {
      if (!theirs.has(page.path)) {
        throw new Error(`${page.url}: no ${other.id} sibling (expected ${other.id}/${page.path})`);
      }
    }
  }
}

export function buildNav(pages, lang) {
  return TRACKS.map((track) => ({
    id: track.id,
    label: track.label[lang],
    pages: pages
      .filter((p) => p.lang === lang && p.track === track.id)
      .sort((a, b) => a.order - b.order || a.title.localeCompare(b.title))
      .map(({ title, url, order, summary }) => ({ title, url, order, summary })),
  }));
}

export function buildIndex(pages, lang) {
  const trackLabel = (id) => TRACKS.find((t) => t.id === id)?.label[lang] || "";
  return pages
    .filter((p) => p.lang === lang)
    .map((page) => {
      const { headings, intro, sections } = processHeadings(page.body, UI[lang]);
      return {
        title: page.title,
        track: trackLabel(page.track),
        url: page.path,
        summary: page.summary,
        intro,
        headings: headings.map((h, i) => ({ id: h.id, text: h.text, body: sections[i] || "" })),
      };
    });
}

// ---------------------------------------------------------------------------
// Rendering

function relPrefix(url) {
  const depth = url.split("/").length - 1;
  return depth === 0 ? "" : "../".repeat(depth);
}

function renderNav(nav, currentUrl, rel, lang, ui) {
  const link = (p) =>
    `<li><a href="${rel}${p.url}"${p.url === currentUrl ? ' aria-current="page"' : ""}>${escapeHtml(p.title)}</a></li>`;
  const homeUrl = `${lang}/index.html`;
  const home = `<a class="nav-home" href="${rel}${homeUrl}"${currentUrl === homeUrl ? ' aria-current="page"' : ""}>${escapeHtml(ui.overview)}</a>`;
  const tracks = nav
    .map(
      (t) =>
        `<section class="nav-track" aria-label="${escapeHtml(t.label)}"><p class="eyebrow">${escapeHtml(t.label)}</p>` +
        (t.pages.length
          ? `<ul>${t.pages.map(link).join("")}</ul>`
          : `<p class="nav-empty">${escapeHtml(ui.noChapters)}</p>`) +
        `</section>`,
    )
    .join("");
  return home + tracks;
}

function renderToc(headings, ui) {
  if (!headings.length) return "";
  const items = headings
    .map((h) => `<li class="toc-l${h.level}"><a href="#${h.id}">${escapeHtml(h.text)}</a></li>`)
    .join("");
  return `<aside class="toc" aria-label="${escapeHtml(ui.onThisPage)}">\n<p class="eyebrow">${escapeHtml(ui.onThisPage)}</p><ol>${items}</ol>\n</aside>\n`;
}

/** The same page in the other language, or that language's start page. */
export function switchHref(page, pages) {
  const lang = LANGS.find((l) => l.id === page.lang);
  const sibling = pages.find((p) => p.lang === lang.switchTo && p.path === page.path);
  return sibling ? sibling.url : `${lang.switchTo}/index.html`;
}

const BRAND = (rel) =>
  `<img class="mark" src="${rel}assets/icon.png" width="28" height="28" alt="">`;

function shell({ lang, title, summary, rel, root, nav, currentUrl, eyebrow, main, toc, version, switchTo, whatsNew }) {
  const ui = UI[lang];
  const chip = `<span class="chip" title="${escapeHtml(ui.versionTitle)}">v${escapeHtml(version)}</span>`;
  const language = LANGS.find((l) => l.id === lang);
  const i18n = {
    noMatches: ui.noMatches,
    searchUnavailable: ui.searchUnavailable,
    results: ui.results,
    result: ui.result,
    linkCopied: ui.linkCopied,
    copyFailed: ui.copyFailed,
    openNav: ui.openNav,
    closeNav: lang === "de" ? "Navigation schließen" : "Close navigation",
    toLight: lang === "de" ? "Zum hellen Farbschema wechseln" : "Switch to light theme",
    toDark: ui.toDark,
  };
  return `<!doctype html>
<html lang="${lang}" data-root="${root}" data-lang="${lang}" data-i18n='${escapeHtml(JSON.stringify(i18n)).replace(/'/g, "&#39;")}'>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)} — Old Brain Fix</title>
${summary ? `<meta name="description" content="${escapeHtml(summary)}">\n` : ""}<script>try{var t=localStorage.getItem("oldbrainfix-theme");if(t==="light"||t==="dark"){document.documentElement.setAttribute("data-theme",t)}}catch(e){}</script>
<link rel="stylesheet" href="${rel}assets/site.css">
<link rel="icon" href="${rel}assets/icon.png" type="image/png">
</head>
<body>
<a class="skip" href="#content">${escapeHtml(ui.skip)}</a>
<div class="sr-only" id="live" aria-live="polite" aria-atomic="true"></div>
<header class="site-header">
<button class="nav-toggle" type="button" aria-controls="sidebar" aria-expanded="false" aria-label="${escapeHtml(ui.openNav)}"><span class="nav-toggle-bars" aria-hidden="true"></span></button>
<a class="brand" href="${rel}${lang}/index.html">${BRAND(rel)}<span class="brand-name">Old Brain Fix</span></a>
${chip}
<div class="search" role="search">
<input class="search-input" id="search" type="search" placeholder="${escapeHtml(ui.search)}" aria-label="${escapeHtml(ui.searchLabel)}" role="combobox" aria-autocomplete="list" aria-controls="search-results" aria-expanded="false" autocomplete="off" spellcheck="false">
<kbd class="search-kbd" aria-hidden="true">/</kbd>
<ul class="search-results" id="search-results" role="listbox" aria-label="${escapeHtml(ui.searchResults)}" hidden></ul>
</div>
<a class="lang-switch" href="${rel}${switchTo}" lang="${language.switchTo}" hreflang="${language.switchTo}" aria-label="${escapeHtml(ui.language)}: ${escapeHtml(language.switchLabel)}">${escapeHtml(language.switchLabel)}</a>
<button class="theme-toggle" type="button" aria-label="${escapeHtml(ui.toDark)}" title="${escapeHtml(ui.switchTheme)}">
<svg class="icon-sun" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><circle cx="12" cy="12" r="4" fill="currentColor"/><g stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></g></svg>
<svg class="icon-moon" viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z" fill="currentColor"/></svg>
</button>
</header>
<div class="layout">
<nav class="sidebar" id="sidebar" aria-label="${lang === "de" ? "Dokumentation" : "Documentation"}">
${renderNav(nav, currentUrl, rel, lang, ui)}
</nav>
<main class="content" id="content" tabindex="-1">
${eyebrow ? `<p class="eyebrow track-eyebrow">${escapeHtml(eyebrow)}</p>\n` : ""}${main}
</main>
${toc}</div>
<footer class="site-footer">
<span>Old Brain Fix ${chip}</span>
<nav aria-label="${escapeHtml(ui.projectLinks)}"><a href="${REPO_URL}">GitHub</a>${whatsNew ? `<a href="${rel}${whatsNew}">${escapeHtml(ui.whatsNew)}</a>` : ""}</nav>
</footer>
<script src="${rel}assets/site.js" defer></script>
</body>
</html>
`;
}

/** The pages the build writes itself keep their text as it is: no glossary term is marked on them. */
const UNMARKED = new Set(["reference/glossary.html", "reference/whats-new.html"]);

export function renderPage(page, { navs, version, pages, url = page.url, terms = {} }) {
  const rel = relPrefix(url);
  const ui = UI[page.lang];
  const { html, headings } = processHeadings(page.body, ui);
  // An alias at the root sees the page's relative links from one level up.
  const linked = url === page.url ? html : html.replace(/(href|src)="\.\.\//g, `$1="${page.lang}/`);
  // Glossary hovers (obf-1415, glossary-terms.js).
  const marked = UNMARKED.has(page.path)
    ? linked
    : markTerms(linked, terms[page.lang] ?? [], `${rel}${page.lang}/reference/glossary.html`);
  const body = marked
    .replace(/<table(\s[^>]*)?>[\s\S]*?<\/table>/g, (t) => `<div class="table-wrap">${t}</div>`);
  const track = TRACKS.find((t) => t.id === page.track);
  const main = `<h1>${escapeHtml(page.title)}</h1>\n${body}`;
  return shell({
    lang: page.lang,
    title: page.title,
    summary: page.summary,
    rel,
    root: rel || "./",
    nav: navs[page.lang],
    currentUrl: page.url,
    eyebrow: track ? track.label[page.lang] : "",
    main,
    toc: renderToc(headings, ui),
    version,
    switchTo: switchHref(page, pages),
    whatsNew: pages.find((p) => p.lang === page.lang && p.path === "reference/whats-new.html")?.url,
  });
}

export function render404({ navs, version, base = "/" }) {
  const ui = UI.en;
  const main = `<h1>${escapeHtml(ui.notFound)}</h1>
<p class="lede">${escapeHtml(ui.notFoundLede)}</p>
<p>${escapeHtml(ui.notFoundHelp)} <a href="${base}en/index.html">${escapeHtml(ui.overviewLink)}</a>.</p>
<p lang="de">${escapeHtml(UI.de.notFoundLede)} <a href="${base}de/index.html">${escapeHtml(UI.de.overview)}</a>.</p>`;
  return shell({
    lang: "en",
    title: ui.notFound,
    summary: "",
    rel: base,
    root: base,
    nav: navs.en,
    currentUrl: "",
    eyebrow: "404",
    main,
    toc: "",
    version,
    switchTo: "de/index.html",
  });
}

/** The root page: German browsers go to de/, everyone else to en/; without script the links are there. */
export function renderRoot() {
  return `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Old Brain Fix</title>
<script>var l=(navigator.language||"").toLowerCase().slice(0,2)==="de"?"de":"en";location.replace(l+"/index.html")</script>
<meta http-equiv="refresh" content="1; url=en/index.html">
<link rel="icon" href="assets/icon.png" type="image/png">
</head>
<body>
<p><a href="en/index.html">English</a> · <a href="de/index.html" lang="de">Deutsch</a></p>
</body>
</html>
`;
}

// ---------------------------------------------------------------------------
// Link check

const ATTR_LINK = /\s(?:xlink:)?(?:href|src)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>"']+))/g;
const SRCSET = /\ssrcset\s*=\s*(?:"([^"]*)"|'([^']*)')/g;
const CSS_URL = /url\(\s*(?:"([^"]*)"|'([^']*)'|([^)"']*))\s*\)/g;

/** Every link (href, src, srcset candidates, CSS url()) in one output file. */
export function extractLinks(file, content) {
  const links = [];
  if (file.endsWith(".css")) {
    for (const m of content.matchAll(CSS_URL)) links.push((m[1] ?? m[2] ?? m[3]).trim());
    return links;
  }
  if (!file.endsWith(".html")) return links;
  for (const m of content.matchAll(ATTR_LINK)) links.push(m[1] ?? m[2] ?? m[3]);
  for (const m of content.matchAll(SRCSET)) {
    for (const candidate of (m[1] ?? m[2]).split(",")) {
      const url = candidate.trim().split(/\s+/)[0];
      if (url) links.push(url);
    }
  }
  return links;
}

const EXTERNAL = /^(https?:|mailto:|data:|tel:)/i;

/** files: Map<relativePath, content> of every output file. Throws on the first broken link or anchor. */
export function checkLinks(files, { base = "/" } = {}) {
  const ids = new Map();
  for (const [file, html] of files) if (file.endsWith(".html")) ids.set(file, collectIds(html));
  const asIndex = (target) => `${target.replace(/\/$/, "")}/index.html`;
  const exists = (target) => files.has(target) || files.has(asIndex(target));
  for (const [file, content] of files) {
    for (const link of extractLinks(file, content)) {
      if (EXTERNAL.test(link)) continue;
      const hashAt = link.indexOf("#");
      const fragment = hashAt >= 0 ? link.slice(hashAt + 1) : "";
      let target = (hashAt >= 0 ? link.slice(0, hashAt) : link).replace(/\?.*$/, "");
      if (target.startsWith("/")) {
        if (!target.startsWith(base)) {
          throw new Error(`Broken link in ${file}: "${link}" is outside the site base ${base}`);
        }
        target = target.slice(base.length) || "index.html";
      } else if (target) {
        target = path.posix.normalize(path.posix.join(path.posix.dirname(file), target));
        if (target === "." || target === "./") target = "index.html";
      }
      let resolved = target || file;
      if (target) {
        if (!exists(resolved)) {
          throw new Error(`Broken link in ${file}: "${link}" does not resolve to a file in the output`);
        }
        if (!files.has(resolved)) resolved = asIndex(resolved);
      }
      if (fragment && !ids.get(resolved)?.has(fragment)) {
        throw new Error(`Broken link in ${file}: "${link}" points to a missing anchor #${fragment}`);
      }
    }
  }
}

// Authored pages must not use root-relative links: on GitHub Pages the site
// lives under /oldbrainfix/, so "/en/x.html" breaks there however it looks locally.
function rejectRootRelativeLinks(page) {
  for (const link of extractLinks(page.url, page.body)) {
    if (link.startsWith("/")) {
      throw new Error(
        `Broken link in ${page.url}: "${link}" is root-relative; the site is served under a ` +
          `path on GitHub Pages, use a relative link`,
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Build

function copyDir(from, to, files) {
  fs.mkdirSync(to, { recursive: true });
  for (const entry of fs.readdirSync(from, { withFileTypes: true })) {
    const src = path.join(from, entry.name);
    const dst = path.join(to, entry.name);
    if (entry.isDirectory()) copyDir(src, dst, files);
    else {
      fs.copyFileSync(src, dst);
      files.push(dst);
    }
  }
}

const isInside = (dir, parent) => {
  const rel = path.relative(parent, dir);
  return rel !== "" && !rel.startsWith("..") && !path.isAbsolute(rel);
};

/** The output folder is wiped; refuse anything that is not clearly a build output. */
function guardOutDir(outDir, srcDir) {
  const tmp = fs.realpathSync(os.tmpdir());
  const out = path.resolve(outDir);
  if (!isInside(out, REPO_ROOT) && !isInside(out, tmp)) {
    throw new Error(`Refusing to wipe ${out}: the output folder must be inside the repository or the temp dir`);
  }
  const src = path.resolve(srcDir);
  if (out === src || isInside(src, out)) {
    throw new Error(`Refusing to wipe ${out}: it contains the source folder ${src}`);
  }
}

/** Every page of the site in nav order and checked: both trees, each page with its sibling. */
/**
 * The quickstart's voice on every guide page (obf-1335, voice.js); the
 * glossary rule only where the site has its German glossary, which a test
 * site may leave out.
 */
function checkVoice(pages, srcDir) {
  const terms = fs.existsSync(path.join(srcDir, "glossary.de.md")) ? glossaryTerms(REPO_ROOT, srcDir) : {};
  for (const page of pages.filter((p) => p.track === "guide")) {
    const problems = voiceProblems(page, terms);
    if (problems.length) throw new Error(`${page.url}: ${problems[0]}`);
  }
}

export function collectPages({ srcDir = path.join(REPO_ROOT, "site"), generated = [] } = {}) {
  const pages = loadPages(srcDir);
  for (const page of generated) {
    if (pages.some((p) => p.url === page.url)) {
      throw new Error(`${page.url}: an authored page shadows the generated page`);
    }
    pages.push(page);
  }
  sortPages(pages);
  for (const lang of LANGS) {
    if (!pages.some((p) => p.url === `${lang.id}/index.html`)) {
      throw new Error(`${srcDir}: no ${lang.id}/index.html`);
    }
  }
  checkSiblings(pages);
  for (const page of pages) rejectRootRelativeLinks(page);
  checkVoice(pages, srcDir);
  expandGuide(pages, srcDir);
  return pages;
}

export function buildSite({
  srcDir = path.join(REPO_ROOT, "site"),
  outDir = path.join(REPO_ROOT, "site-dist"),
  version = readVersion(fs.readFileSync(path.join(REPO_ROOT, "pubspec.yaml"), "utf8")),
  base = "/",
  assetsDir = path.join(srcDir, "assets"),
  pages = null,
  generated = [],
} = {}) {
  if (!base.startsWith("/") || !base.endsWith("/")) {
    throw new Error(`--base must start and end with "/": got "${base}"`);
  }
  guardOutDir(outDir, srcDir);
  if (!pages) pages = collectPages({ srcDir, generated });
  const navs = Object.fromEntries(LANGS.map((l) => [l.id, buildNav(pages, l.id)]));
  // The hovers need both glossaries, which a test site may leave out.
  const terms = fs.existsSync(path.join(srcDir, "glossary.de.md")) ? glossaryHovers(REPO_ROOT, srcDir) : {};
  const ctx = { navs, version, pages, base, terms };

  fs.rmSync(outDir, { recursive: true, force: true });
  fs.mkdirSync(outDir, { recursive: true });

  const files = new Map();
  for (const page of pages) {
    files.set(page.url, renderPage(page, ctx));
    // An alias is the same page at a second address, for links the stores hold.
    if (page.alias) {
      if (page.alias.includes("/") || !page.alias.endsWith(".html")) {
        throw new Error(`${page.url}: alias "${page.alias}" must be a plain root file name`);
      }
      if (files.has(page.alias)) throw new Error(`${page.url}: alias "${page.alias}" is taken`);
      files.set(page.alias, renderPage(page, { ...ctx, url: page.alias }));
    }
  }
  files.set("404.html", render404(ctx));
  files.set("index.html", renderRoot());

  const copied = [];
  if (fs.existsSync(assetsDir)) copyDir(assetsDir, path.join(outDir, "assets"), copied);
  for (const file of copied) {
    const rel = path.relative(outDir, file).split(path.sep).join("/");
    if (!files.has(rel)) files.set(rel, /\.(css|js|html|svg)$/.test(rel) ? fs.readFileSync(file, "utf8") : "");
  }

  checkLinks(files, { base });

  for (const [rel, html] of files) {
    if (!rel.endsWith(".html")) continue;
    const dest = path.join(outDir, rel);
    fs.mkdirSync(path.dirname(dest), { recursive: true });
    fs.writeFileSync(dest, html);
  }
  for (const lang of LANGS) {
    fs.writeFileSync(
      path.join(outDir, lang.id, "search-index.json"),
      JSON.stringify(buildIndex(pages, lang.id), null, 0),
    );
  }
  fs.writeFileSync(path.join(outDir, ".nojekyll"), "");
  return { pages: pages.length, outDir, version };
}

// ---------------------------------------------------------------------------
// Preview server

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".webp": "image/webp",
  ".ico": "image/x-icon",
  ".txt": "text/plain; charset=utf-8",
};

export function resolveRequest(root, urlPath) {
  let decoded;
  try {
    decoded = decodeURIComponent(urlPath);
  } catch {
    return null;
  }
  let file = path.resolve(root, `.${decoded}`);
  const rel = path.relative(root, file);
  if (rel.startsWith("..") || path.isAbsolute(rel)) return null;
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, "index.html");
  return fs.existsSync(file) ? file : null;
}

export function serve(outDir, port, host = "127.0.0.1") {
  const root = path.resolve(outDir);
  const server = http.createServer((req, res) => {
    const urlPath = new URL(req.url, "http://localhost").pathname;
    let file = resolveRequest(root, urlPath);
    let status = 200;
    if (!file) {
      file = path.join(root, "404.html");
      status = 404;
    }
    res.writeHead(status, { "content-type": MIME[path.extname(file)] || "application/octet-stream" });
    fs.createReadStream(file).pipe(res);
  });
  server.listen(port, host, () => {
    const { port: bound } = server.address();
    console.log(`Serving ${root} at http://${host}:${bound}/ (Ctrl+C to stop)`);
  });
  return server;
}

// ---------------------------------------------------------------------------
// CLI

function parseArgs(argv) {
  const opts = { serve: false, port: 8080 };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--serve") {
      opts.serve = true;
      if (/^\d+$/.test(argv[i + 1] || "")) opts.port = Number(argv[++i]);
    } else if (arg === "--src") opts.srcDir = path.resolve(argv[++i]);
    else if (arg === "--out") opts.outDir = path.resolve(argv[++i]);
    else if (arg === "--base") opts.base = argv[++i];
    else throw new Error(`Unknown argument: ${arg}`);
  }
  return opts;
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  try {
    const opts = parseArgs(process.argv.slice(2));
    const result = buildSite({ ...opts, generated: generatedPages(opts.srcDir) });
    console.log(`Built ${result.pages} pages (v${result.version}) into ${result.outDir}`);
    if (opts.serve) serve(result.outDir, opts.port);
  } catch (err) {
    console.error(`build-site: ${err.message}`);
    process.exit(1);
  }
}
