//! A rich paste (obf-1174, ADR 0033): the HTML a clipboard carries, as
//! Word, Teams, a mail or a web page put it there, as Markdown of the
//! subset: headings, bold, italic, struck through, links, lists, tables,
//! code and code blocks, written by `markdown.rs`'s writer; as the Dart
//! core's `html_markdown.dart` reads it, character for character.

use super::markdown::{MarkdownOut, Run};
use super::{MAX_REPEAT, is_xml_space, reference, tag_end, whole};

/// The elements that stand on lines of their own: the paragraph being
/// read ends where one starts or ends.
const BLOCKS: &[&str] = &[
    "address",
    "article",
    "aside",
    "blockquote",
    "body",
    "caption",
    "dd",
    "details",
    "dialog",
    "div",
    "dl",
    "dt",
    "fieldset",
    "figcaption",
    "figure",
    "footer",
    "form",
    "h1",
    "h2",
    "h3",
    "h4",
    "h5",
    "h6",
    "header",
    "hr",
    "html",
    "li",
    "main",
    "nav",
    "ol",
    "p",
    "pre",
    "section",
    "summary",
    "table",
    "tbody",
    "td",
    "tfoot",
    "th",
    "thead",
    "tr",
    "ul",
];

/// The elements that have no end and hold nothing.
const VOID: &[&str] = &[
    "area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source",
    "track", "wbr",
];

fn block(name: &str) -> bool {
    BLOCKS.contains(&name)
}

/// What the HTML gives, in its order.
enum HtmlEvent {
    /// A start tag: its name in lower case, its raw attributes, and
    /// whether it closes itself.
    Start(String, String, bool),
    End(String),
    Text(String),
}

/// An element open while the HTML is read, and what it does to the text
/// in it: each format it sets or unsets, `None` where it says nothing.
#[derive(Default)]
struct Frame {
    name: String,
    bold: Option<bool>,
    italic: Option<bool>,
    strike: Option<bool>,
    code: bool,
    /// Whether it is a link, and where it leads.
    is_link: bool,
    link: Option<String>,
    /// A heading's level, 1 to 6; 0 for none.
    heading: usize,
    /// Whether its text is never shown: the head, a script, a style.
    skip: bool,
    /// A list's kind: numbered or bulleted; `None` for no list.
    list: Option<bool>,
    /// Whether an item's mark is written, on its first line.
    marked: bool,
    /// The level of a Word list paragraph (`mso-list: … level2 …`),
    /// from 1.
    mso_level: Option<usize>,
}

/// The formats of the text being read.
#[derive(Default)]
struct Formats {
    bold: bool,
    italic: bool,
    strike: bool,
    code: bool,
    link: Option<String>,
    heading: usize,
    skip: bool,
    pre: bool,
}

#[derive(Default)]
struct Reader {
    out: MarkdownOut,
    frames: Vec<Frame>,
    /// Whether a paragraph is open, and whether what it holds ends in a
    /// space, so the next one is dropped; line breaks still to come.
    open: bool,
    space: bool,
    breaks: usize,
    /// The code of the `<pre>` being read, outside a table; `None`
    /// outside.
    code: Option<String>,
    /// Whether the next text of `code` is its first, whose first line
    /// break HTML drops.
    code_start: bool,
    /// How deep in Word's `<![if …]>` blocks the reading is, and their
    /// text: a Word list's mark.
    ifs: usize,
    marker: String,
    /// How deep in tables the reading is.
    tables: usize,
}

impl Reader {
    fn formats(&self) -> Formats {
        let mut f = Formats::default();
        for frame in &self.frames {
            f.bold = frame.bold.unwrap_or(f.bold);
            f.italic = frame.italic.unwrap_or(f.italic);
            f.strike = frame.strike.unwrap_or(f.strike);
            f.code = f.code || frame.code;
            if frame.is_link {
                f.link.clone_from(&frame.link);
            }
            if frame.heading > 0 {
                f.heading = frame.heading;
            }
            f.skip = f.skip || frame.skip;
            f.pre = f.pre || frame.name == "pre";
        }
        f
    }

    fn start(&mut self, name: &str, attributes: &str, empty: bool) {
        if name == "![if" {
            self.ifs = self.ifs.saturating_add(1);
            return;
        }
        if self.ifs > 0 {
            return;
        }
        if block(name) {
            self.close_paragraph();
        }
        match name {
            "p" => self.close_open(
                &["p"],
                &["td", "th", "li", "div", "blockquote", "table", "body"],
            ),
            "li" => self.close_open(&["li"], &["ul", "ol", "table"]),
            "td" | "th" => self.close_open(&["td", "th"], &["tr", "table"]),
            "tr" => self.close_open(&["tr"], &["table"]),
            _ => {}
        }
        if block(name) {
            self.marker.clear();
        }
        if name == "br" {
            self.line_break();
        }
        if empty || VOID.contains(&name) {
            return;
        }
        let mut frame = Frame {
            name: name.to_string(),
            ..Frame::default()
        };
        match name {
            "b" | "strong" => frame.bold = Some(true),
            "i" | "em" => frame.italic = Some(true),
            "s" | "strike" | "del" => frame.strike = Some(true),
            "code" | "kbd" | "samp" | "tt" => frame.code = true,
            "a" => {
                frame.is_link = true;
                frame.link = attribute(attributes, "href");
            }
            "h1" | "h2" | "h3" | "h4" | "h5" | "h6" => {
                frame.heading = name
                    .as_bytes()
                    .get(1)
                    .map_or(0, |b| usize::from(b.saturating_sub(b'0')));
            }
            "head" | "title" | "script" | "style" | "template" => frame.skip = true,
            "ul" => frame.list = Some(false),
            "ol" => frame.list = Some(true),
            "table" => {
                self.tables = self.tables.saturating_add(1);
                self.out.table();
            }
            "tr" => self.out.row(1),
            "td" | "th" => {
                self.out.cell(1);
                let colspan = attribute(attributes, "colspan").unwrap_or_default();
                if let Some(span) = whole(&colspan) {
                    self.out.span(span.clamp(1, MAX_REPEAT));
                }
            }
            "pre" if self.tables == 0 && self.code.is_none() => {
                self.code = Some(String::new());
                self.code_start = true;
            }
            _ => {}
        }
        if let Some(style) = attribute(attributes, "style") {
            set_style(&mut frame, &style);
        }
        self.frames.push(frame);
    }

    /// Ends the innermost element of one of `names` the way HTML does
    /// when another starts, unless one of `stops` is open inside it.
    fn close_open(&mut self, names: &[&str], stops: &[&str]) {
        let mut found = None;
        for (i, frame) in self.frames.iter().enumerate().rev() {
            let name = frame.name.as_str();
            if names.contains(&name) {
                found = Some(i);
                break;
            }
            if stops.contains(&name) {
                break;
            }
        }
        if let Some(i) = found {
            self.end_to(i);
        }
    }

    fn end(&mut self, name: &str) {
        if name == "![if" {
            self.ifs = self.ifs.saturating_sub(1);
            return;
        }
        if self.ifs > 0 {
            return;
        }
        if let Some(i) = self.frames.iter().rposition(|f| f.name == name) {
            self.end_to(i);
            return;
        }
        if block(name) {
            self.close_paragraph();
        }
    }

    /// Ends the elements open from the innermost to the one at `index`.
    fn end_to(&mut self, index: usize) {
        while self.frames.len() > index {
            let Some(frame) = self.frames.pop() else {
                return;
            };
            let name = frame.name.as_str();
            if block(name) {
                self.close_paragraph();
            }
            match name {
                "pre" => {
                    if !self.frames.iter().any(|f| f.name == "pre")
                        && let Some(kept) = self.code.take()
                    {
                        self.out.code_block(&kept);
                    }
                }
                "td" | "th" => self.out.end_cell(),
                "tr" => self.out.end_row(),
                "table" => {
                    self.tables = self.tables.saturating_sub(1);
                    self.out.end_table();
                }
                _ => {}
            }
        }
    }

    fn line_break(&mut self) {
        if let Some(kept) = &mut self.code {
            kept.push('\n');
            self.code_start = false;
            return;
        }
        let f = self.formats();
        if f.skip {
            return;
        }
        if self.open {
            self.breaks = self.breaks.saturating_add(1);
        } else {
            self.open_paragraph(&f);
            self.close_paragraph();
        }
    }

    fn text(&mut self, raw: &str) {
        if self.ifs > 0 {
            self.marker.push_str(raw);
            return;
        }
        let f = self.formats();
        if f.skip {
            return;
        }
        if let Some(kept) = &mut self.code {
            let mut text = raw.replace("\r\n", "\n").replace('\r', "\n");
            if self.code_start && !text.is_empty() {
                if text.starts_with('\n') {
                    text.remove(0);
                }
                self.code_start = false;
            }
            kept.push_str(&text);
            return;
        }
        let mut text = if f.pre {
            raw.to_string()
        } else {
            collapse(raw)
        };
        if !self.open {
            if text.starts_with(' ') {
                text.remove(0);
            }
            if text.is_empty() {
                return;
            }
            self.open_paragraph(&f);
        }
        if self.breaks > 0 {
            self.out.add(Run {
                text: "\n".repeat(self.breaks),
                ..Run::default()
            });
            self.breaks = 0;
            self.space = true;
        }
        if self.space && text.starts_with(' ') {
            text.remove(0);
        }
        if text.is_empty() {
            return;
        }
        self.space = text.ends_with(' ');
        self.out.add(Run {
            text,
            bold: f.bold,
            italic: f.italic,
            link: f.link,
            strike: f.strike,
            code: f.code || f.pre,
        });
    }

    fn open_paragraph(&mut self, f: &Formats) {
        self.out.paragraph();
        self.open = true;
        self.space = true;
        self.breaks = 0;
        if self.tables > 0 {
            return;
        }
        let mut item = None;
        if f.heading == 0 {
            let mut marks = None;
            for (i, frame) in self.frames.iter().enumerate().rev() {
                if frame.name == "li" {
                    if !frame.marked {
                        let mut lists = 0usize;
                        let mut numbered = None;
                        for outer in self.frames.iter().take(i) {
                            if let Some(kind) = outer.list {
                                lists = lists.saturating_add(1);
                                numbered = Some(kind);
                            }
                        }
                        marks = Some(i);
                        item = Some((numbered.unwrap_or(false), lists.saturating_sub(1).min(2)));
                    }
                    break;
                }
                if let Some(level) = frame.mso_level {
                    item = Some((numbered_mark(&self.marker), level.saturating_sub(1).min(2)));
                    break;
                }
            }
            if let Some(frame) = marks.and_then(|i| self.frames.get_mut(i)) {
                frame.marked = true;
            }
        }
        let Some(p) = self.out.para() else {
            return;
        };
        if f.heading > 0 {
            p.heading = if f.heading == 1 { 1 } else { 2 };
        } else if let Some((numbered, level)) = item {
            p.numbered = Some(numbered);
            p.level = level;
        }
    }

    fn close_paragraph(&mut self) {
        if !self.open {
            return;
        }
        self.open = false;
        self.breaks = 0;
        if let Some(p) = self.out.para() {
            while let Some(last) = p.runs.last_mut() {
                let kept = last.text.trim_end_matches(' ').len();
                last.text.truncate(kept);
                if kept > 0 {
                    break;
                }
                p.runs.pop();
            }
        }
        self.out.end_paragraph();
    }

    fn read(mut self, html: &str) -> String {
        for event in events(html) {
            match event {
                HtmlEvent::Start(name, attributes, empty) => self.start(&name, &attributes, empty),
                HtmlEvent::End(name) => self.end(&name),
                HtmlEvent::Text(text) => {
                    if !text.is_empty() {
                        self.text(&text);
                    }
                }
            }
        }
        self.end_to(0);
        self.close_paragraph();
        self.out
            .written()
            .replace('\u{A0}', " ")
            .trim_matches('\n')
            .to_string()
    }
}

/// Sets the formats the CSS `style` says on `frame`.
fn set_style(frame: &mut Frame, style: &str) {
    for declaration in style.split(';') {
        let Some((property, value)) = declaration.split_once(':') else {
            continue;
        };
        let property = property.trim_matches(is_xml_space).to_ascii_lowercase();
        let value = value.trim_matches(is_xml_space).to_ascii_lowercase();
        match property.as_str() {
            "font-weight" => {
                if value == "bold" || value == "bolder" {
                    frame.bold = Some(true);
                } else if value == "normal" || value == "lighter" {
                    frame.bold = Some(false);
                } else if let Some(weight) = whole(&value) {
                    frame.bold = Some(weight >= 600);
                }
            }
            "font-style" => {
                if value.starts_with("italic") || value.starts_with("oblique") {
                    frame.italic = Some(true);
                } else if value == "normal" {
                    frame.italic = Some(false);
                }
            }
            "text-decoration" | "text-decoration-line" => {
                if value.contains("line-through") {
                    frame.strike = Some(true);
                } else if value.contains("none") {
                    frame.strike = Some(false);
                }
            }
            "mso-list" => {
                for word in value.split(' ') {
                    if let Some(level) = word.strip_prefix("level") {
                        frame.mso_level = whole(level);
                    }
                }
            }
            _ => {}
        }
    }
}

/// Whether a Word list's `mark`, such as `1.` or `a)`, numbers its
/// item; a bullet such as `·` or `o` does not.
fn numbered_mark(mark: &str) -> bool {
    let kept: Vec<char> = mark
        .chars()
        .filter(|c| !matches!(c, ' ' | '\t' | '\n' | '\r' | '\u{A0}'))
        .collect();
    kept.len() >= 2 && matches!(kept.last(), Some('.' | ')'))
}

fn html_blank(c: char) -> bool {
    matches!(c, ' ' | '\t' | '\n' | '\r' | '\u{0C}')
}

/// `text` with each run of HTML's blanks as one space.
fn collapse(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut blank = false;
    for c in text.chars() {
        if html_blank(c) {
            if !blank {
                out.push(' ');
            }
            blank = true;
        } else {
            out.push(c);
            blank = false;
        }
    }
    out
}

/// The value of the attribute `wanted` in the `attributes` of an HTML
/// tag, by its name in any case, quoted or not, its references resolved;
/// `None` where it is not there.
fn attribute(attributes: &str, wanted: &str) -> Option<String> {
    let bytes = attributes.as_bytes();
    let n = bytes.len();
    let blank = |b: u8| matches!(b, b' ' | b'\t' | b'\n' | b'\r' | 0x0C);
    // Past the end, a byte that is no blank, `=`, `/` or quote.
    let byte = |at: usize| bytes.get(at).copied().unwrap_or(b'x');
    let mut at = 0;
    while at < n {
        while at < n && (blank(byte(at)) || byte(at) == b'/') {
            at = at.saturating_add(1);
        }
        let name_start = at;
        while at < n && !blank(byte(at)) && byte(at) != b'=' && byte(at) != b'/' {
            at = at.saturating_add(1);
        }
        if at == name_start {
            break;
        }
        let name = attributes.get(name_start..at)?.to_ascii_lowercase();
        while at < n && blank(byte(at)) {
            at = at.saturating_add(1);
        }
        let mut value = "";
        if at < n && byte(at) == b'=' {
            at = at.saturating_add(1);
            while at < n && blank(byte(at)) {
                at = at.saturating_add(1);
            }
            let quote = byte(at);
            if quote == b'"' || quote == b'\'' {
                let close = bytes
                    .get(at.saturating_add(1)..)
                    .unwrap_or_default()
                    .iter()
                    .position(|b| *b == quote)
                    .map(|i| at.saturating_add(1).saturating_add(i));
                value = attributes.get(at.saturating_add(1)..close.unwrap_or(n))?;
                at = close.map_or(n, |c| c.saturating_add(1));
            } else {
                let value_start = at;
                while at < n && !blank(byte(at)) {
                    at = at.saturating_add(1);
                }
                value = attributes.get(value_start..at)?;
            }
        }
        if name == wanted {
            return Some(unescape(value));
        }
    }
    None
}

/// A forgiving reader of HTML, the same in both cores: start tags with
/// their names in lower case, end tags, and text with its references
/// resolved; comments, declarations and processing instructions skipped,
/// Word's `<![if …]>` and `<![endif]>` as the start and end of `![if`,
/// the insides of scripts and styles skipped, and a `<` that starts no
/// tag as text. It stops at the first tag that does not end.
fn events(html: &str) -> Vec<HtmlEvent> {
    let bytes = html.as_bytes();
    let lower = html.to_ascii_lowercase();
    let find =
        |what: &str, from: usize| html.get(from..)?.find(what).map(|i| from.saturating_add(i));
    let name_end = |b: u8| matches!(b, b' ' | b'\t' | b'\n' | b'\r' | 0x0C | b'/' | b'>');
    let mut out = Vec::new();
    let mut at = 0;
    while at < html.len() {
        if bytes.get(at) != Some(&b'<') {
            let stop = find("<", at).unwrap_or(html.len());
            out.push(HtmlEvent::Text(unescape(
                html.get(at..stop).unwrap_or_default(),
            )));
            at = stop;
            continue;
        }
        let rest = html.get(at..).unwrap_or_default();
        if rest.starts_with("<!--") {
            let Some(end) = find("-->", at.saturating_add(4)) else {
                break;
            };
            at = end.saturating_add(3);
            continue;
        }
        if rest.starts_with("<![") {
            let Some(end) = find(">", at.saturating_add(3)) else {
                break;
            };
            let inner = lower.get(at.saturating_add(3)..end).unwrap_or_default();
            if inner.starts_with("if") {
                out.push(HtmlEvent::Start("![if".to_string(), String::new(), false));
            } else if inner.starts_with("endif") {
                out.push(HtmlEvent::End("![if".to_string()));
            }
            at = end.saturating_add(1);
            continue;
        }
        if rest.starts_with("<!") || rest.starts_with("<?") {
            let Some(end) = find(">", at.saturating_add(2)) else {
                break;
            };
            at = end.saturating_add(1);
            continue;
        }
        let closing = rest.starts_with("</");
        let name_at = if closing {
            at.saturating_add(2)
        } else {
            at.saturating_add(1)
        };
        if !bytes.get(name_at).is_some_and(u8::is_ascii_alphabetic) {
            out.push(HtmlEvent::Text("<".to_string()));
            at = at.saturating_add(1);
            continue;
        }
        let Some(end) = tag_end(rest).map(|e| at.saturating_add(e)) else {
            break;
        };
        let mut name_stop = name_at;
        while name_stop < end && !bytes.get(name_stop).is_some_and(|b| name_end(*b)) {
            name_stop = name_stop.saturating_add(1);
        }
        let name = lower
            .get(name_at..name_stop)
            .unwrap_or_default()
            .to_string();
        at = end.saturating_add(1);
        if closing {
            out.push(HtmlEvent::End(name));
            continue;
        }
        let attributes = html.get(name_stop..end).unwrap_or_default();
        let (attributes, empty) = match attributes.strip_suffix('/') {
            Some(kept) => (kept, true),
            None => (attributes, false),
        };
        let raw = !empty && (name == "script" || name == "style");
        let close = format!("</{name}");
        out.push(HtmlEvent::Start(name, attributes.to_string(), empty));
        if raw {
            match lower.get(at..).and_then(|r| r.find(&close)) {
                Some(i) => at = at.saturating_add(i),
                None => break,
            }
        }
    }
    out
}

/// `text` with HTML's character and entity references resolved: the
/// XML ones and a few named ones; one that is not known stays as
/// written.
fn unescape(text: &str) -> String {
    if !text.contains('&') {
        return text.to_string();
    }
    let mut out = String::new();
    let mut rest = text;
    while let Some(at) = rest.find('&') {
        out.push_str(rest.get(..at).unwrap_or_default());
        rest = rest.get(at..).unwrap_or_default();
        let resolved = rest.find(';').and_then(|end| {
            let name = rest.get(1..end)?;
            Some((html_reference(name)?, end))
        });
        match resolved {
            Some((c, end)) => {
                out.push(c);
                rest = rest.get(end.saturating_add(1)..).unwrap_or_default();
            }
            None => {
                out.push('&');
                rest = rest.get(1..).unwrap_or_default();
            }
        }
    }
    out.push_str(rest);
    out
}

/// The character the HTML reference `name` stands for.
fn html_reference(name: &str) -> Option<char> {
    Some(match name {
        "nbsp" => '\u{A0}',
        "shy" => '\u{AD}',
        "copy" => '\u{A9}',
        "reg" => '\u{AE}',
        "trade" => '\u{2122}',
        "deg" => '\u{B0}',
        "times" => '\u{D7}',
        "euro" => '\u{20AC}',
        "hellip" => '\u{2026}',
        "ndash" => '\u{2013}',
        "mdash" => '\u{2014}',
        "lsquo" => '\u{2018}',
        "rsquo" => '\u{2019}',
        "sbquo" => '\u{201A}',
        "ldquo" => '\u{201C}',
        "rdquo" => '\u{201D}',
        "bdquo" => '\u{201E}',
        "laquo" => '\u{AB}',
        "raquo" => '\u{BB}',
        "bull" => '\u{2022}',
        "middot" => '\u{B7}',
        "auml" => '\u{E4}',
        "ouml" => '\u{F6}',
        "uuml" => '\u{FC}',
        "Auml" => '\u{C4}',
        "Ouml" => '\u{D6}',
        "Uuml" => '\u{DC}',
        "szlig" => '\u{DF}',
        _ => return reference(name),
    })
}

/// What a rich paste puts in (obf-1174, ADR 0033): the `html` a
/// clipboard carries beside its `text`, as Markdown of the subset;
/// `None` where the paste takes `text` as it is, as the HTML uses no
/// format the subset keeps, or is what this app writes for `text`
/// ([`crate::markdown::html`]): a formatted text of its own, copied.
pub fn pasted_markdown(html: &str, text: &str) -> Option<String> {
    let own = crate::markdown::html(text);
    let own = own.trim_matches(is_xml_space);
    if !own.is_empty() && html.contains(own) {
        return None;
    }
    let markdown = Reader::default().read(html);
    crate::markdown::uses(&markdown).then_some(markdown)
}
