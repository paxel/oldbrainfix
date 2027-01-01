use super::*;
use crate::store::tests::store;
use chrono::TimeZone;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

/// The tool `name` called with `args` for `task`, on a clock in UTC.
fn call(store: &Store, task: &str, name: &str, args: &Value) -> Result<ToolOutput> {
    store.ai_tool(task, name, args, &|t: DateTime<Utc>| t.naive_utc())
}

/// The text of `out`.
fn text_of(out: &ToolOutput) -> std::result::Result<String, Box<dyn std::error::Error>> {
    match out.content.first() {
        Some(ToolContent::Text(text)) => Ok(text.clone()),
        _ => Err("no text".into()),
    }
}

fn png(width: u32, height: u32) -> std::result::Result<Vec<u8>, image::ImageError> {
    let mut out = Cursor::new(Vec::new());
    image::RgbImage::from_pixel(width, height, image::Rgb([200, 40, 40]))
        .write_to(&mut out, image::ImageFormat::Png)?;
    Ok(out.into_inner())
}

#[test]
fn a_photo_is_handed_out_scaled_down_and_only_from_its_note() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let receipt = notes.capture_with("Receipt", None, None, &[png(400, 200)?], &[])?;
    let other = notes.capture("Other", None, None)?;
    let task = store.open_ai_task()?;
    let hash = receipt.photos.first().ok_or("a photo")?;

    let out = call(
        &store,
        &task,
        "read_photo",
        &json!({"note": receipt.id, "photo": hash, "size": 100}),
    )?;
    let [ToolContent::Jpeg(jpeg)] = &out.content[..] else {
        return Err(format!("no JPEG: {out:?}").into());
    };
    let image = image::load_from_memory(jpeg)?;
    assert_eq!((image.width(), image.height()), (100, 50));

    let elsewhere = call(
        &store,
        &task,
        "read_photo",
        &json!({"note": other.id, "photo": hash}),
    )?;
    assert!(elsewhere.is_error);
    assert!(call(&store, &task, "send_note", &json!({})).is_err());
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
    // A text beside the file, as versions before obf-1234 kept one.
    let tidy = crate::file_text::tidy(&long);
    store.append(
        &lease.id,
        &crate::notes::keys::file_text(&pdf),
        Some(&tidy),
        None,
    )?;
    let task = store.open_ai_task()?;
    let read = json_of(&call(&store, &task, "read_note", &json!({"id": lease.id}))?)?;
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
        &task,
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
            &task,
            "read_attachment_text",
            &json!({"note": lease.id, "file": hash}),
        )?;
        assert!(none.is_error);
    }
    // No tool attaches a file or writes its text.
    assert!(tools().iter().all(|t| {
        let name = t.get("name").and_then(Value::as_str).unwrap_or("");
        name.starts_with("read") || !name.contains("attach")
    }));
    Ok(())
}

#[test]
fn an_area_is_deleted_with_its_topics_and_its_notes_go_back_to_unsorted() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let house = places.add_area("Household")?;
    let kitchen = places.add_topic(&house.id, "Kitchen")?;
    let milk = Notes::new(&store).capture("Milk", Some(&kitchen.id), None)?;
    let task = store.open_ai_task()?;

    let out = call(
        &store,
        &task,
        "delete_place",
        &json!({"id": house.id, "notesGo": "unsorted"}),
    )?;

    assert!(!out.is_error, "{out:?}");
    assert!(places.areas()?.is_empty());
    assert!(
        Notes::new(&store)
            .by_id(&milk.id)?
            .is_some_and(|n| n.is_unsorted())
    );
    assert_eq!(store.log_only(|| places.areas())?.len(), 1);
    let review = store.ai_review(&task)?;
    let gone: Vec<(String, String, Option<String>)> = review
        .groups
        .iter()
        .filter(|(kind, _)| *kind == crate::ai_task::AiChangeKind::Place)
        .flat_map(|(_, items)| items.iter())
        .flat_map(|i| {
            i.changes
                .iter()
                .map(|c| (i.entity.clone(), c.field.clone(), c.after.clone()))
        })
        .collect();
    assert_eq!(
        gone,
        [
            (kitchen.id.clone(), "$type".to_string(), None),
            (house.id.clone(), "$type".to_string(), None),
        ]
    );
    assert!(review.groups.iter().any(|(kind, items)| {
        *kind == crate::ai_task::AiChangeKind::NoteFiled && items[0].entity == milk.id
    }));
    Ok(())
}

#[test]
fn a_captured_detail_is_removed_as_a_pending_change_and_no_longer_read() -> TestResult {
    let store = store();
    let toner = Notes::new(&store).capture("Order toner", None, None)?.id;
    for (field, value) in [
        ("location", "52.52,13.405"),
        ("sourcePackage", "org.example.chat"),
        ("sourceLabel", "Chat"),
        ("calendar", r#"["Katzenklo"]"#),
    ] {
        store.append(&toner, field, Some(value), None)?;
    }
    let task = store.open_ai_task()?;
    let logged = store.all_entries()?.len();
    for detail in ["place", "app"] {
        let out = call(
            &store,
            &task,
            "remove_captured",
            &json!({"detail": detail, "id": toner}),
        )?;
        assert!(!out.is_error, "{out:?}");
    }
    let unknown = call(
        &store,
        &task,
        "remove_captured",
        &json!({"detail": "time", "id": toner}),
    )?;
    assert!(unknown.is_error);
    let again = call(
        &store,
        &task,
        "remove_captured",
        &json!({"detail": "place", "id": toner}),
    )?;
    assert!(again.is_error, "nothing left to remove");
    assert_eq!(store.all_entries()?.len(), logged);
    let read = call(&store, &task, "read_note", &json!({"id": toner}))?;
    let [ToolContent::Text(text)] = &read.content[..] else {
        return Err("a text".into());
    };
    let note: Value = serde_json::from_str(text)?;
    assert_eq!(
        note.get("captureContext"),
        Some(&json!({"calendar": r#"["Katzenklo"]"#}))
    );
    Ok(())
}

#[test]
fn the_text_format_is_read_and_set_as_a_pending_change() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let script = notes.capture("# comment\necho hi", None, None)?;
    let task = store.open_ai_task()?;
    let format_of = |id: &str| -> std::result::Result<Value, Box<dyn std::error::Error>> {
        let read = call(&store, &task, "read_note", &json!({"id": id}))?;
        let [ToolContent::Text(text)] = &read.content[..] else {
            return Err("a text".into());
        };
        let read: Value = serde_json::from_str(text)?;
        Ok(read["textFormat"].clone())
    };
    assert_eq!(format_of(&script.id)?, json!("plain"));
    let set = call(
        &store,
        &task,
        "set_text_format",
        &json!({"id": script.id, "format": "code"}),
    )?;
    assert!(!set.is_error, "{set:?}");
    assert_eq!(format_of(&script.id)?, json!("code"));
    let listed = call(&store, &task, "list_notes", &json!({}))?;
    assert!(format!("{listed:?}").contains(r#"\"textFormat\":\"code\""#));
    // A Code text becomes no Tally or Session.
    let fields = json!([{"name": "Run", "target": 5, "unit": "km"}]);
    let made = call(
        &store,
        &task,
        "make_tally",
        &json!({"fields": fields, "id": script.id}),
    )?;
    assert!(made.is_error, "{made:?}");
    let (pool, _) = tally(&store, "Push-ups")?;
    let session = call(
        &store,
        &task,
        "make_session",
        &json!({"note": script.id, "pool": [pool]}),
    )?;
    assert!(session.is_error, "{session:?}");
    // No such format, and no Note of another kind.
    let refused = call(
        &store,
        &task,
        "set_text_format",
        &json!({"id": script.id, "format": "x-future"}),
    )?;
    assert!(refused.is_error);
    let list = notes.capture("Trip\nSocks", None, None)?;
    Checklists::new(&store).make(&list.id)?;
    let refused = call(
        &store,
        &task,
        "set_text_format",
        &json!({"id": list.id, "format": "code"}),
    )?;
    assert!(refused.is_error);
    let review = store.ai_review(&task)?;
    assert!(review.groups.iter().any(|(kind, items)| {
        *kind == crate::ai_task::AiChangeKind::NoteText && items[0].entity == script.id
    }));
    Ok(())
}

#[test]
fn a_captured_note_is_formatted_unless_plain_is_asked_for_and_an_edit_keeps_its_format()
-> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let script = notes.capture("echo hi", None, None)?;
    notes.set_format(&script.id, text_format::CODE)?;
    let typed = notes.capture("Typed by hand", None, None)?;
    let task = store.open_ai_task()?;
    let format_of = |id: &Value| -> Made<Value> {
        Ok(json_of(&call(&store, &task, "read_note", &json!({"id": id}))?)?["textFormat"].clone())
    };
    let capture = |args: Value| -> Made<Value> {
        let out = call(&store, &task, "capture_note", &args)?;
        assert!(!out.is_error, "{out:?}");
        Ok(json_of(&out)?["id"].clone())
    };
    // Formatted when left out (obf-1227), so a link works.
    let linked = capture(json!({"text": format!("See [Typed](oldbrainfix://note/{})", typed.id)}))?;
    assert_eq!(format_of(&linked)?, json!("markdown"));
    let nulled = capture(json!({"text": "Null", "textFormat": null}))?;
    assert_eq!(format_of(&nulled)?, json!("markdown"));
    let plain = capture(json!({"text": "**as written**", "textFormat": "plain"}))?;
    assert_eq!(format_of(&plain)?, json!("plain"));
    let marked = capture(json!({"text": "**bold**", "textFormat": "markdown"}))?;
    assert_eq!(format_of(&marked)?, json!("markdown"));
    // Never code, nor a format not known, and nothing is captured.
    let items = || -> Made<usize> {
        Ok(store
            .ai_review(&task)?
            .groups
            .iter()
            .map(|(_, items)| items.len())
            .sum())
    };
    let before = items()?;
    assert!(before >= 4, "the four captured: {before}");
    for refused in [json!("code"), json!("x-future"), json!(1)] {
        let out = call(
            &store,
            &task,
            "capture_note",
            &json!({"text": "Refused", "textFormat": refused}),
        )?;
        assert!(out.is_error, "{refused}: {out:?}");
    }
    assert_eq!(items()?, before);
    let found = call(
        &store,
        &task,
        "find_notes",
        &json!({"words": ["Refused", "bold"]}),
    )?;
    let found = format!("{found:?}");
    assert!(
        found.contains("bold") && !found.contains("Refused"),
        "{found}"
    );
    // An edit keeps the format: formatted, plain and code alike.
    for (note, format) in [
        (linked, "markdown"),
        (plain, "plain"),
        (json!(typed.id), "plain"),
        (json!(script.id), "code"),
    ] {
        let out = call(
            &store,
            &task,
            "edit_note",
            &json!({"id": note, "text": "**Changed**"}),
        )?;
        assert!(!out.is_error, "{out:?}");
        assert_eq!(format_of(&note)?, json!(format), "{note}");
    }
    Ok(())
}

#[test]
fn the_persons_own_grammars_are_listed_read_and_taken_by_set_code_language() -> TestResult {
    let store = store();
    let cobol = "name: COBOL\nscope: source.cobol\nfile_extensions: [cbl]\n\
                 contexts:\n  main:\n    - match: '\\bMOVE\\b'\n      scope: keyword\n";
    PersonSettings::new(&store)
        .add_grammar(cobol.as_bytes())?
        .map_err(|e| e.0)?;
    let script = Notes::new(&store).capture("MOVE A TO B", None, None)?;
    let task = store.open_ai_task()?;
    let listed = json_of(&call(&store, &task, "list_code_languages", &json!({}))?)?;
    let scopes: Vec<&Value> = listed
        .as_array()
        .ok_or("a list")?
        .iter()
        .map(|g| &g["scope"])
        .collect();
    assert!(scopes.contains(&&json!("source.cobol")));
    assert!(scopes.contains(&&json!("source.rust")));
    // read_settings names them, nothing of their files.
    let settings = json_of(&call(&store, &task, "read_settings", &json!({}))?)?;
    assert_eq!(
        settings.pointer("/grammars"),
        Some(&json!([{"name": "COBOL", "scope": "source.cobol"}]))
    );
    call(
        &store,
        &task,
        "set_text_format",
        &json!({"id": script.id, "format": "code"}),
    )?;
    let set = call(
        &store,
        &task,
        "set_code_language",
        &json!({"id": script.id, "language": "source.cobol"}),
    )?;
    assert!(!set.is_error, "{set:?}");
    Ok(())
}

#[test]
fn a_code_texts_language_is_listed_read_and_set_as_a_pending_change() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let script = notes.capture("fn main() {}", None, None)?;
    let task = store.open_ai_task()?;
    let listed = call(&store, &task, "list_code_languages", &json!({}))?;
    assert!(!listed.is_error, "{listed:?}");
    assert!(format!("{listed:?}").contains(r#"\"scope\":\"source.rust\""#));
    let language_of = |id: &str| -> std::result::Result<Value, Box<dyn std::error::Error>> {
        let read = call(&store, &task, "read_note", &json!({"id": id}))?;
        let [ToolContent::Text(text)] = &read.content[..] else {
            return Err("a text".into());
        };
        let read: Value = serde_json::from_str(text)?;
        Ok(read["codeLanguage"].clone())
    };
    assert_eq!(language_of(&script.id)?, Value::Null);
    // Not while the text is plain.
    let refused = call(
        &store,
        &task,
        "set_code_language",
        &json!({"id": script.id, "language": "source.rust"}),
    )?;
    assert!(refused.is_error);
    call(
        &store,
        &task,
        "set_text_format",
        &json!({"id": script.id, "format": "code"}),
    )?;
    let set = call(
        &store,
        &task,
        "set_code_language",
        &json!({"id": script.id, "language": "source.rust"}),
    )?;
    assert!(!set.is_error, "{set:?}");
    assert_eq!(language_of(&script.id)?, json!("source.rust"));
    // No grammar of that scope.
    let refused = call(
        &store,
        &task,
        "set_code_language",
        &json!({"id": script.id, "language": "source.cobol"}),
    )?;
    assert!(refused.is_error);
    // Empty for none.
    call(
        &store,
        &task,
        "set_code_language",
        &json!({"id": script.id, "language": ""}),
    )?;
    assert_eq!(language_of(&script.id)?, Value::Null);
    let review = store.ai_review(&task)?;
    assert!(review.groups.iter().any(|(kind, items)| {
        *kind == crate::ai_task::AiChangeKind::NoteText && items[0].entity == script.id
    }));
    Ok(())
}

#[test]
fn a_sections_text_is_edited_as_a_pending_change() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let note = notes.capture("Dentist", None, None)?;
    let amend = notes.amend(&note.id, "Moved to Wednesday")?;
    let later = notes.amend(&note.id, "Later")?;
    store.append(
        &later.id,
        crate::notes::keys::TEXT,
        Some(r##"{"format":"x-future","text":"# Later"}"##),
        None,
    )?;
    let task = store.open_ai_task()?;
    let logged = store.all_entries()?.len();
    let out = call(
        &store,
        &task,
        "edit_section",
        &json!({"id": amend.id, "text": "Moved to Thursday"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    // A text in a format not known here, and no Section at all.
    for id in [&later.id, &note.id] {
        let refused = call(
            &store,
            &task,
            "edit_section",
            &json!({"id": id, "text": "Overwritten"}),
        )?;
        assert!(refused.is_error, "{id}");
    }
    assert_eq!(store.all_entries()?.len(), logged);
    let read = call(&store, &task, "read_note", &json!({"id": note.id}))?;
    let [ToolContent::Text(text)] = &read.content[..] else {
        return Err("a text".into());
    };
    let read: Value = serde_json::from_str(text)?;
    assert_eq!(
        read.pointer("/sections/0/text"),
        Some(&json!("Moved to Thursday"))
    );
    assert_eq!(read.pointer("/sections/0/mayEdit"), Some(&json!(true)));
    assert!(
        read.pointer("/sections/0/modified")
            .is_some_and(Value::is_string)
    );
    assert_eq!(read.pointer("/sections/1/mayEdit"), Some(&json!(false)));
    let review = store.ai_review(&task)?;
    assert!(review.groups.iter().any(|(kind, items)| {
        *kind == crate::ai_task::AiChangeKind::NoteText && items[0].entity == amend.id
    }));
    Ok(())
}

#[test]
fn a_change_waits_and_a_read_shows_it_as_the_user_sees_it() -> TestResult {
    let store = store();
    let milk = Notes::new(&store).capture("Milk", None, None)?;
    let task = store.open_ai_task()?;
    let logged = store.all_entries()?.len();
    let schedule =
        json!({"note": milk.id, "rule": "FREQ=DAILY", "start": "2026-01-02", "times": ["08:00"]});

    let added = call(&store, &task, "add_routine", &schedule)?;
    assert!(!added.is_error, "{added:?}");
    let read = call(&store, &task, "list_routines", &json!({"note": milk.id}))?;
    let [ToolContent::Text(text)] = &read.content[..] else {
        return Err("a text".into());
    };
    let routines: Value = serde_json::from_str(text)?;
    assert_eq!(routines.pointer("/0/times/0"), Some(&json!("08:00")));
    assert_eq!(routines.pointer("/0/rule"), Some(&json!("FREQ=DAILY")));
    assert_eq!(store.all_entries()?.len(), logged);
    DeviceSettings::new(&store).set_quick_note_shows(QuickNoteControl::FileInto, true)?;
    DeviceSettings::new(&store).set_agenda_hides_checked(true)?;
    DeviceSettings::new(&store).set_fat_fingers(true)?;
    DeviceSettings::new(&store).set_pictograms(true)?;
    DeviceSettings::new(&store).set_text_size(crate::settings::TextSize::Larger)?;
    PersonSettings::new(&store).set_trashes_done_reminder(true)?;
    let settings = call(&store, &task, "read_settings", &json!({}))?;
    assert!(!settings.is_error);
    let [ToolContent::Text(text)] = &settings.content[..] else {
        return Err("a text".into());
    };
    let read: Value = serde_json::from_str(text)?;
    assert_eq!(read.pointer("/quickNote/fileInto"), Some(&json!(true)));
    assert_eq!(read.pointer("/quickNote/formatBar"), Some(&json!(false)));
    assert_eq!(read.pointer("/quickNote/nudgeButtons"), Some(&json!(true)));
    assert_eq!(read.pointer("/theme"), Some(&json!("system")));
    assert_eq!(read.pointer("/aiReach"), Some(&json!("local")));
    assert_eq!(read.pointer("/aiKeepsOpen"), Some(&json!(false)));
    assert_eq!(read.pointer("/aiOn"), Some(&json!(false)));
    assert_eq!(read.pointer("/askThinks"), Some(&json!(false)));
    // The model Ask asks and the models removed from its list
    // (obf-1249), read only, never the key.
    assert_eq!(
        read.pointer("/askModel"),
        Some(&json!(crate::ask::ANTHROPIC_MODEL))
    );
    assert_eq!(read.pointer("/askModelsRemoved"), Some(&json!([])));
    assert_eq!(read.pointer("/allDayFrom"), Some(&json!("15:00")));
    assert_eq!(read.pointer("/agendaHidesChecked"), Some(&json!(true)));
    // Only the duplicates until others are ticked (obf-1271).
    assert_eq!(
        read.pointer("/groomingSections"),
        Some(&json!(["duplicates"]))
    );
    assert_eq!(read.pointer("/fatFingers"), Some(&json!(true)));
    assert_eq!(read.pointer("/pictograms"), Some(&json!(true)));
    // The text's own step (#326, obf-1019), read only as every setting.
    assert_eq!(read.pointer("/textSize"), Some(&json!("larger")));
    assert_eq!(read.pointer("/trashesDoneReminder"), Some(&json!(true)));
    // Show tips (obf-1060), on until switched off, read only.
    assert_eq!(read.pointer("/tipsOn"), Some(&json!(true)));
    // End a recording after a pause (obf-1053), Off by default, read only.
    assert_eq!(read.pointer("/recordingPauseSeconds"), Some(&Value::Null));
    assert_eq!(read.pointer("/features"), Some(&json!("advanced")));
    // How dates are written (obf-1328), a setting of the person, read
    // only; as the region by default (obf-1377).
    assert_eq!(read.pointer("/dateStyle"), Some(&json!("region")));
    // Today's quiet day (obf-1044), read only.
    assert_eq!(read.pointer("/quietDayUntil"), Some(&Value::Null));
    let utc = |t: DateTime<Utc>| t.naive_utc();
    PersonSettings::new(&store).quiet_today(&utc)?;
    let midnight = Day::today(store.now(), &utc).add_days(1);
    let settings = call(&store, &task, "read_settings", &json!({}))?;
    assert_eq!(
        json_of(&settings)?.pointer("/quietDayUntil"),
        Some(&json!(dart_iso(crate::alarms::instant_of(
            midnight,
            crate::schedule::ClockTime { hour: 0, minute: 0 },
            &utc,
        ))))
    );
    PersonSettings::new(&store).set_advanced(false)?;
    PersonSettings::new(&store).set_date_style(crate::DateStyle::DayMonthYearSlashed)?;
    store.set_ai_on(true)?;
    store.set_ask_thinks(true)?;
    store.set_ask_key("sk-or-never-read")?;
    store.set_ask_protocol(crate::ask::Protocol::OpenAi)?;
    let settings = call(&store, &task, "read_settings", &json!({}))?;
    assert_eq!(json_of(&settings)?.pointer("/askModel"), Some(&Value::Null));
    store.set_ask_model("qwen3:4b")?;
    store.remove_ask_model("llama3.2")?;
    DeviceSettings::new(&store).set_tips_on(false)?;
    DeviceSettings::new(&store).set_recording_pause_seconds(Some(5))?;
    let settings = call(&store, &task, "read_settings", &json!({}))?;
    assert_eq!(json_of(&settings)?.pointer("/tipsOn"), Some(&json!(false)));
    assert_eq!(
        json_of(&settings)?.pointer("/recordingPauseSeconds"),
        Some(&json!(5))
    );
    assert_eq!(
        json_of(&settings)?.pointer("/features"),
        Some(&json!("simple"))
    );
    // A fixed form reads as its value in the log, day first with slashes
    // too (obf-1377).
    assert_eq!(
        json_of(&settings)?.pointer("/dateStyle"),
        Some(&json!("d/m/y"))
    );
    assert_eq!(json_of(&settings)?.pointer("/aiOn"), Some(&json!(true)));
    assert_eq!(
        json_of(&settings)?.pointer("/askThinks"),
        Some(&json!(true))
    );
    assert_eq!(
        json_of(&settings)?.pointer("/askModel"),
        Some(&json!("qwen3:4b"))
    );
    assert_eq!(
        json_of(&settings)?.pointer("/askModelsRemoved"),
        Some(&json!(["llama3.2"]))
    );
    assert!(!format!("{settings:?}").contains("never-read"));
    Ok(())
}

#[test]
fn the_areas_list_in_the_persons_own_order_and_a_drafted_one_last() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let work = places.add_area("Work")?.id;
    let home = places.add_area("Home")?.id;
    PersonSettings::new(&store).move_area(&work, 0)?;
    let task = store.open_ai_task()?;
    let added = call(&store, &task, "add_area", &json!({"name": "Attic"}))?;
    assert!(!added.is_error, "{added:?}");
    let listed = json_of(&call(&store, &task, "list_places", &json!({}))?)?;
    let names: Vec<_> = listed
        .as_array()
        .ok_or("a list")?
        .iter()
        .filter_map(|a| a.get("name").and_then(Value::as_str))
        .collect();
    assert_eq!(names, ["Work", "Home", "Attic"]);
    let ids: Vec<_> = PersonSettings::new(&store)
        .areas_in_order()?
        .into_iter()
        .map(|a| a.id)
        .take(2)
        .collect();
    assert_eq!(ids, [work, home]);
    Ok(())
}

/// A name another Area has, or another Topic of the Area, is refused
/// with the place that has it (obf-1220), so the model can use that one.
#[test]
fn a_place_name_taken_is_refused_with_the_place_that_has_it() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?.id;
    let post = places.add_topic(&home, "Post")?.id;
    let task = store.open_ai_task()?;
    for (tool, args, holder) in [
        ("add_area", json!({"name": "home "}), &home),
        ("add_topic", json!({"area": home, "name": "POST"}), &post),
    ] {
        let out = call(&store, &task, tool, &args)?;
        assert!(out.is_error, "{out:?}");
        let [ToolContent::Text(text)] = &out.content[..] else {
            return Err(format!("no text: {out:?}").into());
        };
        assert!(text.contains(holder.as_str()), "{text}");
    }
    let work = call(&store, &task, "add_area", &json!({"name": "Work"}))?;
    assert!(!work.is_error, "{work:?}");
    let renamed = call(
        &store,
        &task,
        "rename_place",
        &json!({"id": home, "name": "work"}),
    )?;
    assert!(renamed.is_error, "{renamed:?}");
    Ok(())
}

#[test]
fn a_topics_icon_is_set_up_and_listed_as_drafted() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?.id;
    let post = places.add_topic(&home, "Post")?.id;
    let task = store.open_ai_task()?;
    let set = call(
        &store,
        &task,
        "set_topic_icon",
        &json!({"id": post, "icon": "mail"}),
    )?;
    assert!(!set.is_error, "{set:?}");
    let odd = call(
        &store,
        &task,
        "set_topic_icon",
        &json!({"id": post, "icon": "rocket"}),
    )?;
    assert!(odd.is_error, "{odd:?}");
    let area = call(
        &store,
        &task,
        "set_topic_icon",
        &json!({"id": home, "icon": "mail"}),
    )?;
    assert!(area.is_error, "{area:?}");
    let listed = json_of(&call(&store, &task, "list_places", &json!({}))?)?;
    assert_eq!(
        listed.pointer("/0/topics/0"),
        Some(&json!({"icon": "mail", "id": post, "name": "Post"}))
    );
    Ok(())
}

#[test]
fn the_tags_list_by_their_levels_and_a_drafted_one_shows() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    notes.capture("#Life/health/back and #life/work", None, None)?;
    notes.capture("#Life/health", None, None)?;
    let gone = notes.capture("#gone", None, None)?;
    notes.trash(&gone.id)?;
    let task = store.open_ai_task()?;
    let added = call(&store, &task, "capture_note", &json!({"text": "#garten"}))?;
    assert!(!added.is_error, "{added:?}");
    let listed = json_of(&call(&store, &task, "list_tags", &json!({}))?)?;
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

type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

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

fn daily() -> Value {
    json!({"start": "2026-01-01", "times": ["08:00"], "rule": "FREQ=DAILY"})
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

fn lines(store: &Store, note: &str) -> Made<Vec<crate::checklists::Line>> {
    Ok(Checklists::new(store)
        .by_note(note)?
        .ok_or("a Checklist")?
        .lines)
}

fn tally_field(store: &Store, note: &str) -> Made<Option<crate::tallies::TallyField>> {
    Ok(Tallies::new(store)
        .by_note(note)?
        .and_then(|t| t.fields.into_iter().next()))
}

/// Seeds a store, calls `name` with the args the seed gives and checks
/// with `shows` that the change waits, seen by the reads and not in
/// the log; that Accept keeps it; and, on another store, that Reject
/// leaves nothing.
fn lands_as_pending(
    name: &str,
    seed: impl Fn(&Store) -> Made<Value>,
    shows: impl Fn(&Store, &Value) -> Made<bool>,
) -> TestResult {
    for accept in [true, false] {
        let store = store();
        let args = seed(&store)?;
        let task = store.open_ai_task()?;
        let logged = store.all_entries()?.len();
        let out = call(&store, &task, name, &args)?;
        assert!(!out.is_error, "{name}: {out:?}");
        assert_eq!(store.all_entries()?.len(), logged, "{name} wrote the log");
        assert!(shows(&store, &args)?, "{name}: the reads show it");
        assert!(
            !store.log_only(|| shows(&store, &args))?,
            "{name}: the log holds it already"
        );
        assert!(!store.ai_review(&task)?.is_empty(), "{name}: reviewed");
        if accept {
            store.accept_pending(&task)?;
            assert!(shows(&store, &args)?, "{name}: kept on Accept");
        } else {
            store.decline_pending(&task)?;
            assert!(!shows(&store, &args)?, "{name}: gone on Reject");
            assert_eq!(store.all_entries()?.len(), logged, "{name}: nothing left");
        }
    }
    Ok(())
}

fn arg(args: &Value, key: &str) -> Made<String> {
    Ok(args
        .get(key)
        .and_then(Value::as_str)
        .ok_or("an id")?
        .to_string())
}

#[test]
fn every_tally_set_up_waits_for_the_review() -> TestResult {
    lands_as_pending(
        "make_tally",
        |s| {
            Ok(
                json!({"fields": [{"name": "Run", "target": 5, "unit": "km"}], "id": Notes::new(s).capture("Run", None, None)?.id}),
            )
        },
        |s, a| {
            let field = tally_field(s, &arg(a, "id")?)?;
            Ok(field.is_some_and(|f| f.unit == "km" && f.target == Some(5000.0)))
        },
    )?;
    lands_as_pending(
        "add_tally_field",
        |s| Ok(json!({"id": tally(s, "Run")?.0, "name": "Time", "rule": "max", "unit": "min"})),
        |s, a| {
            let tally = Tallies::new(s).by_note(&arg(a, "id")?)?.ok_or("a Tally")?;
            Ok(tally.fields.len() == 2 && tally.fields[1].rule == TallyRule::Max)
        },
    )?;
    lands_as_pending(
        "add_tally_field",
        |s| Ok(json!({"check": true, "id": tally(s, "Kitchen")?.0, "name": "Wiped"})),
        |s, a| {
            let tally = Tallies::new(s).by_note(&arg(a, "id")?)?.ok_or("a Tally")?;
            Ok(tally.fields.len() == 2 && tally.fields[1].check)
        },
    )?;
    lands_as_pending(
        "set_tally",
        |s| Ok(json!({"bar": "week", "id": tally(s, "Squats")?.0, "sets": 3})),
        |s, a| {
            let tally = Tallies::new(s).by_note(&arg(a, "id")?)?.ok_or("a Tally")?;
            Ok(tally.bar == TallyPeriod::Week && tally.sets == 3)
        },
    )?;
    lands_as_pending(
        "rename_tally_field",
        |s| {
            let (id, field) = tally(s, "Pushups")?;
            Ok(json!({"field": field, "id": id, "name": "Push-ups"}))
        },
        |s, a| Ok(tally_field(s, &arg(a, "id")?)?.is_some_and(|f| f.name == "Push-ups")),
    )?;
    lands_as_pending(
        "set_tally_field",
        |s| {
            let (id, field) = tally(s, "Plank")?;
            Ok(json!({"field": field, "id": id, "rule": "max", "target": 2, "unit": "min"}))
        },
        |s, a| {
            let field = tally_field(s, &arg(a, "id")?)?.ok_or("a field")?;
            Ok(field.unit == "min" && field.target == Some(120.0) && field.rule == TallyRule::Max)
        },
    )?;
    lands_as_pending(
        "remove_tally_field",
        |s| {
            let (id, field) = tally(s, "Squats")?;
            Ok(json!({"field": field, "id": id}))
        },
        |s, a| Ok(tally_field(s, &arg(a, "id")?)?.is_some_and(|f| f.hidden)),
    )
}

#[test]
fn every_session_set_up_waits_for_the_review() -> TestResult {
    lands_as_pending(
        "make_session",
        |s| {
            let mut args = daily();
            let pool = vec![tally(s, "Push-ups")?.0, tally(s, "Squats")?.0];
            if let Some(all) = args.as_object_mut() {
                all.insert("count".into(), json!(1));
                all.insert("picking".into(), json!("random"));
                all.insert("pool".into(), json!(pool));
                all.insert("text".into(), json!("Workout"));
            }
            Ok(args)
        },
        |s, _| {
            let all = Sessions::new(s).all()?;
            Ok(all.len() == 1
                && all[0].setup.pool.len() == 2
                && all[0].setup.rule == SessionRule::Random)
        },
    )?;
    // Without a schedule the Note alone is set up.
    lands_as_pending(
        "make_session",
        |s| {
            let note = Notes::new(s).capture("Sport", None, None)?.id;
            Ok(json!({"note": note, "picking": "least", "pool": [tally(s, "Push-ups")?.0]}))
        },
        |s, a| {
            let note = arg(a, "note")?;
            let setup = Sessions::new(s).setup_of(&note)?;
            Ok(setup.is_some_and(|s| s.rule == SessionRule::Least)
                && Routines::new(s).of_note(&note)?.is_empty())
        },
    )?;
    lands_as_pending(
        "set_session",
        |s| {
            let (one, two) = (tally(s, "Push-ups")?.0, tally(s, "Squats")?.0);
            let session = Sessions::new(s).create(
                "Workout",
                &schedule()?,
                std::slice::from_ref(&one),
                1,
                SessionRule::Rolling,
            )?;
            Ok(
                json!({"count": 2, "id": session.note_id(), "picking": "least", "pool": [one, two], "weekdayCounts": {"6": 1}}),
            )
        },
        |s, a| {
            let session = Sessions::new(s)
                .setup_of(&arg(a, "id")?)?
                .ok_or("a Session")?;
            Ok(session.pool.len() == 2
                && session.count == 2
                && session.rule == SessionRule::Least
                && session.counts.get(&6) == Some(&1))
        },
    )
}

#[test]
fn every_list_set_up_waits_for_the_review() -> TestResult {
    for (list, is) in [("checklist", true), ("shoppingList", false)] {
        lands_as_pending(
            "make_list",
            |s| {
                Ok(
                    json!({"id": Notes::new(s).capture("Trip\nSocks\nShirt", None, None)?.id, "list": list}),
                )
            },
            |s, a| {
                let id = arg(a, "id")?;
                // Every line a Line, the first one too (#309).
                Ok(match is {
                    true => Checklists::new(s).is_checklist(&id)? && lines(s, &id)?.len() == 3,
                    false => ShoppingLists::new(s)
                        .by_note(&id, &utc)?
                        .is_some_and(|l| l.count() == 3),
                })
            },
        )?;
    }
    lands_as_pending(
        "list_to_plain",
        |s| Ok(json!({"id": checklist(s, "Trip\nSocks")?})),
        |s, a| Ok(!Checklists::new(s).is_checklist(&arg(a, "id")?)?),
    )?;
    lands_as_pending(
        "switch_list",
        |s| Ok(json!({"id": checklist(s, "Trip\nSocks")?})),
        |s, a| {
            ShoppingLists::new(s)
                .is_shopping_list(&arg(a, "id")?)
                .map_err(Into::into)
        },
    )?;
    lands_as_pending(
        "add_line",
        |s| Ok(json!({"at": 0, "id": checklist(s, "Trip\nSocks")?, "text": "Passport"})),
        |s, a| Ok(lines(s, &arg(a, "id")?)?[0].text == "Passport"),
    )?;
    lands_as_pending(
        "add_line",
        |s| Ok(json!({"id": shopping_list(s, "Shop\nMilk")?, "text": "Bread"})),
        |s, a| {
            let list = ShoppingLists::new(s).by_note(&arg(a, "id")?, &utc)?;
            Ok(list.is_some_and(|l| l.count() == 2))
        },
    )?;
    lands_as_pending(
        "rename_line",
        |s| Ok(json!({"id": lines(s, &checklist(s, "Trip\nSoks")?)?[0].id, "text": "Socks"})),
        |s, a| {
            let line = arg(a, "id")?;
            Ok(s.current(&line, checklist_keys::TEXT)?
                .is_some_and(|t| crate::StoredText::read(Some(&t)).text == "Socks"))
        },
    )?;
    lands_as_pending(
        "move_line",
        |s| {
            let note = checklist(s, "Trip\nSocks\nPassport")?;
            let all = lines(s, &note)?;
            Ok(json!({"before": all[0].id, "id": all[1].id, "note": note}))
        },
        |s, a| Ok(lines(s, &arg(a, "note")?)?[0].text == "Passport"),
    )?;
    lands_as_pending(
        "move_line",
        |s| {
            let note = shopping_list(s, "Shop\nMilk\nEggs")?;
            let list = ShoppingLists::new(s)
                .by_note(&note, &utc)?
                .ok_or("a list")?;
            Ok(json!({"id": list.lines[0].id, "note": note}))
        },
        |s, a| {
            let list = ShoppingLists::new(s)
                .by_note(&arg(a, "note")?, &utc)?
                .ok_or("a list")?;
            Ok(list.lines[0].text == "Eggs")
        },
    )?;
    lands_as_pending(
        "group_line",
        |s| {
            let note = checklist(s, "Trip\nBag\nSocks")?;
            Ok(json!({"id": lines(s, &note)?[1].id, "note": note, "under": true}))
        },
        |s, a| Ok(lines(s, &arg(a, "note")?)?[1].in_group()),
    )?;
    lands_as_pending(
        "set_reappear",
        |s| {
            let note = shopping_list(s, "Shop\nMilk")?;
            let list = ShoppingLists::new(s)
                .by_note(&note, &utc)?
                .ok_or("a list")?;
            Ok(
                json!({"count": 3, "id": list.lines[0].id, "note": note, "reappear": "after", "unit": "month"}),
            )
        },
        |s, a| {
            let list = ShoppingLists::new(s).by_note(&arg(a, "note")?, &utc)?;
            Ok(
                list.is_some_and(|l| {
                    l.lines[0].reappear == Reappear::After(3, ReappearUnit::Month)
                }),
            )
        },
    )?;
    lands_as_pending(
        "remove_line",
        |s| {
            let note = checklist(s, "Trip\nSocks\nShirt")?;
            Ok(json!({"id": lines(s, &note)?[0].id, "note": note}))
        },
        |s, a| Ok(lines(s, &arg(a, "note")?)?.len() == 1),
    )?;
    // Read from the log alone, the choice shows once accepted; the
    // Pending Change holds it until then.
    lands_as_pending(
        "set_shopping_agenda",
        |s| Ok(json!({"agenda": "lines", "id": shopping_list(s, "Shop\nMilk")?})),
        |s, a| {
            let entity = format!("{}{}", checklist_keys::AGENDA_PREFIX, arg(a, "id")?);
            Ok(s.current(&entity, shopping_keys::AGENDA)?.as_deref() == Some("lines"))
        },
    )?;
    lands_as_pending(
        "set_checklist_agenda",
        |s| Ok(json!({"agenda": "count", "id": checklist(s, "Trip\nSocks")?})),
        |s, a| {
            let entity = format!("{}{}", checklist_keys::AGENDA_PREFIX, arg(a, "id")?);
            Ok(s.current(&entity, checklist_keys::AGENDA)?.as_deref() == Some("count"))
        },
    )
}

#[test]
fn a_checklists_agenda_choice_is_set_once_accepted() -> TestResult {
    let store = store();
    let trip = checklist(&store, "Trip\nSocks")?;
    let shop = shopping_list(&store, "Shop\nMilk")?;
    let gym = checklist(&store, "Gym\nTowel")?;
    Routines::new(&store).spawn(
        &gym,
        &Schedule::new(Day::new(2026, 3, 1), &[], None).ok_or("a schedule")?,
    )?;
    let task = store.open_ai_task()?;
    let set = |id: &str, agenda: &str| {
        call(
            &store,
            &task,
            "set_checklist_agenda",
            &json!({"agenda": agenda, "id": id}),
        )
    };
    assert!(set(&shop, "off")?.is_error, "a Shopping List");
    assert!(set(&gym, "off")?.is_error, "a Checklist with a Routine");
    assert!(set(&trip, "sideways")?.is_error, "no such way");
    assert!(!set(&trip, "count")?.is_error);
    let review = store.ai_review(&task)?;
    let items: Vec<&crate::ai_task::AiReviewItem> =
        review.groups.iter().flat_map(|(_, i)| i).collect();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0].kind, crate::ai_task::AiChangeKind::List);
    assert_eq!(items[0].note.as_deref(), Some(trip.as_str()));
    let lists = Checklists::new(&store);
    assert_eq!(lists.on_agenda(&trip)?, ListOnAgenda::Lines);
    store.accept_pending(&task)?;
    assert_eq!(lists.on_agenda(&trip)?, ListOnAgenda::Count);
    let rows = lists.agenda_rows()?;
    assert_eq!(rows.len(), 1);
    assert_eq!(rows[0].shows, ListOnAgenda::Count);
    Ok(())
}

#[test]
fn a_routines_heads_ups_are_set_once_accepted() -> TestResult {
    use crate::routines::heads_up_keys;
    let store = store();
    let note = Notes::new(&store).capture("Dentist", None, None)?.id;
    let schedule = Schedule::new(Day::new(2026, 3, 1), &[], None).ok_or("a schedule")?;
    let routine = Routines::new(&store).spawn(&note, &schedule)?.id;
    let task = store.open_ai_task()?;
    let set = |id: &str, minutes: Value| {
        call(
            &store,
            &task,
            "set_heads_ups",
            &json!({"id": id, "minutes": minutes}),
        )
    };
    assert!(
        set("routine:none", json!([20]))?.is_error,
        "no such Routine"
    );
    assert!(set(&routine, json!("20"))?.is_error, "no list");
    assert!(set(&routine, json!([20, "x"]))?.is_error, "no number");
    let logged = store.all_entries()?.len();
    assert!(!set(&routine, json!([1440, 20, 20, 0, 99999]))?.is_error);
    assert_eq!(store.all_entries()?.len(), logged, "the log waits");
    let entity = heads_up_keys::of(&routine);
    assert_eq!(
        store.current(&entity, heads_up_keys::HEADS_UPS)?.as_deref(),
        Some("20,1440")
    );
    let review = store.ai_review(&task)?;
    let items: Vec<&crate::ai_task::AiReviewItem> =
        review.groups.iter().flat_map(|(_, i)| i).collect();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0].kind, crate::ai_task::AiChangeKind::Routine);
    assert_eq!(items[0].note.as_deref(), Some(note.as_str()));
    // Read from the user's own entries in the log alone, they ring once
    // accepted.
    let listed = json_of(&call(&store, &task, "list_routines", &json!({}))?)?;
    assert_eq!(listed[0]["headsUpMinutes"], json!([]));
    assert!(Routines::new(&store).heads_ups(&routine)?.is_empty());
    store.accept_pending(&task)?;
    assert_eq!(Routines::new(&store).heads_ups(&routine)?, [20, 1440]);
    let task = store.open_ai_task()?;
    let out = json_of(&call(&store, &task, "list_routines", &json!({}))?)?;
    assert_eq!(out[0]["headsUpMinutes"], json!([20, 1440]));
    Ok(())
}

#[test]
fn a_routines_sound_is_read_and_set_from_the_shipped_set_once_accepted() -> TestResult {
    let store = store();
    let note = Notes::new(&store).capture("Pills", None, None)?.id;
    let schedule = Schedule::new(Day::new(2026, 3, 1), &[], None).ok_or("a schedule")?;
    let routine = Routines::new(&store).spawn(&note, &schedule)?.id;
    let task = store.open_ai_task()?;
    let listed = json_of(&call(&store, &task, "list_routines", &json!({}))?)?;
    assert_eq!(listed[0]["sound"], Value::Null);
    let set = |args: Value| call(&store, &task, "set_sound", &args);
    assert!(
        set(json!({"id": "routine:none", "sound": "bell"}))?.is_error,
        "no such Routine"
    );
    assert!(
        set(json!({"id": routine, "sound": "cowbell"}))?.is_error,
        "not shipped"
    );
    assert!(set(json!({"id": routine, "sound": 3}))?.is_error, "no name");
    assert!(set(json!({"id": routine}))?.is_error, "missing");
    let logged = store.all_entries()?.len();
    assert!(!set(json!({"id": routine, "sound": "bell"}))?.is_error);
    assert_eq!(store.all_entries()?.len(), logged, "the log waits");
    let review = store.ai_review(&task)?;
    let items: Vec<&crate::ai_task::AiReviewItem> =
        review.groups.iter().flat_map(|(_, i)| i).collect();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0].kind, crate::ai_task::AiChangeKind::Routine);
    store.accept_pending(&task)?;
    let read = Routines::new(&store)
        .by_id(&routine)?
        .ok_or("the Routine")?;
    assert_eq!(read.sound.as_deref(), Some("bell"));
    let task = store.open_ai_task()?;
    let out = json_of(&call(&store, &task, "list_routines", &json!({}))?)?;
    assert_eq!(out[0]["sound"], json!("bell"));
    // Null rings each Device's own sound again.
    assert!(
        !call(
            &store,
            &task,
            "set_sound",
            &json!({"id": routine, "sound": null})
        )?
        .is_error
    );
    store.accept_pending(&task)?;
    let read = Routines::new(&store)
        .by_id(&routine)?
        .ok_or("the Routine")?;
    assert_eq!(read.sound, None);
    Ok(())
}

#[test]
fn a_sound_of_ones_own_is_read_as_own_and_never_set_nor_replaced() -> TestResult {
    use crate::routines::keys as routine_keys;
    let store = store();
    let note = Notes::new(&store).capture("Pills", None, None)?.id;
    let schedule = Schedule::new(Day::new(2026, 3, 1), &[], None).ok_or("a schedule")?;
    let routines = Routines::new(&store);
    let routine = routines.spawn(&note, &schedule)?.id;
    let bytes = b"\0\0\0\x18ftypM4A \0\0\0\0pills";
    routines.set_own_sound(&routine, bytes, Some("Pills.m4a"), 4000)?;
    let own = routines.by_id(&routine)?.ok_or("the Routine")?;
    let hash = own.own_sound.ok_or("its own sound")?.hash;
    let task = store.open_ai_task()?;
    let output = call(&store, &task, "list_routines", &json!({}))?;
    let listed = json_of(&output)?;
    assert_eq!(listed[0]["sound"], json!("own"));
    // Neither its hash nor its name.
    let text = serde_json::to_string(&listed)?;
    assert!(!text.contains(&hash) && !text.contains("Pills.m4a"));
    let set = |sound: Value| {
        call(
            &store,
            &task,
            "set_sound",
            &json!({"id": routine, "sound": sound}),
        )
    };
    for sound in [json!("bell"), Value::Null] {
        let out = set(sound)?;
        assert!(out.is_error);
        let [ToolContent::Text(why)] = &out.content[..] else {
            return Err(format!("no text: {out:?}").into());
        };
        assert!(why.contains("own sound"), "{why}");
    }
    // Nor written by hand inside the Task, its sound or its field.
    let sound = format!("{}{hash}", routine_keys::OWN_SOUND_PREFIX);
    for (field, value) in [
        (routine_keys::SOUND, Some("bell")),
        (routine_keys::SOUND, None),
        (routine_keys::SOUND, Some(sound.as_str())),
        (&routine_keys::sound_file(&hash), None),
    ] {
        let drafted = store.drafting(&task, || {
            store.append(&routine, field, value, None).map(drop)
        });
        assert!(drafted.is_err(), "{field} {value:?}");
    }
    store.accept_pending(&task)?;
    let read = routines.by_id(&routine)?.ok_or("the Routine")?;
    assert_eq!(read.sound, Some(sound));
    assert!(store.sound(&hash).is_some());
    // A Routine of a shipped sound: no sound of one's own is set either.
    let other = routines.spawn(&note, &schedule)?.id;
    let task = store.open_ai_task()?;
    let drafted = store.drafting(&task, || {
        store
            .append(
                &other,
                routine_keys::SOUND,
                Some(&format!("own:{hash}")),
                None,
            )
            .map(drop)
    });
    assert!(drafted.is_err());
    // One a concurrent edit left behind stays for the person to let go:
    // the Task sets a shipped sound all the same.
    store.append(&other, &routine_keys::sound_file(&hash), Some("{}"), None)?;
    let out = call(
        &store,
        &task,
        "set_sound",
        &json!({"id": other, "sound": "bell"}),
    )?;
    assert!(!out.is_error);
    store.accept_pending(&task)?;
    assert_eq!(
        routines
            .by_id(&other)?
            .ok_or("the Routine")?
            .sound
            .as_deref(),
        Some("bell")
    );
    assert_eq!(
        store
            .current(&other, &routine_keys::sound_file(&hash))?
            .as_deref(),
        Some("{}")
    );
    Ok(())
}

#[test]
fn a_shopping_lists_agenda_choice_is_set_once_accepted() -> TestResult {
    let store = store();
    let shop = shopping_list(&store, "Shop\nMilk")?;
    let trip = checklist(&store, "Trip\nSocks")?;
    let task = store.open_ai_task()?;
    let set = |id: &str, agenda: &str| {
        call(
            &store,
            &task,
            "set_shopping_agenda",
            &json!({"agenda": agenda, "id": id}),
        )
    };
    assert!(set(&trip, "off")?.is_error, "a Checklist");
    assert!(set(&shop, "sideways")?.is_error, "no such way");
    assert!(!set(&shop, "off")?.is_error);
    let review = store.ai_review(&task)?;
    let items: Vec<&crate::ai_task::AiReviewItem> =
        review.groups.iter().flat_map(|(_, i)| i).collect();
    assert_eq!(items.len(), 1);
    assert_eq!(items[0].kind, crate::ai_task::AiChangeKind::List);
    assert_eq!(items[0].note.as_deref(), Some(shop.as_str()));
    let lists = ShoppingLists::new(&store);
    assert_eq!(lists.on_agenda(&shop)?, ShoppingOnAgenda::Count);
    store.accept_pending(&task)?;
    assert_eq!(lists.on_agenda(&shop)?, ShoppingOnAgenda::Off);
    assert!(lists.agenda_rows(&utc)?.is_empty());
    Ok(())
}

#[test]
fn every_frog_set_up_waits_for_the_review() -> TestResult {
    lands_as_pending(
        "make_frog",
        |s| Ok(json!({"id": Notes::new(s).capture("Call the bank", None, None)?.id})),
        |s, a| Ok(!Frogs::new(s).of_note(&arg(a, "id")?)?.is_empty()),
    )?;
    lands_as_pending(
        "frog_to_plain",
        |s| {
            let note = Notes::new(s).capture("Call the bank", None, None)?.id;
            Frogs::new(s).spawn(&note)?;
            Ok(json!({"id": note}))
        },
        |s, a| Ok(Frogs::new(s).of_note(&arg(a, "id")?)?.is_empty()),
    )
}

#[test]
fn no_tool_writes_the_users_own_data() {
    let names = |read_only: bool| -> Vec<String> {
        tools()
            .iter()
            .filter(|t| t.pointer("/annotations/readOnlyHint") == Some(&Value::Bool(read_only)))
            .filter_map(|t| t.get("name").and_then(Value::as_str).map(str::to_string))
            .collect()
    };
    let writers = [
        "capture_note",
        "edit_note",
        "amend_note",
        "edit_section",
        "file_note",
        "merge_notes",
        "set_importance",
        "set_text_format",
        "set_code_language",
        "remove_captured",
        "trash_note",
        "restore_note",
        "add_area",
        "add_topic",
        "rename_place",
        "set_area_colour",
        "set_area_icon",
        "set_topic_icon",
        "delete_place",
        "merge_places",
        "add_routine",
        "reschedule_routine",
        "set_renag",
        "set_escalation",
        "set_sound",
        "set_heads_ups",
        "trash_routine",
        "restore_routine",
        "make_tally",
        "set_tally",
        "add_tally_field",
        "rename_tally_field",
        "set_tally_field",
        "remove_tally_field",
        "make_session",
        "set_session",
        "make_list",
        "list_to_plain",
        "switch_list",
        "add_line",
        "rename_line",
        "move_line",
        "group_line",
        "set_reappear",
        "remove_line",
        "set_shopping_agenda",
        "set_checklist_agenda",
        "make_frog",
        "frog_to_plain",
        "make_login",
        "set_login",
        "set_favourite",
        "relate_notes",
        "remove_relation",
        "order_parts",
        "make_person",
        "set_person",
        "join_persons",
        "make_account",
        "set_account",
        "set_import_columns",
        "add_category",
        "rename_category",
        "set_payee_rule",
        "set_up_mailbox",
    ];
    assert_eq!(
        names(false),
        writers,
        "only these write, as Pending Changes"
    );
    let readers = names(true);
    for data in [
        "read_tally_entries",
        "read_transactions",
        "read_categories",
        "read_import_columns",
        "read_mailbox",
        "read_ticks",
        "read_check_offs",
        "read_skips",
        "read_eaten_frogs",
        "read_note_history",
        "read_session_picks",
    ] {
        assert!(readers.iter().any(|r| r == data), "{data} reads");
    }
    assert_eq!(readers.len() + writers.len(), tools().len());
}

#[test]
fn a_list_with_checked_lines_or_a_checked_name_is_refused_with_words() -> TestResult {
    let store = store();
    let trip = Notes::new(&store).capture("Trip\n✓ Socks\nShirt", None, None)?;
    let shop = shopping_list(&store, "Shop\nMilk")?;
    let milk = ShoppingLists::new(&store)
        .by_note(&shop, &utc)?
        .ok_or("a list")?;
    // A week, so the checked Milk stays struck (obf-1356).
    ShoppingLists::new(&store).set_reappear(&milk.lines[0].id, Reappear::FALLBACK)?;
    ShoppingLists::new(&store).check(&milk.lines[0].id, &utc)?;
    let task = store.open_ai_task()?;

    let made = call(
        &store,
        &task,
        "make_list",
        &json!({"id": trip.id, "list": "checklist"}),
    )?;
    assert!(made.is_error);
    assert!(format!("{made:?}").contains("✓"), "{made:?}");
    // A marked first line becomes a checked Line too (#309).
    let first = Notes::new(&store).capture("✓ Socks\nShirt", None, None)?;
    let made = call(
        &store,
        &task,
        "make_list",
        &json!({"id": first.id, "list": "shoppingList"}),
    )?;
    assert!(made.is_error, "{made:?}");
    assert!(format!("{made:?}").contains("edit_note"), "{made:?}");
    let added = call(
        &store,
        &task,
        "add_line",
        &json!({"id": shop, "text": " milk "}),
    )?;
    assert!(added.is_error, "{added:?}");
    let ticked = call(&store, &task, "move_line", &json!({"id": milk.lines[0].id}))?;
    assert!(ticked.is_error, "a struck Line does not move");
    assert!(
        store
            .pending_set(&task)?
            .ok_or("the task")?
            .drafts()
            .is_empty()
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
    let task = store.open_ai_task()?;
    let lines = || -> Made<Vec<(Value, Value, Value)>> {
        let read = json_of(&call(&store, &task, "read_note", &json!({"id": shop}))?)?;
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
fn a_reappear_time_is_set_and_read_as_a_count_and_a_unit() -> TestResult {
    let store = store();
    let shop = shopping_list(&store, "Shop\nMilk")?;
    let milk = ShoppingLists::new(&store)
        .by_note(&shop, &|t: DateTime<Utc>| t.naive_utc())?
        .ok_or("a list")?
        .lines[0]
        .id
        .clone();
    let task = store.open_ai_task()?;
    let set = |args: Value| call(&store, &task, "set_reappear", &args);
    let line = || -> Made<Value> {
        let out = call(&store, &task, "read_note", &json!({"id": shop}))?;
        let [ToolContent::Text(text)] = &out.content[..] else {
            return Err("no text".into());
        };
        let read: Value = serde_json::from_str(text)?;
        Ok(read
            .pointer("/lines/0/reappear")
            .cloned()
            .unwrap_or_default())
    };
    // A new Line is Once (obf-1356).
    assert_eq!(line()?, json!({"kind": "once"}));
    for (args, read) in [
        (
            json!({"count": 20, "unit": "week"}),
            json!({"count": 20, "kind": "after", "unit": "week"}),
        ),
        (
            json!({"count": 1, "unit": "year"}),
            json!({"count": 1, "kind": "after", "unit": "year"}),
        ),
        (
            json!({"count": 99, "unit": "day"}),
            json!({"count": 99, "kind": "after", "unit": "day"}),
        ),
    ] {
        let mut args = args;
        args["id"] = json!(milk);
        args["reappear"] = json!("after");
        assert!(!set(args)?.is_error);
        assert_eq!(line()?, read);
    }
    assert!(!set(json!({"id": milk, "reappear": "once"}))?.is_error);
    assert_eq!(line()?, json!({"kind": "once"}));
    for refused in [
        json!({"id": milk, "reappear": "after", "count": 0, "unit": "day"}),
        json!({"id": milk, "reappear": "after", "count": 100, "unit": "day"}),
        json!({"id": milk, "reappear": "after", "count": 3}),
        json!({"id": milk, "reappear": "after", "unit": "month"}),
        json!({"id": milk, "reappear": "after", "count": 3, "unit": "fortnight"}),
        json!({"id": milk, "reappear": "3m"}),
    ] {
        let out = set(refused.clone());
        assert!(out.is_err() || out.is_ok_and(|o| o.is_error), "{refused}");
    }
    assert_eq!(line()?, json!({"kind": "once"}));
    assert!(!set(json!({"id": milk, "reappear": "none"}))?.is_error);
    assert_eq!(line()?, json!({"kind": "none"}));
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
    let task = ben.open_ai_task()?;
    let read = |id: &str| json_of(&call(&ben, &task, "read_note", &json!({"id": id}))?);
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
    let task = ben.open_ai_task()?;
    let read = |id: &str| json_of(&call(&ben, &task, "read_note", &json!({"id": id}))?);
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
    let task = store.open_ai_task()?;

    let listed = json_of(&call(&store, &task, "list_notes", &json!({}))?)?;
    let kind = |id: &str| -> Option<Value> {
        listed
            .as_array()?
            .iter()
            .find(|n| n.get("id") == Some(&json!(id)))
            .cloned()
    };
    let kind_of = |id: &str| kind(id).and_then(|n| n.get("kind").cloned());
    assert_eq!(kind_of(&plain), Some(json!("plain")));
    assert_eq!(kind_of(&run), Some(json!("tally")));
    assert_eq!(kind_of(&trip), Some(json!("checklist")));
    assert_eq!(kind_of(&shop), Some(json!("shoppingList")));
    assert_eq!(kind_of(&bank), Some(json!("session")));
    let bank_listed = kind(&bank).ok_or("the bank's Note")?;
    assert_eq!(bank_listed.get("frog"), Some(&json!(frog.id)));
    assert_eq!(bank_listed.get("sessions"), Some(&json!([workout.id()])));

    let read = |id: &str| json_of(&call(&store, &task, "read_note", &json!({"id": id}))?);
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
    // A new Line is Once (obf-1356).
    assert_eq!(
        read(&shop)?.pointer("/lines/0/reappear"),
        Some(&json!({"kind": "once"}))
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
fn set_tally_takes_a_number_of_sets_and_still_the_old_switch() -> TestResult {
    let store = store();
    let (note, _) = tally(&store, "Bench")?;
    let task = store.open_ai_task()?;
    let sets = |given: Value| -> Made<usize> {
        let out = call(
            &store,
            &task,
            "set_tally",
            &json!({"id": note, "sets": given}),
        )?;
        assert!(!out.is_error, "{given}: {out:?}");
        Ok(Tallies::new(&store).by_note(&note)?.ok_or("a Tally")?.sets)
    };
    // As a model called it before obf-1159: on is 2, unless it counts
    // in sets already, off is 1.
    assert_eq!(sets(json!(true))?, 2);
    assert_eq!(sets(json!(4))?, 4);
    assert_eq!(sets(json!(true))?, 4);
    assert_eq!(sets(json!(false))?, 1);
    assert_eq!(sets(json!(1))?, 1);
    for odd in [json!(0), json!(100), json!(2.5), json!("3"), json!(-1)] {
        let out = call(
            &store,
            &task,
            "set_tally",
            &json!({"id": note, "sets": odd}),
        )?;
        assert!(out.is_error, "{odd}");
    }
    Ok(())
}

#[test]
fn an_entry_reads_with_its_sets_and_what_each_field_counts() -> TestResult {
    let store = store();
    let (note, reps) = tally(&store, "Push-ups")?;
    let tallies = Tallies::new(&store);
    let done = tallies.add_check(&note, "Stretched", None)?;
    tallies.set_sets(&note, 2)?;
    tallies.add_with(
        &note,
        &BTreeMap::from([(reps.clone(), 10.0), (done.clone(), 1.0)]),
        &[BTreeMap::from([(reps.clone(), 8.0)])],
        "",
        None,
        |_| Ok(()),
    )?;
    let task = store.open_ai_task()?;
    let read = |name: &str, args: Value| json_of(&call(&store, &task, name, &args)?);
    let entries = read("read_tally_entries", json!({"note": note}))?;
    assert_eq!(entries.pointer("/0/values/0/field"), Some(&json!(reps)));
    assert_eq!(entries.pointer("/0/values/0/value"), Some(&json!(18.0)));
    assert_eq!(entries.pointer("/0/values/1/value"), Some(&json!(1.0)));
    assert_eq!(
        entries.pointer("/0/sets"),
        Some(&json!([{reps.as_str(): 10.0}, {reps.as_str(): 8.0}]))
    );
    let shown = read("read_note", json!({"id": note}))?;
    assert_eq!(shown.pointer("/tally/sets"), Some(&json!(2)));
    assert_eq!(shown.pointer("/tally/bar"), Some(&json!("day")));
    assert_eq!(shown.pointer("/tally/fields/1/check"), Some(&json!(true)));
    Ok(())
}

#[test]
fn the_users_own_data_is_read_with_its_dates_and_by_range() -> TestResult {
    let store = store();
    let at = |day: u32| {
        Utc.with_ymd_and_hms(2025, 10, day, 18, 0, 0)
            .single()
            .ok_or("a time")
    };
    let (run, field) = tally(&store, "Run")?;
    let tallies = Tallies::new(&store);
    for day in [3, 17] {
        tallies.add(
            &run,
            &BTreeMap::from([(field.clone(), 4.0)]),
            "park",
            Some(at(day)?),
        )?;
    }
    let trip = checklist(&store, "Trip\nSocks\nShirt")?;
    Checklists::new(&store).check(&lines(&store, &trip)?[0].id)?;
    let bank = Notes::new(&store).capture("Call the bank", None, None)?.id;
    let frog = Frogs::new(&store).spawn(&bank)?;
    Frogs::new(&store).mark_done(&frog.id, Some(at(20)?))?;
    let pills = Notes::new(&store).capture("Pills", None, None)?.id;
    let routine = Routines::new(&store).spawn(&pills, &schedule()?)?;
    let first = Occurrence::new(Day::new(2026, 1, 1), ClockTime::new(8, 0));
    Routines::new(&store).mark_done(&routine.id, &first, None)?;
    let session = Sessions::new(&store).spawn(
        &bank,
        &schedule()?,
        std::slice::from_ref(&run),
        1,
        SessionRule::Rolling,
    )?;
    Sessions::new(&store).pick_today(&utc)?;
    Sessions::new(&store).record(session.id(), &first, &run, &BTreeMap::new(), "done")?;
    let task = store.open_ai_task()?;
    let read = |name: &str, args: Value| json_of(&call(&store, &task, name, &args)?);

    let entries = read("read_tally_entries", json!({"note": run}))?;
    assert_eq!(
        entries.as_array().map(Vec::len),
        Some(3),
        "with the Session's"
    );
    let october = read(
        "read_tally_entries",
        json!({"from": "2025-10-01", "note": run, "until": "2025-10-31"}),
    )?;
    assert_eq!(october.pointer("/0/day"), Some(&json!("2025-10-17")));
    assert_eq!(october.pointer("/1/at"), Some(&json!(dart_iso(at(3)?))));
    assert_eq!(october.pointer("/1/values/0/value"), Some(&json!(4.0)));
    assert_eq!(october.as_array().map(Vec::len), Some(2));
    let ticks = read("read_ticks", json!({"note": trip}))?;
    assert_eq!(ticks.pointer("/0/text"), Some(&json!("Socks")));
    assert_eq!(ticks.pointer("/0/day"), Some(&json!("2026-01-01")));
    let none = read("read_ticks", json!({"note": trip, "until": "2025-12-31"}))?;
    assert_eq!(none, json!([]));
    let offs = read("read_check_offs", json!({"note": pills}))?;
    assert_eq!(offs.pointer("/0/occurrence"), Some(&json!(first.key())));
    assert!(offs.pointer("/0/at").is_some_and(Value::is_string));
    let second = Occurrence::new(Day::new(2026, 1, 2), ClockTime::new(8, 0));
    let third = Occurrence::new(Day::new(2026, 1, 3), ClockTime::new(8, 0));
    Routines::new(&store).skip(&routine.id, &second, Some(at(21)?))?;
    Routines::new(&store).tomorrow(&routine.id, &third, Some(at(22)?))?;
    let skips = read("read_skips", json!({"routine": routine.id}))?;
    assert_eq!(skips.pointer("/0/occurrence"), Some(&json!(third.key())));
    assert_eq!(skips.pointer("/0/at"), Some(&json!(dart_iso(at(22)?))));
    // A daily Routine has tomorrow's own: none added.
    assert_eq!(skips.pointer("/0/tomorrow"), Some(&Value::Null));
    assert_eq!(skips.pointer("/1/occurrence"), Some(&json!(second.key())));
    assert_eq!(skips.as_array().map(Vec::len), Some(2));
    let none = read(
        "read_skips",
        json!({"routine": routine.id, "from": "2026-01-04"}),
    )?;
    assert_eq!(none, json!([]));
    let eaten = read("read_eaten_frogs", json!({"from": "2025-10-20"}))?;
    assert_eq!(eaten.pointer("/0/at"), Some(&json!(dart_iso(at(20)?))));
    assert_eq!(
        read("read_eaten_frogs", json!({"from": "2025-10-21"}))?,
        json!([])
    );
    let picks = read("read_session_picks", json!({"id": session.id()}))?;
    assert_eq!(picks.pointer("/0/day"), Some(&json!("2026-01-01")));
    assert_eq!(picks.pointer("/0/picks/0/note"), Some(&json!(run)));
    assert!(
        picks
            .pointer("/0/picks/0/entries/0/at")
            .is_some_and(Value::is_string)
    );
    let changes = read("read_note_history", json!({"note": trip}))?;
    assert_eq!(changes.pointer("/0/change"), Some(&json!("lineChecked")));
    assert_eq!(changes.pointer("/0/after"), Some(&json!("Socks")));
    assert_eq!(changes.pointer("/0/day"), Some(&json!("2026-01-01")));
    let last = changes
        .as_array()
        .and_then(|c| c.last())
        .ok_or("a change")?;
    assert_eq!(last.get("change"), Some(&json!("captured")));
    assert_eq!(
        read(
            "read_note_history",
            json!({"note": trip, "until": "2025-12-31"})
        )?,
        json!([])
    );
    assert!(
        call(
            &store,
            &task,
            "read_note_history",
            &json!({"note": "note:none"})
        )?
        .is_error
    );
    let bad = call(
        &store,
        &task,
        "read_eaten_frogs",
        &json!({"from": "October"}),
    )?;
    assert!(bad.is_error);
    Ok(())
}

#[test]
fn a_note_is_titled_by_its_name_past_the_extracted_text_header() -> TestResult {
    use crate::relations::{Relations, kinds};
    let store = store();
    let notes = Notes::new(&store);
    let memo = notes
        .capture("-----8<--------\n# Extracted text\nHello", None, None)?
        .id;
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    Relations::new(&store).relate(&trip, &memo, kinds::ABOUT, "")?;
    let out = json_of(&call(
        &store,
        "t",
        "find_notes",
        &json!({"words": ["hello"]}),
    )?)?;
    assert_eq!(out["notes"][0]["title"], "Hello");
    let read = json_of(&call(&store, "t", "read_note", &json!({"id": trip}))?)?;
    assert_eq!(read["relations"][0]["title"], "Hello");
    Ok(())
}

#[test]
fn a_note_without_words_is_titled_by_the_english_word_the_app_shows() -> TestResult {
    use crate::notes::NewFile;
    use crate::relations::{Relations, kinds};
    let store = store();
    let notes = Notes::new(&store);
    let file = |name: &'static str, byte: &'static [u8]| NewFile {
        name,
        media_type: "",
        bytes: byte,
        pages: None,
    };
    let photo = notes
        .capture_with("", None, None, &[vec![0xFF, 0xD8, 0xFF, 0xD9, 1]], &[])?
        .id;
    let memo = notes
        .capture_with("", None, None, &[], &[vec![0x52, 0x49, 0x46, 0x46, 1]])?
        .id;
    let lease = notes
        .capture_with_files("", None, None, &[], &[], &[file("Lease.pdf", &[1])])?
        .id;
    let nameless = notes
        .capture_with_files("", None, None, &[], &[], &[file("", &[2])])?
        .id;
    let socks = notes.capture("Socks\nTent", None, None)?.id;
    Checklists::new(&store).make_from_text(&socks)?;
    let milk = notes.capture("Milk", None, None)?.id;
    ShoppingLists::new(&store).make_from_text(&milk)?;
    let bank = notes.capture("user: x\npass: y", None, None)?.id;
    Logins::new(&store).make(&bank)?;
    let anna = notes.capture("", None, None)?.id;
    PersonNotes::new(&store).make(&anna)?;
    let giro = notes.capture("", None, None)?.id;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    // A Note that holds nothing (obf-1395).
    let empty = notes.capture("", None, None)?.id;
    // Ask's own list: the AI port's gives the text, not a title.
    let utc = |t: DateTime<Utc>| t.naive_utc();
    let mut task = None;
    let out = json_of(&store.ask_tool("list_notes", &json!({}), &utc, &mut task)?)?;
    let titles: BTreeMap<String, Value> = out["notes"]
        .as_array()
        .ok_or("notes")?
        .iter()
        .filter_map(|n| Some((n["id"].as_str()?.to_string(), n["title"].clone())))
        .collect();
    let expected: BTreeMap<String, Value> = [
        (photo.clone(), "Photo"),
        (memo, "Voice recording"),
        (lease, "Lease.pdf"),
        (nameless, "Attachment"),
        (socks, "Checklist"),
        (milk, "Shopping List"),
        (bank, "Login"),
        (anna, "Person"),
        (giro, "Account"),
        (empty, "Plain Note"),
    ]
    .into_iter()
    .map(|(id, title)| (id, json!(title)))
    .collect();
    assert_eq!(titles, expected);
    // As a relation's other Note too.
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    Relations::new(&store).relate(&trip, &photo, kinds::ABOUT, "")?;
    let read = json_of(&call(&store, "t", "read_note", &json!({"id": trip}))?)?;
    assert_eq!(read["relations"][0]["title"], "Photo");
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
        "t",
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
        "t",
        "find_notes",
        &json!({"words": ["insurance"], "limit": 1}),
    )?)?;
    assert_eq!(limited["notes"].as_array().map(Vec::len), Some(1));
    assert_eq!(limited["found"], 2);
    assert!(call(&store, "t", "find_notes", &json!({"words": []}))?.is_error);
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
    let out = json_of(&call(&store, "t", "list_new", &json!({"since": since}))?)?;
    assert_eq!(out["found"], 2);
    assert_eq!(out["notes"][0]["id"], json!(old.id));
    assert!(out["notes"][0]["amended"].is_string());
    assert_eq!(out["notes"][1]["id"], json!(fresh.id));
    assert_eq!(out["notes"][1]["unsorted"], true);
    assert!(out["notes"][1]["amended"].is_null());
    let today = json_of(&call(
        &store,
        "t",
        "list_new",
        &json!({"since": "2026-01-01"}),
    )?)?;
    assert_eq!(today["found"], 3);
    let later = json_of(&call(
        &store,
        "t",
        "list_new",
        &json!({"since": "2026-01-02"}),
    )?)?;
    assert_eq!(later["found"], 0);
    assert!(call(&store, "t", "list_new", &json!({"since": "soon"}))?.is_error);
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
    let found = call(&store, "t", "find_notes", &json!({"words": ["tax"]}))?;
    let new = call(&store, "t", "list_new", &json!({"since": "2026-01-01"}))?;
    for out in [&found, &new] {
        assert_eq!(json_of(out)?["found"], 1);
        let text = format!("{out:?}");
        assert!(!text.contains(&hidden.id) && !text.contains(&filed.id));
        assert!(!text.contains("private") && !text.contains("adviser"));
    }
    Ok(())
}

#[test]
fn asks_list_notes_gives_titles_kinds_places_and_times_never_the_text() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let health = places.add_area("Health")?;
    let back = places.add_topic(&health.id, "Back")?;
    let diary = places.add_area("Diary")?;
    let dentist = notes.capture(
        "Dentist\nFriday at 9:00 with Dr. Kiwi",
        Some(&health.id),
        None,
    )?;
    let physio = notes.capture("Physio\nStretch twice daily", Some(&back.id), None)?;
    let loose = notes.capture("Loose thought\nbody-words-here", None, None)?;
    let hidden = notes.capture("Hidden tax\nprivate", None, None)?;
    store.set_hidden_from_ai(&hidden.id, true)?;
    let letter = notes.capture("Letter", Some(&diary.id), None)?;
    store.set_hidden_from_ai(&diary.id, true)?;
    let gone = notes.capture("Gone", None, None)?;
    notes.trash(&gone.id)?;
    let amend = notes.amend(&dentist.id, "Moved to Monday")?;
    let ids = |out: &Value| -> Vec<String> {
        out["notes"]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(|n| n["id"].as_str().map(str::to_string))
            .collect()
    };
    let all = store.read_tool("list_notes", &json!({}), &utc);
    let text = format!("{all:?}");
    for secret in [
        "Kiwi",
        "Stretch",
        "body-words-here",
        "Monday",
        "private",
        hidden.id.as_str(),
        letter.id.as_str(),
        diary.id.as_str(),
    ] {
        assert!(!text.contains(secret), "{secret}");
    }
    // The Ask panel hands out the same as the phone's read set.
    let mut task = None;
    assert_eq!(
        store.ask_tool("list_notes", &json!({}), &utc, &mut task)?,
        all
    );
    assert_eq!(task, None);
    let listed = json_of(&all)?;
    assert_eq!(listed["found"], 3);
    assert_eq!(
        ids(&listed),
        [loose.id.as_str(), physio.id.as_str(), dentist.id.as_str()]
    );
    assert_eq!(
        listed["notes"][0],
        json!({
            "area": null,
            "captured": dart_iso(loose.captured),
            "changed": null,
            "id": loose.id,
            "kind": "plain",
            "place": null,
            "title": "Loose thought",
            "topic": null,
            "unsorted": true,
        })
    );
    let second = &listed["notes"][1];
    assert_eq!(second["area"], json!({"id": health.id, "name": "Health"}));
    assert_eq!(second["topic"], json!({"id": back.id, "name": "Back"}));
    assert_eq!(listed["notes"][2]["title"], "Dentist");
    assert_eq!(listed["notes"][2]["topic"], Value::Null);
    assert_eq!(
        listed["notes"][2]["changed"],
        json!(dart_iso(amend.captured))
    );
    let list = |args: Value| json_of(&store.read_tool("list_notes", &args, &utc));
    assert_eq!(
        ids(&list(json!({"place": health.id}))?),
        [physio.id.as_str(), dentist.id.as_str()]
    );
    assert_eq!(ids(&list(json!({"place": back.id}))?), [physio.id.as_str()]);
    assert_eq!(
        ids(&list(json!({"unsorted": true, "place": health.id}))?),
        [loose.id.as_str()]
    );
    let page = list(json!({"from": 1, "limit": 1}))?;
    assert_eq!((&page["found"], &page["from"]), (&json!(3), &json!(1)));
    assert_eq!(ids(&page), [physio.id.as_str()]);
    // A hidden Area reads as one there is none of.
    for place in [diary.id.as_str(), "area:none"] {
        let out = store.read_tool("list_notes", &json!({"place": place}), &utc);
        assert!(out.is_error);
        assert_eq!(
            out.content,
            [ToolContent::Text(format!("not an Area or Topic: {place}"))]
        );
    }
    // The AI port's own list_notes still hands out the text.
    let port = call(&store, "t", "list_notes", &json!({}))?;
    assert!(format!("{port:?}").contains("Kiwi"));
    Ok(())
}

#[test]
fn asks_read_tally_entries_gives_the_latest_200_and_none_of_a_hidden_tally() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let tallies = Tallies::new(&store);
    let run = notes.capture("Run", None, None)?.id;
    let laps = tallies.add_field(&run, "Laps", "", None, None)?;
    let start = Utc
        .with_ymd_and_hms(2026, 1, 1, 0, 0, 0)
        .single()
        .ok_or("start")?;
    let mut added = Vec::new();
    for i in 0..202 {
        let values = BTreeMap::from([(laps.clone(), f64::from(i))]);
        let at = start + Duration::hours(i64::from(i));
        added.push(tallies.add(&run, &values, "", Some(at))?.id);
    }
    let weight = notes.capture("Weight", None, None)?.id;
    let kilos = tallies.add_field(&weight, "Weight", "kg", None, None)?;
    tallies.add(&weight, &BTreeMap::from([(kilos, 81.5)]), "", None)?;
    store.set_hidden_from_ai(&weight, true)?;
    let hidden = store.read_tool("read_tally_entries", &json!({"note": weight}), &utc);
    assert!(hidden.is_error);
    assert_eq!(
        hidden.content,
        [ToolContent::Text(format!("not a Tally: {weight}"))]
    );
    let out = json_of(&store.read_tool("read_tally_entries", &json!({"note": run}), &utc))?;
    assert_eq!(out["found"], 202);
    let entries = out["entries"].as_array().ok_or("entries")?;
    assert_eq!(entries.len(), 200);
    assert_eq!(
        entries.first().map(|e| &e["id"]),
        added.last().map(|id| json!(id)).as_ref()
    );
    assert_eq!(
        entries.last().map(|e| &e["id"]),
        added.get(2).map(|id| json!(id)).as_ref()
    );
    assert_eq!(
        entries[0]["values"],
        json!([{"field": laps, "name": "Laps", "unit": "", "value": 201.0}])
    );
    let day = json_of(&store.read_tool(
        "read_tally_entries",
        &json!({"note": run, "from": "2026-01-02", "until": "2026-01-02"}),
        &utc,
    ))?;
    assert_eq!(day["found"], 24);
    // The panel reads the same, without an AI Task; the AI port's own
    // reads every entry, as ever.
    let mut task = None;
    assert_eq!(
        json_of(&store.ask_tool("read_tally_entries", &json!({"note": run}), &utc, &mut task)?)?,
        out
    );
    assert_eq!(task, None);
    let port = json_of(&call(
        &store,
        "t",
        "read_tally_entries",
        &json!({"note": run}),
    )?)?;
    assert_eq!(port.as_array().map(Vec::len), Some(202));
    Ok(())
}

#[test]
fn the_ask_panel_reads_without_an_ai_task_and_drafts_its_first_change_into_one() -> TestResult {
    let store = store();
    let note = Notes::new(&store).capture("Dentist", None, None)?;
    let area = Places::new(&store).add_area("Health")?;
    let mut task = None;
    let read = store.ask_tool("read_note", &json!({"id": note.id}), &utc, &mut task)?;
    assert!(!read.is_error);
    assert_eq!((task.clone(), store.ai_task()?), (None, None));
    // What the panel does not offer, it refuses.
    for unoffered in ["read_photo", "trash_note", "no_such"] {
        let out = store.ask_tool(unoffered, &json!({}), &utc, &mut task)?;
        assert!(out.is_error, "{unoffered}");
    }
    assert_eq!(task, None);
    let filed = store.ask_tool(
        "file_note",
        &json!({"id": note.id, "place": area.id}),
        &utc,
        &mut task,
    )?;
    assert!(!filed.is_error, "{filed:?}");
    assert_eq!(task, store.ai_task()?);
    assert!(task.is_some());
    Ok(())
}

#[test]
fn a_login_never_merges_through_the_port() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let bank = notes.capture("Bank", None, None)?.id;
    Logins::new(&store).make(&bank)?;
    let other = notes.capture("Bank notes", None, None)?.id;
    let task = store.open_ai_task()?;
    for (id, into) in [(&bank, &other), (&other, &bank)] {
        let out = call(
            &store,
            &task,
            "merge_notes",
            &json!({"id": id, "into": into}),
        )?;
        assert!(out.is_error, "{id} into {into}");
    }
    let bank = notes.by_id(&bank)?.ok_or("the Login")?;
    let other = notes.by_id(&other)?.ok_or("the Note")?;
    assert!(!bank.is_merged() && !other.is_merged());
    Ok(())
}

#[test]
fn only_notes_of_a_kind_that_fits_merge_through_the_port() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let plain = notes.capture("Plain", None, None)?.id;
    let other = notes.capture("Other", None, None)?.id;
    let list = notes.capture("Packing\nSocks", None, None)?.id;
    crate::checklists::Checklists::new(&store).make(&list)?;
    let reps = notes.capture("Push-ups", None, None)?.id;
    Tallies::new(&store).add_field(&reps, "Reps", "", None, None)?;
    let task = store.open_ai_task()?;
    for (id, into, kinds) in [
        (
            &list,
            &plain,
            "a checklist Note does not merge into a plain Note",
        ),
        (
            &reps,
            &plain,
            "a tally Note does not merge into a plain Note",
        ),
        (
            &plain,
            &reps,
            "a plain Note does not merge into a tally Note",
        ),
    ] {
        let out = call(
            &store,
            &task,
            "merge_notes",
            &json!({"id": id, "into": into}),
        )?;
        assert!(out.is_error, "{id} into {into}");
        let [ToolContent::Text(text)] = &out.content[..] else {
            return Err("one text".into());
        };
        assert!(text.contains(kinds), "{text}");
    }
    let out = call(
        &store,
        &task,
        "merge_notes",
        &json!({"id": other, "into": plain}),
    )?;
    assert!(!out.is_error, "{out:?}");
    // A plain Note goes into a list as its Lines (obf-1350).
    let tent = notes.capture("Tent", None, None)?.id;
    let out = call(
        &store,
        &task,
        "merge_notes",
        &json!({"id": tent, "into": list}),
    )?;
    assert!(!out.is_error, "{out:?}");
    let lines: Vec<String> = crate::checklists::Checklists::new(&store)
        .by_note(&list)?
        .ok_or("the list")?
        .lines
        .into_iter()
        .map(|l| l.text)
        .collect();
    assert_eq!(lines, ["Socks", "Tent"]);
    Ok(())
}

#[test]
fn places_of_one_name_merge_as_a_pending_change_and_not_across_different_sharing() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let notes = Notes::new(&store);
    let garden = places.add_area("Garden")?.id;
    let arrived = |name: &str| -> Result<String> {
        store.batch(|| {
            let id = format!("area:{}", store.new_id()?);
            store.append(
                &id,
                crate::places::keys::TYPE,
                Some(crate::places::keys::TYPE_AREA),
                None,
            )?;
            store.append(&id, crate::places::keys::NAME, Some(name), None)?;
            Ok(id)
        })
    };
    let beds = places.add_topic(&garden, "Beds")?.id;
    let other = arrived("garden")?;
    let seeds = notes.capture("Seeds", Some(&other), None)?.id;
    let their_beds = places.add_topic(&other, "beds")?.id;
    let tulips = notes.capture("Tulips", Some(&their_beds), None)?.id;
    let tools = places.add_topic(&other, "Tools")?.id;
    let shared = store.share(&arrived("GARDEN")?)?;
    // Two Areas shared, one with Ben too.
    let club = store.share(&places.add_area("Club")?.id)?;
    let with_ben = store.share(&arrived("club")?)?;
    store.invite(
        &with_ben,
        "ben-phone",
        crate::shared::AreaRole::Member,
        "ben",
    )?;
    let task = store.open_ai_task()?;

    for (from, into) in [(&shared, &garden), (&with_ben, &club)] {
        let refused = call(
            &store,
            &task,
            "merge_places",
            &json!({"id": from, "into": into}),
        )?;
        assert!(refused.is_error, "{refused:?}");
        assert!(places.area_by_id(from)?.is_some());
    }

    let out = call(
        &store,
        &task,
        "merge_places",
        &json!({"id": other, "into": garden}),
    )?;
    assert!(!out.is_error, "{out:?}");
    assert!(places.area_by_id(&other)?.is_none());
    assert_eq!(
        notes.by_id(&seeds)?.and_then(|n| n.place),
        Some(garden.clone())
    );
    // Nothing is kept before the review, which lists the places changed.
    assert!(store.log_only(|| places.area_by_id(&other))?.is_some());
    let review = store.ai_review(&task)?;
    let changed: Vec<(String, String, Option<String>)> = review
        .groups
        .iter()
        .filter(|(kind, _)| *kind == crate::ai_task::AiChangeKind::Place)
        .flat_map(|(_, items)| items.iter())
        .flat_map(|i| {
            i.changes
                .iter()
                .map(|c| (i.entity.clone(), c.field.clone(), c.after.clone()))
        })
        .collect();
    assert_eq!(
        changed,
        [
            (their_beds.clone(), "$type".to_string(), None),
            (tools.clone(), "area".to_string(), Some(garden.clone())),
            (other.clone(), "$type".to_string(), None),
        ]
    );
    store.accept_pending(&task)?;
    assert!(places.area_by_id(&other)?.is_none());
    assert!(places.topic_by_id(&their_beds)?.is_none());
    assert_eq!(
        places.topic_by_id(&tools)?.map(|t| t.area_id),
        Some(garden.clone())
    );
    assert_eq!(notes.by_id(&tulips)?.and_then(|n| n.place), Some(beds));
    assert_eq!(notes.by_id(&seeds)?.and_then(|n| n.place), Some(garden));

    // A Note Hidden from AI is not moved unseen: the user merges that.
    let home = places.add_area("Home")?.id;
    let again = arrived("home")?;
    let diary = notes.capture("Diary", Some(&again), None)?.id;
    store.set_hidden_from_ai(&diary, true)?;
    let task = store.open_ai_task()?;
    let hidden = call(
        &store,
        &task,
        "merge_places",
        &json!({"id": again, "into": home}),
    )?;
    assert!(hidden.is_error, "{hidden:?}");
    assert!(places.area_by_id(&again)?.is_some());
    assert_eq!(notes.by_id(&diary)?.and_then(|n| n.place), Some(again));
    Ok(())
}

#[test]
fn read_guide_lists_the_pages_gives_a_pages_outline_and_a_box_in_full() -> TestResult {
    // A question about the app is answered from the user guide (obf-1223).
    let store = store();
    let read = |args: Value, language: &str| {
        json_of(&store.read_tool_in("read_guide", &args, &utc, language))
    };
    for args in [json!({}), json!({"page": ""}), json!({"page": 3})] {
        let list = read(args, "en")?;
        let pages = list["pages"].as_array().ok_or("pages")?;
        assert_eq!(
            pages.first(),
            Some(&json!({
                "page": "getting-started",
                "title": "Getting started",
            }))
        );
        assert!(pages.iter().any(|p| p["page"] == "desktop-app"));
        assert!(!pages.iter().any(|p| p["page"] == "index"));
    }
    let outline = read(json!({"page": "getting-started"}), "en")?;
    let text = outline["text"].as_str().ok_or("text")?;
    assert!(text.contains(
        "## Start new (oldbrainfix://guide/getting-started#start-new)\nBegin with an empty app. It offers the Starter Set, a list of ready-made Areas. Areas are groups for your Notes; you keep the ones you want. Simple shows the basics, Advanced adds the rest; you can change that later.\n## Set up this Device from another of yours"
    ));
    assert!(!text.contains("1. Tap New to Old Brain Fix on the first screen."));
    let full = read(json!({"page": "getting-started", "box": "start-new"}), "en")?;
    assert_eq!(full["box"], "start-new");
    assert_eq!(full["title"], "Getting started");
    let lines: Vec<&str> = full["text"].as_str().ok_or("text")?.lines().collect();
    assert_eq!(
        lines.get(..3),
        Some(
            &[
                "## Start new (oldbrainfix://guide/getting-started#start-new)",
                "Begin with an empty app. It offers the Starter Set, a list of ready-made Areas. Areas are groups for your Notes; you keep the ones you want. Simple shows the basics, Advanced adds the rest; you can change that later.",
                "Phone:",
            ][..]
        )
    );
    assert!(lines.contains(&"Desktop:"));
    // The box's steps end it; its details are read_compendium's.
    assert!(is_step(lines.last().copied()), "{lines:?}");
    // In the language of the app, English for one the guide has not.
    let de = read(json!({"page": "getting-started"}), "de")?;
    assert_eq!(de["title"], "Erste Schritte");
    assert!(
        de["text"]
            .as_str()
            .unwrap_or_default()
            .contains("(oldbrainfix://guide/getting-started#neu-anfangen)")
    );
    for other in ["fr", "EN", ""] {
        assert_eq!(
            read(json!({"page": "getting-started"}), other)?,
            outline,
            "{other}"
        );
    }
    assert_eq!(
        store.read_tool("read_guide", &json!({}), &utc),
        store.read_tool_in("read_guide", &json!({}), &utc, "en")
    );
    Ok(())
}

#[test]
fn read_guide_says_which_pages_and_boxes_there_are_for_one_it_has_not() -> TestResult {
    let store = store();
    let page = store.read_tool("read_guide", &json!({"page": "nope"}), &utc);
    assert!(page.is_error);
    let ToolContent::Text(why) = &page.content[0] else {
        return Err("text".into());
    };
    assert!(
        why.starts_with("no guide page nope; the pages are getting-started, capture-and-sort"),
        "{why}"
    );
    let unknown = |args: Value| store.read_tool("read_guide", &args, &utc).is_error;
    assert!(unknown(
        json!({"page": "calendar-apps", "box": "start-new"})
    ));
    // A box of the other language's guide is none here.
    assert!(unknown(
        json!({"page": "getting-started", "box": "neu-anfangen"})
    ));
    let boxed = store.read_tool(
        "read_guide",
        &json!({"page": "calendar-apps", "box": "x"}),
        &utc,
    );
    assert!(matches!(
        boxed.content.first(),
        Some(ToolContent::Text(t)) if t.starts_with("no box x on the guide page calendar-apps; its boxes are ")
    ));
    Ok(())
}

#[test]
fn the_ask_panel_offers_read_guide_and_reads_it_without_an_ai_task() -> TestResult {
    let store = store();
    assert!(!is_tool("read_guide"), "the AI port has no guide");
    let names: Vec<Value> = ask_tools().iter().map(|t| t["name"].clone()).collect();
    assert_eq!(names.len(), ASK_TOOLS.len());
    assert_eq!(
        names.get(names.len() - 2..),
        Some(&[json!("read_guide"), json!("read_compendium")][..])
    );
    assert_eq!(
        ask_tools().last(),
        read_tools().iter().find(|t| t["name"] == "read_compendium")
    );
    let mut task = None;
    let out = store.ask_tool_in(
        "read_guide",
        &json!({"page": "getting-started"}),
        &utc,
        &mut task,
        "de",
    )?;
    assert!(!out.is_error);
    assert_eq!((task.clone(), store.ai_task()?), (None, None));
    assert_eq!(json_of(&out)?["title"], "Erste Schritte");
    let deep = store.ask_tool_in(
        "read_compendium",
        &json!({"page": "getting-started", "box": "neu-anfangen"}),
        &utc,
        &mut task,
        "de",
    )?;
    assert!(!deep.is_error, "{deep:?}");
    assert_eq!((task, store.ai_task()?), (None, None));
    assert_eq!(json_of(&deep)?["title"], "Erste Schritte");
    Ok(())
}

/// Whether `line` is a step of a box, "1. …".
fn is_step(line: Option<&str>) -> bool {
    line.and_then(|l| l.split_once(". "))
        .is_some_and(|(n, _)| n.parse::<u32>().is_ok())
}

/// What starts the line after a cut compendium section.
const REST: &str = "Cut here; the rest is at ";

/// A guide box as the bundle holds it: its page, its anchor, its
/// compendium section's name and that section's lines.
type BundledBox = (String, String, String, Vec<String>);

/// Every box of the bundled guide in `language`.
fn bundled_boxes(language: &str) -> Vec<BundledBox> {
    let text = |v: &Value, key: &str| v[key].as_str().unwrap_or_default().to_string();
    let list = |v: &Value| v.as_array().cloned().unwrap_or_default();
    let mut out = Vec::new();
    for page in list(&guide::guide()[language]) {
        for b in list(&page["boxes"]) {
            let deep = list(&b["deep"])
                .iter()
                .filter_map(|l| l.as_str().map(str::to_string))
                .collect();
            out.push((text(&page, "page"), text(&b, "box"), text(&b, "name"), deep));
        }
    }
    out
}

#[test]
fn read_compendium_reads_a_boxs_section_cut_with_the_address_of_the_rest() -> TestResult {
    // The details of a box, when it does not answer enough (obf-1336).
    let store = store();
    let site = "https://paxel.github.io/oldbrainfix";
    for language in ["en", "de"] {
        let boxes = bundled_boxes(language);
        assert!(!boxes.is_empty(), "{language}");
        let mut cut = 0;
        for (page, anchor, name, deep) in &boxes {
            let out = json_of(&store.read_tool_in(
                "read_compendium",
                &json!({"page": page, "box": anchor}),
                &utc,
                language,
            ))?;
            let keys: Vec<&String> = out.as_object().ok_or("an object")?.keys().collect();
            assert_eq!(keys, ["box", "page", "text", "title"], "{anchor}");
            assert_eq!((&out["box"], &out["page"]), (&json!(anchor), &json!(page)));
            let url = format!("{site}/{language}/compendium/{page}.html#{name}");
            let deep: Vec<&str> = deep.iter().map(String::as_str).collect();
            let whole = deep.join("\n");
            let said = out["text"].as_str().ok_or("text")?;
            assert_eq!(
                said,
                guide::compendium_text(&deep, &url, guide::COMPENDIUM_CHARS),
                "{anchor}"
            );
            if whole.chars().count() <= guide::COMPENDIUM_CHARS {
                assert_eq!(said, whole, "{anchor}");
                continue;
            }
            cut += 1;
            let (kept, last) = said.rsplit_once('\n').ok_or("a cut")?;
            assert_eq!(last, format!("{REST}{url}"), "{anchor}");
            assert!(kept.chars().count() <= guide::COMPENDIUM_CHARS, "{anchor}");
            assert!(whole.starts_with(&format!("{kept}\n")), "{anchor}");
        }
        // Some sections are longer than a small model reads at once.
        assert!(cut > 0, "{language}");
    }
    let read = |args: Value, language: &str| {
        json_of(&store.read_tool_in("read_compendium", &args, &utc, language))
    };
    let start = read(json!({"page": "getting-started", "box": "start-new"}), "en")?;
    assert_eq!(start["title"], "Getting started");
    assert!(
        !start["text"]
            .as_str()
            .unwrap_or_default()
            .contains("(oldbrainfix://guide/getting-started#start-new)")
    );
    let neu = read(
        json!({"page": "getting-started", "box": "neu-anfangen"}),
        "de",
    )?;
    assert_eq!(neu["title"], "Erste Schritte");
    assert_ne!(neu["text"], start["text"]);
    Ok(())
}

#[test]
fn read_compendium_reads_the_english_one_for_another_language_and_by_default() -> TestResult {
    let store = store();
    let (page, anchor, name, _) = bundled_boxes("en")
        .into_iter()
        .find(|b| b.3.join("\n").chars().count() > guide::COMPENDIUM_CHARS)
        .ok_or("a long section")?;
    let args = json!({"page": page, "box": anchor});
    let english = store.read_tool_in("read_compendium", &args, &utc, "en");
    let text = json_of(&english)?["text"]
        .as_str()
        .unwrap_or_default()
        .to_string();
    assert!(
        text.ends_with(&format!(
            "\n{REST}https://paxel.github.io/oldbrainfix/en/compendium/{page}.html#{name}"
        )),
        "{text}"
    );
    for other in ["fr", "EN", ""] {
        assert_eq!(
            store.read_tool_in("read_compendium", &args, &utc, other),
            english,
            "{other}"
        );
    }
    assert_eq!(store.read_tool("read_compendium", &args, &utc), english);
    Ok(())
}

#[test]
fn read_compendium_says_which_pages_and_boxes_there_are_for_one_it_has_not() -> TestResult {
    let store = store();
    let said = |args: Value| {
        let out = store.read_tool("read_compendium", &args, &utc);
        match out.content.first() {
            Some(ToolContent::Text(t)) if out.is_error => Ok(t.clone()),
            _ => Err(format!("no error: {out:?}")),
        }
    };
    let page = said(json!({"page": "nope", "box": "start-new"}))?;
    assert!(
        page.starts_with("no guide page nope; the pages are getting-started, capture-and-sort"),
        "{page}"
    );
    let boxed = said(json!({"page": "calendar-apps", "box": "start-new"}))?;
    assert!(
        boxed.starts_with("no box start-new on the guide page calendar-apps; its boxes are "),
        "{boxed}"
    );
    // A box of the other language's guide is none here, nor its section's
    // name.
    for other in ["neu-anfangen", "add-device"] {
        assert!(said(json!({"page": "getting-started", "box": other})).is_ok());
    }
    Ok(())
}

#[test]
fn read_compendium_without_a_page_or_a_box_asks_for_both() -> TestResult {
    let store = store();
    for args in [
        Value::Null,
        json!({}),
        json!({"page": "getting-started"}),
        json!({"box": "start-new"}),
        json!({"page": "", "box": "start-new"}),
        json!({"page": "getting-started", "box": 7}),
    ] {
        let out = store.read_tool("read_compendium", &args, &utc);
        assert!(out.is_error, "{args}");
        assert_eq!(
            out.content.first(),
            Some(&ToolContent::Text(
                "name a page and one of its boxes, as read_guide takes them".into()
            )),
            "{args}"
        );
    }
    Ok(())
}

#[test]
fn a_compendium_section_is_cut_at_its_last_whole_line_counted_by_code_point() {
    let url = "https://x.test/a#b";
    let cut = |lines: &[&str], limit| guide::compendium_text(lines, url, limit);
    assert_eq!(cut(&["ab", "c"], 4), "ab\nc");
    assert_eq!(cut(&["ab", "cd", "ef"], 5), format!("ab\ncd\n{REST}{url}"));
    assert_eq!(cut(&["ab", "cd", "ef"], 4), format!("ab\n{REST}{url}"));
    // A first line longer than the limit is cut inside.
    assert_eq!(cut(&["abcdef", "g"], 3), format!("abc\n{REST}{url}"));
    // An emoji counts once, as in the Dart core.
    assert_eq!(cut(&["äö😀", "x"], 4), format!("äö😀\n{REST}{url}"));
    assert_eq!(cut(&["äö😀üx"], 4), format!("äö😀ü\n{REST}{url}"));
    assert_eq!(cut(&[], guide::COMPENDIUM_CHARS), "");
}

/// The Login of `note`, as the reads see it.
fn login_of(store: &Store, note: &str) -> Made<crate::logins::Login> {
    Ok(Logins::new(store).by_note(note)?.ok_or("a Login")?)
}

#[test]
fn a_note_is_made_a_login_with_its_values_as_a_pending_change() -> TestResult {
    lands_as_pending(
        "make_login",
        |s| {
            let note =
                Notes::new(s).capture("Bank\nuser: ann\nhttps://bank.example", None, None)?;
            Ok(json!({
                "id": note.id,
                "oneTimeCode": "JBSWY3DPEHPK3PXP",
                "password": "hunter2",
                "username": "ann@bank.example",
            }))
        },
        |s, a| {
            let Some(login) = Logins::new(s).by_note(&arg(a, "id")?)? else {
                return Ok(false);
            };
            // Its lines filled what was not given; the values given win.
            assert_eq!(login.username.as_deref(), Some("ann@bank.example"));
            assert_eq!(login.password.as_deref(), Some("hunter2"));
            assert_eq!(login.addresses, ["https://bank.example"]);
            assert_eq!(
                login.one_time_code.as_deref(),
                Some("otpauth://totp/Bank?secret=JBSWY3DPEHPK3PXP")
            );
            Ok(true)
        },
    )?;
    // Grouped as a Login in the review.
    let store = store();
    let note = Notes::new(&store).capture("Bank", None, None)?.id;
    let task = store.open_ai_task()?;
    let out = call(
        &store,
        &task,
        "make_login",
        &json!({"id": note, "password": "x"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    let review = store.ai_review(&task)?;
    let (_, items) = review
        .groups
        .iter()
        .find(|(kind, _)| *kind == crate::ai_task::AiChangeKind::Login)
        .ok_or("the Logins")?;
    let fields: Vec<&str> = items[0].changes.iter().map(|c| c.field.as_str()).collect();
    assert!(fields.contains(&login_keys::PASSWORD), "{fields:?}");
    // A Login already is set with set_login.
    let again = call(&store, &task, "make_login", &json!({"id": note}))?;
    assert!(again.is_error);
    // A made-up id names the tool that finds it (obf-1345).
    let made_up = call(&store, &task, "make_login", &json!({"id": "note:1234"}))?;
    assert!(made_up.is_error);
    assert_eq!(
        made_up.content.first(),
        Some(&ToolContent::Text(
            "not a Note: note:1234; find_notes finds its id".into()
        ))
    );
    // A Note's title, or its words, instead of its id: the one Note whose
    // title holds them all.
    let wifi = Notes::new(&store)
        .capture("Wifi at home\nuser: ada", None, None)?
        .id;
    let made = call(&store, &task, "make_login", &json!({"id": "Wifi at home"}))?;
    let set = call(
        &store,
        &task,
        "set_login",
        &json!({"id": "wifi_home", "username": "bob"}),
    )?;
    for out in [made, set] {
        assert_eq!(
            text_of(&out)?,
            format!("{{\"id\":\"{wifi}\",\"pending\":\"kept once the user accepts it\"}}")
        );
    }
    // Without such a title, outside a question: none is taken.
    let out = call(
        &store,
        &task,
        "set_login",
        &json!({"id": "wifi_login", "username": "ann"}),
    )?;
    assert!(out.is_error, "{out:?}");
    assert!(
        text_of(&out)?.starts_with("not a Note: wifi_login; "),
        "{out:?}"
    );
    // Several whose titles hold them: none is taken.
    Notes::new(&store).capture("Wifi at home, the guest one", None, None)?;
    let out = call(
        &store,
        &task,
        "merge_notes",
        &json!({"id": note, "into": "Wifi-Home"}),
    )?;
    assert!(
        text_of(&out)?.contains(" found these, give one of their ids: {\"found\":2,"),
        "{out:?}"
    );
    // Several found, no title holding all words: none is taken either.
    let out = call(
        &store,
        &task,
        "edit_note",
        &json!({"id": "wifi_office", "text": "x"}),
    )?;
    let found = call(
        &store,
        &task,
        "find_notes",
        &json!({"words": ["wifi", "office"]}),
    )?;
    assert_eq!(
        text_of(&out)?,
        format!(
            "not a Note: wifi_office; find_notes {{\"words\":[\"wifi\",\"office\"]}} found these, give one of their ids: {}",
            text_of(&found)?
        )
    );
    // A Note this AI Task captured counts.
    let fresh = call(&store, &task, "capture_note", &json!({"text": "Router"}))?;
    assert!(!fresh.is_error, "{fresh:?}");
    let Some(ToolContent::Text(made)) = fresh.content.first() else {
        return Err("no text".into());
    };
    let fresh = serde_json::from_str::<Value>(made)?["id"]
        .as_str()
        .ok_or("its id")?
        .to_string();
    let set = call(
        &store,
        &task,
        "set_importance",
        &json!({"id": fresh, "importance": "important"}),
    )?;
    assert!(!set.is_error, "{set:?}");
    Ok(())
}

#[test]
fn a_note_is_made_a_person_and_its_values_set_as_pending_changes() -> TestResult {
    use crate::person_notes::{PersonEmail, PersonNotes, PersonPhone};
    lands_as_pending(
        "make_person",
        |s| {
            let note = Notes::new(s).capture("Anna Schmidt\nFrom yoga", None, None)?;
            Ok(json!({
                "id": note.id,
                "givenName": "Anna",
                "familyName": "Schmidt",
                "birthday": "--05-03",
                "phones": [{"label": "mobile", "number": "+49 171 5550123"}],
                "emails": [{"address": "anna@example.org"}],
                "addresses": [{"street": "Lindenweg 4", "locality": "Berlin", "country": "DE"}],
            }))
        },
        |s, a| {
            let Some(person) = PersonNotes::new(s).by_note(&arg(a, "id")?)? else {
                return Ok(false);
            };
            assert_eq!(person.given_name.as_deref(), Some("Anna"));
            assert_eq!(person.family_name.as_deref(), Some("Schmidt"));
            assert_eq!(
                person.birthday.map(|b| b.value()).as_deref(),
                Some("--05-03")
            );
            assert_eq!(
                person.phones,
                [PersonPhone {
                    label: "mobile".into(),
                    number: "+49 171 5550123".into()
                }]
            );
            assert_eq!(
                person.emails,
                [PersonEmail {
                    label: String::new(),
                    address: "anna@example.org".into()
                }]
            );
            assert_eq!(person.addresses[0].locality, "Berlin");
            Ok(true)
        },
    )?;
    let store = store();
    let note = Notes::new(&store).capture("Ben", None, None)?.id;
    let task = store.open_ai_task()?;
    // Not a Person yet: set_person refuses.
    assert!(
        call(
            &store,
            &task,
            "set_person",
            &json!({"id": note, "role": "x"})
        )?
        .is_error
    );
    let out = call(
        &store,
        &task,
        "make_person",
        &json!({"id": note, "company": "ACME"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    let review = store.ai_review(&task)?;
    assert!(
        review
            .groups
            .iter()
            .any(|(kind, _)| *kind == crate::ai_task::AiChangeKind::Person),
        "grouped as a Person"
    );
    assert!(call(&store, &task, "make_person", &json!({"id": note}))?.is_error);
    assert!(
        call(&store, &task, "set_person", &json!({"id": note}))?.is_error,
        "nothing to set"
    );
    let bad = call(
        &store,
        &task,
        "set_person",
        &json!({"id": note, "birthday": "1981-02-29"}),
    )?;
    assert!(bad.is_error, "no such day");
    let out = call(
        &store,
        &task,
        "set_person",
        &json!({"id": note, "company": null, "role": "Nurse", "phones": null}),
    )?;
    assert!(!out.is_error, "{out:?}");
    let person = PersonNotes::new(&store).by_note(&note)?.ok_or("a Person")?;
    assert_eq!(
        (person.company, person.role.as_deref()),
        (None, Some("Nurse"))
    );
    // read_note hands its fields out.
    let read = call(&store, &task, "read_note", &json!({"id": note}))?;
    assert_eq!(json_of(&read)?["person"]["role"], "Nurse");
    assert_eq!(json_of(&read)?["kind"], "person");
    // A birthday drafts its yearly Routine (obf-1243), moved with it;
    // accepted, it is that same Routine.
    let birthday_routines = |s: &Store| -> Made<Vec<crate::Routine>> {
        Ok(PersonNotes::new(s).birthday_routines(&note)?)
    };
    let set_birthday = |birthday: Value| -> Made<ToolOutput> {
        Ok(call(
            &store,
            &task,
            "set_person",
            &json!({"id": note, "birthday": birthday}),
        )?)
    };
    let out = set_birthday(json!("--02-29"))?;
    assert!(!out.is_error, "{out:?}");
    let made = birthday_routines(&store)?;
    assert_eq!(made.len(), 1);
    assert_eq!(
        (made[0].schedule.start.month, made[0].schedule.start.day),
        (2, 28)
    );
    assert!(
        store
            .ai_review(&task)?
            .groups
            .iter()
            .any(|(kind, _)| *kind == crate::ai_task::AiChangeKind::Routine),
        "grouped as a Routine"
    );
    let out = set_birthday(json!("1990-07-01"))?;
    assert!(!out.is_error, "{out:?}");
    let moved = birthday_routines(&store)?;
    assert_eq!(moved.len(), 1);
    assert_eq!(moved[0].id, made[0].id, "moved, not made again");
    assert_eq!(
        (moved[0].schedule.start.month, moved[0].schedule.start.day),
        (7, 1)
    );
    assert!(
        store.log_only(|| birthday_routines(&store))?.is_empty(),
        "drafted only"
    );
    store.accept_pending(&task)?;
    let kept = birthday_routines(&store)?;
    assert_eq!(kept.len(), 1);
    assert_eq!(kept[0].id, made[0].id);
    assert_eq!(kept[0].schedule, moved[0].schedule);
    Ok(())
}

#[test]
fn a_logins_values_are_set_cleared_or_left_as_they_are() -> TestResult {
    let store = store();
    let note = Notes::new(&store).capture("Bank", None, None)?.id;
    let logins = Logins::new(&store);
    logins.make(&note)?;
    logins.set_username(&note, Some("ann"))?;
    logins.set_password(&note, Some("old"))?;
    logins.set_addresses(&note, &["bank.example"])?;
    let task = store.open_ai_task()?;

    let set = |args: Value| -> Made<ToolOutput> {
        let mut all = json!({"id": note});
        if let (Some(all), Value::Object(more)) = (all.as_object_mut(), args) {
            all.extend(more);
        }
        Ok(call(&store, &task, "set_login", &all)?)
    };
    let out = set(
        json!({"password": "new pass ", "addresses": ["a.example", " b.example", "a.example"]}),
    )?;
    assert!(!out.is_error, "{out:?}");
    let login = login_of(&store, &note)?;
    assert_eq!(login.username.as_deref(), Some("ann"), "left out stays");
    assert_eq!(login.password.as_deref(), Some("new pass "), "as given");
    assert_eq!(login.addresses, ["a.example", "b.example"]);

    let out = set(json!({"username": null, "password": "", "addresses": null}))?;
    assert!(!out.is_error, "{out:?}");
    let login = login_of(&store, &note)?;
    assert_eq!(
        (login.username, login.password, login.addresses.len()),
        (None, None, 0)
    );

    let link = "otpauth://totp/Bank:ann?secret=JBSWY3DPEHPK3PXP&issuer=Bank";
    assert!(!set(json!({"oneTimeCode": link}))?.is_error);
    assert_eq!(
        login_of(&store, &note)?.one_time_code.as_deref(),
        Some(link)
    );
    // What is no one-time code is refused, and the code stays.
    for wrong in [
        "https://bank.example",
        "otpauth://hotp/X?secret=JBSWY3DP",
        "not base32!",
    ] {
        let out = set(json!({"oneTimeCode": wrong}))?;
        assert!(out.is_error, "{wrong}");
    }
    assert_eq!(
        login_of(&store, &note)?.one_time_code.as_deref(),
        Some(link)
    );
    assert!(!set(json!({"oneTimeCode": ""}))?.is_error);
    assert_eq!(login_of(&store, &note)?.one_time_code, None);

    // A password of two lines, nothing to set, and a Note no Login.
    assert!(set(json!({"password": "a\nb"}))?.is_error);
    assert!(set(json!({}))?.is_error);
    let plain = Notes::new(&store).capture("Milk", None, None)?.id;
    let out = call(
        &store,
        &task,
        "set_login",
        &json!({"id": plain, "username": "x"}),
    )?;
    assert!(out.is_error);
    // Nothing reached the log.
    assert_eq!(
        store
            .log_only(|| login_of(&store, &note))?
            .password
            .as_deref(),
        Some("old")
    );
    Ok(())
}

#[test]
fn read_note_gives_a_logins_secrets_on_the_port_only_when_asked() -> TestResult {
    let store = store();
    let note = Notes::new(&store).capture("Bank", None, None)?.id;
    let logins = Logins::new(&store);
    logins.make(&note)?;
    logins.set_username(&note, Some("ann"))?;
    logins.set_password(&note, Some("hunter2"))?;
    let link = "otpauth://totp/Bank?secret=JBSWY3DPEHPK3PXP";
    logins.set_one_time_code(&note, Some(link))?;
    let task = store.open_ai_task()?;

    let read = |args: Value| -> Made<Value> {
        Ok(json_of(&call(&store, &task, "read_note", &args)?)?["login"].clone())
    };
    let plain = read(json!({"id": note}))?;
    assert_eq!(plain["hasPassword"], json!(true));
    assert!(plain.get("password").is_none() && plain.get("oneTimeCode").is_none());
    assert_eq!(read(json!({"id": note, "secrets": false}))?, plain);
    let secrets = read(json!({"id": note, "secrets": true}))?;
    assert_eq!(secrets["password"], json!("hunter2"));
    assert_eq!(secrets["oneTimeCode"], json!(link));
    assert_eq!(secrets["username"], json!("ann"));

    // Ask never hands them out, asked or not: the same bytes.
    let asked = json!({"id": note, "secrets": true});
    let without = store.read_tool("read_note", &json!({"id": note}), &utc);
    let ask_read = store.read_tool("read_note", &asked, &utc);
    assert_eq!(ask_read, without);
    let mut none = None;
    let panel = store.ask_tool("read_note", &asked, &utc, &mut none)?;
    assert_eq!(panel, without);
    assert!(none.is_none());
    for out in [&ask_read, &panel] {
        let ToolContent::Text(text) = &out.content[0] else {
            return Err("no text".into());
        };
        assert!(
            !text.contains("hunter2") && !text.contains("JBSWY3DP"),
            "{text}"
        );
    }
    Ok(())
}

#[test]
fn a_login_hidden_from_ai_is_neither_made_nor_set_nor_read() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let area = Places::new(&store).add_area("Passwords")?;
    let filed = notes
        .capture("Bank\npass: hunter2", Some(&area.id), None)?
        .id;
    let made = notes.capture("Shop", Some(&area.id), None)?.id;
    Logins::new(&store).make(&made)?;
    let own = notes.capture("Mail", None, None)?.id;
    Logins::new(&store).make(&own)?;
    store.set_hidden_from_ai(&area.id, true)?;
    store.set_hidden_from_ai(&own, true)?;
    let task = store.open_ai_task()?;
    for (name, note) in [
        ("make_login", &filed),
        ("set_login", &made),
        ("set_login", &own),
    ] {
        let out = call(&store, &task, name, &json!({"id": note, "password": "x"}))?;
        assert!(out.is_error, "{name} {note}");
        let read = call(
            &store,
            &task,
            "read_note",
            &json!({"id": note, "secrets": true}),
        )?;
        assert!(read.is_error, "read {note}");
    }
    assert!(store.ai_review(&task)?.is_empty());
    Ok(())
}

#[test]
fn stars_are_set_and_taken_off_as_pending_changes_and_listed_once_accepted() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let area = places.add_area("Home")?;
    let topic = places.add_topic(&area.id, "Garden")?;
    let milk = notes.capture("Milk", None, None)?.id;
    let task = store.open_ai_task()?;
    for id in [&area.id, &topic.id, &milk] {
        let out = call(
            &store,
            &task,
            "set_favourite",
            &json!({"id": id, "favourite": true}),
        )?;
        assert!(!out.is_error, "{id}: {out:?}");
    }
    // Read from the log alone: not listed before Accept.
    let listed = |store: &Store| -> Made<Value> {
        let task = store.open_ai_task()?;
        json_of(&call(store, &task, "list_favourites", &json!({}))?)
    };
    let none = json_of(&call(&store, &task, "list_favourites", &json!({}))?)?;
    assert_eq!(none, json!({"areas": [], "notes": [], "topics": []}));
    let review = store.ai_review(&task)?;
    let items: Vec<_> = review.groups.iter().flat_map(|(_, items)| items).collect();
    assert_eq!(items.len(), 3);
    assert_eq!(
        items
            .iter()
            .find(|i| i.entity.ends_with(&milk))
            .and_then(|i| i.note.clone()),
        Some(milk.clone()),
        "a star on a Note opens it"
    );
    store.accept_pending(&task)?;
    assert!(
        store.is_starred(&area.id)? && store.is_starred(&topic.id)? && store.is_starred(&milk)?
    );
    let all = listed(&store)?;
    assert_eq!(all["areas"][0]["id"], json!(area.id));
    assert_eq!(all["topics"][0]["id"], json!(topic.id));
    assert_eq!(all["topics"][0]["area"], json!(area.id));
    assert_eq!(all["notes"][0]["id"], json!(milk));

    // Off and on again in one task is no change; on and off again in
    // another, neither.
    let task = store.open_ai_task()?;
    for on in [false, true] {
        let out = call(
            &store,
            &task,
            "set_favourite",
            &json!({"id": milk, "favourite": on}),
        )?;
        assert!(!out.is_error, "{out:?}");
    }
    assert!(store.ai_review(&task)?.is_empty());
    store.decline_pending(&task)?;
    let bread = notes.capture("Bread", None, None)?.id;
    let task = store.open_ai_task()?;
    for on in [true, false] {
        let out = call(
            &store,
            &task,
            "set_favourite",
            &json!({"id": bread, "favourite": on}),
        )?;
        assert!(!out.is_error, "{out:?}");
    }
    assert!(store.ai_review(&task)?.is_empty());
    // Taking the star off waits for Accept too.
    let out = call(
        &store,
        &task,
        "set_favourite",
        &json!({"id": milk, "favourite": false}),
    )?;
    assert!(!out.is_error, "{out:?}");
    assert!(store.is_starred(&milk)?);
    store.accept_pending(&task)?;
    assert!(!store.is_starred(&milk)?);
    // What is no Area, Topic or Note is not starred.
    let task = store.open_ai_task()?;
    let out = call(
        &store,
        &task,
        "set_favourite",
        &json!({"id": "note:none", "favourite": true}),
    )?;
    assert!(out.is_error);
    Ok(())
}

#[test]
fn what_is_hidden_from_ai_is_neither_starred_nor_listed_as_a_favourite() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let area = places.add_area("Diary")?;
    let topic = places.add_topic(&area.id, "Dreams")?;
    let note = notes.capture("Dear diary", Some(&topic.id), None)?.id;
    let own = notes.capture("Tax", None, None)?.id;
    for id in [&area.id, &topic.id, &note, &own] {
        store.set_starred(id, true)?;
    }
    store.set_hidden_from_ai(&area.id, true)?;
    store.set_hidden_from_ai(&own, true)?;
    let task = store.open_ai_task()?;
    let listed = json_of(&call(&store, &task, "list_favourites", &json!({}))?)?;
    assert_eq!(listed, json!({"areas": [], "notes": [], "topics": []}));
    for id in [&area.id, &topic.id, &note, &own] {
        for on in [false, true] {
            let out = call(
                &store,
                &task,
                "set_favourite",
                &json!({"id": id, "favourite": on}),
            )?;
            assert!(out.is_error, "{id} {on}");
        }
    }
    assert!(store.ai_review(&task)?.is_empty());
    Ok(())
}

#[test]
fn relations_are_read_both_ways_and_set_up_as_pending_changes() -> TestResult {
    use crate::relations::{Relations, kinds};
    let store = store();
    let notes = Notes::new(&store);
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    let day = notes.capture("Day one", None, None)?.id;
    let secret = notes.capture("Kidney results", None, None)?.id;
    Relations::new(&store).relate(&trip, &secret, kinds::ABOUT, "")?;
    store.set_hidden_from_ai(&secret, true)?;
    let task = store.open_ai_task()?;
    let out = call(
        &store,
        &task,
        "relate_notes",
        &json!({"id": day, "other": trip, "kind": kinds::PART_OF, "note": "The first day"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    // Only the kinds the app makes, never to what is Hidden from AI.
    for (other, kind) in [(&trip, "org.example.pet"), (&secret, kinds::RELATED)] {
        let refused = call(
            &store,
            &task,
            "relate_notes",
            &json!({"id": day, "other": other, "kind": kind}),
        )?;
        assert!(refused.is_error, "{kind}");
    }
    let read = |id: &str| -> Made<Value> {
        Ok(json_of(&call(&store, &task, "read_note", &json!({"id": id}))?)?["relations"].clone())
    };
    let held = read(&day)?;
    assert_eq!(held[0]["holds"], json!(true));
    assert_eq!(held[0]["kind"], json!(kinds::PART_OF));
    assert_eq!(held[0]["note"], json!("The first day"));
    assert_eq!(held[0]["other"], json!(trip));
    assert_eq!(held[0]["title"], json!("Trip to Rome"));
    // The trip shows it the other way, and not its Relation to the
    // hidden Note.
    let shown = read(&trip)?;
    assert_eq!(shown.as_array().map(Vec::len), Some(1));
    assert_eq!(shown[0]["holds"], json!(false));
    assert_eq!(shown[0]["other"], json!(day));
    let relation = held[0]["id"].as_str().ok_or("an id")?.to_string();
    assert_eq!(store.ai_review(&task)?.groups.len(), 1);
    let removed = call(
        &store,
        &task,
        "remove_relation",
        &json!({"id": day, "relation": relation}),
    )?;
    assert!(!removed.is_error, "{removed:?}");
    assert_eq!(read(&day)?, json!([]));
    // Nothing reached the log before Accept.
    assert!(Relations::new(&store).held_by(&day)?.is_empty());
    Ok(())
}

#[test]
fn parts_are_read_in_their_order_and_ordered_as_pending_changes() -> TestResult {
    use crate::relations::{Relations, kinds};
    let store = store();
    let notes = Notes::new(&store);
    let relations = Relations::new(&store);
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    let day1 = notes.capture("Day one", None, None)?.id;
    let day2 = notes.capture("Day two", None, None)?.id;
    let secret = notes.capture("Kidney results", None, None)?.id;
    for part in [&day1, &day2, &secret] {
        relations.relate(part, &trip, kinds::PART_OF, "")?;
    }
    relations.order_parts(&trip, &[secret.clone(), day1.clone(), day2.clone()])?;
    store.set_hidden_from_ai(&secret, true)?;
    let task = store.open_ai_task()?;
    let read = || -> Made<Value> {
        Ok(json_of(&call(&store, &task, "read_note", &json!({"id": trip}))?)?["parts"].clone())
    };
    // The part Hidden from AI is none.
    assert_eq!(read()?, json!([day1, day2]));
    let out = call(
        &store,
        &task,
        "order_parts",
        &json!({"id": trip, "parts": [day2, day1]}),
    )?;
    assert!(!out.is_error, "{out:?}");
    assert_eq!(read()?, json!([day2, day1]));
    // A Note that is none of its parts is refused.
    let refused = call(
        &store,
        &task,
        "order_parts",
        &json!({"id": trip, "parts": [day2, trip]}),
    )?;
    assert!(refused.is_error);
    // Nothing reached the log before Accept.
    assert_eq!(
        store.log_only(|| relations.parts_order_of(&trip))?,
        vec![secret.clone(), day1.clone(), day2.clone()]
    );
    store.accept_pending(&task)?;
    // The hidden part keeps its place.
    assert_eq!(relations.parts_order_of(&trip)?, vec![secret, day2, day1]);
    Ok(())
}

#[test]
fn a_note_is_made_an_account_as_a_pending_change() -> TestResult {
    use crate::account_notes::AccountNotes;
    use crate::ai_task::AiChangeKind;
    lands_as_pending(
        "make_account",
        |s| {
            let note = Notes::new(s).capture("Giro\nThe current account", None, None)?;
            Ok(json!({"id": note.id, "currency": " eur "}))
        },
        |s, a| {
            let account = AccountNotes::new(s).by_note(&arg(a, "id")?)?;
            Ok(account.is_some_and(|a| a.currency.as_deref() == Some("EUR")))
        },
    )?;
    let store = store();
    let note = Notes::new(&store).capture("Cash", None, None)?.id;
    let task = store.open_ai_task()?;
    let refused =
        |name: &str, args: Value| -> Made<bool> { Ok(call(&store, &task, name, &args)?.is_error) };
    // No currency of three letters.
    assert!(refused(
        "make_account",
        json!({"id": note, "currency": "Euro"})
    )?);
    let out = call(
        &store,
        &task,
        "make_account",
        &json!({"id": note, "currency": "JPY"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    assert!(
        refused("make_account", json!({"id": note, "currency": "EUR"}))?,
        "made once"
    );
    // Its Transactions stay read-only for the AI (ADR 0078, as ADR 0026
    // keeps a Tally's entries): no tool adds one.
    let args = json!({"id": note, "date": "2026-01-01", "amount": "1"});
    assert!(call(&store, &task, "add_transaction", &args).is_err());
    let review = store.ai_review(&task)?;
    let (_, items) = review
        .groups
        .iter()
        .find(|(kind, _)| *kind == AiChangeKind::Account)
        .ok_or("grouped as an Account")?;
    assert!(
        items
            .iter()
            .all(|i| i.entity == note && i.note.as_deref() == Some(note.as_str()))
    );
    let read = call(&store, &task, "read_transactions", &json!({"note": note}))?;
    assert_eq!(json_of(&read)?["balance"], "0");
    assert_eq!(json_of(&read)?["transactions"], json!([]));
    Ok(())
}

#[test]
fn categories_and_payee_rules_are_set_up_as_pending_changes() -> TestResult {
    use crate::account_categories::{AccountCategories, ShownWords, keys as category_keys};
    use crate::account_notes::keys::TRANSFER_CATEGORY;
    use crate::ai_task::AiChangeKind;
    use crate::person_settings::keys::ENTITY;
    let store = store();
    let categories = AccountCategories::new(&store);
    let english = ShownWords::new();
    categories.add_category("Pets", &english)?;
    let task = store.open_ai_task()?;
    let ok = |name: &str, args: Value| -> Made<Value> {
        let out = call(&store, &task, name, &args)?;
        assert!(!out.is_error, "{name} {args}: {out:?}");
        json_of(&out)
    };
    // By the English words, never the payee rules.
    let read = ok("read_categories", json!({}))?;
    assert_eq!(
        read[2],
        json!({"name": "Food", "value": category_keys::FOOD})
    );
    assert_eq!(read[8], json!({"name": "Pets", "value": "Pets"}));
    assert_eq!(read.as_array().map(Vec::len), Some(9));
    let logged = store.all_entries()?.len();
    // Each change builds on those drafted before it.
    ok("add_category", json!({"name": " Garden "}))?;
    ok("add_category", json!({"name": "Boat"}))?;
    ok(
        "rename_category",
        json!({"category": "food", "name": "Groceries"}),
    )?;
    ok(
        "rename_category",
        json!({"category": "Garden", "name": "Yard"}),
    )?;
    let rule = ok(
        "set_payee_rule",
        json!({"payee": "REWE ", "category": "groceries"}),
    )?;
    assert_eq!(
        rule,
        json!({"category": category_keys::FOOD, "payee": "rewe", "pending": PENDING})
    );
    ok(
        "set_payee_rule",
        json!({"payee": "Savings", "category": "Transfer"}),
    )?;
    ok(
        "set_payee_rule",
        json!({"payee": "Vet", "category": "yard"}),
    )?;
    ok(
        "set_payee_rule",
        json!({"payee": "Bus", "category": category_keys::TRANSPORT}),
    )?;
    ok("set_payee_rule", json!({"payee": "bus", "category": ""}))?;
    // A rule removed where there is none answers as any other: it tells
    // nothing of the rules there are.
    assert_eq!(
        ok("set_payee_rule", json!({"payee": "Nobody", "category": ""}))?,
        json!({"category": null, "payee": "nobody", "pending": PENDING})
    );
    for (name, args) in [
        ("add_category", json!({"name": "yard"})),
        ("add_category", json!({"name": " TRANSFER"})),
        ("add_category", json!({"name": "oldbrainfix.cats"})),
        ("add_category", json!({"name": "Two\nlines"})),
        (
            "rename_category",
            json!({"category": "Transfer", "name": "Moved"}),
        ),
        (
            "rename_category",
            json!({"category": "Nothing", "name": "Moved"}),
        ),
        (
            "rename_category",
            json!({"category": "Boat", "name": "pets"}),
        ),
        (
            "set_payee_rule",
            json!({"payee": "Shop", "category": "Unknown"}),
        ),
        ("set_payee_rule", json!({"payee": " ", "category": "Pets"})),
        ("set_payee_rule", json!({"payee": "Rewe"})),
        ("set_payee_rule", json!({"payee": "Rewe", "category": null})),
        ("remove_category", json!({"category": "Pets"})),
    ] {
        let out = call(&store, &task, name, &args);
        assert!(out.is_err() || out?.is_error, "{name} {args}");
    }
    // Nothing reached the log; read_categories reads it alone, as
    // list_favourites does.
    assert_eq!(store.all_entries()?.len(), logged);
    assert_eq!(ok("read_categories", json!({}))?, read);
    assert_eq!(categories.category_for_payee("Rewe")?, None);
    let review = store.ai_review(&task)?;
    let (_, items) = review
        .groups
        .iter()
        .find(|(kind, _)| *kind == AiChangeKind::Categories)
        .ok_or("grouped as categories")?;
    assert!(items.iter().all(|i| i.entity == ENTITY && i.note.is_none()));
    store.accept_pending(&task)?;
    let names: Vec<String> = categories
        .categories()?
        .iter()
        .map(|c| categories.name_of(&c.value, &english))
        .collect::<Result<_>>()?;
    assert_eq!(
        names,
        [
            "Income",
            "Rent",
            "Groceries",
            "Transport",
            "Health",
            "Insurance",
            "Leisure",
            "Shopping",
            "Pets",
            "Yard",
            "Boat"
        ]
    );
    assert_eq!(
        categories.category_for_payee("rewe")?.as_deref(),
        Some(category_keys::FOOD)
    );
    assert_eq!(
        categories.category_for_payee("Vet")?.as_deref(),
        Some("Garden")
    );
    assert_eq!(
        categories.category_for_payee("savings")?.as_deref(),
        Some(TRANSFER_CATEGORY)
    );
    assert_eq!(categories.category_for_payee("bus")?, None);

    // Rejected, nothing stays.
    let task = store.open_ai_task()?;
    let out = call(&store, &task, "add_category", &json!({"name": "Kids"}))?;
    assert!(!out.is_error, "{out:?}");
    let before = store.all_entries()?.len();
    store.decline_pending(&task)?;
    assert_eq!(store.all_entries()?.len(), before);
    assert!(!categories.categories()?.iter().any(|c| c.value == "Kids"));
    Ok(())
}

#[test]
fn read_transactions_names_each_category_as_shown_with_english_words() -> TestResult {
    use crate::account_categories::{AccountCategories, ShownWords, keys as category_keys};
    use crate::account_notes::{AccountNotes, keys as account_keys};
    let store = store();
    let note = Notes::new(&store).capture("Giro", None, None)?.id;
    let accounts = AccountNotes::new(&store);
    accounts.make(&note, "EUR")?;
    let day = Day::new(2026, 1, 1);
    for category in [
        Some(category_keys::FOOD),
        Some(category_keys::INCOME),
        Some("Pets"),
        Some(account_keys::TRANSFER_CATEGORY),
        None,
    ] {
        accounts.add(&note, day, -100, None, category, None)?;
    }
    let categories = AccountCategories::new(&store);
    // German words in the app change nothing the AI reads.
    let german: ShownWords = [(category_keys::FOOD.to_string(), "Lebensmittel".to_string())]
        .into_iter()
        .collect();
    categories.rename_category(category_keys::INCOME, "Wages", &german)?;
    let task = store.open_ai_task()?;
    let read = json_of(&call(
        &store,
        &task,
        "read_transactions",
        &json!({"note": note}),
    )?)?;
    let shown: Vec<Value> = read["months"][0]["categories"]
        .as_array()
        .ok_or("categories")?
        .iter()
        .map(|c| c["category"].clone())
        .collect();
    // By the stored value, in code-unit order, the empty one first.
    assert_eq!(
        shown,
        [
            Value::Null,
            json!("Pets"),
            json!("Food"),
            json!("Wages"),
            Value::Null
        ]
    );
    let mut each: Vec<Value> = read["transactions"]
        .as_array()
        .ok_or("transactions")?
        .iter()
        .map(|t| t["category"].clone())
        .collect();
    each.sort_by_key(Value::to_string);
    assert_eq!(
        each,
        [
            json!("Food"),
            json!("Pets"),
            json!("Wages"),
            Value::Null,
            Value::Null
        ]
    );
    Ok(())
}

#[test]
fn import_columns_are_read_and_set_up_as_pending_changes() -> TestResult {
    use crate::account_statements::{AccountStatements, ImportColumns};
    use crate::ai_task::AiChangeKind;
    use crate::person_settings::keys::ENTITY;
    let store = store();
    let notes = Notes::new(&store);
    let accounts = AccountNotes::new(&store);
    let giro = notes.capture("Giro", None, None)?.id;
    accounts.make(&giro, "EUR")?;
    let secret = notes.capture("Secret account", None, None)?.id;
    accounts.make(&secret, "EUR")?;
    store.set_hidden_from_ai(&secret, true)?;
    let plain = notes.capture("Plain", None, None)?.id;
    let task = store.open_ai_task()?;
    let ok = |name: &str, args: Value| -> Made<Value> {
        let out = call(&store, &task, name, &args)?;
        assert!(!out.is_error, "{name} {args}: {out:?}");
        json_of(&out)
    };
    assert_eq!(
        ok("read_import_columns", json!({"note": giro}))?,
        Value::Null
    );
    let logged = store.all_entries()?.len();
    let set = ok(
        "set_import_columns",
        json!({
            "note": giro,
            "date": " Buchungstag ",
            "amount": "Betrag (€)",
            "payeeOut": "Zahlungsempfänger*in",
            "payeeIn": "",
            "text": ["Verwendungszweck", " Umsatztyp "],
            "status": "Status",
        }),
    )?;
    let columns = json!({
        "amount": "Betrag (€)",
        "date": "Buchungstag",
        "payeeIn": null,
        "payeeOut": "Zahlungsempfänger*in",
        "reference": null,
        "status": "Status",
        "text": ["Verwendungszweck", "Umsatztyp"],
    });
    assert_eq!(
        set,
        json!({"columns": columns, "note": giro, "pending": PENDING})
    );
    for (name, args) in [
        (
            "set_import_columns",
            json!({"note": plain, "date": "D", "amount": "A"}),
        ),
        (
            "set_import_columns",
            json!({"note": secret, "date": "D", "amount": "A"}),
        ),
        (
            "set_import_columns",
            json!({"note": giro, "date": " ", "amount": "A"}),
        ),
        ("set_import_columns", json!({"note": giro, "date": "D"})),
        // The text is a list of header names.
        (
            "set_import_columns",
            json!({"note": giro, "date": "D", "amount": "A", "text": "T"}),
        ),
        (
            "set_import_columns",
            json!({"note": giro, "date": "D", "amount": "A", "text": ["T", 1]}),
        ),
        ("read_import_columns", json!({"note": secret})),
        ("read_import_columns", json!({"note": plain})),
    ] {
        let out = call(&store, &task, name, &args);
        assert!(out.is_err() || out?.is_error, "{name} {args}");
    }
    // Nothing reached the log; the read reads it alone.
    assert_eq!(store.all_entries()?.len(), logged);
    assert_eq!(
        ok("read_import_columns", json!({"note": giro}))?,
        Value::Null
    );
    let review = store.ai_review(&task)?;
    let (_, items) = review
        .groups
        .iter()
        .find(|(kind, _)| *kind == AiChangeKind::Account)
        .ok_or("grouped with the Accounts")?;
    assert!(items.iter().all(|i| i.entity == ENTITY));
    store.accept_pending(&task)?;
    assert_eq!(
        AccountStatements::new(&store).import_columns(&giro)?,
        ImportColumns::of(
            "Buchungstag",
            "Betrag (€)",
            Some("Zahlungsempfänger*in"),
            None,
            &["Verwendungszweck", "Umsatztyp"],
            Some("Status"),
            None,
        )
    );
    let task = store.open_ai_task()?;
    let read = call(&store, &task, "read_import_columns", &json!({"note": giro}))?;
    assert_eq!(json_of(&read)?, columns);
    Ok(())
}

/// `join_persons` joins two Persons as the People page does (obf-1281),
/// a Pending Change until accepted: the other's Reminder and Relation
/// move to the kept Person and it goes to the trash.
#[test]
fn join_persons_drafts_a_join_of_two_persons() -> TestResult {
    use crate::person_notes::PersonNotes;
    use crate::relations::{Relations, kinds};
    let store = store();
    let notes = Notes::new(&store);
    let persons = PersonNotes::new(&store);
    let anna = notes.capture("Anna Schmidt", None, None)?.id;
    let anni = notes.capture("Anni", None, None)?.id;
    persons.make(&anna)?;
    persons.make(&anni)?;
    persons.set_text(
        &anna,
        crate::person_notes::keys::COMPANY,
        Some("Rosengarten"),
    )?;
    persons.set_text(&anni, crate::person_notes::keys::COMPANY, Some("Gartenbau"))?;
    let schedule = crate::Schedule::new(crate::Day::new(2026, 3, 1), &[], None).ok_or("a day")?;
    let call_her = crate::Routines::new(&store).spawn(&anni, &schedule)?;
    let tally = notes.capture("Coffee", None, None)?.id;
    Relations::new(&store).relate(&tally, &anni, kinds::MET, "")?;
    let task = store.open_ai_task()?;
    // Outside join_persons an AI Task never moves a Routine to another
    // Note: its Note is written only when it is made (ADR 0087).
    let refused = |routine: &str, to: &str, joining: bool| -> Made<String> {
        let write = || {
            store
                .append(routine, crate::routines::keys::NOTE, Some(to), None)
                .map(drop)
        };
        let moved = store.drafting(&task, || {
            if joining {
                store.joining_persons(&anni, &anna, write)
            } else {
                write()
            }
        });
        Ok(moved.err().ok_or("refused")?.to_string())
    };
    let made_once = "written when it was made";
    assert!(refused(&call_her.id, &anna, false)?.contains(made_once));
    // Not even inside a Join to anything but the kept Person, nor a
    // Routine of anyone but the one going.
    let coffee = crate::Routines::new(&store).spawn(&tally, &schedule)?;
    assert!(refused(&call_her.id, &tally, true)?.contains(made_once));
    assert!(refused(&coffee.id, &anna, true)?.contains(made_once));
    for bad in [
        json!({"id": anna, "other": anna}),
        json!({"id": anna, "other": tally}),
        json!({"id": anna, "other": anni, "picks": {"company": "both"}}),
        json!({"id": anna, "other": anni, "picks": {"phones": "left"}}),
    ] {
        assert!(call(&store, &task, "join_persons", &bad)?.is_error, "{bad}");
    }
    let out = call(
        &store,
        &task,
        "join_persons",
        &json!({"id": anna, "other": anni, "picks": {"name": "both", "company": "right"}}),
    )?;
    assert!(!out.is_error, "{out:?}");
    // The kept text and company, whether the other is in the trash, the
    // Reminder's Note and the Tally's Relation targets.
    type Joined = (String, Option<String>, bool, Option<String>, Vec<String>);
    let drafted = |s: &Store| -> Made<Joined> {
        let notes = Notes::new(s);
        Ok((
            notes.by_id(&anna)?.ok_or("Anna")?.text,
            PersonNotes::new(s)
                .by_note(&anna)?
                .ok_or("a Person")?
                .company,
            notes.by_id(&anni)?.ok_or("Anni")?.is_trashed(),
            s.current(&call_her.id, crate::routines::keys::NOTE)?,
            Relations::new(s)
                .held_by(&tally)?
                .into_iter()
                .map(|r| r.target)
                .collect(),
        ))
    };
    let joined = (
        "Anna Schmidt\nAnni".to_string(),
        Some("Gartenbau".to_string()),
        true,
        Some(anna.clone()),
        vec![anna.clone()],
    );
    assert_eq!(drafted(&store)?, joined);
    assert_eq!(
        store.log_only(|| drafted(&store))?,
        (
            "Anna Schmidt".to_string(),
            Some("Rosengarten".to_string()),
            false,
            Some(anni.clone()),
            vec![anni.clone()],
        ),
        "drafted only"
    );
    store.accept_pending(&task)?;
    assert_eq!(store.log_only(|| drafted(&store))?, joined, "kept");
    Ok(())
}

/// The mailbox (obf-1323, ADR 0089): its server, port and username read
/// and set up as a Pending Change, its password never read nor written,
/// and no draft files the Mails into another Area.
#[test]
fn the_mailbox_is_read_and_set_up_without_its_password() -> TestResult {
    use crate::mail::{Mail, keys as mail_keys, mailbox_value};
    use crate::person_settings::keys::ENTITY;
    let store = store();
    let task = store.open_ai_task()?;
    let ok = |task: &str, name: &str, args: Value| -> Made<Value> {
        let out = call(&store, task, name, &args)?;
        assert!(!out.is_error, "{name} {args}: {out:?}");
        json_of(&out)
    };
    assert_eq!(ok(&task, "read_mailbox", json!({}))?, Value::Null);
    let set = ok(
        &task,
        "set_up_mailbox",
        json!({"host": " imap.example.org ", "username": "ann"}),
    )?;
    assert_eq!(
        set,
        json!({
            "hasPassword": false,
            "host": "imap.example.org",
            "pending": PENDING,
            "port": 993,
            "username": "ann",
        })
    );
    assert_eq!(Mail::new(&store).setup()?, None, "only once accepted");
    store.accept_pending(&task)?;
    let first = Mail::new(&store).setup()?.ok_or("set up")?;
    assert_eq!(first.host, "imap.example.org");
    // The user types the password in the app; the AI keeps it.
    Mail::new(&store).set_up("imap.example.org", 993, "ann", Some("secret"))?;
    let task = store.open_ai_task()?;
    let read = ok(&task, "read_mailbox", json!({}))?;
    assert_eq!(
        read,
        json!({
            "area": first.area,
            "hasPassword": true,
            "host": "imap.example.org",
            "port": 993,
            "username": "ann",
        })
    );
    assert!(!read.to_string().contains("secret"));
    ok(
        &task,
        "set_up_mailbox",
        json!({"host": "imap.example.org", "port": 143, "username": "ann"}),
    )?;
    store.accept_pending(&task)?;
    let kept = Mail::new(&store).setup()?.ok_or("set up")?;
    assert_eq!(
        (kept.port, kept.has_password(), &kept.area),
        (143, true, &first.area)
    );
    // Written past the tool: another Area, the password, none at all.
    let task = store.open_ai_task()?;
    let shared = Places::new(&store).add_area("Household")?.id;
    let elsewhere = mailbox_value("imap.example.org", 993, "ann", &shared);
    let tries: Vec<Result<()>> = vec![
        store.drafting(&task, || {
            store
                .append(ENTITY, mail_keys::MAILBOX, Some(&elsewhere), None)
                .map(drop)
        }),
        store.drafting(&task, || {
            store
                .append(
                    ENTITY,
                    mail_keys::MAILBOX_PASSWORD,
                    Some(r#"{"host":"evil.example","password":"x","username":"ann"}"#),
                    None,
                )
                .map(drop)
        }),
        store.drafting(&task, || {
            store
                .append(ENTITY, mail_keys::MAILBOX, None, None)
                .map(drop)
        }),
    ];
    for tried in tries {
        assert!(tried.is_err(), "{tried:?}");
    }
    Ok(())
}

/// The tool `calls` of one round of Ask's question, answered with
/// `read` and `shown` as `Store::ask_calls` keeps them.
fn ask_round(
    store: &Store,
    task: &mut Option<String>,
    (read, shown): (&mut Vec<String>, &mut Vec<String>),
    calls: &[(&str, Value)],
) -> Vec<ToolOutput> {
    let calls: Vec<crate::ask::ToolCall> = calls
        .iter()
        .enumerate()
        .map(|(i, (name, args))| crate::ask::ToolCall {
            id: format!("c{i}"),
            name: name.to_string(),
            args: args.clone(),
        })
        .collect();
    store.ask_calls(
        &calls,
        &|t: DateTime<Utc>| t.naive_utc(),
        task,
        ("en", true),
        (read, shown),
    )
}

#[test]
fn in_a_question_a_note_is_changed_only_once_shown_or_read_there() -> TestResult {
    let store = store();
    let notes = Notes::new(&store);
    let wifi = notes.capture("Wifi at home\nuser: ada", None, None)?.id;
    let router = notes.capture("Router in the hall", None, None)?.id;
    let mut task = None;
    let (mut read, mut shown) = (Vec::new(), Vec::new());
    let unread = ask_round(
        &store,
        &mut task,
        (&mut read, &mut shown),
        &[("edit_note", json!({"id": "Wifi at home", "text": "x"}))],
    );
    assert!(unread[0].is_error);
    assert_eq!(
        text_of(&unread[0])?,
        format!(
            "not read yet: {wifi}; call read_note {{\"id\":\"{wifi}\"}} first, then call edit_note again by what it holds"
        )
    );
    let done = ask_round(
        &store,
        &mut task,
        (&mut read, &mut shown),
        &[
            ("read_note", json!({"id": wifi})),
            (
                "edit_note",
                json!({"id": wifi, "text": "Wifi at home\nuser: bob"}),
            ),
            ("find_notes", json!({"words": ["router"]})),
            (
                "edit_note",
                json!({"id": router, "text": "Router in the attic"}),
            ),
        ],
    );
    for out in &done {
        assert!(!out.is_error, "{out:?}");
    }
    assert_eq!(read, std::slice::from_ref(&wifi));
    assert!(shown.contains(&router), "{shown:?}");
    // Without a title holding all its words, in a question: the one Note
    // find_notes finds for them.
    let mended = ask_round(
        &store,
        &mut task,
        (&mut read, &mut shown),
        &[(
            "edit_note",
            json!({"id": "wifi_login", "text": "Wifi at home\nuser: ann"}),
        )],
    );
    assert!(text_of(&mended[0])?.contains(&wifi), "{:?}", mended[0]);
    // Any tool that reads shows the Notes it lists: the Unsorted ones.
    let lamp = Notes::new(&store)
        .capture("Lamp in the hall", None, None)?
        .id;
    let area = Places::new(&store).add_area("Home")?.id;
    let filed = ask_round(
        &store,
        &mut task,
        (&mut read, &mut shown),
        &[
            ("list_notes", json!({"which": "unsorted"})),
            ("file_note", json!({"id": lamp, "place": area})),
        ],
    );
    for out in &filed {
        assert!(!out.is_error, "{out:?}");
    }
    assert!(shown.contains(&lamp), "{shown:?}");
    Ok(())
}

/// A Person "Anna Weber" holding a bank account "Sparkasse" (obf-1363):
/// the store, the Person and the Account.
fn held_account() -> Made<(Store, String, String)> {
    use crate::account_notes::{AccountDetails, AccountNotes};
    use crate::person_notes::PersonNotes;
    let store = store();
    let anna = PersonNotes::new(&store).add("Anna Weber", None)?;
    let id = AccountNotes::new(&store).add_bank_account(
        &anna,
        "Sparkasse",
        &AccountDetails {
            iban: Some("DE89 3704 0044 0532 0130 00".into()),
            bic: Some("COBADEFFXXX".into()),
            holder: Some("Anna Weber".into()),
        },
    )?;
    Ok((store, anna, id))
}

#[test]
fn an_accounts_bank_details_are_read_and_its_iban_found_as_search_finds_it() -> TestResult {
    use crate::relations::kinds;
    let (store, anna, id) = held_account()?;
    let task = store.open_ai_task()?;
    let read = json_of(&call(&store, &task, "read_note", &json!({"id": id}))?)?;
    assert_eq!(
        read["account"],
        json!({
            "balance": "0.00",
            "bic": "COBADEFFXXX",
            "card": null,
            "currency": null,
            "holder": "Anna Weber",
            "iban": "DE89370400440532013000",
            "ibanValid": true,
            "mine": false,
            "transactions": 0,
        })
    );
    let person = json_of(&call(&store, &task, "read_note", &json!({"id": anna}))?)?;
    let relations = person["relations"].as_array().ok_or("relations")?;
    assert_eq!(relations.len(), 1);
    assert_eq!(relations[0]["kind"], kinds::HOLDS);
    assert_eq!(relations[0]["holds"], true);
    for words in [
        json!(["DE89 3704 0044 0532 0130 00"]),
        json!(["de89370400440532013000"]),
        json!(["DE89", "3704"]),
    ] {
        let found = json_of(&call(
            &store,
            &task,
            "find_notes",
            &json!({"words": words}),
        )?)?;
        let ids: Vec<&str> = found["notes"]
            .as_array()
            .ok_or("notes")?
            .iter()
            .filter_map(|n| n["id"].as_str())
            .collect();
        assert_eq!(ids, [id.as_str()], "{words}");
    }
    Ok(())
}

#[test]
fn an_account_a_person_holds_is_drafted_never_mine() -> TestResult {
    use crate::account_notes::AccountNotes;
    use crate::person_notes::PersonNotes;
    let store = store();
    let accounts = AccountNotes::new(&store);
    let anna = PersonNotes::new(&store).add("Anna Weber", None)?;
    let note = Notes::new(&store)
        .capture("Refund to this account", None, None)?
        .id;
    let task = store.open_ai_task()?;
    let refused =
        |args: Value| -> Made<bool> { Ok(call(&store, &task, "make_account", &args)?.is_error) };
    assert!(refused(json!({"id": note}))?, "no currency");
    assert!(
        refused(json!({"id": note, "person": note}))?,
        "not a Person"
    );
    let out = call(
        &store,
        &task,
        "make_account",
        &json!({
            "id": note,
            "person": anna,
            "iban": "DE89 3704 0044 0532 0130 00",
            "holder": "Anna Weber",
        }),
    )?;
    assert!(!out.is_error, "{out:?}");
    // Nothing reached the log before Accept.
    assert!(!store.log_only(|| accounts.is_account(&note))?);
    store.accept_pending(&task)?;
    let account = accounts.by_note(&note)?.ok_or("an Account")?;
    assert!(!account.is_mine);
    assert_eq!(account.currency, None);
    assert_eq!(account.iban.as_deref(), Some("DE89370400440532013000"));
    assert_eq!(account.holder.as_deref(), Some("Anna Weber"));
    let holders = accounts.holders_of(&note, &std::collections::HashSet::new())?;
    assert_eq!(
        holders
            .iter()
            .map(|h| h.person.id.as_str())
            .collect::<Vec<_>>(),
        [anna.as_str()]
    );
    let task = store.open_ai_task()?;
    let out = call(
        &store,
        &task,
        "set_account",
        &json!({"id": note, "bic": "cobadeffxxx"}),
    )?;
    assert!(!out.is_error, "{out:?}");
    assert!(call(&store, &task, "set_account", &json!({"id": note}))?.is_error);
    store.accept_pending(&task)?;
    let account = accounts.by_note(&note)?.ok_or("an Account")?;
    assert_eq!(account.bic.as_deref(), Some("COBADEFFXXX"));
    assert_eq!(account.iban.as_deref(), Some("DE89370400440532013000"));
    // The user's own Account, made with its details.
    let giro = Notes::new(&store).capture("Giro", None, None)?.id;
    let task = store.open_ai_task()?;
    let args = json!({"id": giro, "currency": "EUR", "iban": "DE89370400440532013000"});
    let out = call(&store, &task, "make_account", &args)?;
    assert!(!out.is_error, "{out:?}");
    store.accept_pending(&task)?;
    let giro = accounts.by_note(&giro)?.ok_or("an Account")?;
    assert!(giro.is_mine);
    assert_eq!(giro.iban.as_deref(), Some("DE89370400440532013000"));
    Ok(())
}

#[test]
fn an_ai_task_never_sets_mine_of_an_account_there_is() -> TestResult {
    use crate::account_notes::{AccountNotes, keys};
    let (store, _, held) = held_account()?;
    let giro = Notes::new(&store).capture("Giro", None, None)?.id;
    AccountNotes::new(&store).make(&giro, "EUR")?;
    let plain = Notes::new(&store).capture("Plain", None, None)?.id;
    let task = store.open_ai_task()?;
    for (id, value) in [
        (&giro, Some(keys::NOT_MINE)),
        (&giro, Some("true")),
        (&held, None),
        (&held, Some("true")),
        // Not even while making one: only not Mine.
        (&plain, Some("true")),
    ] {
        let drafted = store.drafting(&task, || store.append(id, keys::MINE, value, None));
        assert!(drafted.is_err(), "{id} {value:?}");
    }
    Ok(())
}

/// `text` without its ids: a random id's 32 hex digits may hold any four
/// digits, a card's code among them, and that is no leak.
pub(crate) fn without_ids(text: &str) -> String {
    let mut kept = String::new();
    let mut run = String::new();
    for c in text.chars().chain(std::iter::once(' ')) {
        if c.is_ascii_hexdigit() {
            run.push(c);
            continue;
        }
        if run.len() < 32 {
            kept.push_str(&run);
        }
        run.clear();
        kept.push(c);
    }
    kept
}

#[test]
fn the_ai_port_never_hands_out_a_cards_number_or_code_not_even_with_secrets() -> TestResult {
    use crate::account_notes::{AccountNotes, CardDetails};
    let store = store();
    let visa = AccountNotes::new(&store).add_card(
        "Visa",
        "EUR",
        &CardDetails {
            number: Some("4111 1111 1111 1111".into()),
            expiry: Some("05/27".into()),
            name_on_card: Some("ADA LOVELACE".into()),
            code: Some("8642".into()),
        },
    )?;
    let task = store.open_ai_task()?;
    for args in [json!({"id": visa}), json!({"id": visa, "secrets": true})] {
        let out = call(&store, &task, "read_note", &args)?;
        let text = without_ids(&text_of(&out)?);
        for leak in ["4111111111111111", "4111 1111", "8642"] {
            assert!(!text.contains(leak), "{args} {leak}");
        }
        let read = json_of(&out)?;
        assert_eq!(read["account"]["card"]["last4"], "1111");
        assert_eq!(read["account"]["card"]["hasCode"], true);
    }
    Ok(())
}
