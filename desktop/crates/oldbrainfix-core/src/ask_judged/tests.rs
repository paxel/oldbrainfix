use super::*;
use crate::notes::Notes;
use crate::places::Places;
use crate::store::tests::store;
use chrono::{DateTime, Utc};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn utc(t: DateTime<Utc>) -> chrono::NaiveDateTime {
    t.naive_utc()
}

/// The id Ask's change tool `name` drafted for `args`.
fn change(
    store: &Store,
    name: &str,
    args: Value,
) -> std::result::Result<String, Box<dyn std::error::Error>> {
    let mut task = store.ai_task()?;
    let out = store.ask_tool(name, &args, &utc, &mut task)?;
    let crate::ai_tools::ToolContent::Text(text) = out.content.first().ok_or("no output")? else {
        return Err("no text".into());
    };
    assert!(!out.is_error, "{text}");
    let json: Value = serde_json::from_str(text)?;
    Ok(json["id"].as_str().ok_or("no id")?.to_string())
}

fn on(changes: &[AskChange]) -> Vec<Vec<&str>> {
    changes
        .iter()
        .map(|c| c.entities.iter().map(String::as_str).collect())
        .collect()
}

fn text_of(store: &Store, id: &str) -> std::result::Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).by_id(id)?.ok_or("no Note")?.text)
}

#[test]
fn each_tool_call_is_one_change_and_one_is_accepted_while_the_other_waits() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let milk = notes.capture("Milk", None, None)?.id;
    let bread = notes.capture("Bread", None, None)?.id;
    change(&store, "edit_note", json!({"id": milk, "text": "Oat milk"}))?;
    change(
        &store,
        "edit_note",
        json!({"id": bread, "text": "Rye bread"}),
    )?;
    let changes = store.ask_changes()?;
    assert_eq!(on(&changes), [vec![&*milk], vec![&*bread]]);
    store.accept_ask_changes(&changes[1..])?;
    assert_eq!(text_of(&store, &bread)?, "Rye bread");
    assert_eq!(
        store.logged(&milk, "text")?.map(|v| v.contains("Oat")),
        Some(false)
    );
    assert_eq!(on(&store.ask_changes()?), [vec![&*milk]]);
    assert_eq!(store.ask_call_ids()?, changes[0].calls);
    store.reject_ask_changes(&store.ask_changes()?)?;
    assert_eq!(text_of(&store, &milk)?, "Milk");
    assert_eq!(store.ai_task()?, None);
    assert_eq!(store.local_setting(ASK_CALLS_KEY)?, None);
    Ok(())
}

#[test]
fn two_calls_on_the_same_note_are_one_change_under_the_later_one() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let milk = notes.capture("Milk", None, None)?.id;
    let bread = notes.capture("Bread", None, None)?.id;
    for (id, text) in [(&milk, "Oat milk"), (&bread, "Rye"), (&milk, "Soy milk")] {
        change(&store, "edit_note", json!({"id": id, "text": text}))?;
    }
    let ids = store.ask_call_ids()?;
    let changes = store.ask_changes()?;
    assert_eq!(on(&changes), [vec![&*bread], vec![&*milk]]);
    assert_eq!(changes[1].calls, [ids[0].clone(), ids[2].clone()]);
    store.accept_ask_changes(&changes[1..])?;
    assert_eq!(text_of(&store, &milk)?, "Soy milk");
    Ok(())
}

#[test]
fn a_note_filed_into_a_topic_ask_made_and_that_topic_are_kept_together() -> TestResult {
    // Whether the filing or the Topic is decided, whether it is accepted,
    // and what waits after.
    for (filing, accept, left) in [
        (true, true, 0),
        (true, false, 1),
        (false, true, 1),
        (false, false, 0),
    ] {
        let store = store();
        let places = Places::new(&store);
        let area = places.add_area("Home")?.id;
        let note = Notes::new(&store).capture("Milk", None, None)?.id;
        let topic = change(&store, "add_topic", json!({"area": area, "name": "Food"}))?;
        change(&store, "file_note", json!({"id": note, "place": topic}))?;
        let changes = store.ask_changes()?;
        assert_eq!(on(&changes), [vec![&*topic], vec![&*note]]);
        let chosen = &changes[usize::from(filing)..=usize::from(filing)];
        if accept {
            store.accept_ask_changes(chosen)?;
        } else {
            store.reject_ask_changes(chosen)?;
        }
        let waits = store.ask_changes()?;
        assert_eq!(waits.len(), left, "filing {filing}, accept {accept}");
        // The Note is in the Topic only where the Topic is kept or waits.
        let placed = store.current(&note, "place")? == Some(topic.clone());
        let topic_there = !store.logged_history(&topic)?.is_empty()
            || waits.iter().any(|c| c.entities.contains(&topic));
        assert!(!placed || topic_there, "filing {filing}, accept {accept}");
    }
    Ok(())
}

#[test]
fn what_the_ai_port_changed_is_judged_apart() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let milk = notes.capture("Milk", None, None)?.id;
    let bread = notes.capture("Bread", None, None)?.id;
    let task = store.open_ai_task()?;
    store.ai_tool(
        &task,
        "edit_note",
        &json!({"id": milk, "text": "Oat milk"}),
        &utc,
    )?;
    change(&store, "edit_note", json!({"id": bread, "text": "Rye"}))?;
    assert_eq!(on(&store.ask_changes()?), [vec![&*bread]]);
    let port = store.port_review()?;
    assert_eq!(port.groups.len(), 1);
    assert_eq!(port.groups[0].1[0].entity, milk);
    store.accept_port_changes()?;
    assert!(store.port_review()?.is_empty());
    assert_eq!(on(&store.ask_changes()?), [vec![&*bread]], "Ask's waits on");
    store.reject_port_changes()?;
    assert_eq!(on(&store.ask_changes()?), [vec![&*bread]]);
    store.accept_ask_changes(&store.ask_changes()?)?;
    assert_eq!(text_of(&store, &milk)?, "Oat milk");
    assert_eq!(text_of(&store, &bread)?, "Rye");
    Ok(())
}

#[test]
fn the_setting_holds_ids_alone_as_the_phone_writes_it() -> TestResult {
    let store = store();
    let milk = Notes::new(&store).capture("Milk", None, None)?.id;
    change(&store, "edit_note", json!({"id": milk, "text": "Oat milk"}))?;
    let id = store.ask_call_ids()?.remove(0);
    assert_eq!(
        store.local_setting(ASK_CALLS_KEY)?,
        Some(format!(r#"[{{"entities":["{milk}"],"id":"{id}"}}]"#))
    );
    store.set_local_setting(ASK_CALLS_KEY, "{")?;
    assert!(store.ask_call_ids()?.is_empty());
    Ok(())
}
