//! A page's lines as Markdown in the subset of Old Brain Fix's formatted
//! text (ADR 0033, obf-1235): a line in type larger than the page's body
//! text a heading, `#` from half as large again, `##` below; a line
//! starting with a bullet an item of a bulleted list; text in a bold or
//! italic font between `**` and `*`. Every other character that would be
//! read as a mark is escaped, as the cores' `Markdown.escape` does, so
//! the text reads as it was shown. Tables are not found.

use crate::content::Line;
use crate::font::Style;

/// How much larger than the body text a line is a heading of the second
/// level.
const HEADING: f64 = 1.15;

/// How much larger than the body text a line is a heading of the first
/// level.
const HEADING_LARGE: f64 = 1.5;

/// The most characters other than blanks a heading has.
const MAX_HEADING_CHARS: usize = 200;

/// The characters that start an item of a bulleted list, alone: bullets
/// and the bullets of the Symbol and Wingdings fonts in their private
/// use codes.
const BULLETS: [char; 14] = [
    '•', '◦', '▪', '▫', '●', '○', '■', '□', '‣', '⁃', '∙', '·', '\u{F0B7}', '\u{F0A7}',
];

/// The characters that start an item of a bulleted list when a blank
/// follows them.
const DASHES: [char; 4] = ['-', '–', '—', '*'];

/// The page's `lines` as Markdown, one line each.
pub fn page(lines: &[Line]) -> String {
    let body = body_size(lines);
    let out: Vec<String> = lines.iter().map(|l| line(l, body)).collect();
    out.join("\n")
}

/// The size of the page's body text: the one most of its characters
/// other than blanks have, by lines, to half a point; the smaller of
/// two as common. `None` for a page without text.
fn body_size(lines: &[Line]) -> Option<f64> {
    let mut counts: Vec<(i64, usize)> = Vec::new();
    for l in lines {
        let chars = l
            .runs
            .iter()
            .flat_map(|(text, _)| text.chars())
            .filter(|c| !c.is_whitespace())
            .count();
        if chars == 0 || !l.size.is_finite() {
            continue;
        }
        let key = (l.size * 2.0).round() as i64;
        match counts.iter_mut().find(|(k, _)| *k == key) {
            Some((_, n)) => *n = (*n).saturating_add(chars),
            None => counts.push((key, chars)),
        }
    }
    counts
        .into_iter()
        .max_by(|(ka, na), (kb, nb)| na.cmp(nb).then(kb.cmp(ka)))
        .map(|(key, _)| key as f64 / 2.0)
        .filter(|size| *size > 0.0)
}

fn line(l: &Line, body: Option<f64>) -> String {
    let plain: String = l.runs.iter().map(|(text, _)| text.as_str()).collect();
    let chars = plain.chars().filter(|c| !c.is_whitespace()).count();
    if chars == 0 {
        return String::new();
    }
    if let Some(body) = body
        && l.size >= body * HEADING
        && chars <= MAX_HEADING_CHARS
    {
        let mark = if l.size >= body * HEADING_LARGE {
            "# "
        } else {
            "## "
        };
        return format!("{mark}{}", line_start(&escape(plain.trim())));
    }
    let start = plain.trim_start();
    if let Some(first) = start.chars().next() {
        let rest = start.get(first.len_utf8()..).unwrap_or_default();
        let item = (BULLETS.contains(&first)
            || (DASHES.contains(&first) && rest.starts_with(char::is_whitespace)))
            && !rest.trim().is_empty();
        if item {
            let skip = plain.len().saturating_sub(rest.trim_start().len());
            return format!("- {}", line_start(&emphasis(&cut(&l.runs, skip))));
        }
    }
    line_start(&emphasis(&l.runs))
}

/// `runs` without their first `skip` bytes.
fn cut(runs: &[(String, Style)], mut skip: usize) -> Vec<(String, Style)> {
    let mut out = Vec::new();
    for (text, style) in runs {
        if skip >= text.len() {
            skip = skip.saturating_sub(text.len());
            continue;
        }
        out.push((text.get(skip..).unwrap_or_default().to_string(), *style));
        skip = 0;
    }
    out
}

/// `runs` escaped, runs in a bold or italic font between their marks,
/// the blanks at their ends outside them.
fn emphasis(runs: &[(String, Style)]) -> String {
    let mut merged: Vec<(String, Style)> = Vec::new();
    for (text, style) in runs {
        match merged.last_mut() {
            Some((held, s)) if s == style => held.push_str(text),
            _ => merged.push((text.clone(), *style)),
        }
    }
    let mut out = String::new();
    for (text, style) in &merged {
        let marks = match (style.bold, style.italic) {
            (true, true) => "***",
            (true, false) => "**",
            (false, true) => "*",
            (false, false) => "",
        };
        let core = text.trim_matches(white);
        if marks.is_empty() || core.is_empty() {
            out.push_str(&escape(text));
            continue;
        }
        let start = text
            .len()
            .saturating_sub(text.trim_start_matches(white).len());
        let end = start.saturating_add(core.len());
        out.push_str(text.get(..start).unwrap_or_default());
        out.push_str(marks);
        out.push_str(&escape(core));
        out.push_str(marks);
        out.push_str(text.get(end..).unwrap_or_default());
    }
    out
}

/// Whether `c` counts as space next to an emphasis mark (ADR 0033).
fn white(c: char) -> bool {
    matches!(
        c,
        ' ' | '\t' | '\u{0C}' | '\u{A0}' | '\u{1680}' | '\u{2000}'
            ..='\u{200A}' | '\u{202F}' | '\u{205F}' | '\u{3000}'
    )
}

fn punct(c: char) -> bool {
    c.is_ascii_punctuation()
}

/// `text` with a `\` before every character within a line that would be
/// read as a mark, as `Markdown.escape` has it: every `*`, `` ` ``, `[`
/// and `|`, a `~`, a `+` or a `=` next to another of its kind, a `_` not
/// between two characters that are neither space nor punctuation, and a
/// `\` before ASCII punctuation.
fn escape(text: &str) -> String {
    let chars: Vec<char> = text.chars().collect();
    let mut out = String::new();
    for (i, &c) in chars.iter().enumerate() {
        let before = i.checked_sub(1).and_then(|j| chars.get(j)).copied();
        let after = chars.get(i.saturating_add(1)).copied();
        let needs = match c {
            '\\' => after.is_some_and(punct),
            '*' | '`' | '[' | '|' => true,
            '~' | '+' | '=' => before == Some(c) || after == Some(c),
            '_' => {
                let plain = |d: Option<char>| d.is_some_and(|d| !white(d) && !punct(d));
                !(plain(before) && plain(after))
            }
            _ => false,
        };
        if needs {
            out.push('\\');
        }
        out.push(c);
    }
    out
}

/// `line` with a `\` before the mark it would start with: a heading's,
/// a quote's, an item's (`-`, `+`; a `*` is escaped already) or the `.`
/// after a number's digits.
fn line_start(line: &str) -> String {
    let at = line
        .len()
        .saturating_sub(line.trim_start_matches([' ', '\t']).len());
    let rest = line.get(at..).unwrap_or_default();
    let mark = match rest.chars().next() {
        Some('#' | '>' | '-' | '+') => Some(at),
        Some(c) if c.is_ascii_digit() => {
            let digits = rest.chars().take_while(char::is_ascii_digit).count();
            (rest.get(digits..).unwrap_or_default().starts_with('.'))
                .then_some(at.saturating_add(digits))
        }
        _ => None,
    };
    match mark {
        Some(i) => format!(
            "{}\\{}",
            line.get(..i).unwrap_or_default(),
            line.get(i..).unwrap_or_default()
        ),
        None => line.to_string(),
    }
}

#[cfg(test)]
mod tests;
