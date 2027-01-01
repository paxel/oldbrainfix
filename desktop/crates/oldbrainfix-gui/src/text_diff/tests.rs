use super::*;

fn plain(line: &DiffLine) -> String {
    match line {
        DiffLine::Same(text) => format!(" {text}"),
        DiffLine::Removed(words) => {
            format!(
                "-{}",
                words.iter().map(|(w, _)| w.as_str()).collect::<String>()
            )
        }
        DiffLine::Added(words) => {
            format!(
                "+{}",
                words.iter().map(|(w, _)| w.as_str()).collect::<String>()
            )
        }
        DiffLine::Fold(n) => format!("… {n}"),
    }
}

#[test]
fn a_changed_line_shows_removed_then_added_with_context_and_folds() {
    let before: Vec<String> = (1..=12).map(|n| format!("line {n}")).collect();
    let mut after = before.clone();
    after[6] = "line seven".to_string();
    let diff = unified(&before.join("\n"), &after.join("\n"), CONTEXT);
    let shown: Vec<String> = diff.iter().map(plain).collect();
    assert_eq!(
        shown,
        [
            "… 3",
            " line 4",
            " line 5",
            " line 6",
            "-line 7",
            "+line seven",
            " line 8",
            " line 9",
            " line 10",
            "… 2",
        ]
    );
}

#[test]
fn the_words_that_changed_in_a_line_are_marked() {
    let diff = unified("Milk and bread", "Milk and eggs", CONTEXT);
    assert_eq!(
        diff,
        [
            DiffLine::Removed(vec![("Milk and ".into(), false), ("bread".into(), true)]),
            DiffLine::Added(vec![("Milk and ".into(), false), ("eggs".into(), true)]),
        ]
    );
}

#[test]
fn added_and_removed_lines_alone_are_not_marked_word_by_word() {
    let diff = unified("a\nb", "a\nb\nc", CONTEXT);
    let shown: Vec<String> = diff.iter().map(plain).collect();
    assert_eq!(shown, [" a", " b", "+c"]);
    let diff = unified("a\nb\nc", "a\nc", CONTEXT);
    let shown: Vec<String> = diff.iter().map(plain).collect();
    assert_eq!(shown, [" a", "-b", " c"]);
}

#[test]
fn the_same_text_has_no_change_and_folds_whole() {
    assert_eq!(unified("a\nb", "a\nb", CONTEXT), [DiffLine::Fold(2)]);
}

#[test]
fn side_by_side_the_same_line_stands_on_one_height_whole() {
    let rows = |before: Option<&str>, after: Option<&str>| -> Vec<_> {
        let said = |words: Option<Vec<Word>>| {
            words.map(|w| w.into_iter().map(|(w, _)| w).collect::<String>())
        };
        paired(before, after)
            .into_iter()
            .map(|p| (said(p.left), said(p.right), p.same))
            .collect()
    };
    let row = |left: Option<&str>, right: Option<&str>, same| {
        (left.map(str::to_string), right.map(str::to_string), same)
    };
    assert_eq!(
        rows(Some("a\nb\nc\nd"), Some("a\nB\nx\nc\nd")),
        [
            row(Some("a"), Some("a"), true),
            row(Some("b"), Some("B"), false),
            row(None, Some("x"), false),
            row(Some("c"), Some("c"), true),
            row(Some("d"), Some("d"), true),
        ]
    );
    assert_eq!(
        rows(Some("a\nb"), Some("b")),
        [row(Some("a"), None, false), row(Some("b"), Some("b"), true)]
    );
    assert_eq!(rows(None, Some("a")), [row(None, Some("a"), false)]);
    assert_eq!(
        paired(Some("buy oat"), Some("buy soy"))[0].left,
        Some(vec![("buy ".into(), false), ("oat".into(), true)])
    );
}
