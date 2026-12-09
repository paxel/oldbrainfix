//! The text of Word documents and OpenDocument texts as Markdown
//! (obf-1235, ADR 0047), within the subset of ADR 0033: headings, bold,
//! italic, lists, tables and links; strike-through, code and code blocks
//! too for a rich paste (obf-1174, `html.rs`); as the Dart core's
//! `file_markdown.dart` writes it, character for character.

use std::collections::HashMap;

use super::{
    Event, MAX_REPEAT, Parts, Tag, Xml, inline_mark, local, relationships, repeated, whole,
};
use crate::markdown;
use crate::transcript_prompts::dart_trim;

/// A run of text read out of a document, with its formats.
#[derive(Default)]
pub(super) struct Run {
    pub(super) text: String,
    pub(super) bold: bool,
    pub(super) italic: bool,
    /// Where the link it is in leads; `None` outside a link.
    pub(super) link: Option<String>,
    /// Struck through, and code (obf-1174).
    pub(super) strike: bool,
    pub(super) code: bool,
}

impl Run {
    fn same_format(&self, other: &Run) -> bool {
        other.bold == self.bold
            && other.italic == self.italic
            && other.link == self.link
            && other.strike == self.strike
            && other.code == self.code
    }
}

/// A paragraph being read: a heading of `heading` 1 or 2, else 0; an
/// item of a list, `numbered` or bulleted, `level` 0 to 2 in (two spaces
/// each, obf-1187), else `numbered` `None`; and its runs.
#[derive(Default)]
pub(super) struct Para {
    pub(super) heading: usize,
    pub(super) numbered: Option<bool>,
    pub(super) level: usize,
    pub(super) runs: Vec<Run>,
}

/// Writes a document's paragraphs and tables as Markdown: each
/// paragraph on a line, a table between blank lines.
#[derive(Default)]
pub(super) struct MarkdownOut {
    out: String,
    paras: Vec<Para>,
    /// How deep in tables the reading is; only the outermost one is
    /// written as a table, a table in a cell goes into the cell's text.
    tables: usize,
    rows: Option<Vec<Vec<String>>>,
    row: Option<(usize, Vec<String>)>,
    cell: Option<(usize, Vec<String>)>,
    span: usize,
}

impl MarkdownOut {
    /// The text written.
    pub(super) fn written(&self) -> &str {
        &self.out
    }

    /// The paragraph being read, the innermost one.
    pub(super) fn para(&mut self) -> Option<&mut Para> {
        self.paras.last_mut()
    }

    /// Starts a paragraph, inside the one being read too (a text box, a
    /// note), which is then written first.
    pub(super) fn paragraph(&mut self) {
        self.paras.push(Para::default());
    }

    /// Adds `text` to the paragraph being read, with its formats.
    fn text(&mut self, text: &str, bold: bool, italic: bool, link: Option<String>) {
        self.add(Run {
            text: text.to_string(),
            bold,
            italic,
            link,
            ..Run::default()
        });
    }

    /// Adds `run` to the paragraph being read, its line breaks as `\n`.
    pub(super) fn add(&mut self, run: Run) {
        if run.text.is_empty() {
            return;
        }
        if let Some(p) = self.paras.last_mut() {
            p.runs.push(Run {
                text: run.text.replace("\r\n", "\n").replace('\r', "\n"),
                ..run
            });
        }
    }

    /// Writes `code` as a fenced code block on lines of its own, its
    /// fences of backticks longer than any run of them in it and at
    /// least three, as `markdown::code_block` makes them; nothing for
    /// code of blanks alone or inside a table.
    pub(super) fn code_block(&mut self, code: &str) {
        if self.tables > 0 {
            return;
        }
        let lines = code.replace("\r\n", "\n").replace('\r', "\n");
        let lines = lines.trim_end_matches('\n');
        if lines.chars().all(|c| matches!(c, ' ' | '\t' | '\n')) {
            return;
        }
        let fence = "`".repeat(longest_ticks(lines).saturating_add(1).max(3));
        self.out.push_str(&format!("{fence}\n{lines}\n{fence}\n"));
    }

    /// Ends the paragraph being read: a line of its own, or in a table's
    /// cell a part of the cell's text.
    pub(super) fn end_paragraph(&mut self) {
        let Some(p) = self.paras.pop() else {
            return;
        };
        if self.tables > 0 {
            let line = inline(&p.runs, (true, true), true)
                .trim_matches(' ')
                .to_string();
            if let Some((_, parts)) = &mut self.cell
                && !line.is_empty()
            {
                parts.push(line);
            }
            return;
        }
        let prefix = match (p.heading, p.numbered) {
            (1, _) => "# ".to_string(),
            (h, _) if h > 1 => "## ".to_string(),
            (_, Some(numbered)) => format!(
                "{}{} ",
                "  ".repeat(p.level),
                if numbered { "1." } else { "-" }
            ),
            _ => String::new(),
        };
        let body = inline(&p.runs, (p.heading > 0, p.heading == 0), false);
        if !dart_trim(&body).is_empty() {
            self.out.push_str(&prefix);
            self.out.push_str(&body);
        }
        self.out.push('\n');
    }

    pub(super) fn table(&mut self) {
        if self.tables == 0 {
            self.rows = Some(Vec::new());
        }
        self.tables = self.tables.saturating_add(1);
    }

    /// Starts a row, written `repeat` times.
    pub(super) fn row(&mut self, repeat: usize) {
        if self.tables == 1 {
            self.row = Some((repeat, Vec::new()));
        }
    }

    /// Starts a cell, written `repeat` times.
    pub(super) fn cell(&mut self, repeat: usize) {
        if self.tables == 1 {
            self.cell = Some((repeat, Vec::new()));
            self.span = 1;
        }
    }

    /// The cell being read spans `span` columns: empty cells follow it.
    pub(super) fn span(&mut self, span: usize) {
        if self.tables == 1 {
            self.span = span;
        }
    }

    pub(super) fn end_cell(&mut self) {
        if self.tables != 1 {
            return;
        }
        let cell = self.cell.take();
        if let (Some((repeat, parts)), Some((_, cells))) = (cell, &mut self.row) {
            let text = parts.join(" ");
            for _ in 0..repeat {
                cells.push(text.clone());
            }
            for _ in 1..self.span {
                cells.push(String::new());
            }
        }
    }

    pub(super) fn end_row(&mut self) {
        if self.tables != 1 {
            return;
        }
        let row = self.row.take();
        if let (Some((repeat, cells)), Some(rows)) = (row, &mut self.rows) {
            for _ in 0..repeat {
                rows.push(cells.clone());
            }
        }
    }

    /// Ends a table: the outermost one is written as GFM's, its first
    /// row the header row, rows without text left out, as many columns
    /// as the last cell with text needs; nothing when no cell has text.
    pub(super) fn end_table(&mut self) {
        if self.tables == 0 {
            return;
        }
        self.tables = self.tables.saturating_sub(1);
        if self.tables > 0 {
            return;
        }
        let rows: Vec<Vec<String>> = self
            .rows
            .take()
            .unwrap_or_default()
            .into_iter()
            .filter(|row| row.iter().any(|c| !c.is_empty()))
            .collect();
        if rows.is_empty() {
            return;
        }
        let mut columns = 1;
        for row in &rows {
            for (i, cell) in row.iter().enumerate() {
                if !cell.is_empty() && i.saturating_add(1) > columns {
                    columns = i.saturating_add(1);
                }
            }
        }
        self.out.push('\n');
        for (k, row) in rows.iter().enumerate() {
            let cells: Vec<&str> = (0..columns)
                .map(|i| row.get(i).map_or("", String::as_str))
                .collect();
            self.out.push_str(&format!("| {} |\n", cells.join(" | ")));
            if k == 0 {
                self.out
                    .push_str(&format!("|{}\n", " --- |".repeat(columns)));
            }
        }
        self.out.push('\n');
    }
}

/// The longest run of backticks in `text`.
fn longest_ticks(text: &str) -> usize {
    let mut longest = 0;
    let mut run: usize = 0;
    for c in text.chars() {
        run = if c == '`' { run.saturating_add(1) } else { 0 };
        longest = longest.max(run);
    }
    longest
}

/// `runs` as one line's Markdown, or several where they break the line:
/// runs alike joined, each one's text escaped ([`markdown::escape`]),
/// bold, italic and struck through ones between `**`, `*` and `~~`
/// where `emphasis` asks for them, code between backticks, runs in a
/// link as its label. `one_line` writes tabs and line breaks as spaces;
/// in a table's `cell` a `|` of code is `\|`.
fn inline(runs: &[Run], (one_line, emphasis): (bool, bool), cell: bool) -> String {
    let mut merged: Vec<Run> = Vec::new();
    for run in runs {
        let text = if one_line {
            run.text.replace(['\t', '\n'], " ")
        } else {
            run.text.clone()
        };
        let kept = Run {
            text,
            bold: emphasis && run.bold,
            italic: emphasis && run.italic,
            link: destination(run.link.as_deref()),
            strike: emphasis && run.strike,
            code: run.code,
        };
        match merged.last_mut() {
            Some(last) if last.same_format(&kept) => last.text.push_str(&kept.text),
            _ => merged.push(kept),
        }
    }
    let mut out = String::new();
    let mut k = 0;
    while let Some(first) = merged.get(k) {
        let link = first.link.clone();
        let mut label = String::new();
        loop {
            if let Some(run) = merged.get(k) {
                label.push_str(&emphasised(run, cell));
            }
            k = k.saturating_add(1);
            match (&link, merged.get(k)) {
                (Some(link), Some(next)) if next.link.as_ref() == Some(link) => {}
                _ => break,
            }
        }
        match link {
            Some(link) if !dart_trim(&label).is_empty() && !label.contains('\n') => {
                out.push_str(&format!("[{label}]({link})"));
            }
            _ => out.push_str(&label),
        }
    }
    out
}

/// The text of `run` escaped, or as code ([`code_span`]), each of its
/// lines between the marks of its formats, the spaces at their ends
/// outside them.
fn emphasised(run: &Run, cell: bool) -> String {
    let emphasis = match (run.bold, run.italic) {
        (true, true) => "***",
        (true, false) => "**",
        (false, true) => "*",
        (false, false) => "",
    };
    let strike = if run.strike { "~~" } else { "" };
    let marks = format!("{strike}{emphasis}");
    let closing = format!("{emphasis}{strike}");
    let lines: Vec<String> = run
        .text
        .split('\n')
        .map(|line| {
            if marks.is_empty() && !run.code {
                return markdown::escape(line);
            }
            let core = line.trim_matches(white);
            if core.is_empty() {
                return line.to_string();
            }
            let start = line
                .len()
                .saturating_sub(line.trim_start_matches(white).len());
            let end = start.saturating_add(core.len());
            let inner = if run.code {
                code_span(core, cell)
            } else {
                markdown::escape(core)
            };
            format!(
                "{}{marks}{inner}{closing}{}",
                line.get(..start).unwrap_or_default(),
                line.get(end..).unwrap_or_default()
            )
        })
        .collect();
    lines.join("\n")
}

/// `code` between runs of backticks longer than any in it, a space
/// inside both where it starts or ends with one; in a table's `cell`
/// each `|` as `\|`, which code there shows as `|` (ADR 0033).
fn code_span(code: &str, cell: bool) -> String {
    let ticks = "`".repeat(longest_ticks(code).saturating_add(1));
    let pad = if code.starts_with('`') || code.ends_with('`') {
        " "
    } else {
        ""
    };
    let kept = if cell {
        code.replace('|', "\\|")
    } else {
        code.to_string()
    };
    format!("{ticks}{pad}{kept}{pad}{ticks}")
}

/// Whether `c` counts as space next to an emphasis mark (ADR 0033).
fn white(c: char) -> bool {
    matches!(
        c,
        ' ' | '\t' | '\u{0C}' | '\u{A0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200A}' | '\u{202F}' | '\u{205F}' | '\u{3000}'
    )
}

/// The destination a link to `target` is written with: a web or mail
/// address, its spaces as `%20`, with no other blank or control
/// character, no `<`, `>` or `\`, and its parentheses balanced; `None`
/// for any other, whose label stays as text.
fn destination(target: Option<&str>) -> Option<String> {
    let kept = target?.trim_matches(' ').replace(' ', "%20");
    let lower = kept.to_ascii_lowercase();
    if !lower.starts_with("http://")
        && !lower.starts_with("https://")
        && !lower.starts_with("mailto:")
    {
        return None;
    }
    let mut depth = 0usize;
    for b in kept.bytes() {
        if b <= 0x20 || matches!(b, 0x7f | b'<' | b'>' | b'\\') {
            return None;
        }
        if b == b'(' {
            depth = depth.saturating_add(1);
        }
        if b == b')' {
            depth = depth.checked_sub(1)?;
        }
    }
    (depth == 0).then_some(kept)
}

/// A Word on/off property such as `<w:b/>`: on unless its value says
/// off.
fn on_off(tag: &Tag) -> bool {
    !matches!(
        tag.attribute("val").as_deref(),
        Some("0" | "false" | "off" | "none")
    )
}

#[derive(Default)]
struct DocxStyle {
    name: Option<String>,
    based_on: Option<String>,
    outline: Option<usize>,
    num_id: Option<String>,
    ilvl: Option<usize>,
    bold: Option<bool>,
    italic: Option<bool>,
}

/// The paragraph and character styles of a Word document
/// (`word/styles.xml`), by their ids.
struct DocxStyles {
    styles: HashMap<String, DocxStyle>,
}

impl DocxStyles {
    fn read(xml: Option<&str>) -> DocxStyles {
        let mut styles: HashMap<String, DocxStyle> = HashMap::new();
        let Some(xml) = xml else {
            return DocxStyles { styles };
        };
        let mut current: Option<String> = None;
        let (mut in_paragraph, mut in_run) = (0usize, 0usize);
        for event in Xml::new(xml) {
            match event {
                Event::Start(tag) => {
                    let name = local(tag.name);
                    if name == "style" && !tag.empty {
                        let id = tag.attribute("styleId").unwrap_or_default();
                        styles.insert(id.clone(), DocxStyle::default());
                        current = Some(id);
                        continue;
                    }
                    match name {
                        "pPr" if !tag.empty => in_paragraph = in_paragraph.saturating_add(1),
                        "rPr" if !tag.empty => in_run = in_run.saturating_add(1),
                        _ => {}
                    }
                    let Some(style) = current.as_ref().and_then(|id| styles.get_mut(id)) else {
                        continue;
                    };
                    match name {
                        "name" => style.name = tag.attribute("val"),
                        "basedOn" => style.based_on = tag.attribute("val"),
                        "outlineLvl" if in_paragraph > 0 => {
                            style.outline = whole(&tag.attribute("val").unwrap_or_default());
                        }
                        "numId" if in_paragraph > 0 => style.num_id = tag.attribute("val"),
                        "ilvl" if in_paragraph > 0 => {
                            style.ilvl = whole(&tag.attribute("val").unwrap_or_default());
                        }
                        "b" if in_run > 0 && in_paragraph == 0 => style.bold = Some(on_off(&tag)),
                        "i" if in_run > 0 && in_paragraph == 0 => style.italic = Some(on_off(&tag)),
                        _ => {}
                    }
                }
                Event::End(name) => match local(name) {
                    "style" => current = None,
                    "pPr" => in_paragraph = in_paragraph.saturating_sub(1),
                    "rPr" => in_run = in_run.saturating_sub(1),
                    _ => {}
                },
                Event::Text(_) => {}
            }
        }
        DocxStyles { styles }
    }

    /// The first value `get` finds on the style `id` or the styles it is
    /// based on, at most 16 deep.
    fn find<T>(&self, id: Option<&str>, get: impl Fn(&DocxStyle) -> Option<T>) -> Option<T> {
        let mut at = id.map(str::to_string);
        for _ in 0..16 {
            let style = self.styles.get(at.as_ref()?)?;
            if let Some(value) = get(style) {
                return Some(value);
            }
            at = style.based_on.clone();
        }
        None
    }

    /// The heading level of the paragraph style `id`: its outline level,
    /// else its name "heading 1" to "heading 9" or "Title" (an id of that
    /// form for a style not defined); 0 for none.
    fn heading(&self, id: Option<&str>) -> usize {
        let Some(id) = id else {
            return 0;
        };
        if !self.styles.contains_key(id) {
            return named(id);
        }
        self.find(Some(id), |s| match s.outline {
            Some(outline) => Some(if outline < 9 {
                outline.saturating_add(1)
            } else {
                0
            }),
            None => Some(named(s.name.as_deref().unwrap_or_default())).filter(|n| *n > 0),
        })
        .unwrap_or(0)
    }
}

/// The heading level the style name `name` says, 0 for none.
fn named(name: &str) -> usize {
    let lower = name.to_ascii_lowercase().replace(' ', "");
    if lower == "title" {
        return 1;
    }
    match lower.strip_prefix("heading").and_then(whole) {
        Some(level) if (1..=9).contains(&level) => level,
        _ => 0,
    }
}

/// What the numbering of a Word document (`word/numbering.xml`) makes
/// of each list's levels: by the list's id and the level, whether its
/// items are numbered (`Some(true)`), bulleted (`Some(false)`) or have no
/// mark (`None`). A level not found is bulleted.
fn docx_numbering(xml: Option<&str>) -> HashMap<(String, usize), Option<bool>> {
    let mut out = HashMap::new();
    let Some(xml) = xml else {
        return out;
    };
    let mut formats: HashMap<(String, usize), String> = HashMap::new();
    let mut lists: HashMap<String, String> = HashMap::new();
    let (mut abstract_id, mut level, mut list): (Option<String>, Option<usize>, Option<String>) =
        (None, None, None);
    for event in Xml::new(xml) {
        match event {
            Event::Start(tag) => match local(tag.name) {
                "abstractNum" if !tag.empty => abstract_id = tag.attribute("abstractNumId"),
                "lvl" if !tag.empty => level = whole(&tag.attribute("ilvl").unwrap_or_default()),
                "numFmt" => {
                    if let (Some(a), Some(l)) = (&abstract_id, level) {
                        formats.insert((a.clone(), l), tag.attribute("val").unwrap_or_default());
                    }
                }
                "num" if !tag.empty => list = tag.attribute("numId"),
                "abstractNumId" => {
                    if let (Some(n), Some(a)) = (&list, tag.attribute("val")) {
                        lists.insert(n.clone(), a);
                    }
                }
                _ => {}
            },
            Event::End(name) => match local(name) {
                "abstractNum" => abstract_id = None,
                "lvl" => level = None,
                "num" => list = None,
                _ => {}
            },
            Event::Text(_) => {}
        }
    }
    for (list, abstract_id) in &lists {
        for ((a, l), format) in &formats {
            if a == abstract_id {
                let kind = match format.as_str() {
                    "bullet" => Some(false),
                    "none" => None,
                    _ => Some(true),
                };
                out.insert((list.clone(), *l), kind);
            }
        }
    }
    out
}

/// The paragraph properties of a Word paragraph being read.
#[derive(Default)]
struct DocxPara {
    style: Option<String>,
    outline: Option<usize>,
    num_id: Option<String>,
    ilvl: Option<usize>,
}

/// The text of a Word document as Markdown (obf-1235): each paragraph
/// on a line, a heading by its style or outline level, an item of a list
/// by its numbering, a table as GFM's, bold, italic and links to web and
/// mail addresses; tabs and line breaks as written, deleted text and
/// field codes left out.
pub(super) fn docx(parts: &mut Parts) -> String {
    let Some(xml) = parts.text("word/document.xml") else {
        return String::new();
    };
    let styles = DocxStyles::read(parts.text("word/styles.xml").as_deref());
    let numbering = docx_numbering(parts.text("word/numbering.xml").as_deref());
    let targets: HashMap<String, String> = relationships(
        &parts
            .text("word/_rels/document.xml.rels")
            .unwrap_or_default(),
    )
    .into_iter()
    .collect();
    let mut out = MarkdownOut::default();
    let mut paras: Vec<DocxPara> = Vec::new();
    let mut links: Vec<Option<String>> = Vec::new();
    let (mut in_properties, mut in_run, mut in_run_properties, mut in_text) =
        (0usize, 0usize, 0usize, 0usize);
    let (mut bold, mut italic, mut run_style): (Option<bool>, Option<bool>, Option<String>) =
        (None, None, None);
    let write = |out: &mut MarkdownOut,
                 paras: &[DocxPara],
                 links: &[Option<String>],
                 (bold, italic, run_style): (Option<bool>, Option<bool>, Option<&str>),
                 text: &str| {
        let style = paras.last().and_then(|p| p.style.as_deref());
        let bold = bold
            .or_else(|| styles.find(run_style, |s| s.bold))
            .or_else(|| styles.find(style, |s| s.bold))
            .unwrap_or(false);
        let italic = italic
            .or_else(|| styles.find(run_style, |s| s.italic))
            .or_else(|| styles.find(style, |s| s.italic))
            .unwrap_or(false);
        out.text(text, bold, italic, links.last().cloned().flatten());
    };
    let end_paragraph = |out: &mut MarkdownOut, paras: &mut Vec<DocxPara>| {
        if out.para().is_some()
            && let Some(props) = paras.pop()
        {
            let level = match props.outline {
                Some(outline) => {
                    if outline < 9 {
                        outline.saturating_add(1)
                    } else {
                        0
                    }
                }
                None => styles.heading(props.style.as_deref()),
            };
            let style = props.style.as_deref();
            let num_id = props
                .num_id
                .or_else(|| styles.find(style, |s| s.num_id.clone()));
            let ilvl = props
                .ilvl
                .or_else(|| styles.find(style, |s| s.ilvl))
                .unwrap_or(0);
            if let Some(p) = out.para() {
                p.heading = if level > 1 { 2 } else { level };
                if let Some(num_id) = num_id.filter(|n| level == 0 && n != "0") {
                    p.numbered = numbering
                        .get(&(num_id, ilvl))
                        .copied()
                        .unwrap_or(Some(false));
                    p.level = ilvl.min(2);
                }
            }
        }
        out.end_paragraph();
    };
    for event in Xml::new(&xml) {
        match event {
            Event::Start(tag) => {
                let name = local(tag.name);
                let props = paras.last_mut();
                match name {
                    "p" => {
                        paras.push(DocxPara::default());
                        out.paragraph();
                        if tag.empty {
                            end_paragraph(&mut out, &mut paras);
                        }
                    }
                    "pPr" if !tag.empty => in_properties = in_properties.saturating_add(1),
                    "pStyle" if in_properties > 0 => {
                        if let Some(props) = props {
                            props.style = tag.attribute("val");
                        }
                    }
                    "outlineLvl" if in_properties > 0 => {
                        if let Some(props) = props {
                            props.outline = whole(&tag.attribute("val").unwrap_or_default());
                        }
                    }
                    "numId" if in_properties > 0 => {
                        if let Some(props) = props {
                            props.num_id = tag.attribute("val");
                        }
                    }
                    "ilvl" if in_properties > 0 => {
                        if let Some(props) = props {
                            props.ilvl = whole(&tag.attribute("val").unwrap_or_default());
                        }
                    }
                    "r" if !tag.empty => {
                        in_run = in_run.saturating_add(1);
                        (bold, italic, run_style) = (None, None, None);
                    }
                    "rPr" if !tag.empty && in_run > 0 => {
                        in_run_properties = in_run_properties.saturating_add(1)
                    }
                    "b" if in_run_properties > 0 => bold = Some(on_off(&tag)),
                    "i" if in_run_properties > 0 => italic = Some(on_off(&tag)),
                    "rStyle" if in_run_properties > 0 => run_style = tag.attribute("val"),
                    "t" if !tag.empty => in_text = in_text.saturating_add(1),
                    "tab" if tag.empty && in_run > 0 => {
                        write(
                            &mut out,
                            &paras,
                            &links,
                            (bold, italic, run_style.as_deref()),
                            "\t",
                        );
                    }
                    "br" | "cr" if tag.empty => {
                        write(
                            &mut out,
                            &paras,
                            &links,
                            (bold, italic, run_style.as_deref()),
                            "\n",
                        );
                    }
                    "hyperlink" if !tag.empty => {
                        links.push(tag.attribute("id").and_then(|id| targets.get(&id).cloned()));
                    }
                    "tbl" if !tag.empty => out.table(),
                    "tr" if !tag.empty => out.row(1),
                    "tc" if !tag.empty => out.cell(1),
                    "gridSpan" => {
                        let span = whole(&tag.attribute("val").unwrap_or_default()).unwrap_or(1);
                        out.span(span.clamp(1, MAX_REPEAT));
                    }
                    _ => {}
                }
            }
            Event::End(name) => match local(name) {
                "p" => end_paragraph(&mut out, &mut paras),
                "pPr" => in_properties = in_properties.saturating_sub(1),
                "r" => {
                    in_run = in_run.saturating_sub(1);
                    (bold, italic, run_style) = (None, None, None);
                }
                "rPr" => in_run_properties = in_run_properties.saturating_sub(1),
                "t" => in_text = in_text.saturating_sub(1),
                "hyperlink" => {
                    links.pop();
                }
                "tbl" => out.end_table(),
                "tr" => out.end_row(),
                "tc" => out.end_cell(),
                _ => {}
            },
            Event::Text(text) => {
                if in_text > 0 {
                    write(
                        &mut out,
                        &paras,
                        &links,
                        (bold, italic, run_style.as_deref()),
                        &text,
                    );
                }
            }
        }
    }
    out.out
}

/// An OpenDocument style: the style it is based on, and whether it makes
/// text bold and italic, `None` where it does not say.
type OdtStyle = (Option<String>, Option<bool>, Option<bool>);

/// The text styles and list styles of an OpenDocument text, from
/// `styles.xml` and then `content.xml`.
#[derive(Default)]
struct OdtStyles {
    /// Each style by its name: the style it is based on, and whether it
    /// makes text bold and italic, `None` where it does not say.
    styles: HashMap<String, OdtStyle>,
    /// Each list style by its name: by level from 1, whether its items
    /// are numbered.
    lists: HashMap<String, HashMap<usize, bool>>,
}

impl OdtStyles {
    fn read(&mut self, xml: Option<&str>) {
        let Some(xml) = xml else {
            return;
        };
        let (mut style, mut list): (Option<String>, Option<String>) = (None, None);
        for event in Xml::new(xml) {
            match event {
                Event::Start(tag) => match local(tag.name) {
                    "style" => {
                        let name = tag.attribute("name");
                        if let Some(name) = &name {
                            self.styles.insert(
                                name.clone(),
                                (tag.attribute("parent-style-name"), None, None),
                            );
                        }
                        style = if tag.empty { None } else { name };
                    }
                    "text-properties" => {
                        if let Some((_, b, i)) = style.as_ref().and_then(|s| self.styles.get_mut(s))
                        {
                            if let Some(weight) = tag.attribute("font-weight") {
                                *b = Some(weight == "bold" || whole(&weight).unwrap_or(0) >= 600);
                            }
                            if let Some(slant) = tag.attribute("font-style") {
                                *i = Some(slant == "italic" || slant == "oblique");
                            }
                        }
                    }
                    "list-style" => {
                        list = if tag.empty {
                            None
                        } else {
                            tag.attribute("name")
                        };
                        if let Some(list) = &list {
                            self.lists.insert(list.clone(), HashMap::new());
                        }
                    }
                    "list-level-style-number" => {
                        if let (Some(list), Some(level)) =
                            (&list, whole(&tag.attribute("level").unwrap_or_default()))
                            && let Some(levels) = self.lists.get_mut(list)
                        {
                            levels
                                .insert(level, tag.attribute("num-format").as_deref() != Some(""));
                        }
                    }
                    "list-level-style-bullet" | "list-level-style-image" => {
                        if let (Some(list), Some(level)) =
                            (&list, whole(&tag.attribute("level").unwrap_or_default()))
                            && let Some(levels) = self.lists.get_mut(list)
                        {
                            levels.insert(level, false);
                        }
                    }
                    _ => {}
                },
                Event::End(name) => match local(name) {
                    "style" => style = None,
                    "list-style" => list = None,
                    _ => {}
                },
                Event::Text(_) => {}
            }
        }
    }

    /// Whether the style `name` makes text bold (`italic` false) or
    /// italic, by it or the styles it is based on, at most 16 deep;
    /// `None` where none says.
    fn says(&self, name: Option<&str>, italic: bool) -> Option<bool> {
        let mut at = name.map(str::to_string);
        for _ in 0..16 {
            let (parent, b, i) = self.styles.get(at.as_ref()?)?;
            if let Some(value) = if italic { i } else { b } {
                return Some(*value);
            }
            at = parent.clone();
        }
        None
    }

    /// Whether the items of the list style `name` at `level` are
    /// numbered; bulleted where it does not say.
    fn numbered(&self, name: Option<&str>, level: usize) -> bool {
        name.and_then(|n| self.lists.get(n))
            .and_then(|levels| levels.get(&level))
            .copied()
            .unwrap_or(false)
    }
}

/// The text of an OpenDocument text as Markdown (obf-1235): each
/// paragraph and heading on a line, a heading by its outline level, an
/// item of a list by its list style, a table as GFM's, bold, italic and
/// links to web and mail addresses; spaces, tabs and line breaks as
/// written, tracked deletions left out.
pub(super) fn odt(parts: &mut Parts) -> String {
    let Some(xml) = parts.text("content.xml") else {
        return String::new();
    };
    let mut styles = OdtStyles::default();
    styles.read(parts.text("styles.xml").as_deref());
    styles.read(Some(&xml));
    let mut out = MarkdownOut::default();
    let (mut in_body, mut in_paragraph, mut in_deleted) = (0usize, 0usize, 0usize);
    // Each paragraph's and span's style, innermost last.
    let mut formats: Vec<Option<String>> = Vec::new();
    let mut links: Vec<Option<String>> = Vec::new();
    // The style of each list, innermost last; an inner one without its
    // own has its outer one's.
    let mut lists: Vec<Option<String>> = Vec::new();
    let mut item = false;
    let says = |formats: &[Option<String>], italic: bool| {
        formats
            .iter()
            .rev()
            .find_map(|style| styles.says(style.as_deref(), italic))
            .unwrap_or(false)
    };
    let write = |out: &mut MarkdownOut,
                 formats: &[Option<String>],
                 links: &[Option<String>],
                 text: &str| {
        out.text(
            text,
            says(formats, false),
            says(formats, true),
            links.last().cloned().flatten(),
        );
    };
    let start_paragraph =
        |out: &mut MarkdownOut, tag: &Tag, lists: &[Option<String>], item: &mut bool| {
            out.paragraph();
            if let Some(p) = out.para() {
                if local(tag.name) == "h" {
                    let level =
                        whole(&tag.attribute("outline-level").unwrap_or_default()).unwrap_or(1);
                    p.heading = if level > 1 { 2 } else { 1 };
                } else if *item && let Some(list) = lists.last() {
                    p.numbered = Some(styles.numbered(list.as_deref(), lists.len()));
                    p.level = lists.len().saturating_sub(1).min(2);
                }
            }
            *item = false;
        };
    for event in Xml::new(&xml) {
        let reading = in_body > 0 && in_deleted == 0;
        match event {
            Event::Start(tag) => {
                let name = local(tag.name);
                if tag.empty {
                    if !reading {
                        continue;
                    }
                    match name {
                        "p" | "h" => {
                            start_paragraph(&mut out, &tag, &lists, &mut item);
                            out.end_paragraph();
                        }
                        "table-cell" | "covered-table-cell" => {
                            out.cell(repeated(&tag, "number-columns-repeated"));
                            out.end_cell();
                        }
                        "table-row" => {
                            out.row(repeated(&tag, "number-rows-repeated"));
                            out.end_row();
                        }
                        _ if in_paragraph > 0 => {
                            let mut mark = String::new();
                            inline_mark(&tag, &mut mark);
                            write(&mut out, &formats, &links, &mark);
                        }
                        _ => {}
                    }
                    continue;
                }
                match name {
                    "body" => in_body = in_body.saturating_add(1),
                    "tracked-changes" => in_deleted = in_deleted.saturating_add(1),
                    _ if !reading => {}
                    "p" | "h" => {
                        in_paragraph = in_paragraph.saturating_add(1);
                        start_paragraph(&mut out, &tag, &lists, &mut item);
                        formats.push(tag.attribute("style-name"));
                    }
                    "span" => formats.push(tag.attribute("style-name")),
                    "a" => links.push(tag.attribute("href")),
                    "list" => {
                        let style = tag
                            .attribute("style-name")
                            .or_else(|| lists.last().cloned().flatten());
                        lists.push(style);
                    }
                    "list-item" => item = true,
                    "list-header" => item = false,
                    "table" => out.table(),
                    "table-row" => out.row(repeated(&tag, "number-rows-repeated")),
                    "table-cell" | "covered-table-cell" => {
                        out.cell(repeated(&tag, "number-columns-repeated"));
                    }
                    _ => {}
                }
            }
            Event::End(name) => match local(name) {
                "body" => in_body = in_body.saturating_sub(1),
                "tracked-changes" => in_deleted = in_deleted.saturating_sub(1),
                _ if !reading => {}
                "p" | "h" => {
                    in_paragraph = in_paragraph.saturating_sub(1);
                    formats.pop();
                    out.end_paragraph();
                }
                "span" => {
                    formats.pop();
                }
                "a" => {
                    links.pop();
                }
                "list" => {
                    lists.pop();
                    item = false;
                }
                "list-item" => item = false,
                "table" => out.end_table(),
                "table-row" => out.end_row(),
                "table-cell" | "covered-table-cell" => out.end_cell(),
                _ => {}
            },
            Event::Text(text) => {
                if reading && in_paragraph > 0 {
                    write(&mut out, &formats, &links, &text);
                }
            }
        }
    }
    out.out
}
