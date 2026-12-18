//! The user guide as Ask reads it (obf-1223), the twin of the Dart core's
//! `ask_guide.dart`: the guide's pages made plain text by
//! `tool/site/guide-text.js` into the Dart core's `guide_text.dart`, which
//! this core includes as it is and reads the JSON between its quotes, so
//! both hand out the same bytes. A question about the app itself is
//! answered from it, not from the Notes: `read_guide` lists the pages,
//! gives a page's outline, or one of its boxes in full, in the language
//! of the app, English where the guide has none; `read_compendium` gives
//! a box's section of the compendium, the guide's in-depth twin
//! (obf-1336).

use std::sync::OnceLock;

use serde_json::{Value, json};

use super::ToolOutput;

/// The generated file, a Dart const holding the guide as JSON.
const GUIDE_FILE: &str =
    include_str!("../../../../../packages/oldbrainfix_core/lib/src/guide_text.dart");

/// What stands before and after the JSON in [`GUIDE_FILE`].
const JSON_START: &str = "r'''\n";
const JSON_END: &str = "\n'''";

/// How many lines of a box make the page's outline: its heading with its
/// link, and its purpose.
const OUTLINE_LINES: usize = 2;

/// How many characters of a box's compendium section `read_compendium`
/// gives at most, its last line not counted: a fixed cut, about a
/// thousand tokens, so that one section does not flood a small local
/// model's context (obf-1336).
pub(super) const COMPENDIUM_CHARS: usize = 4000;

/// What starts the line after a compendium section cut, before the
/// address of the rest.
const REST: &str = "Cut here; the rest is at ";

/// The guide's text by language, read once; an object without pages
/// should the file not read.
pub(super) fn guide() -> &'static Value {
    static GUIDE: OnceLock<Value> = OnceLock::new();
    GUIDE.get_or_init(|| {
        GUIDE_FILE
            .split_once(JSON_START)
            .and_then(|(_, rest)| rest.rsplit_once(JSON_END))
            .and_then(|(json, _)| serde_json::from_str(json).ok())
            .unwrap_or_else(|| json!({}))
    })
}

/// The language the guide is read in for `language`: it, or English
/// where the guide has none.
fn shown(language: &str) -> &str {
    if guide().get(language).is_some() {
        language
    } else {
        "en"
    }
}

/// The pages of the guide in `language`, English where it has none.
fn pages(language: &str) -> Vec<&'static Value> {
    guide()
        .get(shown(language))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|p| p.is_object())
        .collect()
}

fn text<'a>(json: &'a Value, key: &str) -> &'a str {
    json.get(key).and_then(Value::as_str).unwrap_or_default()
}

/// The lines under `key` of `json`.
fn lines<'a>(json: &'a Value, key: &str) -> Vec<&'a str> {
    json.get(key)
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .collect()
}

fn boxes(page: &Value) -> Vec<&Value> {
    page.get("boxes")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|b| b.is_object())
        .collect()
}

/// The text under `key` of the arguments `args`; `None` for none, for an
/// empty one and for any other value.
fn named<'a>(args: &'a Value, key: &str) -> Option<&'a str> {
    args.get(key)
        .and_then(Value::as_str)
        .filter(|t| !t.is_empty())
}

/// The one of `all` whose `key` is `name`.
fn find<'a>(all: &[&'a Value], key: &str, name: &str) -> Option<&'a Value> {
    all.iter().copied().find(|one| text(one, key) == name)
}

/// The failure for the page `name` the guide has not, naming its `pages`.
fn no_page(pages: &[&Value], name: &str) -> ToolOutput {
    let names: Vec<&str> = pages.iter().map(|p| text(p, "page")).collect();
    ToolOutput::failed(&format!(
        "no guide page {name}; the pages are {}",
        names.join(", ")
    ))
}

/// The failure for the box `name` the guide page `page` has not, naming
/// its `boxes`.
fn no_box(boxes: &[&Value], name: &str, page: &str) -> ToolOutput {
    let names: Vec<&str> = boxes.iter().map(|b| text(b, "box")).collect();
    ToolOutput::failed(&format!(
        "no box {name} on the guide page {page}; its boxes are {}",
        names.join(", ")
    ))
}

/// The answer of `read_guide` to `args` in `language` (obf-1223): without
/// a page the pages with their titles; with a page its
/// outline, the text before its boxes and each box's heading with its
/// link and its purpose; with a page and a box that box in full.
pub(super) fn read_guide(args: &Value, language: &str) -> ToolOutput {
    let pages = pages(language);
    let Some(name) = named(args, "page") else {
        let list: Vec<Value> = pages
            .iter()
            .map(|p| {
                json!({
                    "page": text(p, "page"),
                    "title": text(p, "title"),
                })
            })
            .collect();
        return ToolOutput::json(&json!({ "pages": list }));
    };
    let Some(page) = find(&pages, "page", name) else {
        return no_page(&pages, name);
    };
    let boxes = boxes(page);
    let Some(box_name) = named(args, "box") else {
        let mut outline = lines(page, "intro");
        for b in &boxes {
            outline.extend(lines(b, "lines").into_iter().take(OUTLINE_LINES));
        }
        return ToolOutput::json(&json!({
            "page": name,
            "text": outline.join("\n"),
            "title": text(page, "title"),
        }));
    };
    let Some(found) = find(&boxes, "box", box_name) else {
        return no_box(&boxes, box_name, name);
    };
    ToolOutput::json(&json!({
        "box": box_name,
        "page": name,
        "text": lines(found, "lines").join("\n"),
        "title": text(page, "title"),
    }))
}

/// The answer of `read_compendium` to `args` in `language` (obf-1336):
/// the compendium's section of the box `box` on the guide page `page`,
/// named as `read_guide` takes them, cut by [`compendium_text`] with the
/// address of the section on the website in the language read.
pub(super) fn read_compendium(args: &Value, language: &str) -> ToolOutput {
    let pages = pages(language);
    let (Some(name), Some(box_name)) = (named(args, "page"), named(args, "box")) else {
        return ToolOutput::failed("name a page and one of its boxes, as read_guide takes them");
    };
    let Some(page) = find(&pages, "page", name) else {
        return no_page(&pages, name);
    };
    let boxes = boxes(page);
    let Some(found) = find(&boxes, "box", box_name) else {
        return no_box(&boxes, box_name, name);
    };
    let url = format!(
        "{}/{}/compendium/{name}.html#{}",
        crate::app_link::SITE,
        shown(language),
        text(found, "name")
    );
    ToolOutput::json(&json!({
        "box": box_name,
        "page": name,
        "text": compendium_text(&lines(found, "deep"), &url, COMPENDIUM_CHARS),
        "title": text(page, "title"),
    }))
}

/// The `lines` of a compendium section as one text: in full while it
/// holds at most `limit` characters, else its whole lines that fit
/// (`limit` characters of its first line when that alone is longer) and
/// a line saying that the rest is at `url` (obf-1336). Characters are
/// counted as the Dart core counts them, by code point.
pub(super) fn compendium_text(lines: &[&str], url: &str, limit: usize) -> String {
    let text = lines.join("\n");
    if text.chars().count() <= limit {
        return text;
    }
    let head: String = text.chars().take(limit.saturating_add(1)).collect();
    let kept = match head.rsplit_once('\n') {
        Some((kept, _)) => kept.to_string(),
        None => text.chars().take(limit).collect(),
    };
    format!("{kept}\n{REST}{url}")
}
