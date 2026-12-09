use super::*;

const PLAIN: Style = Style {
    bold: false,
    italic: false,
};
const BOLD: Style = Style {
    bold: true,
    italic: false,
};
const ITALIC: Style = Style {
    bold: false,
    italic: true,
};

fn l(size: f64, runs: &[(&str, Style)]) -> Line {
    Line {
        runs: runs.iter().map(|(t, s)| (t.to_string(), *s)).collect(),
        size,
    }
}

#[test]
fn larger_lines_are_headings_by_how_much_larger_they_are() {
    let lines = [
        l(24.0, &[("Lease", BOLD)]),
        l(14.0, &[("Rent # 1", PLAIN)]),
        l(10.0, &[("The rent is due on the first.", PLAIN)]),
        l(10.2, &[("Pay it to Ann.", PLAIN)]),
        l(11.0, &[("Slightly larger", PLAIN)]),
    ];
    assert_eq!(
        page(&lines),
        "# Lease\n## Rent # 1\nThe rent is due on the first.\nPay it to Ann.\nSlightly larger"
    );
}

#[test]
fn a_page_in_one_size_has_no_headings() {
    assert_eq!(page(&[l(30.0, &[("Big", PLAIN)])]), "Big");
    assert_eq!(page(&[]), "");
}

#[test]
fn bold_and_italic_runs_are_marked_with_their_blanks_outside() {
    let lines = [l(
        10.0,
        &[
            ("Pay ", PLAIN),
            ("900 € ", BOLD),
            ("now", ITALIC),
            (" or", PLAIN),
            (" ", BOLD),
        ],
    )];
    assert_eq!(page(&lines), "Pay **900 €** *now* or ");
}

#[test]
fn a_line_starting_with_a_bullet_is_an_item() {
    let lines = [
        l(10.0, &[("• ", PLAIN), ("Keys", BOLD)]),
        l(10.0, &[("\u{F0B7} Coat", PLAIN)]),
        l(10.0, &[("- Gloves", PLAIN)]),
        l(10.0, &[("-5 degrees", PLAIN)]),
        l(10.0, &[("•", PLAIN)]),
        l(10.0, &[("• - dash", PLAIN)]),
    ];
    assert_eq!(
        page(&lines),
        "- **Keys**\n- Coat\n- Gloves\n\\-5 degrees\n•\n- \\- dash"
    );
}

#[test]
fn marks_in_the_text_are_escaped() {
    let lines = [
        l(
            10.0,
            &[("3 * 4 = 12 | a_b _c [x] `y` ~~z~~ C:\\dir \\* ==h==", PLAIN)],
        ),
        l(10.0, &[("# not a heading", PLAIN)]),
        l(10.0, &[("> no quote", PLAIN)]),
        l(10.0, &[("12. no item", PLAIN)]),
        l(10.0, &[("+ no item", PLAIN)]),
    ];
    assert_eq!(
        page(&lines),
        "3 \\* 4 = 12 \\| a_b \\_c \\[x] \\`y\\` \\~\\~z\\~\\~ C:\\dir \\\\\\* \\=\\=h\\=\\=\n\
         \\# not a heading\n\\> no quote\n12\\. no item\n\\+ no item"
    );
}
