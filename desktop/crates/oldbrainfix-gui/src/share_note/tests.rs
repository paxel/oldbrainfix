use super::*;

#[test]
fn a_note_is_proposed_under_its_first_line() {
    assert_eq!(file_name("Milk, eggs & bread\nmore"), "Milk eggs bread.md");
    assert_eq!(file_name("../../etc/passwd"), "etc passwd.md");
    assert_eq!(file_name("**?**"), "note.md");
    assert_eq!(
        file_name("one two three four five six seven eight nine ten"),
        "one two three four five six seven eight.md"
    );
    assert_eq!(file_name(&"x".repeat(50)), format!("{}.md", "x".repeat(40)));
}

#[test]
fn the_markdown_links_its_files_by_name() {
    let files = [
        Beside {
            name: "photo-abc.jpg".into(),
            photo: true,
        },
        Beside {
            name: "recording-def.wav".into(),
            photo: false,
        },
    ];
    assert_eq!(
        markdown("**Milk**", "Milk", &files),
        "**Milk**\n\n![photo-abc.jpg](Milk/photo-abc.jpg)\n\n[recording-def.wav](Milk/recording-def.wav)\n"
    );
    assert_eq!(
        markdown("", "Milk (2) ä", &files[1..]),
        "[recording-def.wav](Milk%20%282%29%20ä/recording-def.wav)\n"
    );
    assert_eq!(short("0123456789abcdef"), "0123456789ab");
    assert_eq!(short("abc"), "abc");
}

#[test]
fn an_attachment_is_linked_by_its_name_read_as_written() {
    let files = [Beside {
        name: "Lease (2) *new*.pdf".into(),
        photo: false,
    }];
    assert_eq!(
        markdown("", "Flat", &files),
        "[Lease (2) \\*new\\*.pdf](Flat/Lease%20%282%29%20%2Anew%2A.pdf)\n"
    );
}

#[test]
fn an_attachments_own_name_is_one_every_file_system_takes() {
    let named = |name: &str, media_type: &str| {
        let value = serde_json::json!({ "name": name, "type": media_type }).to_string();
        own_name(&Attachment::read("0123456789abcdef", &value))
    };
    assert_eq!(named("Lease 2026.PDF", ""), "Lease 2026.PDF");
    assert_eq!(named("a: b?.txt", ""), "a b.txt");
    assert_eq!(named("con.txt", ""), "con_.txt");
    // A long one is cut before its ending.
    assert!(named(&format!("{}.pdf", "x".repeat(90)), "").ends_with("x.pdf"));
    assert_eq!(named("", "application/pdf"), "0123456789ab.pdf");
    assert_eq!(named("", "application/x-unknown"), "0123456789ab");
}
