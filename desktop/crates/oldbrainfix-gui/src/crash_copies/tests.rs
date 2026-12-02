use super::*;

fn copy(note: &str, text: &str, sections: &[(&str, &str)]) -> CrashCopy {
    CrashCopy {
        note: note.to_string(),
        text: text.to_string(),
        sections: sections
            .iter()
            .map(|(id, text)| (id.to_string(), text.to_string()))
            .collect(),
    }
}

#[test]
fn a_copy_reads_back_as_it_was_written() {
    let kept = copy(
        "n-1",
        "Line one\n\nnote 616263 3\nnot a head\n",
        &[("s-1", "A Section\nwith two lines"), ("s-2", "Ünïcödé ✓")],
    );
    assert_eq!(decode(&encode(&kept)), Some(kept));
    let empty = copy("n-2", "", &[]);
    assert_eq!(decode(&encode(&empty)), Some(empty));
}

#[test]
fn a_file_cut_short_or_foreign_does_not_read() {
    let text = encode(&copy("n-1", "Some text", &[("s-1", "More")]));
    for end in 1..text.len() {
        if let Some(cut) = text.get(..end) {
            let read = decode(cut);
            // Cut between its records, it reads as the records before.
            assert!(
                read.is_none() || read == Some(copy("n-1", "Some text", &[])),
                "{cut:?}"
            );
        }
    }
    assert_eq!(decode(""), None);
    assert_eq!(decode("section 6e 1\nx\n"), None);
    assert_eq!(decode("note zz 1\nx\n"), None);
    assert_eq!(decode("other 6e 1\nx\n"), None);
}

#[test]
fn copies_are_written_read_and_deleted_on_disk() {
    let dir = tempfile::tempdir().unwrap();
    let dir = dir.path().join(DIR);
    // Nothing there yet: none, and nothing to delete.
    assert!(read_all(&dir).is_empty());
    remove(&dir, "n-1").unwrap();
    let first = copy("n-1", "First", &[("s-1", "Part")]);
    let second = copy("n/2", "Second", &[]);
    write(&dir, &first).unwrap();
    write(&dir, &second).unwrap();
    assert_eq!(read_all(&dir), vec![first.clone(), second.clone()]);
    // Written again, the newer one stays, and nothing lies beside.
    let newer = copy("n-1", "First, longer", &[]);
    write(&dir, &newer).unwrap();
    assert_eq!(read_all(&dir), vec![newer, second.clone()]);
    let names: Vec<String> = std::fs::read_dir(&dir)
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    assert!(names.iter().all(|n| n.ends_with(".txt")), "{names:?}");
    // One cut short beside, as by a kill, is passed over.
    std::fs::write(dir.join("6e2d33.txt.tmp"), "note 6e2d33 4\nhal").unwrap();
    std::fs::write(dir.join("6e2d34.txt"), "note 6e2d34 9\nhal").unwrap();
    assert_eq!(
        read_all(&dir),
        vec![copy("n-1", "First, longer", &[]), second]
    );
    remove(&dir, "n-1").unwrap();
    remove(&dir, "n/2").unwrap();
    assert!(read_all(&dir).is_empty());
}

#[test]
fn typing_is_copied_once_it_rests_and_deleted_once_saved() {
    let dir = tempfile::tempdir().unwrap();
    let mut copies = CrashCopies::in_folder(dir.path());
    let typed = copy("n-1", "Typed", &[]);
    // Typing: nothing written before the pause.
    assert_eq!(copies.frame(0.0, Some((typed.clone(), true))), Some(PAUSE));
    assert_eq!(
        copies.frame(1.0, Some((typed.clone(), true))),
        Some(PAUSE - 1.0)
    );
    copies.settle();
    assert!(copies.on_disk().is_empty());
    // Typed on: the pause starts again.
    let more = copy("n-1", "Typed more", &[]);
    assert_eq!(copies.frame(1.5, Some((more.clone(), true))), Some(PAUSE));
    assert_eq!(copies.frame(3.5, Some((more.clone(), true))), None);
    copies.settle();
    assert_eq!(copies.on_disk(), vec![more.clone()]);
    // Saved: it goes.
    assert_eq!(copies.frame(4.0, Some((more, false))), None);
    copies.settle();
    assert!(copies.on_disk().is_empty());
}

#[test]
fn a_note_left_takes_its_copy_with_it() {
    let dir = tempfile::tempdir().unwrap();
    let mut copies = CrashCopies::in_folder(dir.path());
    let typed = copy("n-1", "Typed", &[]);
    copies.frame(0.0, Some((typed.clone(), true)));
    copies.frame(PAUSE, Some((typed.clone(), true)));
    copies.settle();
    assert_eq!(copies.on_disk(), vec![typed]);
    copies.frame(PAUSE + 1.0, None);
    copies.settle();
    assert!(copies.on_disk().is_empty());
}

#[test]
fn a_copy_found_at_the_start_is_only_touched_by_its_answer() {
    let dir = tempfile::tempdir().unwrap();
    let found = copy("n-1", "From before", &[]);
    write(&dir.path().join(DIR), &found).unwrap();
    let mut copies = CrashCopies::in_folder(dir.path());
    // Opened and saved without being restored: the copy stays.
    copies.frame(0.0, Some((copy("n-1", "Stored", &[]), false)));
    copies.settle();
    assert_eq!(copies.on_disk(), vec![found.clone()]);
    // Waiting to be offered: typing into the Note and saving it write
    // nothing over it and delete nothing.
    copies.offer(vec![Offer {
        copy: found.clone(),
        name: "From before".into(),
    }]);
    copies.frame(1.0, Some((copy("n-1", "New", &[]), true)));
    copies.frame(1.0 + PAUSE, Some((copy("n-1", "New", &[]), true)));
    copies.forget("n-1");
    copies.settle();
    assert_eq!(copies.on_disk(), vec![found.clone()]);
    // Offered and put off: the same.
    assert_eq!(copies.next_offer().map(|o| o.copy), Some(found.clone()));
    assert_eq!(copies.next_offer(), None);
    copies.later("n-1");
    copies.frame(5.0, Some((copy("n-1", "Newer", &[]), true)));
    copies.frame(5.0 + PAUSE, Some((copy("n-1", "Newer", &[]), true)));
    copies.settle();
    assert_eq!(copies.on_disk(), vec![found.clone()]);
    // Discarded: it goes.
    copies.discard("n-1");
    copies.settle();
    assert!(copies.on_disk().is_empty());
}

#[test]
fn a_copy_restored_goes_once_saved_and_waits_for_its_note() {
    let dir = tempfile::tempdir().unwrap();
    let found = copy("n-1", "From before", &[]);
    write(&dir.path().join(DIR), &found).unwrap();
    let mut copies = CrashCopies::in_folder(dir.path());
    copies.offer(vec![Offer {
        copy: found.clone(),
        name: "From before".into(),
    }]);
    copies.restore(found.clone());
    assert_eq!(copies.take_wanted(None, Some("n-1")), None);
    assert_eq!(copies.take_wanted(Some("n-1"), Some("n-1")), Some(found));
    assert_eq!(copies.take_wanted(Some("n-1"), Some("n-1")), None);
    copies.frame(0.0, Some((copy("n-1", "From before", &[]), false)));
    copies.settle();
    assert!(copies.on_disk().is_empty());
    // Another Note opened first: the copy is no longer put in.
    copies.restore(copy("n-2", "x", &[]));
    assert_eq!(copies.take_wanted(Some("n-3"), Some("n-3")), None);
    assert_eq!(copies.take_wanted(Some("n-2"), Some("n-2")), None);
}

#[test]
fn nothing_is_copied_without_a_folder() {
    let mut copies = CrashCopies::default();
    assert!(!copies.on());
    assert_eq!(copies.frame(0.0, Some((copy("n-1", "x", &[]), true))), None);
    assert_eq!(copies.frame(9.0, Some((copy("n-1", "x", &[]), true))), None);
    copies.settle();
    assert!(copies.on_disk().is_empty());
}
