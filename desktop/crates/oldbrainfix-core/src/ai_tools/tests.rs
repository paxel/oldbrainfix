use super::*;
use crate::schedule::{ClockTime, Schedule};
use crate::sessions::SessionRule;
use crate::store::tests::store;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// The tool `name` called with `args`, on a clock in UTC.
fn call(store: &Store, name: &str, args: &Value) -> Result<ToolOutput> {
    Ok(store.ask_tool(name, args, &utc))
}

fn utc(t: DateTime<Utc>) -> chrono::NaiveDateTime {
    t.naive_utc()
}

/// The text a tool handed back, read as JSON.
fn json_of(out: &ToolOutput) -> Made<Value> {
    let [ToolContent::Text(text)] = &out.content[..] else {
        return Err(format!("no text: {out:?}").into());
    };
    Ok(serde_json::from_str(text)?)
}

fn schedule() -> Made<Schedule> {
    let eight: Vec<ClockTime> = ClockTime::new(8, 0).into_iter().collect();
    let rule = Recurrence::parse("FREQ=DAILY").map_err(|e| format!("{e}"))?;
    Ok(Schedule::new(Day::new(2026, 1, 1), &eight, Some(rule)).ok_or("a schedule")?)
}

/// A Note made a Tally with one field: its id and the field's.
fn tally(store: &Store, text: &str) -> Made<(String, String)> {
    let note = Notes::new(store).capture(text, None, None)?.id;
    let field = Tallies::new(store).add_field(&note, text, "", None, None)?;
    Ok((note, field))
}

/// A Note made a Checklist of `text`.
fn checklist(store: &Store, text: &str) -> Made<String> {
    let note = Notes::new(store).capture(text, None, None)?.id;
    Checklists::new(store).make(&note)?;
    Ok(note)
}

fn shopping_list(store: &Store, text: &str) -> Made<String> {
    let note = Notes::new(store).capture(text, None, None)?.id;
    ShoppingLists::new(store).make(&note)?;
    Ok(note)
}

#[test]
fn only_the_reading_tools_are_offered_and_no_other_name_writes() -> TestResult {
    let store = store();
    let note = Notes::new(&store).capture("Dentist", None, None)?;
    let area = Places::new(&store).add_area("Health")?;
    let tools = ask_tools();
    let names: Vec<&str> = tools
        .iter()
        .filter_map(|t| t.get("name").and_then(Value::as_str))
        .collect();
    assert_eq!(names, ASK_TOOLS);
    let read = call(&store, "read_note", &json!({"id": note.id}))?;
    assert!(!read.is_error, "{read:?}");
    // The write and set-up tools are gone (ADR 0058): each is refused as
    // a tool there is none of, and nothing is written or waits.
    let logged = store.all_entries()?.len();
    for (gone, args) in [
        ("file_note", json!({"id": note.id, "place": area.id})),
        ("edit_note", json!({"id": note.id, "text": "Changed"})),
        ("add_area", json!({"name": "Attic"})),
        ("add_topic", json!({"area": area.id, "name": "Teeth"})),
        ("capture_note", json!({"text": "New"})),
        ("trash_note", json!({"id": note.id})),
        ("list_notes", json!({})),
        ("read_photo", json!({})),
        ("no_such", json!({})),
    ] {
        let out = call(&store, gone, &args)?;
        assert!(out.is_error, "{gone}");
        assert_eq!(json_of(&out).ok(), None, "{gone}");
    }
    assert_eq!(store.all_entries()?.len(), logged);
    assert!(store.pending_sets()?.is_empty());
    let kept = Notes::new(&store).by_id(&note.id)?.ok_or("the Note")?;
    assert_eq!((kept.text.as_str(), kept.place), ("Dentist", None));
    Ok(())
}

#[test]
fn attached_files_are_read_with_their_texts_but_never_their_bytes() -> TestResult {
    use crate::notes::NewFile;
    let store = store();
    let notes = Notes::new(&store);
    let long = "Rent ".repeat(1000);
    let file = |name, bytes, pages| NewFile {
        name,
        media_type: "",
        bytes,
        pages,
    };
    let lease = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[
            file("Lease.pdf", b"%PDF-1.4 lease", Some(2)),
            file("Scan.pdf", b"%PDF-1.4 scan", Some(40)),
            file("plan.dwg", b"dwg", None),
        ],
    )?;
    let [pdf, scan, dwg] = [0, 1, 2].map(|i| lease.attachments[i].hash.clone());
    notes.set_attachment_text(&lease.id, &pdf, &long)?;
    let read = json_of(&call(&store, "read_note", &json!({"id": lease.id}))?)?;
    let files = read["attachments"].as_array().ok_or("attachments")?;
    assert_eq!(files.len(), 3);
    assert_eq!(files[0]["name"], json!("Lease.pdf"));
    assert_eq!(files[0]["type"], json!("application/pdf"));
    assert_eq!(files[0]["size"], json!(14));
    assert_eq!(files[0]["pages"], json!(2));
    assert_eq!(files[0]["textState"], json!("read"));
    assert_eq!(files[0]["textLength"], json!(4999));
    assert_eq!(
        files[0]["text"].as_str().map(|t| t.chars().count()),
        Some(ATTACHMENT_TEXT_CHARS)
    );
    assert_eq!(files[1]["textState"], json!("fromComputer"));
    assert_eq!(files[2]["textState"], json!("none"));
    assert!(!read.to_string().contains("%PDF"), "no bytes go out");

    let rest = json_of(&call(
        &store,
        "read_attachment_text",
        &json!({"note": lease.id, "file": pdf, "from": 4990, "size": 100}),
    )?)?;
    assert_eq!(
        rest,
        json!({"file": pdf, "from": 4990, "text": "Rent Rent", "total": 4999})
    );
    for hash in [&scan, &dwg] {
        let none = call(
            &store,
            "read_attachment_text",
            &json!({"note": lease.id, "file": hash}),
        )?;
        assert!(none.is_error);
    }
    Ok(())
}

#[test]
fn the_areas_list_in_the_persons_own_order() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let work = places.add_area("Work")?.id;
    places.add_area("Home")?;
    PersonSettings::new(&store).move_area(&work, 0)?;
    let listed = json_of(&call(&store, "list_places", &json!({}))?)?;
    let names: Vec<_> = listed
        .as_array()
        .ok_or("a list")?
        .iter()
        .filter_map(|a| a.get("name").and_then(Value::as_str))
        .collect();
    assert_eq!(names, ["Work", "Home"]);
    Ok(())
}

#[test]
fn the_tags_list_by_their_levels() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    notes.capture("#Life/health/back and #life/work", None, None)?;
    notes.capture("#Life/health", None, None)?;
    notes.capture("#garten", None, None)?;
    let gone = notes.capture("#gone", None, None)?;
    notes.trash(&gone.id)?;
    let listed = json_of(&call(&store, "list_tags", &json!({}))?)?;
    assert_eq!(
        listed,
        json!([
            {"children": [], "name": "garten", "notes": 1, "tag": "#garten"},
            {"children": [
                {"children": [
                    {"children": [], "name": "back", "notes": 1, "tag": "#Life/health/back"},
                ], "name": "health", "notes": 2, "tag": "#Life/health"},
                {"children": [], "name": "work", "notes": 1, "tag": "#Life/work"},
            ], "name": "Life", "notes": 2, "tag": "#Life"},
        ])
    );
    Ok(())
}

#[test]
fn a_line_checked_once_today_reads_struck_and_gone_for_the_day() -> TestResult {
    let store = store();
    let shop = shopping_list(&store, "Shop\nMilk\nEggs")?;
    let lists = ShoppingLists::new(&store);
    let eggs = lists.by_note(&shop, &utc)?.ok_or("a list")?.lines[1]
        .id
        .clone();
    lists.set_reappear(&eggs, Reappear::Once)?;
    lists.check(&eggs, &utc)?;
    let lines = || -> Made<Vec<(Value, Value, Value)>> {
        let read = json_of(&call(&store, "read_note", &json!({"id": shop}))?)?;
        Ok(read["lines"]
            .as_array()
            .ok_or("the Lines")?
            .iter()
            .map(|l| (l["text"].clone(), l["struck"].clone(), l["gone"].clone()))
            .collect())
    };
    assert_eq!(
        lines()?,
        [
            (json!("Milk"), json!(false), json!(false)),
            (json!("Eggs"), json!(true), json!(true)),
        ]
    );
    // Checked on a day before, it is gone from here too.
    store.append(
        &eggs,
        checklist_keys::CHECKED,
        Some("2025-12-31T10:00:00.000Z"),
        None,
    )?;
    assert_eq!(lines()?, [(json!("Milk"), json!(false), json!(false))]);
    Ok(())
}

#[test]
fn a_note_from_an_axt_file_names_where_it_came_from_and_only_as_its_own_devices_wrote_it()
-> TestResult {
    use crate::axt::{AxtFrom, keys};
    use crate::{OwnProfile, SigningKey};
    let person = |seed: u8, name: &str| -> Made<Store> {
        let key = move || Ok(SigningKey::from_seed([seed; 32]));
        let store = Store::in_memory(crate::store::tests::ticking(), key)?;
        OwnProfile::new(&store).apply_defaults(name, None)?;
        Ok(store)
    };
    let ann = person(1, "Ann")?;
    let ben = person(2, "Ben")?;
    let cy = person(3, "Cy")?;
    let note = Notes::new(&ann).capture("Dentist", None, None)?;
    let file = ann.axt_write(std::slice::from_ref(&note.id))?;
    let wall = |t: DateTime<Utc>| t.naive_utc();
    let opened = ben.axt_read(&file, &wall)?.map_err(|_| "no AXT file")?;
    let ids: Vec<String> = opened.records.iter().map(|r| r.id.clone()).collect();
    let taken = ben.axt_take(&opened, &ids, None)?.remove(0);
    let plain = Notes::new(&ben).capture("Milk", None, None)?.id;
    let forged = AxtFrom {
        sender: "ab".repeat(32),
        id: "3e4f5a6b-7c8d-4e9f-a0b1-c2d3e4f5a6b7".into(),
        type_name: crate::axt::types::NOTE.into(),
        version: 1,
    }
    .encode();
    ben.insert(&cy.append(&plain, keys::FROM, Some(&forged), None)?.wire())?;
    let read = |id: &str| json_of(&call(&ben, "read_note", &json!({"id": id}))?);
    let record = &opened.records[0];
    assert_eq!(
        read(&taken)?.get("axtFrom"),
        Some(&json!({
            "id": record.id,
            "sender": opened.sender,
            "type": crate::axt::types::NOTE,
            "version": record.version,
        }))
    );
    assert_eq!(read(&plain)?.get("axtFrom"), None);
    Ok(())
}

#[test]
fn a_note_from_a_pack_names_its_sender_while_it_keeps_the_badge() -> TestResult {
    use crate::{OwnProfile, SigningKey};
    let person = |seed: u8, name: &str| -> Made<Store> {
        let key = move || Ok(SigningKey::from_seed([seed; 32]));
        let store = Store::in_memory(crate::store::tests::ticking(), key)?;
        OwnProfile::new(&store).apply_defaults(name, None)?;
        Ok(store)
    };
    let ann = person(1, "Ann")?;
    let ben = person(2, "Ben")?;
    let note = Notes::new(&ann).capture("Drink water", None, None)?;
    let pack = ann.pack_of(&note.id, &std::collections::HashSet::new())?;
    let file = ann.write_pack(&pack, &pack.all_keys(), true)?;
    let opened = ben.open_pack(&file)?.map_err(|e| e.name())?;
    let wall = |t: DateTime<Utc>| t.naive_utc();
    let ticks = opened.pack.all_keys();
    ben.add_pack(&opened, &ticks, false, &wall, "Pack", "From a Pack")?;
    let badged = Notes::new(&ben).all()?.remove(0).id;
    ben.add_pack(&opened, &ticks, true, &wall, "Pack", "From a Pack")?;
    let claimed = Notes::new(&ben).all()?.remove(0).id;
    assert_ne!(badged, claimed);
    let read = |id: &str| json_of(&call(&ben, "read_note", &json!({"id": id}))?);
    assert_eq!(read(&badged)?.get("from"), Some(&json!("Ann")));
    assert_eq!(read(&claimed)?.get("from"), None);
    Ok(())
}

#[test]
fn notes_name_their_kind_and_parts() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let plain = notes.capture("Plain ☐ box", None, None)?.id;
    let (run, field) = tally(&store, "Run")?;
    Tallies::new(&store).set_unit(&run, &field, "km")?;
    Tallies::new(&store).set_target(&run, &field, Some(5000.0))?;
    let trip = checklist(&store, "Trip\nBag\n Socks")?;
    let shop = shopping_list(&store, "Shop\nMilk")?;
    let bank = notes.capture("Call the bank", None, None)?.id;
    let frog = Frogs::new(&store).spawn(&bank)?;
    let workout = Sessions::new(&store).spawn(
        &bank,
        &schedule()?,
        std::slice::from_ref(&run),
        1,
        SessionRule::Least,
    )?;

    let read = |id: &str| json_of(&call(&store, "read_note", &json!({"id": id}))?);
    let kind_of = |id: &str| -> Made<Value> { Ok(read(id)?["kind"].clone()) };
    assert_eq!(kind_of(&plain)?, json!("plain"));
    assert_eq!(kind_of(&run)?, json!("tally"));
    assert_eq!(kind_of(&trip)?, json!("checklist"));
    assert_eq!(kind_of(&shop)?, json!("shoppingList"));
    assert_eq!(kind_of(&bank)?, json!("session"));
    let bank_read = read(&bank)?;
    assert_eq!(bank_read.get("frog"), Some(&json!(frog.id)));
    assert_eq!(bank_read.get("sessions"), Some(&json!([workout.id()])));

    let tallied = read(&run)?;
    assert_eq!(tallied.pointer("/tally/fields/0/unit"), Some(&json!("km")));
    assert_eq!(tallied.pointer("/tally/fields/0/target"), Some(&json!(5.0)));
    let packed = read(&trip)?;
    assert_eq!(packed.pointer("/lines/1/text"), Some(&json!("Socks")));
    assert!(
        packed
            .pointer("/lines/1/group")
            .is_some_and(|g| g.is_string())
    );
    assert_eq!(
        read(&shop)?.pointer("/lines/0/reappear"),
        Some(&json!({"kind": "none"}))
    );
    assert_eq!(read(&shop)?.pointer("/agenda"), Some(&json!("count")));
    assert_eq!(read(&trip)?.pointer("/name"), Some(&json!("Trip")));
    assert_eq!(read(&trip)?.pointer("/description"), Some(&json!("")));
    assert_eq!(read(&plain)?.pointer("/name"), Some(&Value::Null));
    let gym = tally(&store, "Gym\nMondays and Thursdays")?.0;
    let gymmed = read(&gym)?;
    assert_eq!(gymmed.pointer("/name"), Some(&json!("Gym")));
    assert_eq!(
        gymmed.pointer("/description"),
        Some(&json!("Mondays and Thursdays"))
    );
    assert_eq!(read(&trip)?.pointer("/agenda"), Some(&json!("lines")));
    assert_eq!(read(&plain)?.pointer("/agenda"), Some(&Value::Null));
    let banked = read(&bank)?;
    assert_eq!(banked.pointer("/frogs/0/id"), Some(&json!(frog.id)));
    assert_eq!(
        banked.pointer("/routines/0/session/picking"),
        Some(&json!("least"))
    );
    assert_eq!(
        banked.pointer("/routines/0/session/pool"),
        Some(&json!([run]))
    );
    assert_eq!(banked.pointer("/session/pool"), Some(&json!([run])));
    assert_eq!(banked.pointer("/session/picking"), Some(&json!("least")));
    assert_eq!(
        banked.pointer("/session/routines"),
        Some(&json!([workout.id()]))
    );
    assert_eq!(read(&trip)?.pointer("/session"), Some(&Value::Null));
    assert_eq!(
        read(&plain)?.pointer("/boxes/0/state"),
        Some(&json!("open"))
    );
    Ok(())
}

#[test]
fn a_tally_reads_with_its_sets_its_bar_and_its_check_fields() -> TestResult {
    let store = store();
    let (note, _) = tally(&store, "Push-ups")?;
    let tallies = Tallies::new(&store);
    tallies.add_check(&note, "Stretched", None)?;
    tallies.set_sets(&note, 2)?;
    let shown = json_of(&call(&store, "read_note", &json!({"id": note}))?)?;
    assert_eq!(shown.pointer("/tally/sets"), Some(&json!(2)));
    assert_eq!(shown.pointer("/tally/bar"), Some(&json!("day")));
    assert_eq!(shown.pointer("/tally/fields/1/check"), Some(&json!(true)));
    Ok(())
}

#[test]
fn the_check_offs_are_read_with_their_dates_and_by_range() -> TestResult {
    let store = store();
    let pills = Notes::new(&store).capture("Pills", None, None)?.id;
    let routine = Routines::new(&store).spawn(&pills, &schedule()?)?;
    let first = Occurrence::new(Day::new(2026, 1, 1), ClockTime::new(8, 0));
    Routines::new(&store).mark_done(&routine.id, &first, None)?;
    let read = |args: Value| json_of(&call(&store, "read_check_offs", &args)?);
    let offs = read(json!({"note": pills}))?;
    assert_eq!(offs.pointer("/0/occurrence"), Some(&json!(first.key())));
    assert!(offs.pointer("/0/at").is_some_and(Value::is_string));
    assert_eq!(read(json!({"routine": routine.id}))?, offs);
    assert_eq!(
        read(json!({"note": pills, "from": "2026-01-02"}))?,
        json!([])
    );
    let bad = call(&store, "read_check_offs", &json!({"from": "October"}))?;
    assert!(bad.is_error);
    Ok(())
}

#[test]
fn find_notes_ranks_the_notes_holding_most_words_first_with_an_excerpt() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let one = notes.capture("Insurance: the bike is covered", None, None)?;
    let both = notes.capture(
        "Bike insurance letter\nThe policy number is 77-3",
        None,
        None,
    )?;
    notes.capture("Groceries", None, None)?;
    let gone = notes.capture("Bike trip insurance", None, None)?;
    notes.trash(&gone.id)?;
    let out = json_of(&call(
        &store,
        "find_notes",
        &json!({"words": ["insurance", "policy", "  "]}),
    )?)?;
    assert_eq!(out["found"], 2);
    assert_eq!(out["notes"][0]["id"], json!(both.id));
    assert_eq!(out["notes"][0]["title"], "Bike insurance letter");
    assert_eq!(out["notes"][0]["words"], json!(["insurance", "policy"]));
    assert_eq!(out["notes"][1]["id"], json!(one.id));
    assert!(
        out["notes"][0]["excerpt"]
            .as_str()
            .is_some_and(|e| e.contains("policy number is 77-3"))
    );
    assert!(out["notes"][0].get("text").is_none());
    let limited = json_of(&call(
        &store,
        "find_notes",
        &json!({"words": ["insurance"], "limit": 1}),
    )?)?;
    assert_eq!(limited["notes"].as_array().map(Vec::len), Some(1));
    assert_eq!(limited["found"], 2);
    assert!(call(&store, "find_notes", &json!({"words": []}))?.is_error);
    Ok(())
}

#[test]
fn list_new_lists_the_notes_captured_or_amended_since_newest_first() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let old = notes.capture("Old Note", None, None)?;
    let older = notes.capture("Older Note", None, None)?;
    let fresh = notes.capture("Fresh Note", None, None)?;
    let since = dart_iso(fresh.captured);
    notes.amend(&old.id, "A new line")?;
    let out = json_of(&call(&store, "list_new", &json!({"since": since}))?)?;
    assert_eq!(out["found"], 2);
    assert_eq!(out["notes"][0]["id"], json!(old.id));
    assert!(out["notes"][0]["amended"].is_string());
    assert_eq!(out["notes"][1]["id"], json!(fresh.id));
    assert_eq!(out["notes"][1]["unsorted"], true);
    assert!(out["notes"][1]["amended"].is_null());
    let today = json_of(&call(&store, "list_new", &json!({"since": "2026-01-01"}))?)?;
    assert_eq!(today["found"], 3);
    let later = json_of(&call(&store, "list_new", &json!({"since": "2026-01-02"}))?)?;
    assert_eq!(later["found"], 0);
    assert!(call(&store, "list_new", &json!({"since": "soon"}))?.is_error);
    let _ = older;
    Ok(())
}

#[test]
fn the_asking_tools_leave_out_what_is_hidden_from_ai() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let area = Places::new(&store).add_area("Diary")?;
    let shown = notes.capture("Tax return 2026", None, None)?;
    let hidden = notes.capture("Tax debts, private", None, None)?;
    let filed = notes.capture("Tax adviser's letter", Some(&area.id), None)?;
    notes.amend(&shown.id, "tax receipts")?;
    store.set_hidden_from_ai(&hidden.id, true)?;
    store.set_hidden_from_ai(&area.id, true)?;
    let found = call(&store, "find_notes", &json!({"words": ["tax"]}))?;
    let new = call(&store, "list_new", &json!({"since": "2026-01-01"}))?;
    for out in [&found, &new] {
        assert_eq!(json_of(out)?["found"], 1);
        let text = format!("{out:?}");
        assert!(!text.contains(&hidden.id) && !text.contains(&filed.id));
        assert!(!text.contains("private") && !text.contains("adviser"));
    }
    Ok(())
}
