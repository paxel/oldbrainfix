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
