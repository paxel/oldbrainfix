//! The user guide as Ask reads it (obf-1223), the twin of the Dart core's
//! `ask_guide.dart`: the guide's pages made plain text by
//! `tool/site/guide-text.js` into the Dart core's `guide_text.dart`, which
//! this core includes as it is and reads the JSON between its quotes, so
//! both hand out the same bytes. A question about the app itself is
//! answered from it, not from the Notes: `read_guide` lists the pages,
//! gives a page's outline, or one of its boxes in full, in the language
//! of the app, English where the guide has none.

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

/// The guide's text by language, read once; an object without pages
/// should the file not read.
fn guide() -> &'static Value {
    static GUIDE: OnceLock<Value> = OnceLock::new();
    GUIDE.get_or_init(|| {
        GUIDE_FILE
            .split_once(JSON_START)
            .and_then(|(_, rest)| rest.rsplit_once(JSON_END))
            .and_then(|(json, _)| serde_json::from_str(json).ok())
            .unwrap_or_else(|| json!({}))
    })
}

/// The pages of the guide in `language`, English where it has none.
fn pages(language: &str) -> Vec<&'static Value> {
    let all = guide();
    all.get(language)
        .or_else(|| all.get("en"))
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

/// The answer of `read_guide` to `args` in `language` (obf-1223): without
/// a page the pages with their titles and summaries; with a page its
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
                    "summary": text(p, "summary"),
                    "title": text(p, "title"),
                })
            })
            .collect();
        return ToolOutput::json(&json!({ "pages": list }));
    };
    let Some(page) = pages.iter().find(|p| text(p, "page") == name) else {
        let names: Vec<&str> = pages.iter().map(|p| text(p, "page")).collect();
        return ToolOutput::failed(&format!(
            "no guide page {name}; the pages are {}",
            names.join(", ")
        ));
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
    let Some(found) = boxes.iter().find(|b| text(b, "box") == box_name) else {
        let names: Vec<&str> = boxes.iter().map(|b| text(b, "box")).collect();
        return ToolOutput::failed(&format!(
            "no box {box_name} on the guide page {name}; its boxes are {}",
            names.join(", ")
        ));
    };
    ToolOutput::json(&json!({
        "box": box_name,
        "page": name,
        "text": lines(found, "lines").join("\n"),
        "title": text(page, "title"),
    }))
}
