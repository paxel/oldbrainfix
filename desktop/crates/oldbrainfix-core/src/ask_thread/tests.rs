use super::*;
use crate::backup_local::local_record;
use crate::backup_settings::SettingsApp;
use crate::store::tests::store;
use serde_json::json;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn entry(question: &str, text: &str, notes: &[&str], read: &[&str]) -> ThreadEntry {
    let ids = |ids: &[&str]| ids.iter().map(|id| id.to_string()).collect();
    ThreadEntry {
        question: question.into(),
        answer: Answer {
            text: text.into(),
            notes: ids(notes),
            read: ids(read),
            cut: true,
            unchecked: false,
        },
        provider: "Anthropic".into(),
        model: "claude-opus-5-5".into(),
        kept: None,
        added: None,
        changes: Vec::new(),
    }
}

#[test]
fn is_kept_as_a_local_setting_never_in_the_log_and_start_over_drops_it() -> TestResult {
    let store = store();
    assert!(thread(&store)?.is_empty());
    let passport = Notes::new(&store).capture("Passport", None, None)?.id;
    let entries = store.all_entries()?.len();
    let link = format!("In the [folder](oldbrainfix://note/{passport}).");
    let mut first = entry("Where is my passport?", &link, &[&passport], &[&passport]);
    first.kept = Some(passport.clone());
    keep_thread(
        &store,
        &[
            first.clone(),
            entry("And the key?", "Not in your Notes.", &[], &[]),
        ],
    )?;
    assert_eq!(store.all_entries()?.len(), entries, "not in the log");
    let kept = thread(&store)?;
    assert_eq!(kept.len(), 2);
    assert_eq!(kept[0], first);
    assert_eq!(kept[1].question, "And the key?");
    let raw: Value = serde_json::from_str(&store.local_setting(THREAD_KEY)?.ok_or("kept")?)?;
    assert_eq!(
        raw[0],
        json!({
            "question": "Where is my passport?",
            "answer": link,
            "notes": [passport],
            "read": [passport],
            "cut": true,
            "unchecked": false,
            "provider": "Anthropic",
            "model": "claude-opus-5-5",
            "kept": passport,
        })
    );
    for app in [SettingsApp::Phone, SettingsApp::Desktop] {
        let record = local_record(&store, app)?;
        let held = record
            .as_ref()
            .and_then(|r| r["settings"].as_object())
            .is_some_and(|s| s.contains_key(THREAD_KEY));
        assert!(!held, "in no Backup");
    }

    drop_thread(&store)?;
    assert!(thread(&store)?.is_empty());
    assert_eq!(store.local_setting(THREAD_KEY)?, None);
    keep_thread(&store, &[entry("Q", "A", &[], &[])])?;
    keep_thread(&store, &[])?;
    assert_eq!(store.local_setting(THREAD_KEY)?, None);
    Ok(())
}

#[test]
fn leaves_out_the_notes_now_hidden_from_ai_or_gone_their_links_made_words() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let passport = notes.capture("Passport", None, None)?.id;
    let diary = notes.capture("Diary", None, None)?.id;
    let gone = "note:gone";
    let mut first = entry(
        "Where?",
        &format!(
            "In the [folder](oldbrainfix://note/{passport}), see \
             [diary](oldbrainfix://note/{diary}) and [old](oldbrainfix://note/{gone})."
        ),
        &[&passport, &diary, gone],
        &[&diary, &passport, gone],
    );
    first.kept = Some(diary.clone());
    first.added = Some(passport.clone());
    keep_thread(&store, &[first])?;
    store.set_hidden_from_ai(&diary, true)?;
    let kept = thread(&store)?;
    let kept = kept.first().ok_or("one")?;
    assert_eq!(
        kept.answer.text,
        format!("In the [folder](oldbrainfix://note/{passport}), see diary and old.")
    );
    assert_eq!(kept.answer.notes, vec![passport.clone()]);
    assert_eq!(kept.answer.read, vec![passport.clone()]);
    assert_eq!(kept.kept, None);
    assert_eq!(kept.added, Some(passport));
    let raw = store.local_setting(THREAD_KEY)?.ok_or("kept")?;
    assert!(!raw.contains(&diary), "kept so");
    assert!(!raw.contains(gone));
    Ok(())
}

#[test]
fn a_broken_setting_holds_no_thread() -> TestResult {
    let store = store();
    store.set_local_setting(THREAD_KEY, "{not json")?;
    assert!(thread(&store)?.is_empty());
    let odd = json!([
        {"question": "Q"},
        "odd",
        {"question": "Kept?", "answer": "Yes.", "notes": "odd"},
    ]);
    store.set_local_setting(THREAD_KEY, &odd.to_string())?;
    let kept = thread(&store)?;
    assert_eq!(kept.len(), 1);
    assert_eq!(kept[0].question, "Kept?");
    assert!(kept[0].answer.notes.is_empty());
    assert_eq!(kept[0].provider, "");
    Ok(())
}

#[test]
fn the_questions_asked_are_kept_the_last_100_an_immediate_repeat_once() -> TestResult {
    let store = store();
    assert!(history(&store)?.is_empty());
    let entries = store.all_entries()?.len();
    for question in [
        " Where is my passport? ",
        "Where is my passport?",
        "   ",
        "And the key?",
        "Where is my passport?",
    ] {
        note_question(&store, question)?;
    }
    assert_eq!(
        history(&store)?,
        [
            "Where is my passport?",
            "And the key?",
            "Where is my passport?"
        ]
    );
    assert_eq!(store.all_entries()?.len(), entries, "not in the log");
    keep_thread(&store, &[entry("Q", "A", &[], &[])])?;
    drop_thread(&store)?;
    assert_eq!(history(&store)?.len(), 3, "Start over leaves it");
    for app in [SettingsApp::Phone, SettingsApp::Desktop] {
        let record = local_record(&store, app)?;
        let held = record
            .as_ref()
            .and_then(|r| r["settings"].as_object())
            .is_some_and(|s| s.contains_key(HISTORY_KEY));
        assert!(!held, "in no Backup");
    }

    for i in 0..120 {
        note_question(&store, &format!("Question {i}"))?;
    }
    let kept = history(&store)?;
    assert_eq!(kept.len(), HISTORY_KEPT);
    assert_eq!(kept.first().map(String::as_str), Some("Question 20"));
    assert_eq!(kept.last().map(String::as_str), Some("Question 119"));
    let raw: Value = serde_json::from_str(&store.local_setting(HISTORY_KEY)?.ok_or("kept")?)?;
    assert_eq!(raw, json!(kept));

    store.set_local_setting(HISTORY_KEY, "{not json")?;
    assert!(history(&store)?.is_empty());
    note_question(&store, "Anew?")?;
    assert_eq!(history(&store)?, ["Anew?"]);
    Ok(())
}

/// The earlier chats as both cores write them (obf-1232): the same
/// literal is in the Dart core's test.
const ONE_CHAT: &str = r#"[[{"answer":"In the folder.","cut":true,"model":"claude-opus-5-5","notes":[],"provider":"Anthropic","question":"Where is my passport?","read":[],"unchecked":false}]]"#;

fn questions(chats: &[Vec<ThreadEntry>]) -> Vec<Vec<String>> {
    chats
        .iter()
        .map(|chat| chat.iter().map(|entry| entry.question.clone()).collect())
        .collect()
}

#[test]
fn new_chat_moves_the_thread_to_the_front_of_the_chats_and_empties_it() -> TestResult {
    let store = store();
    assert!(chats(&store)?.is_empty());
    let entries = store.all_entries()?.len();
    let first = entry("Where is my passport?", "In the folder.", &[], &[]);
    keep_thread(&store, std::slice::from_ref(&first))?;
    new_chat(&store)?;
    assert!(thread(&store)?.is_empty());
    assert_eq!(store.local_setting(THREAD_KEY)?, None);
    assert_eq!(chats(&store)?, vec![vec![first]]);
    assert_eq!(
        store.local_setting(CHATS_KEY)?.as_deref(),
        Some(ONE_CHAT),
        "the same bytes as the Dart core"
    );
    assert_eq!(store.all_entries()?.len(), entries, "not in the log");
    for app in [SettingsApp::Phone, SettingsApp::Desktop] {
        let record = local_record(&store, app)?;
        let held = record
            .as_ref()
            .and_then(|r| r["settings"].as_object())
            .is_some_and(|s| s.contains_key(CHATS_KEY));
        assert!(!held, "in no Backup");
    }

    keep_thread(
        &store,
        &[
            entry("And the key?", "Not in your Notes.", &[], &[]),
            entry("And the car?", "Not in your Notes.", &[], &[]),
        ],
    )?;
    new_chat(&store)?;
    assert_eq!(
        questions(&chats(&store)?),
        [
            vec!["And the key?", "And the car?"],
            vec!["Where is my passport?"]
        ]
    );
    assert!(thread(&store)?.is_empty());
    Ok(())
}

#[test]
fn new_chat_with_nothing_open_keeps_the_chats_as_they_are() -> TestResult {
    let store = store();
    new_chat(&store)?;
    assert_eq!(store.local_setting(CHATS_KEY)?, None);
    store.set_local_setting(CHATS_KEY, ONE_CHAT)?;
    new_chat(&store)?;
    assert_eq!(store.local_setting(CHATS_KEY)?.as_deref(), Some(ONE_CHAT));
    assert_eq!(chats(&store)?.len(), 1);
    Ok(())
}

#[test]
fn opening_a_chat_swaps_it_with_the_open_one() -> TestResult {
    let store = store();
    for question in ["A?", "B?"] {
        keep_thread(&store, &[entry(question, "Yes.", &[], &[])])?;
        new_chat(&store)?;
    }
    keep_thread(&store, &[entry("C?", "Yes.", &[], &[])])?;
    let open = open_chat(&store, 1)?;
    assert_eq!(questions(&[open]), [["A?"]]);
    assert_eq!(questions(&[thread(&store)?]), [["A?"]]);
    assert_eq!(questions(&chats(&store)?), [["C?"], ["B?"]]);

    drop_thread(&store)?;
    let open = open_chat(&store, 0)?;
    assert_eq!(questions(&[open]), [["C?"]]);
    assert_eq!(questions(&chats(&store)?), [["B?"]], "nothing open to keep");
    drop_thread(&store)?;
    open_chat(&store, 0)?;
    assert!(chats(&store)?.is_empty());
    assert_eq!(store.local_setting(CHATS_KEY)?, None);
    assert_eq!(questions(&[thread(&store)?]), [["B?"]]);
    Ok(())
}

#[test]
fn opening_a_chat_beyond_the_list_changes_nothing() -> TestResult {
    let store = store();
    store.set_local_setting(CHATS_KEY, ONE_CHAT)?;
    let open = [entry("Open?", "Yes.", &[], &[])];
    keep_thread(&store, &open)?;
    let thread_raw = store.local_setting(THREAD_KEY)?;
    assert_eq!(open_chat(&store, 1)?, open);
    assert_eq!(open_chat(&store, usize::MAX)?, open);
    assert_eq!(store.local_setting(THREAD_KEY)?, thread_raw);
    assert_eq!(store.local_setting(CHATS_KEY)?.as_deref(), Some(ONE_CHAT));
    Ok(())
}

#[test]
fn the_chats_kept_are_the_last_50_the_oldest_going() -> TestResult {
    let store = store();
    for i in 0..52 {
        keep_thread(&store, &[entry(&format!("Chat {i}"), "Yes.", &[], &[])])?;
        new_chat(&store)?;
    }
    let kept = chats(&store)?;
    assert_eq!(kept.len(), CHATS_KEPT);
    assert_eq!(kept[0][0].question, "Chat 51");
    assert_eq!(kept[CHATS_KEPT - 1][0].question, "Chat 2");
    keep_thread(&store, &[entry("Open?", "Yes.", &[], &[])])?;
    open_chat(&store, CHATS_KEPT - 1)?;
    let kept = chats(&store)?;
    assert_eq!(kept.len(), CHATS_KEPT);
    assert_eq!(kept[0][0].question, "Open?");
    assert_eq!(kept[CHATS_KEPT - 1][0].question, "Chat 3");
    Ok(())
}

#[test]
fn a_broken_setting_holds_no_chats() -> TestResult {
    let store = store();
    store.set_local_setting(CHATS_KEY, "{not json")?;
    assert!(chats(&store)?.is_empty());
    store.set_local_setting(CHATS_KEY, r#"{"question": "Q"}"#)?;
    assert!(chats(&store)?.is_empty());
    let odd = json!([
        "odd",
        [],
        [{"question": "Q"}],
        {"question": "Q", "answer": "A"},
        ["odd", {"question": "Kept?", "answer": "Yes.", "notes": "odd"}],
    ]);
    store.set_local_setting(CHATS_KEY, &odd.to_string())?;
    let kept = chats(&store)?;
    assert_eq!(questions(&kept), [["Kept?"]]);
    assert!(kept[0][0].answer.notes.is_empty());
    assert_eq!(kept[0][0].provider, "");
    Ok(())
}

#[test]
fn leaves_out_of_the_chats_the_notes_now_hidden_from_ai_or_gone() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let passport = notes.capture("Passport", None, None)?.id;
    let diary = notes.capture("Diary", None, None)?.id;
    let gone = "note:gone";
    let mut first = entry(
        "Where?",
        &format!(
            "In the [folder](oldbrainfix://note/{passport}), see \
             [diary](oldbrainfix://note/{diary}) and [old](oldbrainfix://note/{gone})."
        ),
        &[&passport, &diary, gone],
        &[&diary, &passport, gone],
    );
    first.kept = Some(diary.clone());
    first.added = Some(passport.clone());
    keep_thread(&store, &[first])?;
    new_chat(&store)?;
    keep_thread(&store, &[entry("And?", "Nothing.", &[], &[])])?;
    new_chat(&store)?;
    store.set_hidden_from_ai(&diary, true)?;
    let kept = chats(&store)?;
    assert_eq!(questions(&kept), [["And?"], ["Where?"]]);
    let left = &kept[1][0];
    assert_eq!(
        left.answer.text,
        format!("In the [folder](oldbrainfix://note/{passport}), see diary and old.")
    );
    assert_eq!(left.answer.notes, vec![passport.clone()]);
    assert_eq!(left.answer.read, vec![passport.clone()]);
    assert_eq!(left.kept, None);
    assert_eq!(left.added, Some(passport));
    let raw = store.local_setting(CHATS_KEY)?.ok_or("kept")?;
    assert!(!raw.contains(&diary), "kept so");
    assert!(!raw.contains(gone));
    Ok(())
}

#[test]
fn a_chat_opened_leaves_out_the_notes_now_hidden_from_ai() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let passport = notes.capture("Passport", None, None)?.id;
    let diary = notes.capture("Diary", None, None)?.id;
    let link = |id: &str| format!("See [it](oldbrainfix://note/{id}).");
    keep_thread(&store, &[entry("Diary?", &link(&diary), &[&diary], &[])])?;
    new_chat(&store)?;
    keep_thread(
        &store,
        &[entry("Both?", &link(&passport), &[&passport, &diary], &[])],
    )?;
    store.set_hidden_from_ai(&diary, true)?;
    let open = open_chat(&store, 0)?;
    assert_eq!(open.len(), 1);
    assert_eq!(open[0].answer.text, "See it.");
    assert!(open[0].answer.notes.is_empty());
    let raw = store.local_setting(THREAD_KEY)?.ok_or("open")?;
    assert!(!raw.contains(&diary), "kept so");
    let raw = store.local_setting(CHATS_KEY)?.ok_or("kept")?;
    assert!(!raw.contains(&diary), "the one open before, too");
    assert!(raw.contains(&passport));
    Ok(())
}

#[test]
fn start_over_leaves_the_earlier_chats() -> TestResult {
    let store = store();
    keep_thread(
        &store,
        &[entry("Where is my passport?", "In the folder.", &[], &[])],
    )?;
    new_chat(&store)?;
    keep_thread(
        &store,
        &[entry("And the key?", "Not in your Notes.", &[], &[])],
    )?;
    drop_thread(&store)?;
    assert!(thread(&store)?.is_empty());
    assert_eq!(store.local_setting(CHATS_KEY)?.as_deref(), Some(ONE_CHAT));
    Ok(())
}
