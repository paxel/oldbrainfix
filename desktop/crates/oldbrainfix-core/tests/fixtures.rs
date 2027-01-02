//! The Dart core writes the fixture corpus under `desktop/fixtures`
//! (`packages/oldbrainfix_core/tool/gen_fixtures.dart`); this core must
//! read every log the same, sign every entry the same, and write every
//! scenario again to the same log, byte for byte. Schedules, the alarm
//! plan, the Missed Summary, the Nudge, the Frogs offered, the charts
//! of Tallies, the Lines of Checklists and Shopping Lists and the picks
//! of Sessions and the histories of Routines and Notes must
//! come to the same on the
//! same European wall clock, Europe/Berlin here; the calendar files of
//! Routines and Reminders must be the same bytes.

// A test may unwrap, expect, panic and index, its helpers too (#229).
#![allow(
    clippy::unwrap_used,
    clippy::expect_used,
    clippy::panic,
    clippy::indexing_slicing,
    clippy::arithmetic_side_effects,
    clippy::string_slice
)]

use std::path::{Path, PathBuf};

use base64::Engine;
use base64::engine::general_purpose::STANDARD as BASE64;
use chrono::{DateTime, Duration, NaiveDateTime, TimeZone, Utc};
use oldbrainfix_core::alarms::{WallMoment, instant_of};
use oldbrainfix_core::history::{Adherence, DoneTiming, RoutineHistory, schedule_spans};
use oldbrainfix_core::ics::routines_ics;
use oldbrainfix_core::imports::{
    EarlierImport, ImportSourceKind, MAX_FILE_BYTES, keys as import_keys,
};
use oldbrainfix_core::named_places::keys as named_place_keys;
use oldbrainfix_core::notes::keys as note_keys;
use oldbrainfix_core::nudges::QuietHours;
use oldbrainfix_core::places::keys as place_keys;
use oldbrainfix_core::question_marks::{self, SHAPES};
use oldbrainfix_core::routines::{heads_up_keys, routines_by_name};
use oldbrainfix_core::schedule::Frequency;
use oldbrainfix_core::settings::DEFAULT_ALL_DAY_FROM;
use oldbrainfix_core::signing::{entry_bytes, verify_signature};
use oldbrainfix_core::tally_units::{self, KNOWN};
use oldbrainfix_core::{
    AgendaRow, Alarms, Attachment, Blob, CaptureContext, CapturedDetail, Checklist, Checklists,
    ClockTime, Conflict, Day, Frog, Frogs, ImportFile, ImportSummary, Importance, Imports,
    ListOnAgenda, Note, Notes, NotesGo, Occurrence, PersonFilter, Places, Reappear, ReappearUnit,
    Recurrence, RepeatKind, Routine, RoutineOccurrence, Routines, STARTER_SET, Schedule, Search,
    Section, SessionRule, Sessions, ShoppingAgendaRow, ShoppingList, ShoppingLists,
    ShoppingOnAgenda, SigningKey, SimpleRepeat, Store, Tallies, Tally, TallyEntry, TallyPeriod,
    TallyRule, UnitSystem, WireEntry, Wordless, dart_iso, parse_time,
};
use serde_json::{Value, json};
use std::collections::{BTreeMap, HashSet};

type TestResult = Result<(), Box<dyn std::error::Error>>;

const SCENARIOS: [&str; 54] = [
    "account-categories",
    "account-statements",
    "accounts",
    "added-grammars",
    "area-order",
    "area-order-shown",
    "attachments",
    "boxes",
    "calendar-files",
    "checklist-agenda",
    "checklist-routines",
    "checklists",
    "done-trash",
    "edits",
    "favourites",
    "features",
    "formats",
    "frogs",
    "grooming",
    "help",
    "help-aliases",
    "hidden-from-ai",
    "history",
    "import",
    "import-formats",
    "keep",
    "list-switch",
    "markdown",
    "markers",
    "media",
    "merge-kinds",
    "not-today",
    "notes",
    "own-sounds",
    "parts",
    "passwords",
    "person-cards",
    "person-join",
    "persons",
    "place-merge",
    "places",
    "quiet-day",
    "relations",
    "rings",
    "routine-pauses",
    "routines",
    "sections",
    "session-legacy",
    "session-swap",
    "sessions",
    "shopping-lists",
    "tallies",
    "topic-icons",
    "trash",
];

/// The queries every scenario's search is checked with, the generator's.
const QUERIES: [&str; 16] = [
    "",
    "sauce",
    "MILK",
    "receipt",
    "dentist",
    "x-ray",
    "müller",
    // Folded (obf-1047): without the umlaut, in upper case.
    "MULLER",
    "called",
    "loop",
    " e ",
    "heading",
    "format",
    "**",
    "milk #code",
    "4711",
];

/// A text in a format this version does not know, as the generator's
/// `_future` stores it.
const FUTURE: &str = r##"{"format":"x-future","text":"# Heading\n**bold** \u00fc","x":1}"##;

/// Texts by the version of their structure, as the generator's
/// `_versioned` stores them.
const VERSIONED: [&str; 5] = [
    r#"{"format":"plain","text":"Version one written out","v":1}"#,
    r##"{"format":"x-future","text":"# Version one","v":1}"##,
    r#"{"format":"plain","text":"Version two","v":2,"x":1}"#,
    r#"{"format":"plain","v":2}"#,
    r#"{"format":"plain","text":"Odd version","v":"1"}"#,
];

fn fixtures() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../fixtures")
}

#[test]
fn every_scenario_the_dart_core_wrote_is_checked() -> TestResult {
    let mut written = Vec::new();
    for dir in std::fs::read_dir(fixtures())? {
        let dir = dir?.path();
        if dir.join("log.jsonl").is_file() {
            written.push(dir.file_name().map(|n| n.to_string_lossy().into_owned()));
        }
    }
    written.sort();
    let checked: Vec<_> = SCENARIOS.iter().map(|s| Some(s.to_string())).collect();
    assert_eq!(written, checked);
    Ok(())
}

fn read_json(path: &Path) -> Result<Value, Box<dyn std::error::Error>> {
    Ok(serde_json::from_str(&std::fs::read_to_string(path)?)?)
}

/// The writer's key: seed bytes 1 to 32.
/// The own Profile's settings of `store`, as the generator writes them.
fn profile_settings(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    Ok(Value::Object(
        store
            .local_settings_with_prefix("profile")?
            .into_iter()
            .map(|(k, v)| (k, json!(v)))
            .collect(),
    ))
}

/// The backup key `store` holds, with its sealed copy and version, and
/// its AXT key (ADR 0084), as the Dart core's fixtures list them.
fn backup_settings(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let mut out = Vec::new();
    for key in [
        oldbrainfix_core::axt::AXT_KEY_SETTING,
        "backup:key",
        "backup:pass",
        "backup:version",
    ] {
        if let Some(value) = store.local_setting(key)? {
            out.push(json!([key, value]));
        }
    }
    Ok(Value::Array(out))
}

fn writer_key() -> SigningKey {
    let mut seed = [0u8; 32];
    for (i, b) in seed.iter_mut().enumerate() {
        *b = i as u8 + 1;
    }
    SigningKey::from_seed(seed)
}

fn log(scenario: &str) -> Result<Vec<WireEntry>, Box<dyn std::error::Error>> {
    let text = std::fs::read_to_string(fixtures().join(scenario).join("log.jsonl"))?;
    let mut entries = Vec::new();
    for line in text.lines().filter(|l| !l.is_empty()) {
        entries.push(serde_json::from_str(line)?);
    }
    Ok(entries)
}

/// A store holding the scenario's log, its clock held at `now`.
fn load(scenario: &str, now: &str) -> Result<Store, Box<dyn std::error::Error>> {
    let now = parse_time(now)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
    for entry in log(scenario)? {
        store.insert(&entry)?;
    }
    // The help Notes are made only once the own Profile exists, so the
    // generator's store held Ada's.
    if scenario == "help" {
        oldbrainfix_core::OwnProfile::new(&store).apply_defaults("Ada", None)?;
    }
    // And the `help-aliases` one held the phone's, taken over (obf-1222).
    if scenario == "help-aliases" {
        let own = oldbrainfix_core::OwnProfile::new(&store);
        let joiner = joiner_key().public_key();
        own.apply_defaults("Ada", None)?;
        own.take(None, &joiner)?;
        let profile = read_json(&fixtures().join(scenario).join("profile.json"))?;
        own.take(Some(&profile), &joiner)?;
    }
    Ok(store)
}

fn note_json(note: &Note) -> Value {
    let mut out = json!({
        "id": note.id,
        "text": note.text,
        "textFormat": note.text_format,
        "textVersion": note.text_version,
        "textEditable": note.text_editable,
        "captured": dart_iso(note.captured),
        "context": context_json(&note.context),
        "place": note.place,
        "importance": note.importance.name(),
        "trashed": note.trashed.map(dart_iso),
        "mergedInto": note.merged_into,
        "spawned": note.spawned,
        "photos": note.photos,
        "recordings": note.recordings,
        "transcripts": note.transcripts,
        "photoTexts": note.photo_texts,
        "removedPhotos": note.removed_photos,
        "removedRecordings": note.removed_recordings,
        "removedTranscripts": note.removed_transcripts,
        "removedPhotoTexts": note.removed_photo_texts,
    });
    // Only while it shows no words, where it means something
    // (obf-1395), as the generator; in its place there.
    let wordless = note.shown_name().is_empty();
    if let Some(all) = out.as_object_mut() {
        if wordless {
            all.insert("wordless".into(), json!(note.wordless().name()));
        }
        all.extend(files_json(
            &note.attachments,
            &note.attachment_texts,
            &note.removed_attachments,
            &note.removed_attachment_texts,
        ));
        if !note.attachments.is_empty() {
            all.insert(
                "aloneFile".into(),
                json!(note.alone_file().map(|a| a.hash.clone())),
            );
        }
        if wordless && note.wordless() == Wordless::File {
            all.insert("wordlessName".into(), json!(note.wordless_name()));
        }
    }
    out
}

/// The attached files of a Note or Section in the shape of the
/// generator's `_files`: only when it has any.
fn files_json(
    files: &[Attachment],
    texts: &BTreeMap<String, String>,
    removed: &[Attachment],
    removed_texts: &[String],
) -> serde_json::Map<String, Value> {
    let mut out = serde_json::Map::new();
    if files.is_empty() && texts.is_empty() && removed.is_empty() && removed_texts.is_empty() {
        return out;
    }
    out.insert(
        "attachments".into(),
        json!(files.iter().map(attachment_json).collect::<Vec<_>>()),
    );
    out.insert("attachmentTexts".into(), json!(texts));
    out.insert(
        "removedAttachments".into(),
        json!(removed.iter().map(attachment_json).collect::<Vec<_>>()),
    );
    out.insert("removedAttachmentTexts".into(), json!(removed_texts));
    out
}

/// An attached file in the shape of the generator's `_attachment`.
fn attachment_json(a: &Attachment) -> Value {
    json!({
        "hash": a.hash,
        "name": a.name,
        "type": a.media_type,
        "size": a.size,
        "pages": a.pages,
        "computer": a.computer,
        "kind": a.kind().name(),
    })
}

/// What a Note hands to another app in the shape of the generator's
/// `_share`: its attached files (obf-1402) only when it has any.
fn share_json(share: &oldbrainfix_core::share::NoteShare) -> Value {
    let mut out = json!({
        "html": share.html,
        "photos": share.photos,
        "recordings": share.recordings,
        "text": share.text,
    });
    if let Some(all) = out.as_object_mut()
        && !share.attachments.is_empty()
    {
        all.insert(
            "attachments".into(),
            json!(
                share
                    .attachments
                    .iter()
                    .map(attachment_json)
                    .collect::<Vec<_>>()
            ),
        );
    }
    out
}

/// A Capture Context in the shape of the generator's `_context`.
fn context_json(context: &CaptureContext) -> Value {
    json!({
        "location": context.location.map(|at| json!([at.latitude(), at.longitude()])),
        "namedPlace": context.named_place.as_ref().map(|place| json!({
            "id": place.id,
            "name": place.name,
            "centre": [place.centre.latitude(), place.centre.longitude()],
            "radius": place.radius,
        })),
        "sourceApp": context.source_app.as_ref().map(|app| json!({
            "package": app.package,
            "label": app.label,
            "name": app.name(),
        })),
        "calendarEvents": context.calendar_events,
        "bluetoothDevices": context.bluetooth_devices,
        "hasMore": context.has_more(),
    })
}

fn section_json(section: &Section) -> Value {
    let mut out = json!({
        "id": section.id,
        "noteId": section.note_id,
        "text": section.text,
        "textFormat": section.text_format,
        "textVersion": section.text_version,
        "textEditable": section.text_editable,
        "captured": dart_iso(section.captured),
        "context": context_json(&section.context),
        "photos": section.photos,
        "recordings": section.recordings,
        "transcripts": section.transcripts,
        "photoTexts": section.photo_texts,
        "removedPhotos": section.removed_photos,
        "removedRecordings": section.removed_recordings,
        "removedTranscripts": section.removed_transcripts,
        "removedPhotoTexts": section.removed_photo_texts,
        "modified": section.modified.map(dart_iso),
        "editedBy": section.edited_by.as_ref().map(|by| json!({"id": by.id, "name": by.name})),
    });
    if let Some(all) = out.as_object_mut() {
        all.extend(files_json(
            &section.attachments,
            &section.attachment_texts,
            &section.removed_attachments,
            &section.removed_attachment_texts,
        ));
    }
    out
}

fn blobs_json(list: &[Blob]) -> Value {
    json!(
        list.iter()
            .map(|b| json!({"noteId": b.note_id, "hash": b.hash}))
            .collect::<Vec<_>>()
    )
}

/// What this core reads, in the shape of the Dart core's `expected.json`.
fn read(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let notes = Notes::new(store);
    let places = Places::new(store);
    let mut note_ids = store.entities_of_type("note")?;
    note_ids.sort();
    let all = notes.all()?;
    let trashed = notes.trashed()?;
    let mut areas = Vec::new();
    let mut inside = serde_json::Map::new();
    let mut within = serde_json::Map::new();
    let search = Search::new(store);
    let found = |query: &str, place: Option<&str>| -> Result<Value, Box<dyn std::error::Error>> {
        let ids: Vec<String> = search
            .notes(query, place)?
            .into_iter()
            .map(|n| n.id)
            .collect();
        Ok(json!(ids))
    };
    for area in places.areas()? {
        let topics = places.topics(&area.id)?;
        let ids = |place: &str| -> Result<Value, Box<dyn std::error::Error>> {
            Ok(json!(
                notes
                    .inside(place)?
                    .iter()
                    .map(|n| n.id.clone())
                    .collect::<Vec<_>>()
            ))
        };
        inside.insert(area.id.clone(), ids(&area.id)?);
        within.insert(area.id.clone(), found("e", Some(&area.id))?);
        for topic in &topics {
            inside.insert(topic.id.clone(), ids(&topic.id)?);
            within.insert(topic.id.clone(), found("e", Some(&topic.id))?);
        }
        areas.push(json!({
            "id": area.id,
            "name": area.name,
            "starter": area.starter,
            "colour": area.colour,
            "icon": area.icon,
            "topics": topics.iter().map(|t| {
                let mut topic = json!({
                    "id": t.id,
                    "areaId": t.area_id,
                    "name": t.name,
                    "starter": t.starter,
                });
                // Only where one is set (obf-1156), as the generator.
                if let (Some(icon), Some(fields)) = (&t.icon, topic.as_object_mut()) {
                    fields.insert("icon".into(), json!(icon));
                }
                topic
            }).collect::<Vec<_>>(),
        }));
    }
    let mut every = Vec::new();
    let mut removable = serde_json::Map::new();
    for id in &note_ids {
        if let Some(note) = notes.by_id(id)? {
            every.push(note_json(&note));
            let mut refs = Vec::new();
            for hash in &note.photos {
                if notes.may_remove_photo(id, hash)? {
                    refs.push(format!("photo/{hash}"));
                }
            }
            for hash in &note.recordings {
                if notes.may_remove_recording(id, hash)? {
                    refs.push(format!("audio/{hash}"));
                }
            }
            for a in &note.attachments {
                if notes.may_remove_attachment(id, &a.hash)? {
                    refs.push(format!("file/{}", a.hash));
                }
            }
            if !refs.is_empty() {
                removable.insert(id.clone(), json!(refs));
            }
        }
    }
    let mut sections = serde_json::Map::new();
    let listed: Vec<String> = all
        .iter()
        .chain(trashed.iter())
        .map(|n| n.id.clone())
        .collect();
    // The one-pass read of a list gives what each Note's own read does.
    let read = notes.sections_of(&listed)?;
    for id in &listed {
        let list: Vec<Value> = notes.sections(id)?.iter().map(section_json).collect();
        let at_once: Vec<Value> = read
            .get(id)
            .into_iter()
            .flatten()
            .map(section_json)
            .collect();
        assert_eq!(at_once, list, "sections_of {id}");
        sections.insert(id.clone(), json!(list));
    }
    let mut shares = serde_json::Map::new();
    for note in all.iter().chain(trashed.iter()) {
        let share = oldbrainfix_core::share::note_share(note, &notes.sections(&note.id)?, dart_iso);
        shares.insert(note.id.clone(), share_json(&share));
    }
    let ids = |list: &[Note]| list.iter().map(|n| n.id.clone()).collect::<Vec<_>>();
    let mut searched = serde_json::Map::new();
    for query in QUERIES {
        searched.insert(query.to_string(), found(query, None)?);
    }
    let mut findings = serde_json::Map::new();
    for query in FINDING_QUERIES {
        let mut of = serde_json::Map::new();
        for note in Search::new(store).notes(query, None)? {
            let sections = notes.sections(&note.id)?;
            of.insert(note.id.clone(), findings_json(&note, &sections, query));
        }
        findings.insert(query.to_string(), Value::Object(of));
    }
    Ok(json!({
        "now": dart_iso(store.now()),
        "device": store.device_id()?,
        "areas": areas,
        "notes": every,
        "all": ids(&all),
        "unsorted": ids(&notes.unsorted()?),
        "trashed": ids(&trashed),
        "inside": inside,
        "sections": sections,
        "untranscribed": blobs_json(&notes.untranscribed()?),
        "unreadPhotos": blobs_json(&notes.unread_photos()?),
        "removable": removable,
        "shares": shares,
        "search": searched,
        "searchWithin": within,
        "findings": findings,
        "conflicts": conflicts_json(&store.conflicts()?),
    }))
}

/// The queries whose places in each Note found are read (obf-1047), the
/// generator's.
const FINDING_QUERIES: [&str; 7] = [
    "MULLER", "dentist", "receipt", "called", "loop", "lease", "rent due",
];

/// The places of `query` in `note` and its `sections` in the shape of
/// the generator's `_findingsOf`, offsets in code points.
fn findings_json(note: &Note, sections: &[oldbrainfix_core::notes::Section], query: &str) -> Value {
    use oldbrainfix_core::findings::{FindingPart, of_note};
    let points = |of: &str, at: usize| of.get(..at).map(|t| t.chars().count());
    let found: Vec<Value> = of_note(note, query, sections)
        .iter()
        .map(|f| {
            let section = sections.iter().find(|s| Some(&s.id) == f.section.as_ref());
            let pick =
                |own: &std::collections::BTreeMap<String, String>,
                 of_section: Option<&std::collections::BTreeMap<String, String>>| {
                    of_section
                        .unwrap_or(own)
                        .get(&f.key)
                        .cloned()
                        .unwrap_or_default()
                };
            let text = match f.part {
                FindingPart::Text => section.map_or_else(|| note.shown_text(), |s| s.shown_text()),
                FindingPart::Transcript => pick(&note.transcripts, section.map(|s| &s.transcripts)),
                FindingPart::PhotoText => pick(&note.photo_texts, section.map(|s| &s.photo_texts)),
                FindingPart::AttachmentText => {
                    pick(&note.attachment_texts, section.map(|s| &s.attachment_texts))
                }
                FindingPart::FileName => section
                    .map_or(&note.attachments, |s| &s.attachments)
                    .iter()
                    .find(|a| a.hash == f.key)
                    .map(|a| a.name.clone())
                    .unwrap_or_default(),
            };
            json!({
                "cell": f.cell.map(|cell| json!({
                    "column": cell.column,
                    "row": cell.row,
                    "table": cell.table,
                    "tableStart": points(&text, cell.table_start),
                })),
                "context": f.context,
                "contextEnd": points(&f.context, f.context_end),
                "contextStart": points(&f.context, f.context_start),
                "end": points(&text, f.end),
                "key": f.key,
                "line": f.line,
                "part": f.part.name(),
                "section": f.section,
                "start": points(&text, f.start),
            })
        })
        .collect();
    Value::Array(found)
}

/// Conflicts in the shape of the generator's `_conflicts`.
fn conflicts_json(conflicts: &[Conflict]) -> Value {
    json!(
        conflicts
            .iter()
            .map(|c| json!({
                "entity": c.entity,
                "unit": c.unit,
                "type": c.entity_type,
                "resolvable": c.resolvable(),
                "versions": c.versions.iter().map(|v| json!({
                    "entry": v.entry.id(),
                    "device": v.entry.device,
                    "recorded": dart_iso(v.entry.recorded_at),
                    "values": v.values.iter().map(|(k, val)| (k.clone(), json!(val))).collect::<serde_json::Map<String, Value>>(),
                })).collect::<Vec<_>>(),
            }))
            .collect::<Vec<_>>()
    )
}

#[test]
fn every_scenario_reads_as_the_dart_core_reads_it() -> TestResult {
    for scenario in SCENARIOS {
        let expected = read_json(&fixtures().join(scenario).join("expected.json"))?;
        let now = expected["now"].as_str().ok_or("expected.json names now")?;
        let store = load(scenario, now)?;
        let actual = read(&store)?;
        assert_eq!(actual, expected, "{scenario}");
    }
    Ok(())
}

/// The items of a Pack's tree in the shape of the generator's
/// `_packItems`.
fn pack_items(items: &[oldbrainfix_core::PackItem]) -> Value {
    json!(
        items
            .iter()
            .map(|i| json!({
                "key": i.key,
                "kind": i.kind.name(),
                "size": i.size,
                "children": pack_items(&i.children),
            }))
            .collect::<Vec<_>>()
    )
}

#[test]
fn attached_files_wait_are_found_and_go_in_a_pack_as_the_dart_core_has_them() -> TestResult {
    let dir = fixtures().join("attachments");
    let now = read_json(&dir.join("expected.json"))?["now"]
        .as_str()
        .ok_or("now")?
        .to_string();
    let store = load("attachments", &now)?;
    for (hash, bytes) in files(&dir.join("files"))? {
        assert!(store.put_blob("file", &hash, &bytes)?, "{hash}");
    }
    let notes = Notes::new(&store);
    let expected = read_json(&dir.join("attachments.json"))?;
    let mut search = serde_json::Map::new();
    for query in expected["search"].as_object().ok_or("search")?.keys() {
        let ids: Vec<String> = Search::new(&store)
            .notes(query, None)?
            .into_iter()
            .map(|n| n.id)
            .collect();
        search.insert(query.clone(), json!(ids));
    }
    let area = Places::new(&store).areas()?[0].id.clone();
    let pack = store.pack_of(&area, &std::collections::HashSet::new())?;
    let sorted = |ticks: oldbrainfix_core::PackTicks| ticks.into_iter().collect::<Vec<_>>();
    let actual = json!({
        "unreadPhone": blobs_json(&notes.unread_attachments(false)?),
        "unreadComputer": blobs_json(&notes.unread_attachments(true)?),
        "uncountedPdfs": blobs_json(&notes.uncounted_pdfs()?),
        "search": search,
        "missing": store.missing_blobs()?,
        "tree": pack_items(&pack.tree()),
        "all": sorted(pack.all_keys()),
        "start": sorted(pack.export_ticks()),
        "size": pack.size(&pack.all_keys()),
    });
    assert_eq!(actual, expected);
    // The same Pack, byte for byte, and the Dart core's opens alike.
    let theirs = std::fs::read(dir.join("pack.obfpack"))?;
    assert_eq!(store.write_pack(&pack, &pack.all_keys(), false)?, theirs);
    let opened = store.open_pack(&theirs)?.map_err(|e| e.name())?;
    assert_eq!(pack_items(&opened.pack.tree()), expected["tree"]);
    Ok(())
}

#[test]
fn rich_pastes_read_as_the_dart_core_reads_them() -> TestResult {
    // obf-1174: the HTML of a clipboard as Markdown, character for
    // character.
    let expected = read_json(&fixtures().join("html_markdown.json"))?;
    for case in expected.as_array().ok_or("cases")? {
        let html = case["html"].as_str().ok_or("html")?;
        let text = case["text"].as_str().ok_or("text")?;
        let markdown = oldbrainfix_core::file_text::pasted_markdown(html, text);
        assert_eq!(json!(markdown), case["markdown"], "{html}");
    }
    Ok(())
}

#[test]
fn attached_files_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::file_text::{self, FileKind, FileReading};
    use oldbrainfix_core::notes::{clean_name, clean_type};
    let expected = read_json(&fixtures().join("file_texts.json"))?;
    let kind_of = |name: &str| -> FileKind {
        [
            FileKind::Pdf,
            FileKind::Docx,
            FileKind::Xlsx,
            FileKind::Odt,
            FileKind::Ods,
            FileKind::Text,
            FileKind::Other,
        ]
        .into_iter()
        .find(|k| k.name() == name)
        .unwrap_or(FileKind::Other)
    };
    for file in expected["files"].as_array().ok_or("files")? {
        let name = file["name"].as_str().ok_or("name")?;
        let kind = file_text::kind_of(name, file["type"].as_str().ok_or("type")?);
        assert_eq!(kind.name(), file["kind"], "{name}");
        let bytes = BASE64.decode(file["bytes"].as_str().ok_or("bytes")?)?;
        let read = match file_text::read(kind, &bytes) {
            FileReading::Text(text) => json!({"text": text}),
            FileReading::Pdf => json!("pdf"),
            FileReading::Nothing => json!("nothing"),
        };
        assert_eq!(read, file["read"], "{name}");
    }
    for k in expected["kinds"].as_array().ok_or("kinds")? {
        let name = k["name"].as_str().ok_or("name")?;
        let kind = file_text::kind_of(name, k["type"].as_str().ok_or("type")?);
        assert_eq!(kind.name(), k["kind"], "{name}");
        assert_eq!(file_text::media_type_of(name), k["mediaType"], "{name}");
        assert_eq!(json!(kind.gives_markdown()), k["markdown"], "{name}");
    }
    for v in expected["values"].as_array().ok_or("values")? {
        let value = v["value"].as_str().ok_or("value")?;
        let read = Attachment::read(&"a".repeat(64), value);
        assert_eq!(attachment_json(&read), v["read"], "{value}");
    }
    for n in expected["names"].as_array().ok_or("names")? {
        assert_eq!(clean_name(n["name"].as_str().ok_or("name")?), n["kept"]);
    }
    for t in expected["types"].as_array().ok_or("types")? {
        assert_eq!(clean_type(t["type"].as_str().ok_or("type")?), t["kept"]);
    }
    for c in expected["computer"].as_array().ok_or("computer")? {
        let reads = file_text::computer_reads(
            kind_of(c["kind"].as_str().ok_or("kind")?),
            c["size"].as_u64().ok_or("size")?,
            c["pages"].as_u64(),
        );
        assert_eq!(json!(reads), c["reads"], "{c}");
    }
    for t in expected["tidy"].as_array().ok_or("tidy")? {
        assert_eq!(
            file_text::tidy(t["text"].as_str().ok_or("text")?),
            t["kept"]
        );
    }
    for p in expected["pages"].as_array().ok_or("pages")? {
        let pages: Vec<String> = serde_json::from_value(p["pages"].clone())?;
        assert_eq!(file_text::join_pages(&pages), p["joined"]);
    }
    for b in expected["blocks"].as_array().ok_or("blocks")? {
        let (format, text) = (
            b["format"].as_str().ok_or("format")?,
            b["text"].as_str().ok_or("text")?,
        );
        assert_eq!(
            oldbrainfix_core::extracted_text::markdown_block(format, text),
            b["block"],
            "{format} {text:?}"
        );
    }
    for o in expected["offers"].as_array().ok_or("offers")? {
        let (format, text) = (
            o["format"].as_str().ok_or("format")?,
            o["text"].as_str().ok_or("text")?,
        );
        assert_eq!(
            json!(oldbrainfix_core::extracted_text::offers_formatting(
                format, text
            )),
            o["offers"],
            "{format} {text:?}"
        );
    }
    Ok(())
}

#[test]
fn every_logged_entry_verifies_and_signs_the_same_here() -> TestResult {
    let key = writer_key();
    for scenario in SCENARIOS {
        for e in log(scenario)? {
            let bytes = entry_bytes(
                &e.device,
                e.dseq,
                &e.entity,
                &e.field,
                e.value.as_deref(),
                &e.date,
                &e.author,
                &e.recorded,
                e.ctx.as_deref(),
            );
            assert!(
                verify_signature(&key.public_key(), &bytes, e.sig.as_deref()),
                "{scenario} {}:{}",
                e.device,
                e.dseq
            );
            assert_eq!(Some(key.sign(&bytes)), e.sig, "{scenario} {}", e.dseq);
        }
    }
    Ok(())
}

#[test]
fn awkward_text_signs_to_the_same_bytes_and_signature() -> TestResult {
    let fixture = read_json(&fixtures().join("signing.json"))?;
    let key = SigningKey::from_seed_hex(fixture["seed"].as_str().ok_or("seed")?)?;
    assert_eq!(
        BASE64.encode(key.public_key()),
        fixture["publicKey"].as_str().ok_or("publicKey")?
    );
    assert_eq!(
        oldbrainfix_core::signing::device_id_from_key(&key.public_key()),
        fixture["device"].as_str().ok_or("device")?
    );
    assert_eq!(key.code(), fixture["code"].as_str().ok_or("code")?);
    let entries = fixture["entries"].as_array().ok_or("entries")?;
    assert_eq!(entries.len(), 4);
    for e in entries {
        let s = |k: &str| e[k].as_str().ok_or(format!("{k} is text"));
        let bytes = entry_bytes(
            s("device")?,
            e["dseq"].as_i64().ok_or("dseq")?,
            s("entity")?,
            s("field")?,
            e["value"].as_str(),
            s("date")?,
            s("author")?,
            s("recorded")?,
            e["ctx"].as_str(),
        );
        assert_eq!(BASE64.encode(&bytes), s("bytes")?);
        assert_eq!(key.sign(&bytes), s("sig")?);
    }
    Ok(())
}

#[test]
fn an_entry_appended_here_signs_as_the_dart_core_would() -> TestResult {
    // The Dart core's first entry of the `notes` scenario, written again
    // by this core under the same key, clock and author.
    let first = log("notes")?.into_iter().next().ok_or("an entry")?;
    let recorded = parse_time(&first.recorded)?;
    let date = parse_time(&first.date)?;
    let store = Store::in_memory(Box::new(move || recorded), || Ok(writer_key()))?;
    store.set_local_setting("author", &first.author)?;
    let mine = store.append(
        &first.entity,
        &first.field,
        first.value.as_deref(),
        Some(date),
    )?;
    assert_eq!(mine.wire(), first);
    Ok(())
}

#[test]
fn the_store_has_the_dart_core_tables() -> TestResult {
    let dir = tempfile::tempdir()?;
    let path = dir.path().join("oldbrainfix.db");
    drop(Store::open(
        &path,
        Box::new(chrono::Utc::now),
        SigningKey::generate,
    )?);
    let db = rusqlite::Connection::open(&path)?;
    let mut stmt = db.prepare(
        "SELECT sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_%' ORDER BY name",
    )?;
    let rows = stmt.query_map([], |r| r.get::<_, String>(0))?;
    let mut ours = String::new();
    for row in rows {
        ours.push_str(&row?);
        ours.push_str(";\n");
    }
    // And the version both record (ADR 0034).
    let version: i64 = db.query_row("PRAGMA user_version", [], |r| r.get(0))?;
    ours.push_str(&format!("PRAGMA user_version = {version};\n"));
    let theirs = std::fs::read_to_string(fixtures().join("schema.sql"))?;
    let squash = |s: &str| s.split_whitespace().collect::<Vec<_>>().join(" ");
    assert_eq!(squash(&ours), squash(&theirs));
    Ok(())
}

#[test]
fn the_icon_keys_are_the_dart_cores_in_its_groups() -> TestResult {
    let fixture = read_json(&fixtures().join("area_icons.json"))?;
    let theirs: Vec<Vec<String>> = serde_json::from_value(fixture["groups"].clone())?;
    let ours: Vec<Vec<String>> = oldbrainfix_core::AREA_ICON_GROUPS
        .iter()
        .map(|(_, g)| g.iter().map(|k| k.to_string()).collect())
        .collect();
    assert_eq!(ours, theirs);
    let themes: Vec<String> = serde_json::from_value(fixture["themes"].clone())?;
    let named: Vec<&str> = oldbrainfix_core::AREA_ICON_GROUPS
        .iter()
        .map(|(theme, _)| *theme)
        .collect();
    assert_eq!(named, themes);
    Ok(())
}

#[test]
fn an_emoji_is_read_as_the_dart_core_reads_it() -> TestResult {
    let fixture = read_json(&fixtures().join("area_emoji.json"))?;
    let texts = fixture.as_object().ok_or("texts")?;
    assert!(texts.len() > 30);
    for (text, theirs) in texts {
        let ours = oldbrainfix_core::area_emoji(text);
        assert_eq!(ours.as_deref(), theirs.as_str(), "{text:?}");
    }
    Ok(())
}

#[test]
fn the_question_marks_lie_where_the_dart_core_puts_them() -> TestResult {
    let fixture = read_json(&fixtures().join("question_marks.json"))?;
    let shapes = fixture["shapes"].as_array().ok_or("shapes")?;
    assert_eq!(shapes.len(), SHAPES.len());
    for (shape, theirs) in SHAPES.iter().zip(shapes) {
        let strokes: Vec<Vec<f64>> = serde_json::from_value(theirs["strokes"].clone())?;
        let ours: Vec<Vec<f64>> = shape.strokes.iter().map(|s| s.to_vec()).collect();
        assert_eq!(ours, strokes);
        let dot: Option<[f64; 3]> = serde_json::from_value(theirs["dot"].clone())?;
        assert_eq!(shape.dot, dot);
        assert_eq!(Some(shape.weight), theirs["weight"].as_f64());
    }
    let seed = fixture["seed"].as_u64().ok_or("seed")?;
    assert_eq!(seed, u64::from(question_marks::SEED));
    let region: Vec<f64> = serde_json::from_value(fixture["region"].clone())?;
    let [left, top, right, bottom] = region[..] else {
        return Err("a region of four numbers".into());
    };
    let check = |marks: Vec<question_marks::QuestionMark>, theirs: &Value| -> TestResult {
        let theirs = theirs.as_array().ok_or("marks")?;
        assert_eq!(marks.len(), theirs.len());
        for (m, t) in marks.iter().zip(theirs) {
            assert_eq!(Some(m.shape as u64), t["shape"].as_u64());
            assert_eq!(Some(m.x), t["x"].as_f64());
            assert_eq!(Some(m.y), t["y"].as_f64());
            assert_eq!(Some(m.size), t["size"].as_f64());
            assert_eq!(Some(m.rotation), t["rotation"].as_f64());
        }
        Ok(())
    };
    check(
        question_marks::question_marks_in(left, top, right, bottom, question_marks::SEED),
        &fixture["marks"],
    )?;
    check(
        question_marks::question_marks_in(0.0, 0.0, 300.0, 300.0, 1),
        &fixture["otherSeed"],
    )?;
    Ok(())
}

#[test]
fn the_workspace_version_is_the_pubspec_version() -> TestResult {
    let pubspec = std::fs::read_to_string(
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../pubspec.yaml"),
    )?;
    let version = pubspec
        .lines()
        .find_map(|l| l.strip_prefix("version: "))
        .and_then(|v| v.split('+').next())
        .ok_or("pubspec.yaml names a version")?;
    assert_eq!(version.trim(), env!("CARGO_PKG_VERSION"));
    Ok(())
}

// ------------------------------------------------- writing the scenarios

thread_local! {
    /// How far the scenario being written moved the writer's clock on, in
    /// seconds, as the generator's scenarios move `_tick`.
    static JUMPED: std::cell::Cell<i64> = const { std::cell::Cell::new(0) };
}

/// Moves the writer's clock on by `by`.
fn jump(by: Duration) {
    JUMPED.with(|j| j.set(j.get() + by.num_seconds()));
}

/// The generator's store: the writer key, author Ada, a clock that starts
/// at 2026-01-01 10:00 UTC and moves one second per read, on by what the
/// scenario jumps, and ids counted from 1, as `_store()` in the generator
/// makes it.
fn writer_store() -> Result<Store, Box<dyn std::error::Error>> {
    use std::sync::Arc;
    use std::sync::atomic::{AtomicI64, Ordering};
    let start = Utc
        .with_ymd_and_hms(2026, 1, 1, 10, 0, 0)
        .single()
        .ok_or("a valid start")?;
    JUMPED.with(|j| j.set(0));
    let ticks = Arc::new(AtomicI64::new(0));
    let clock = move || {
        let n = ticks.fetch_add(1, Ordering::SeqCst) + 1;
        start + Duration::seconds(n + JUMPED.with(std::cell::Cell::get))
    };
    let mut store = Store::in_memory(Box::new(clock), || Ok(writer_key()))?;
    let ids = Arc::new(AtomicI64::new(0));
    store.set_id_maker(Box::new(move || {
        Ok(format!("{:032x}", ids.fetch_add(1, Ordering::SeqCst) + 1))
    }));
    store.set_local_setting("author", "Ada")?;
    Ok(store)
}

fn utc(y: i32, m: u32, d: u32, h: u32) -> Result<DateTime<Utc>, Box<dyn std::error::Error>> {
    Ok(Utc
        .with_ymd_and_hms(y, m, d, h, 0, 0)
        .single()
        .ok_or("a valid date")?)
}

type Built = Result<(), Box<dyn std::error::Error>>;

/// Writes one scenario into a store.
type Writer = fn(&Store) -> Built;

/// The generator's `notes` scenario.
fn write_notes(store: &Store) -> Built {
    let notes = Notes::new(store);
    let a = notes.capture("Buy more sauce", None, None)?;
    notes.set_importance(&a.id, Importance::Important)?;
    let b = notes.capture("nees mor sauce", None, None)?;
    notes.edit(&b.id, "Needs more sauce")?;
    let c = notes.capture("Maybe paint the shed", None, None)?;
    notes.set_importance(&c.id, Importance::Unimportant)?;
    notes.set_importance(&c.id, Importance::Normal)?;
    notes.set_importance(&c.id, Importance::Unimportant)?;
    let d = notes.capture("First text", None, None)?;
    store.append(
        &d.id,
        note_keys::TEXT,
        Some("Dated back"),
        Some(utc(2025, 12, 31, 0)?),
    )?;
    let e = notes.capture("Sub-millisecond", None, None)?;
    store.append(
        &e.id,
        note_keys::TEXT,
        Some("Half a millisecond later"),
        Some(utc(2026, 1, 2, 9)? + Duration::microseconds(500)),
    )?;
    store.append(
        &e.id,
        note_keys::TEXT,
        Some("Earlier, written later"),
        Some(utc(2026, 1, 2, 9)?),
    )?;
    notes.capture(
        "Quote \" backslash \\ slash / newline \n tab \t bell \u{1} umlaut ü emoji 🧠",
        None,
        None,
    )?;
    Ok(())
}

/// The generator's `sections` scenario.
fn write_sections(store: &Store) -> Built {
    let notes = Notes::new(store);
    let a = notes.capture("Dentist on Tuesday", None, None)?;
    let moved = notes.amend(&a.id, "Moved to Wednesday")?;
    let b = notes.capture("Ask about the crown", None, None)?;
    notes.amend(&b.id, "Bring the old X-ray")?;
    let c = notes.capture("Dentist number", None, None)?;
    notes.merge(&b.id, &a.id)?;
    notes.merge(&a.id, &c.id)?;
    let called = notes.amend(&c.id, "Called, all set")?;
    let x = notes.capture("Loop one", None, None)?;
    let y = notes.capture("Loop two", None, None)?;
    store.append(&y.id, note_keys::MERGED, Some(&x.id), None)?;
    store.append(&x.id, note_keys::MERGED, Some(&y.id), None)?;
    let z = notes.capture("Merged into a stranger", None, None)?;
    store.append(&z.id, note_keys::MERGED, Some("note:elsewhere"), None)?;
    // The generator's `_captureContexts`: what its Named Places, `locate`
    // and `attachContext` write, and the raw values after them.
    let named =
        |name: &str, centre: &str, radius: &str| -> Result<String, Box<dyn std::error::Error>> {
            let id = format!("namedplace:{}", store.new_id()?);
            place_entries(store, &id, name, centre, radius)?;
            Ok(id)
        };
    named("Home", "52.52,13.405", "300.0")?;
    named("Kitchen", "52.521,13.405", "30.0")?;
    let gone = named("Garden", "52.5,13.4", "50.0")?;
    store.append(&gone, named_place_keys::TYPE, None, None)?;
    place_entries(
        store,
        "namedplace:wide",
        "Everywhere",
        "52.52,13.405",
        "wide",
    )?;
    let put = |id: &str, values: &[(&str, Option<&str>)]| -> Built {
        for (field, value) in values {
            store.append(id, field, *value, None)?;
        }
        Ok(())
    };
    use note_keys::{BLUETOOTH, CALENDAR, LOCATION, SOURCE_LABEL, SOURCE_PACKAGE};
    put(
        &a.id,
        &[
            (LOCATION, Some("52.521,13.405")),
            (CALENDAR, Some(r#"["Standup","Lunch"]"#)),
            (BLUETOOTH, Some(r#"["Car kit"]"#)),
        ],
    )?;
    put(
        &moved.id,
        &[
            (LOCATION, Some("52.53,13.405")),
            (BLUETOOTH, Some(r#"["Ear buds"]"#)),
        ],
    )?;
    put(
        &b.id,
        &[
            (LOCATION, Some(" 52.52 , 13.405 ")),
            (SOURCE_PACKAGE, Some("com.whatsapp")),
            (SOURCE_LABEL, Some("WhatsApp")),
            (CALENDAR, Some(r#"["Dentist",3,null,"","Dentist"]"#)),
        ],
    )?;
    put(
        &c.id,
        &[
            (LOCATION, Some("somewhere")),
            (CALENDAR, Some("not json")),
            (BLUETOOTH, Some(r#"{"name":"Car kit"}"#)),
            (SOURCE_PACKAGE, Some("")),
            (SOURCE_LABEL, Some("Ghost")),
        ],
    )?;
    put(
        &called.id,
        &[
            (LOCATION, Some("91,0")),
            (SOURCE_LABEL, Some("Label alone")),
            (BLUETOOTH, Some(r#""Car kit""#)),
        ],
    )?;
    put(
        &x.id,
        &[
            (LOCATION, Some("52.52,13.405,0")),
            (SOURCE_PACKAGE, Some("org.example.notes")),
            (CALENDAR, Some("[]")),
        ],
    )?;
    put(
        &y.id,
        &[
            (LOCATION, Some("+52.521,13.405e0")),
            (CALENDAR, Some(r#"["Late"]"#)),
            (CALENDAR, None),
        ],
    )?;
    put(
        &z.id,
        &[
            (LOCATION, Some("52.5,13.4")),
            (SOURCE_PACKAGE, Some("com.example.mail")),
            (SOURCE_LABEL, Some("  ")),
        ],
    )?;
    notes.edit_section(&moved.id, "Moved to Thursday")?;
    Ok(())
}

/// The entries of a Named Place, as the Dart core's `NamedPlaces.add`
/// writes them.
fn place_entries(store: &Store, id: &str, name: &str, centre: &str, radius: &str) -> Built {
    use named_place_keys::{CENTRE, NAME, RADIUS, TYPE, TYPE_NAMED_PLACE};
    store.batch(|| {
        store.append(id, TYPE, Some(TYPE_NAMED_PLACE), None)?;
        store.append(id, NAME, Some(name), None)?;
        store.append(id, CENTRE, Some(centre), None)?;
        store.append(id, RADIUS, Some(radius), None)?;
        Ok(())
    })?;
    Ok(())
}

/// The generator's `formats` scenario.
fn write_formats(store: &Store) -> Built {
    let notes = Notes::new(store);
    let a = notes.capture("Plain milk", None, None)?;
    notes.edit(&a.id, "Plain oat milk")?;
    let b = notes.capture("Before the format", None, None)?;
    store.append(
        &b.id,
        note_keys::TEXT,
        Some("Written before the format"),
        None,
    )?;
    store.append(&b.id, note_keys::TEXT, Some(r#"{"format":"plain"}"#), None)?;
    let f = notes.capture("Formatted later", None, None)?;
    store.append(&f.id, note_keys::TEXT, Some(FUTURE), None)?;
    let s = notes.amend(&f.id, "Amended here")?;
    store.append(&s.id, note_keys::TEXT, Some(FUTURE), None)?;
    let host = notes.capture("Plain host", None, None)?;
    notes.merge(&f.id, &host.id)?;
    let g = notes.capture("Formatted, standing alone", None, None)?;
    store.append(&g.id, note_keys::TEXT, Some(FUTURE), None)?;
    for value in VERSIONED {
        let note = notes.capture("Versioned", None, None)?;
        store.append(&note.id, note_keys::TEXT, Some(value), None)?;
    }
    Ok(())
}

/// The generator's `markdown` scenario.
fn write_markdown(store: &Store) -> Built {
    use oldbrainfix_core::text_format::{MARKDOWN, PLAIN};
    let notes = Notes::new(store);
    notes.capture("Plain stars ** stay", None, None)?;
    let shop = notes.capture_as("# Shopping\n- **milk** `#code` #real", MARKDOWN, None, None)?;
    notes.edit(&shop.id, "# Shopping\n- **oat milk** `#code` #real")?;
    let call = notes.capture("Call mum", None, None)?;
    notes.edit_as(&call.id, "Call **mum**", MARKDOWN)?;
    notes.edit_as(&call.id, "Call **mum** later", PLAIN)?;
    let eggs = notes.capture("- eggs\n- ~~bread~~", None, None)?;
    notes.set_format(&eggs.id, MARKDOWN)?;
    notes.amend_as(&shop.id, "> ~~old~~ *new*", MARKDOWN)?;
    let pic = notes.add_photo(&shop.id, &photo(61))?;
    notes.set_photo_text(&shop.id, &pic, "2*3 [x] _y_")?;
    let packing = notes.capture_as("**Packing**\n- socks\n  - wool", MARKDOWN, None, None)?;
    Checklists::new(store).make(&packing.id)?;
    Checklists::new(store).to_plain(&packing.id)?;
    let table = notes.capture_as("Item | Qty\n:-|-:\n**Milk** | 2", MARKDOWN, None, None)?;
    let set = oldbrainfix_core::markdown::table::set_cell(&table.text, 0, 1, 1, "3 | 4");
    notes.edit(&table.id, &set.text)?;
    use oldbrainfix_core::text_format::CODE;
    let script = notes.capture_as("#!/bin/sh\n# ☐ no box\necho \"#tag\"", CODE, None, None)?;
    notes.edit_as(
        &script.id,
        "#!/bin/sh\n# ☐ no box\necho \"#tag **x**\"",
        MARKDOWN,
    )?;
    let pasted = notes.capture("# comment\nls -l", None, None)?;
    notes.set_format(&pasted.id, MARKDOWN)?;
    notes.set_format(&pasted.id, CODE)?;
    let back = notes.capture("int x;\nx = 1; ☐", None, None)?;
    notes.set_format(&back.id, CODE)?;
    notes.set_format(&back.id, PLAIN)?;
    Ok(())
}

/// The generator's `boxes` scenario (ADR 0035).
fn write_boxes(store: &Store) -> Built {
    use oldbrainfix_core::boxes::{Boxes, tick_field};
    use oldbrainfix_core::text_boxes::BoxState;
    use oldbrainfix_core::text_format::MARKDOWN;
    let notes = Notes::new(store);
    let boxes = Boxes::new(store);
    let trip = notes.capture(
        "Trip a☐passport\n✅\u{FE0F} tickets ❌ visa ✅\u{200D}🔥",
        None,
        None,
    )?;
    let [passport, tickets, visa] =
        <[_; 3]>::try_from(trip.boxes.clone()).map_err(|_| "three boxes")?;
    boxes.tick(&trip.id, &passport.id, BoxState::Done)?;
    boxes.tick(&trip.id, &tickets.id, BoxState::Failed)?;
    boxes.tick(&trip.id, &tickets.id, BoxState::Done)?;
    boxes.tick(&trip.id, &visa.id, BoxState::Done)?;
    store.append(
        &trip.id,
        &tick_field(&visa.id),
        Some("open"),
        Some(utc(2025, 12, 31, 0)?),
    )?;
    store.append(&trip.id, "box@", Some("done"), None)?;
    store.append(
        &trip.id,
        &format!("{}x", tick_field(&visa.id)),
        Some("failed"),
        None,
    )?;
    store.append(&trip.id, &tick_field(&passport.id), Some("Done"), None)?;
    let text = notes.by_id(&trip.id)?.ok_or("the trip")?.text;
    notes.edit(
        &trip.id,
        &format!(
            "{}\n☐ charger {}",
            &text[..visa.source_start],
            &text[passport.source_start..passport.source_end]
        ),
    )?;
    let copy = notes
        .by_id(&trip.id)?
        .and_then(|n| n.boxes.last().map(|b| b.id.clone()))
        .ok_or("the copy")?;
    boxes.tick(&trip.id, &copy, BoxState::Failed)?;
    let list = notes.capture_as(
        "- ☐ a `☐` [☐ b](https://x.org/☐)\n\n| ☐ c | d |\n| --- | --- |",
        MARKDOWN,
        None,
        None,
    )?;
    let cell = list.boxes.last().ok_or("a cell's box")?;
    boxes.tick(&list.id, &cell.id, BoxState::Done)?;
    let insurance = notes.amend(&trip.id, "☐ insurance")?;
    boxes.tick(&insurance.id, &insurance.boxes[0].id, BoxState::Failed)?;
    let shoes = notes.capture("☐ shoes", None, None)?;
    boxes.tick(&shoes.id, &shoes.boxes[0].id, BoxState::Done)?;
    notes.merge(&shoes.id, &trip.id)?;
    boxes.tick(&shoes.id, &shoes.boxes[0].id, BoxState::Open)?;
    let pic = notes.add_photo(&trip.id, &photo(62))?;
    notes.set_photo_text(&trip.id, &pic, "❌ from a photo")?;
    Ok(())
}

/// The code points of `text` before the byte offset `at`.
fn points(text: &str, at: usize) -> usize {
    text[..at].chars().count()
}

/// A tick in the shape of the generator's `_boxesOf`.
fn tick_json(t: &oldbrainfix_core::text_boxes::BoxTick) -> Value {
    json!({
        "at": dart_iso(t.at),
        "device": t.device,
        "own": t.own,
        "state": t.state.name(),
    })
}

#[test]
fn note_histories_come_to_what_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::NoteHistory;
    let mut checked = 0;
    for scenario in SCENARIOS {
        let dir = fixtures().join(scenario);
        let path = dir.join("note_history.json");
        if !path.is_file() {
            continue;
        }
        let now = read_json(&dir.join("expected.json"))?["now"]
            .as_str()
            .ok_or("expected.json names now")?
            .to_string();
        let store = load(scenario, &now)?;
        let history = NoteHistory::new(&store);
        let mut ids = store.entities_of_type(note_keys::TYPE_NOTE)?;
        ids.sort();
        let mut out = Vec::new();
        for id in ids {
            let mut changes = Vec::new();
            for c in history.of(&id)? {
                changes.push(json!({
                    "at": dart_iso(c.at),
                    "entity": c.entity,
                    "kind": c.kind.name(),
                    "before": c.before,
                    "after": c.after,
                    "format": c.format,
                    "by": c.by.as_ref().map(|p| p.name.clone()),
                    "mayUse": history.may_use(&id, &c)?,
                }));
            }
            out.push(json!({"id": id, "history": changes}));
        }
        assert_eq!(json!({ "notes": out }), read_json(&path)?, "{scenario}");
        checked += 1;
    }
    // A scenario without a Note has no History to compare.
    assert_eq!(checked, SCENARIOS.len() - WITHOUT_NOTES.len());
    Ok(())
}

/// The scenarios whose log holds no Note, so the generator writes no
/// `note_history.json` for them.
const WITHOUT_NOTES: [&str; 2] = ["account-categories", "added-grammars"];

#[test]
fn boxes_show_and_tick_as_the_dart_core_does() -> TestResult {
    for scenario in ["boxes", "import", "markdown"] {
        boxes_come_to_what_the_dart_core_says(scenario)?;
    }
    Ok(())
}

fn boxes_come_to_what_the_dart_core_says(scenario: &str) -> TestResult {
    use oldbrainfix_core::boxes::Boxes;
    use oldbrainfix_core::text_boxes::ShownBox;
    let dir = fixtures().join(scenario);
    let now = read_json(&dir.join("expected.json"))?["now"]
        .as_str()
        .ok_or("expected.json names now")?
        .to_string();
    let store = load(scenario, &now)?;
    let notes = Notes::new(&store);
    let boxes = Boxes::new(&store);
    let text = |id: &str, source: &str, shown: &str, visible: &str, list: &[ShownBox]| {
        let mut out = Vec::new();
        for b in list {
            out.push(json!({
                "id": b.id,
                "state": b.state.name(),
                "starting": b.starting.name(),
                "start": points(shown, b.start),
                "end": points(shown, b.end),
                "sourceStart": points(source, b.source_start),
                "idStart": points(source, b.id_start),
                "sourceEnd": points(source, b.source_end),
                "last": b.last.as_ref().map(tick_json),
                "history": boxes.history(id, &b.id)?.iter().map(tick_json).collect::<Vec<_>>(),
            }));
        }
        Ok::<_, Box<dyn std::error::Error>>(json!({
            "id": id,
            "text": source,
            "shown": shown,
            "visible": visible,
            "boxes": out,
        }))
    };
    let mut ids = store.entities_of_type(note_keys::TYPE_NOTE)?;
    ids.sort();
    let mut out = Vec::new();
    for id in ids {
        let Some(n) = notes.by_id(&id)? else {
            continue;
        };
        out.push(text(
            &n.id,
            &n.text,
            &n.shown_text(),
            &n.visible_text(),
            &n.boxes,
        )?);
        for s in notes.sections(&id)? {
            out.push(text(
                &s.id,
                &s.text,
                &s.shown_text(),
                &s.visible_text(),
                &s.boxes,
            )?);
        }
    }
    let expected = read_json(&dir.join("boxes.json"))?;
    assert_eq!(json!({ "notes": out }), expected);
    Ok(())
}

#[test]
fn boxes_in_texts_are_found_made_and_shown_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::text_boxes::{self, BoxState, BoxTick};
    use oldbrainfix_core::text_format::{self, MARKDOWN, PLAIN};
    let fixture = read_json(&fixtures().join("text_boxes.json"))?;
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(!cases.is_empty());
    let counted = || {
        let mut n = 0u64;
        move || {
            n += 1;
            Ok(format!("{n:032x}"))
        }
    };
    let at = utc(2026, 1, 1, 0)?;
    for case in cases {
        let text = case["text"].as_str().ok_or("a text")?;
        let plain = text_boxes::convert(text, PLAIN, counted())?;
        let markdown = text_boxes::convert(text, MARKDOWN, counted())?;
        let mut ticks = BTreeMap::new();
        for (i, b) in text_boxes::find(&plain).into_iter().enumerate() {
            if i % 2 == 1 {
                let next = BoxState::ALL
                    .iter()
                    .position(|s| *s == b.state)
                    .map_or(0, |p| (p + 1) % BoxState::ALL.len());
                ticks.insert(
                    b.id,
                    BoxTick {
                        state: BoxState::ALL[next],
                        at,
                        device: "d".into(),
                        own: true,
                    },
                );
            }
        }
        let shown = text_boxes::shown(&plain, &ticks);
        let actual = json!({
            "text": text,
            "plain": plain,
            "markdown": markdown,
            "found": text_boxes::find(text).iter().map(|b| json!({
                "id": b.id,
                "state": b.state.name(),
                "start": points(text, b.start),
                "idStart": points(text, b.id_start),
                "end": points(text, b.end),
            })).collect::<Vec<_>>(),
            "shown": shown.text,
            "boxes": shown.boxes.iter().map(|b| json!({
                "id": b.id,
                "state": b.state.name(),
                "starting": (b.state != b.starting).then(|| b.starting.name()),
                "start": points(&shown.text, b.start),
                "end": points(&shown.text, b.end),
                "sourceStart": points(&plain, b.source_start),
                "idStart": points(&plain, b.id_start),
                "sourceEnd": points(&plain, b.source_end),
            })).collect::<Vec<_>>(),
            "baked": text_boxes::baked(&plain, &ticks),
            "strip": text_boxes::strip(text),
            "visible": text_format::visible(MARKDOWN, &markdown),
        });
        assert_eq!(&actual, case, "{text:?}");
    }
    Ok(())
}

// -------------------------------------------- values of a later version

/// The generator's `markers` scenario (ADR 0034).
fn write_markers(store: &Store) -> Built {
    use oldbrainfix_core::AreaRole;
    use oldbrainfix_core::overrides;
    use oldbrainfix_core::routines::keys as routine_keys;
    use oldbrainfix_core::shared::{encode_grant, role_field};
    let notes = Notes::new(store);
    let pills = notes.capture("Take the pills", None, None)?;
    Routines::new(store).spawn(
        &pills.id,
        &schedule(Day::new(2026, 1, 1), &[at(8, 0)?], Some("FREQ=DAILY"))?,
    )?;
    let later = |id: &str, note_id: &str, fields: &[(&str, &str)]| -> Built {
        store.batch(|| {
            store.append(
                id,
                routine_keys::TYPE,
                Some(routine_keys::TYPE_ROUTINE),
                None,
            )?;
            store.append(id, routine_keys::NOTE, Some(note_id), None)?;
            for (key, value) in fields {
                store.append(id, key, Some(value), None)?;
            }
            Ok(())
        })?;
        Ok(())
    };
    later(
        "routine:later-version",
        &pills.id,
        &[
            (routine_keys::START, "2026-01-01"),
            (routine_keys::TIMES, "08:00"),
            (routine_keys::RULE, "FREQ=DAILY"),
            (routine_keys::SCHEDULE_VERSION, "2"),
        ],
    )?;
    later(
        "routine:later-times",
        &pills.id,
        &[
            (routine_keys::START, "2026-01-01"),
            (routine_keys::TIMES, "08:00,8pm"),
        ],
    )?;
    let plants = notes.capture("Water the plants", None, None)?;
    later(
        "routine:later-rule",
        &plants.id,
        &[
            (routine_keys::START, "2026-01-01"),
            (routine_keys::TIMES, ""),
            (routine_keys::RULE, "FREQ=DAILY;BYEASTER=1"),
        ],
    )?;
    later(
        "routine:version-one",
        &plants.id,
        &[
            (routine_keys::START, "2026-01-02"),
            (routine_keys::TIMES, "18:00"),
            (routine_keys::SCHEDULE_VERSION, "1"),
        ],
    )?;
    let garden = notes.capture("Garden", None, None)?;
    notes.merge(&plants.id, &garden.id)?;
    let house = Places::new(store).add_area("Household")?;
    let area = store.share(&house.id)?;
    let me = store.device_id()?;
    store.batch(|| {
        store.append(
            &area,
            &role_field("ben"),
            Some(r#"{"profile":"ben","role":"viewer"}"#),
            None,
        )?;
        store.append(
            &area,
            &role_field("cara"),
            Some(r#"{"profile":"cara","role":"member","v":2}"#),
            None,
        )?;
        store.append(
            &area,
            &role_field("dan"),
            Some(&encode_grant(AreaRole::Member, "dan")),
            None,
        )?;
        Ok(())
    })?;
    store.append(
        &area,
        &role_field(&me),
        Some(&format!(r#"{{"profile":"{me}","role":"viewer"}}"#)),
        None,
    )?;
    store.append(
        &area,
        &role_field("laptop"),
        Some(&encode_grant(AreaRole::Member, &me)),
        None,
    )?;
    store.append(&area, place_keys::NAME, Some("Not counted"), None)?;
    let ben = format!("{}ben", overrides::PREFIX);
    store.append(&ben, overrides::NAME, Some("Ben B."), None)?;
    let cara = format!("{}cara", overrides::PREFIX);
    store.batch(|| {
        store.append(&cara, overrides::NAME, Some("Cara C."), None)?;
        store.append(&cara, overrides::VERSION, Some("2"), None)?;
        Ok(())
    })?;
    // Rings of a later version (obf-1256), and version 1 written out.
    let ring = |more: &[(&'static str, &'static str)]| {
        let mut fields = vec![
            (routine_keys::START, "2026-01-01"),
            (routine_keys::TIMES, "09:00"),
            (routine_keys::RULE, "FREQ=DAILY"),
        ];
        fields.extend_from_slice(more);
        fields
    };
    later(
        "routine:ring-later",
        &pills.id,
        &ring(&[
            (routine_keys::SOUND, "bell"),
            (routine_keys::RENAG, "15"),
            (routine_keys::ESCALATION, "2"),
            (routine_keys::RING_VERSION, "2"),
        ]),
    )?;
    later(
        "routine:ring-unknown",
        &pills.id,
        &ring(&[(routine_keys::SOUND, "cowbell")]),
    )?;
    later(
        "routine:ring-empty",
        &pills.id,
        &ring(&[(routine_keys::SOUND, "")]),
    )?;
    later(
        "routine:ring-one",
        &pills.id,
        &ring(&[
            (routine_keys::SOUND, "marimba"),
            (routine_keys::RING_VERSION, "1"),
        ]),
    )?;
    // A sound of one's own named by a hash of upper-case hex is of a later
    // Ring; a well-formed one is not, bytes or none (obf-1258).
    for (id, hex) in [
        ("routine:ring-own-bad", "0123456789ABCDEF"),
        ("routine:ring-own", "0123456789abcdef"),
    ] {
        let sound = format!("own:{}", hex.repeat(4));
        let mut fields: Vec<(&str, &str)> = ring(&[]);
        fields.push((routine_keys::SOUND, &sound));
        later(id, &pills.id, &fields)?;
    }
    Ok(())
}

/// The generator's `_grantValues`.
const GRANT_VALUES: [&str; 13] = [
    r#"{"profile":"p","role":"member"}"#,
    r#"{"profile":"p","role":"manager","v":1}"#,
    r#"{"profile":"p","role":"viewer"}"#,
    r#"{"profile":"p","role":"member","v":2}"#,
    r#"{"profile":"p","role":"member","v":1.5}"#,
    r#"{"profile":"p","role":"member","v":1.0}"#,
    r#"{"profile":"p","role":"member","v":"1"}"#,
    r#"{"profile":"p","role":"member","v":null}"#,
    r#"{"profile":"p","role":"member","until":"2027"}"#,
    r#"{"profile":"p"}"#,
    r#"{"profile":"","role":"member"}"#,
    r#"{"role":"member"}"#,
    "member",
];

/// The generator's `_laterRecords`.
const LATER_RECORDS: [&str; 12] = [
    r#"{"id":"p","name":"A","version":1}"#,
    r#"{"id":"p","name":"A","v":1,"version":2}"#,
    r#"{"id":"p","name":"A","v":2,"version":3}"#,
    r#"{"id":"p","name":"A","v":1.0,"version":3}"#,
    r#"{"id":"p","name":"A","v":"1","version":3}"#,
    r#"{"id":"p","name":"A","pronouns":"she","version":3}"#,
    r#"{"id":"p","name":{"en":"A"},"v":2,"version":3}"#,
    r#"{"id":"p","name":"A","picture":"%%","v":2,"version":3}"#,
    r#"{"id":"p","name":"A","picture":"AQID","v":2,"version":3}"#,
    r#"{"id":"p","name":"A","picture":"%%","version":3}"#,
    r#"{"id":"p","name":"A","v":2}"#,
    r#"{"name":"A","v":2,"version":3}"#,
];

/// The generator's `_laterSchedules`.
const LATER_SCHEDULES: [&[(&str, &str)]; 13] = [
    &[
        ("start", "2026-01-01"),
        ("times", "08:00"),
        ("rule", "FREQ=DAILY"),
    ],
    &[
        ("start", "2026-01-01"),
        ("times", ""),
        ("scheduleVersion", "1"),
    ],
    &[
        ("start", "2026-01-01"),
        ("times", "08:00"),
        ("scheduleVersion", "2"),
    ],
    &[
        ("start", "2026-01-01"),
        ("times", "08:00"),
        ("scheduleVersion", "01"),
    ],
    &[
        ("start", "2026-01-01"),
        ("times", "08:00"),
        ("scheduleVersion", ""),
    ],
    &[("scheduleVersion", "2")],
    &[("start", "2026-01-01"), ("times", "08:00,")],
    &[("start", "2026-01-01"), ("times", "8:00")],
    &[("start", "2026-01-01"), ("times", "08:00,08:00")],
    &[("start", "2026-01-01"), ("rule", "FREQ=DAILY;BYEASTER=1")],
    &[("start", "2026-13-01")],
    &[("times", "08:00")],
    &[],
];

#[test]
fn values_of_a_later_version_come_to_what_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::{Fields, Grant, Profile};
    let expected = read_json(&fixtures().join("markers").join("markers.json"))?;
    let read_at = read_json(&fixtures().join("markers").join("expected.json"))?;
    let store = load("markers", read_at["now"].as_str().ok_or("now")?)?;
    let routines = Routines::new(&store);
    let notes = Notes::new(&store);
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut all: Vec<String> = routines.all()?.into_iter().map(|r| r.id).collect();
    all.sort();
    assert_eq!(json!(all), expected["routines"]);
    let newer: Vec<Value> = routines
        .newer()?
        .into_iter()
        .map(|r| json!({"id": r.id, "noteId": r.note_id}))
        .collect();
    assert_eq!(json!(newer), expected["newer"]);
    let mut of_note = serde_json::Map::new();
    for note in notes.all()? {
        let ids: Vec<String> = routines
            .newer_of_note(&note.id)?
            .into_iter()
            .map(|r| r.id)
            .collect();
        of_note.insert(note.id.clone(), json!(ids));
    }
    assert_eq!(Value::Object(of_note), expected["newerOfNote"]);
    let mut is_newer = serde_json::Map::new();
    for id in &ids {
        is_newer.insert(
            id.clone(),
            json!(Routines::schedule_is_newer(&store.current_fields(id)?)),
        );
    }
    assert_eq!(Value::Object(is_newer), expected["scheduleIsNewer"]);
    // Each Routine's Ring as read, a later one with no sound (obf-1256).
    let mut rings = serde_json::Map::new();
    for id in &ids {
        if let Some(r) = routines.by_id(id)? {
            rings.insert(
                id.clone(),
                json!({
                    "sound": r.sound,
                    "renagMinutes": r.renag.map(|d| d.num_minutes()),
                    "escalation": r.escalation,
                    "ringNewer": r.ring_newer,
                    "isNewer": Routines::ring_is_newer(&store.current_fields(id)?),
                }),
            );
        }
    }
    assert_eq!(Value::Object(rings), expected["rings"]);
    let area = Places::new(&store)
        .areas()?
        .first()
        .map(|a| a.id.clone())
        .ok_or("an Area")?;
    assert_eq!(
        json!(Places::new(&store).area_by_id(&area)?.map(|a| a.name)),
        expected["areaName"]
    );
    let mut people = Vec::new();
    for p in store.people(&area)? {
        people.push(json!({
            "id": p.id,
            "role": p.role.map(|r| r.name()),
            "newer": p.role.is_none(),
            "devices": p.devices,
        }));
    }
    assert_eq!(json!(people), expected["people"]);
    let grants = store.grants_of(&area)?.ok_or("shared")?;
    let mut devices = serde_json::Map::new();
    for d in ["ben", "cara", "dan", "laptop", &store.device_id()?] {
        let mut shared: Vec<String> = store.areas_shared_with(d)?.into_iter().collect();
        shared.sort();
        let grant = grants.grant_of(d);
        devices.insert(
            d.to_string(),
            json!({
                "access": store.access_in(&area, Some(d))?.name(),
                "role": grant.and_then(|g| g.role).map(|r| r.name()),
                "newer": grant.map(Grant::newer),
                "sharedWith": shared,
            }),
        );
    }
    assert_eq!(Value::Object(devices), expected["devices"]);
    assert_eq!(json!(store.may_write_in(&area)?), expected["mayWriteIn"]);
    assert_eq!(json!(store.may_manage(Some(&area))?), expected["mayManage"]);
    let mut overrides = serde_json::Map::new();
    for id in ["ben", "cara"] {
        overrides.insert(
            id.to_string(),
            json!({
                "name": store.person_override(id)?.and_then(|o| o.name),
                "newer": store.override_is_newer(id)?,
            }),
        );
    }
    assert_eq!(Value::Object(overrides), expected["overrides"]);
    let mut grant_values = serde_json::Map::new();
    for v in GRANT_VALUES {
        grant_values.insert(
            v.to_string(),
            match Grant::parse(v) {
                Some(g) => json!({"profile": g.profile, "role": g.role.map(|r| r.name())}),
                None => Value::Null,
            },
        );
    }
    assert_eq!(Value::Object(grant_values), expected["grantValues"]);
    let mut records = serde_json::Map::new();
    for r in LATER_RECORDS {
        let profile = Profile::parse(r).map(|p| {
            json!({
                "id": p.id,
                "name": p.name,
                "picture": p.picture.map(|b| BASE64.encode(b)),
                "version": p.version,
            })
        });
        records.insert(
            r.to_string(),
            json!({"newer": Profile::record_is_newer(r), "profile": profile}),
        );
    }
    assert_eq!(Value::Object(records), expected["records"]);
    let mut schedules = Vec::new();
    for fields in LATER_SCHEDULES {
        let held = Fields::new(
            fields
                .iter()
                .map(|(k, v)| (k.to_string(), Some(v.to_string())))
                .collect(),
        );
        let shown: serde_json::Map<String, Value> = fields
            .iter()
            .map(|(k, v)| (k.to_string(), json!(v)))
            .collect();
        schedules.push(json!({
            "fields": shown,
            "schedule": Routines::schedule_of(&held).is_some(),
            "newer": Routines::schedule_is_newer(&held),
        }));
    }
    assert_eq!(json!(schedules), expected["schedules"]);
    Ok(())
}

/// The generator's `places` scenario.
fn write_places(store: &Store) -> Built {
    let places = Places::new(store);
    let notes = Notes::new(store);
    let every: Vec<&str> = STARTER_SET
        .iter()
        .flat_map(|(area, topics)| std::iter::once(area.slug).chain(topics.iter().map(|t| t.slug)))
        .collect();
    places.plant_starter_set(&every)?;
    let starter = |slug: &str| -> Result<String, Box<dyn std::error::Error>> {
        let area = places
            .areas()?
            .into_iter()
            .find(|a| a.starter.as_deref() == Some(slug));
        Ok(area.ok_or("a starter Area")?.id)
    };
    let car = starter("car")?;
    places.rename(&car, "Bike")?;
    let kids = places.add_area("Kids")?;
    places.set_colour(&kids.id, Some("6A1B9A"))?;
    places.set_icon(&kids.id, Some("kids"))?;
    let school = places.add_topic(&kids.id, "School")?;
    let household = starter("household")?;
    let kitchen = places
        .topics(&household)?
        .into_iter()
        .find(|t| t.starter.as_deref() == Some("kitchen"))
        .ok_or("the kitchen")?;
    notes.capture("Descale the kettle", Some(&kitchen.id), None)?;
    notes.capture("Sort the cellar", Some(&household), None)?;
    notes.capture("Parents evening", Some(&school.id), None)?;
    notes.capture("New tyres", Some(&car), None)?;
    let lost = notes.capture("Where did this go?", Some(&school.id), None)?;
    store.append(&school.id, place_keys::TYPE, None, None)?;
    notes.capture("Still Unsorted", None, None)?;
    let gone = places.add_area("Gone")?;
    places.add_topic(&gone.id, "Gone too")?;
    places.delete_area(&gone.id, NotesGo::Unsorted)?;
    notes.set_importance(&lost.id, Importance::Important)?;
    Ok(())
}

/// The generator's `topic-icons` scenario (obf-1156).
fn write_topic_icons(store: &Store) -> Built {
    let places = Places::new(store);
    let home = places.add_area("Home")?;
    places.set_colour(&home.id, Some("F06292"))?;
    places.set_icon(&home.id, Some("family"))?;
    let post = places.add_topic(&home.id, "Post")?;
    places.set_topic_icon(&post.id, Some("mail"))?;
    places.rename(&post.id, "Letters")?;
    let bills = places.add_topic(&home.id, "Bills")?;
    places.set_topic_icon(&bills.id, Some("receipt"))?;
    places.set_topic_icon(&bills.id, None)?;
    places.add_topic(&home.id, "Attic")?;
    Notes::new(store).capture("Pay the rent", Some(&post.id), None)?;
    Ok(())
}

/// The generator's `trash` scenario.
fn write_trash(store: &Store) -> Built {
    let notes = Notes::new(store);
    let a = notes.capture("Old shopping list", None, None)?;
    notes.trash(&a.id)?;
    let b = notes.capture("Not so old after all", None, None)?;
    notes.trash(&b.id)?;
    notes.restore(&b.id)?;
    let c = notes.capture("Long gone", None, None)?;
    store.append(
        &c.id,
        note_keys::TRASHED,
        Some(&dart_iso(utc(2025, 11, 1, 0)?)),
        None,
    )?;
    let d = notes.capture("Into the bin with the other", None, None)?;
    let e = notes.capture("The other", None, None)?;
    notes.merge(&d.id, &e.id)?;
    notes.trash(&e.id)?;
    // Sections deleted from their ⋮ (obf-1349).
    let f = notes.capture("Plumber on Monday", None, None)?;
    let gone = notes.amend(&f.id, "Bring the key")?;
    notes.delete_section(&gone.id)?;
    let back = notes.amend(&f.id, "Ring twice")?;
    notes.delete_section(&back.id)?;
    notes.restore_section(&back.id)?;
    let old = notes.amend(&f.id, "Paid in cash")?;
    store.append(
        &old.id,
        note_keys::TRASHED,
        Some(&dart_iso(utc(2025, 11, 1, 0)?)),
        None,
    )?;
    let g = notes.capture("Plumber number", None, None)?;
    notes.merge(&g.id, &f.id)?;
    Routines::new(store).trash_merged_note(&g.id)?;
    Ok(())
}

/// The generator's `done-trash` scenario (#211).
fn write_done_trash(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    use oldbrainfix_core::person_settings::keys;
    let notes = Notes::new(store);
    let routines = Routines::new(store);
    let start = Day::new(2026, 1, 1);
    let once = schedule(start, &[at(8, 0)?], None)?;
    let daily = Schedule::new(start, &[at(8, 0)?], daily()).ok_or("daily")?;
    let eight = Occurrence::new(start, Some(at(8, 0)?));
    let reminder = |text: &str| -> Result<Routine, Box<dyn std::error::Error>> {
        Ok(routines.spawn(&notes.capture(text, None, None)?.id, &once)?)
    };
    routines.check_off(&reminder("Dentist")?.id, &eight, None)?;
    store.append(keys::ENTITY, keys::TRASH_DONE_REMINDER, Some("yes"), None)?;
    routines.check_off(&reminder("Post the letter")?.id, &eight, None)?;
    let settings = PersonSettings::new(store);
    settings.set_trashes_done_reminder(true)?;
    routines.check_off(&reminder("Call the plumber")?.id, &eight, None)?;
    let pills = routines.spawn(&notes.capture("Pills", None, None)?.id, &daily)?;
    routines.check_off(&pills.id, &eight, None)?;
    let passport = reminder("Passport")?;
    routines.spawn(&passport.note_id, &daily)?;
    routines.check_off(&passport.id, &eight, None)?;
    let packing = reminder("Packing")?;
    Checklists::new(store).make(&packing.note_id)?;
    routines.check_off(&packing.id, &eight, None)?;
    let gym = reminder("Gym")?;
    Tallies::new(store).add_field(&gym.note_id, "Push-ups", "times", None, None)?;
    routines.check_off(&gym.id, &eight, None)?;
    settings.set_trashes_done_reminder(false)?;
    routines.check_off(&reminder("Water the plants")?.id, &eight, None)?;
    Ok(())
}

/// The generator's `features` scenario (#197).
fn write_features(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    use oldbrainfix_core::person_settings::keys;
    Notes::new(store).capture("Milk", None, None)?;
    let settings = PersonSettings::new(store);
    settings.set_advanced(false)?;
    settings.set_advanced(false)?;
    store.append(keys::ENTITY, keys::FEATURES, Some("easy"), None)?;
    settings.set_advanced(false)?;
    settings.set_advanced(true)?;
    settings.set_advanced(true)?;
    Ok(())
}

#[test]
fn simple_or_advanced_reads_as_the_dart_core_reads_it() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let expected = read_json(&fixtures().join("features").join("features.json"))?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(!reads.is_empty());
    let entries = log("features")?;
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(chrono::Utc::now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        assert_eq!(
            PersonSettings::new(&store).advanced()?,
            read["advanced"].as_bool().ok_or("advanced")?,
            "after {length} entries"
        );
    }
    Ok(())
}

/// The generator's `added-grammars` scenario (obf-1037).
fn write_added_grammars(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    use oldbrainfix_core::person_settings::keys;
    let settings = PersonSettings::new(store);
    let grammar = |name: &str, scope: &str| {
        format!(
            "name: {name}\nscope: {scope}\nfile_extensions: [cbl, rs]\n\
             contexts:\n  main:\n    - match: '\\bMOVE\\b'\n      scope: keyword\n"
        )
    };
    let add = |source: &str| -> Built {
        settings.add_grammar(source.as_bytes())?.map_err(|e| e.0)?;
        Ok(())
    };
    add(&grammar("COBOL", "source.cobol"))?;
    add(&grammar("COBOL", "source.cobol"))?;
    let refused = settings
        .add_grammar(b"name: X\nscope: source.x\ncontexts:\n  main:\n    - match: a++\n")?;
    assert!(refused.is_err());
    add(&grammar("My Rust", "source.rust"))?;
    add(&grammar("COBOL 85", "source.cobol"))?;
    add(&grammar("Ä", "source.ä"))?;
    add(&grammar("ZZ", "source.😀"))?;
    store.append(
        keys::ENTITY,
        &keys::grammar("source.broken"),
        Some("name: [x\n"),
        None,
    )?;
    store.append(
        keys::ENTITY,
        &keys::grammar("source.go"),
        Some(&grammar("Not Go", "source.notgo")),
        None,
    )?;
    settings.remove_grammar("source.cobol")?;
    settings.remove_grammar("source.cobol")?;
    settings.remove_grammar("source.rust")?;
    Ok(())
}

#[test]
fn the_persons_own_grammars_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let expected = read_json(
        &fixtures()
            .join("added-grammars")
            .join("added_grammars.json"),
    )?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(!reads.is_empty());
    let entries = log("added-grammars")?;
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(chrono::Utc::now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let grammars = PersonSettings::new(&store).grammars()?;
        let all: Vec<&str> = grammars.all.iter().map(|g| g.scope.as_str()).collect();
        let added: Vec<&str> = grammars.added.iter().map(|g| g.name.as_str()).collect();
        let fences: Vec<Option<&str>> = ["cbl", "rs", "rust", "zz"]
            .iter()
            .map(|name| grammars.for_fence(name).map(|g| g.scope.as_str()))
            .collect();
        assert_eq!(json!(all), read["all"], "after {length} entries");
        assert_eq!(json!(added), read["added"], "after {length} entries");
        assert_eq!(json!(fences), read["fences"], "after {length} entries");
    }
    Ok(())
}

/// The generator's `area-order` scenario (#280).
fn write_area_order(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    use oldbrainfix_core::person_settings::keys;
    let places = Places::new(store);
    let settings = PersonSettings::new(store);
    let order = |value: &str, date: Option<DateTime<Utc>>| {
        store.append(keys::ENTITY, keys::AREA_ORDER, Some(value), date)
    };
    let work = places.add_area("Work")?.id;
    let home = places.add_area("Home")?.id;
    let car = places.add_area("Car")?.id;
    Notes::new(store).capture("Timesheet", Some(&work), None)?;
    settings.move_area(&work, 0)?;
    settings.move_area(&work, 0)?;
    places.add_area("Garden")?;
    let wave = places.add_area("～")?.id;
    let smile = places.add_area("😀")?.id;
    settings.move_area(&car, 99)?;
    settings.set_area_order(&[smile.as_str(), "area:gone", home.as_str()])?;
    let topic = places.add_topic(&home, "Kitchen")?.id;
    let stored = json!([wave, "area:gone", topic, 7, null, wave, car]);
    order(&stored.to_string(), None)?;
    let quoted = json!(work).to_string();
    for value in ["not json", r#"{"a":1}"#, quoted.as_str(), ""] {
        order(value, None)?;
    }
    let back = Utc
        .with_ymd_and_hms(2025, 1, 1, 0, 0, 0)
        .single()
        .ok_or("a date")?;
    order(&json!([car, work]).to_string(), Some(back))?;
    settings.move_area(&home, 1)?;
    places.delete_area(&work, NotesGo::Unsorted)?;
    places.plant_starter_set(&["household"])?;
    let household = oldbrainfix_core::places::starter_id(place_keys::TYPE_AREA, "household");
    settings.move_area(&household, 0)?;
    store.share(&household)?;
    Ok(())
}

#[test]
fn the_areas_read_in_the_persons_own_order_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let expected = read_json(&fixtures().join("area-order").join("area_order.json"))?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(!reads.is_empty());
    let entries = log("area-order")?;
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(chrono::Utc::now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let ids: Vec<String> = PersonSettings::new(&store)
            .areas_in_order()?
            .into_iter()
            .map(|a| a.id)
            .collect();
        assert_eq!(json!(ids), read["areas"], "after {length} entries");
    }
    Ok(())
}

/// The generator's `hidden-from-ai` scenario (#267).
fn write_hidden_from_ai(store: &Store) -> Built {
    use oldbrainfix_core::Error;
    use oldbrainfix_core::hidden::keys;
    let places = Places::new(store);
    let notes = Notes::new(store);
    let refused = |done: Result<(), Error>| match done {
        Err(Error::HiddenFromAi(_)) => Ok(()),
        other => Err(format!("not refused: {other:?}")),
    };
    let health = places.add_area("Health")?.id;
    let back = places.add_topic(&health, "Back")?.id;
    let home = places.add_area("Home")?.id;
    let physio = notes.capture("Physio #health/back", Some(&back), None)?.id;
    notes.amend(&physio, "Exercises")?;
    let doctor = notes.capture("Doctor", Some(&health), None)?.id;
    let diary = notes.capture("Diary", None, None)?.id;
    let later = notes.capture("Diary, later", None, None)?.id;
    notes.merge(&later, &diary)?;
    let recipe = notes.capture("Recipe", Some(&home), None)?.id;
    store.set_hidden_from_ai(&health, true)?;
    store.set_hidden_from_ai(&diary, true)?;
    store.set_hidden_from_ai(&diary, true)?;
    store.append(&keys::of(&recipe), keys::HIDDEN, Some("yes"), None)?;
    store.set_hidden_from_ai(&diary, false)?;
    store.set_hidden_from_ai(&diary, true)?;
    let family = store.share(&places.add_area("Family")?.id)?;
    refused(store.share(&health).map(drop))?;
    store.set_hidden_from_ai(&recipe, true)?;
    refused(store.share(&home).map(drop))?;
    refused(notes.file(&diary, &family))?;
    refused(notes.file(&doctor, &family))?;
    refused(store.sent_item_of(&doctor, false).map(drop))?;
    let none = std::collections::HashSet::new();
    refused(store.pack_of(&home, &none).map(drop))?;
    refused(store.pack_of(&diary, &none).map(drop))?;
    notes.file(&doctor, &home)?;
    store.set_hidden_from_ai(&health, false)?;
    Ok(())
}

#[test]
fn what_is_hidden_from_ai_reads_and_is_refused_as_the_dart_core_has_it() -> TestResult {
    use oldbrainfix_core::Error;
    let path = fixtures()
        .join("hidden-from-ai")
        .join("hidden_from_ai.json");
    let expected = read_json(&path)?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    let refusals = expected["refusals"].as_array().ok_or("refusals")?;
    assert!(!reads.is_empty() && !refusals.is_empty());
    let entries = log("hidden-from-ai")?;
    let up_to = |value: &Value| -> Result<Store, Box<dyn std::error::Error>> {
        let length = value["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(chrono::Utc::now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        Ok(store)
    };
    for read in reads {
        let store = up_to(read)?;
        let length = &read["entries"];
        let marks: Vec<String> = store.hidden_from_ai_marks()?.into_iter().collect();
        assert_eq!(json!(marks), read["marks"], "after {length} entries");
        for (id, by) in read["hidden"].as_object().ok_or("hidden")? {
            assert_eq!(
                json!(store.hidden_from_ai_by(id)?),
                *by,
                "{id} after {length}"
            );
        }
        for (id, may) in read["mayHide"].as_object().ok_or("mayHide")? {
            assert_eq!(
                json!(store.may_hide_from_ai(id)?),
                *may,
                "{id} after {length}"
            );
        }
    }
    for refusal in refusals {
        let store = up_to(refusal)?;
        let ids: Vec<&str> = refusal["ids"]
            .as_array()
            .ok_or("ids")?
            .iter()
            .filter_map(Value::as_str)
            .collect();
        let none = std::collections::HashSet::new();
        let done = match (refusal["action"].as_str(), ids.as_slice()) {
            (Some("share"), [area]) => store.share(area).map(drop),
            (Some("file"), [note, place]) => Notes::new(&store).file(note, place),
            (Some("send"), [note]) => store.sent_item_of(note, false).map(drop),
            (Some("pack"), [from]) => store.pack_of(from, &none).map(drop),
            other => return Err(format!("no action {other:?}").into()),
        };
        let Err(Error::HiddenFromAi(marks)) = done else {
            return Err(format!("not refused: {refusal} {done:?}").into());
        };
        assert_eq!(json!(marks), refusal["marks"], "{refusal}");
    }
    Ok(())
}

/// The generator's `favourites` scenario (obf-1208).
fn write_favourites(store: &Store) -> Built {
    use oldbrainfix_core::favourites::keys;
    use oldbrainfix_core::signing::device_id_from_key;
    use oldbrainfix_core::{AreaRole, PersonSettings};
    let places = Places::new(store);
    let notes = Notes::new(store);
    let health = places.add_area("Health")?.id;
    let back = places.add_topic(&health, "Back")?.id;
    let home = places.add_area("Home")?.id;
    let kitchen = places.add_topic(&home, "Kitchen")?.id;
    let family = store.share(&places.add_area("Family")?.id)?;
    let ben = device_id_from_key(&restored_key().public_key());
    store.invite(&family, &ben, AreaRole::Member, &ben)?;
    let physio = notes.capture("Physio", Some(&back), None)?.id;
    let doctor = notes.capture("Doctor", Some(&health), None)?.id;
    let recipe = notes.capture("Recipe", Some(&kitchen), None)?.id;
    notes.capture("Milk", Some(&family), None)?;
    let passport = notes.capture("Passport number", None, None)?.id;
    let old = notes.capture("Old list", None, None)?.id;
    let diary = notes.capture("Diary", None, None)?.id;
    let later = notes.capture("Diary, later", None, None)?.id;
    for id in [
        &home, &health, &back, &physio, &doctor, &recipe, &passport, &old, &later,
    ] {
        store.set_starred(id, true)?;
    }
    store.set_starred(&home, true)?;
    store.append(&keys::of(&diary), keys::STARRED, Some("yes"), None)?;
    store.set_starred(&home, false)?;
    PersonSettings::new(store).move_area(&home, 0)?;
    store.set_starred(&home, true)?;
    notes.trash(&old)?;
    notes.merge(&later, &diary)?;
    places.delete_topic(&back, NotesGo::Area)?;
    Ok(())
}

/// The place Favourites as the generator's `_favouritesOf` lists it.
fn favourites_json(favourites: &oldbrainfix_core::Favourites) -> Value {
    json!({
        "areas": favourites.areas.iter().map(|a| &a.id).collect::<Vec<_>>(),
        "topics": favourites.topics.iter().map(|t| &t.id).collect::<Vec<_>>(),
        "notes": favourites.notes.iter().map(|n| &n.id).collect::<Vec<_>>(),
    })
}

#[test]
fn favourites_read_as_the_dart_core_reads_them() -> TestResult {
    use std::collections::HashSet;
    let dir = fixtures().join("favourites");
    let expected = read_json(&dir.join("favourites.json"))?;
    let closed: HashSet<String> = expected["closed"]
        .as_array()
        .ok_or("closed")?
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    assert!(!closed.is_empty());
    let check = |store: &Store, read: &Value, at: &str| -> TestResult {
        let starred: Vec<String> = store.starred_ids()?.into_iter().collect();
        assert_eq!(json!(starred), read["starred"], "{at}");
        assert_eq!(
            favourites_json(&store.favourites(&HashSet::new())?),
            read["favourites"],
            "{at}"
        );
        assert_eq!(
            favourites_json(&store.favourites(&closed)?),
            read["closed"],
            "{at}"
        );
        let may = read["may"].as_object().ok_or("may")?;
        assert!(!may.is_empty());
        for (id, may) in may {
            assert_eq!(json!(store.may_star(id)?), *may, "{id} {at}");
        }
        Ok(())
    };
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let reader = || Store::in_memory(Box::new(move || now), || Ok(writer_key()));
    let entries = log("favourites")?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(!reads.is_empty());
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = reader()?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        check(&store, read, &format!("after {length} entries"))?;
    }
    // With the stars of the writer's second Device, paired as its own,
    // and of Ben's, which count for nothing.
    let store = reader()?;
    for entry in &entries {
        store.insert(entry)?;
    }
    insert_lines(&store, &dir.join("desk.jsonl"))?;
    insert_lines(&store, &dir.join("ben.jsonl"))?;
    store.remember_device(&oldbrainfix_core::PairedDevice {
        id: expected["desk"].as_str().ok_or("desk")?.to_string(),
        name: "Desk".to_string(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: parse_time("2026-01-02T12:00:00.000Z")?,
        shared: false,
    })?;
    let ben = expected["ben"].as_str().ok_or("ben")?;
    assert!(store.all_entries()?.iter().any(|e| e.device == ben));
    check(
        &store,
        &expected["foreign"],
        "with the stars from elsewhere",
    )
}

/// The generator's `relations` scenario (obf-1237).
fn write_relations(store: &Store) -> Built {
    use oldbrainfix_core::AreaRole;
    use oldbrainfix_core::relations::{Relations, keys, kinds};
    use oldbrainfix_core::signing::device_id_from_key;
    let places = Places::new(store);
    let notes = Notes::new(store);
    let relations = Relations::new(store);
    let health = places.add_area("Health")?.id;
    let back = places.add_topic(&health, "Back")?.id;
    let family = store.share(&places.add_area("Family")?.id)?;
    let ben = device_id_from_key(&restored_key().public_key());
    store.invite(&family, &ben, AreaRole::Member, &ben)?;
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    let day1 = notes.capture("Day one: Colosseum", None, None)?.id;
    let day2 = notes.capture("Day two: Vatican", None, None)?.id;
    let anna = notes.capture("Anna", None, None)?.id;
    let physio = notes.capture("Physio exercises", Some(&back), None)?.id;
    let milk = notes.capture("Milk", Some(&family), None)?.id;
    let later = notes.capture("Trip notes, later", None, None)?.id;
    relations.relate(&day1, &trip, kinds::PART_OF, "")?;
    relations.relate(&day2, &trip, kinds::PART_OF, "")?;
    relations.relate(&day2, &day1, kinds::FOLLOWS, "")?;
    relations.relate(
        &anna,
        &trip,
        kinds::MET,
        "At the station \"Termini\", ünïcode\nand a second line",
    )?;
    relations.relate(&physio, &anna, kinds::ABOUT, "")?;
    let to_milk = relations.relate(&trip, &milk, kinds::RELATED, "")?;
    let long = "ü".repeat(keys::MAX_NOTE_BYTES / 2 + 1);
    for (note, other, kind, about) in [
        (&day1, &trip, kinds::PART_OF, ""),
        (&trip, &trip, kinds::RELATED, ""),
        (&trip, &"note:gone".to_string(), kinds::RELATED, ""),
        (&trip, &anna, "related", ""),
        (&trip, &anna, "axt.1related", ""),
        (&trip, &anna, kinds::RELATED, long.as_str()),
    ] {
        assert!(
            relations.relate(note, other, kind, about).is_err(),
            "{kind}"
        );
    }
    let raw = |note: &str, id: &str, value: String| -> Built {
        store.append(note, &keys::of(id), Some(&value), None)?;
        Ok(())
    };
    raw(
        &trip,
        "unknown",
        format!(r#"{{"kind":"org.example.pet","note":"","target":"{anna}","x":1}}"#),
    )?;
    raw(&trip, "nojson", "not json".to_string())?;
    raw(
        &trip,
        "area",
        format!(r#"{{"kind":"axt.related","note":"","target":"{health}"}}"#),
    )?;
    raw(
        &anna,
        "itself",
        format!(r#"{{"kind":"axt.related","note":"","target":"{anna}"}}"#),
    )?;
    raw(
        &anna,
        "number",
        format!(r#"{{"kind":"axt.related","note":7,"target":"{day2}"}}"#),
    )?;
    relations.remove(&trip, &to_milk)?;
    notes.trash(&day1)?;
    notes.restore(&day1)?;
    relations.relate(&later, &anna, kinds::RELATED, "")?;
    notes.merge(&later, &trip)?;
    notes.undo_merge(&later)?;
    // "Holds" (obf-1363) shows after the five kinds before it.
    relations.relate(&anna, &trip, kinds::HOLDS, "")?;
    Ok(())
}

/// What the generator's `_relationsOf` reads of the Relations.
fn relations_json(
    store: &Store,
    watched: &[String],
    closed: &std::collections::HashSet<String>,
) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::relations::{Relations, ShownRelation};
    use std::collections::HashSet;
    let relations = Relations::new(store);
    let shown = |list: Vec<ShownRelation>| -> Value {
        Value::Array(
            list.into_iter()
                .map(|r| {
                    json!({
                        "id": r.relation.id,
                        "holder": r.relation.holder,
                        "target": r.relation.target,
                        "kind": r.relation.kind,
                        "note": r.relation.note,
                        "outgoing": r.outgoing,
                        "other": r.other.id,
                    })
                })
                .collect(),
        )
    };
    let mut of = serde_json::Map::new();
    let mut in_closed = serde_json::Map::new();
    let mut held = serde_json::Map::new();
    let mut may_relate = serde_json::Map::new();
    let mut may_remove = serde_json::Map::new();
    for id in watched {
        of.insert(id.clone(), shown(relations.of(id, &HashSet::new())?));
        in_closed.insert(id.clone(), shown(relations.of(id, closed)?));
        held.insert(
            id.clone(),
            json!(
                relations
                    .held_by(id)?
                    .into_iter()
                    .map(|r| r.id)
                    .collect::<Vec<_>>()
            ),
        );
        for other in watched {
            if other != id {
                may_relate.insert(
                    format!("{id} {other}"),
                    json!(relations.may_relate(id, other)?),
                );
            }
        }
        may_remove.insert(id.clone(), json!(relations.may_remove(id)?));
    }
    Ok(json!({
        "of": of,
        "closed": in_closed,
        "held": held,
        "mayRelate": may_relate,
        "mayRemove": may_remove,
    }))
}

#[test]
fn relations_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::relations::kinds;
    use std::collections::HashSet;
    let dir = fixtures().join("relations");
    let expected = read_json(&dir.join("relations.json"))?;
    assert_eq!(expected["kinds"], json!(kinds::ALL));
    let closed: HashSet<String> = expected["closed"]
        .as_array()
        .ok_or("closed")?
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    assert!(!closed.is_empty());
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let reader = || Store::in_memory(Box::new(move || now), || Ok(writer_key()));
    let entries = log("relations")?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(reads.len() > 5);
    let watched: Vec<String> = reads[0]["mayRemove"]
        .as_object()
        .ok_or("mayRemove")?
        .keys()
        .cloned()
        .collect();
    assert!(watched.len() > 5);
    let check = |store: &Store, read: &Value, at: &str| -> TestResult {
        let ours = relations_json(store, &watched, &closed)?;
        for key in ["of", "closed", "held", "mayRelate", "mayRemove"] {
            assert_eq!(ours[key], read[key], "{key} {at}");
        }
        Ok(())
    };
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = reader()?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        check(&store, read, &format!("after {length} entries"))?;
    }
    // With Ben's Relation on Ada's Note in Family, which counts for
    // nothing.
    let store = reader()?;
    for entry in &entries {
        store.insert(entry)?;
    }
    insert_lines(&store, &dir.join("ben.jsonl"))?;
    let ben = expected["ben"].as_str().ok_or("ben")?;
    assert!(store.all_entries()?.iter().any(|e| e.device == ben));
    check(&store, &expected["foreign"], "with Ben's Relation")
}

/// The generator's `parts` scenario (obf-1238).
fn write_parts(store: &Store) -> Built {
    use oldbrainfix_core::relations::{Relation, Relations, keys, kinds};
    let places = Places::new(store);
    let notes = Notes::new(store);
    let relations = Relations::new(store);
    let health = places.add_area("Health")?.id;
    let trip = notes.capture("Trip to Rome", None, None)?.id;
    let day1 = notes.capture("Day one: Colosseum", None, None)?.id;
    let day2 = notes.capture("Day two: Vatican", None, None)?.id;
    let day3 = notes
        .capture("Day three: blisters", Some(&health), None)?
        .id;
    let italy = notes.capture("Italy", None, None)?.id;
    let anna = notes.capture("Anna", None, None)?.id;
    for day in [&day1, &day2, &day3] {
        relations.relate(day, &trip, kinds::PART_OF, "")?;
    }
    relations.relate(&day1, &italy, kinds::PART_OF, "")?;
    relations.relate(&trip, &anna, kinds::RELATED, "")?;
    store.append(
        &day2,
        &keys::of("second"),
        Some(&Relation::value(
            kinds::PART_OF,
            &trip,
            "Made at once elsewhere",
        )),
        None,
    )?;
    relations.order_parts(&trip, &[day3.clone(), day1.clone(), day2.clone()])?;
    relations.order_parts(&trip, &[day2.clone(), day1.clone()])?;
    relations.order_parts(&trip, &[day2.clone(), day1.clone()])?;
    for order in [
        vec![day1.clone(), day1.clone()],
        vec![anna.clone()],
        vec![trip.clone()],
    ] {
        assert!(relations.order_parts(&trip, &order).is_err(), "{order:?}");
    }
    store.append(
        &trip,
        keys::PARTS_ORDER,
        Some(&format!("note:gone,,not a note,{day1}")),
        None,
    )?;
    notes.trash(&day1)?;
    notes.restore(&day1)?;
    store.append(&trip, keys::PARTS_ORDER, None, None)?;
    notes.trash(&italy)?;
    Ok(())
}

/// What the generator's `_partsOf` reads of the parts.
fn parts_json(
    store: &Store,
    watched: &[String],
    closed: &std::collections::HashSet<String>,
) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::relations::{Relations, ShownRelation};
    use std::collections::HashSet;
    let relations = Relations::new(store);
    let shown = |list: Vec<ShownRelation>| -> Value {
        Value::Array(
            list.into_iter()
                .map(|r| json!({"id": r.relation.id, "other": r.other.id}))
                .collect(),
        )
    };
    let mut parts = serde_json::Map::new();
    let mut in_closed = serde_json::Map::new();
    let mut related = serde_json::Map::new();
    let mut order = serde_json::Map::new();
    let mut may_order = serde_json::Map::new();
    for id in watched {
        parts.insert(id.clone(), shown(relations.parts_of(id, &HashSet::new())?));
        in_closed.insert(id.clone(), shown(relations.parts_of(id, closed)?));
        related.insert(
            id.clone(),
            shown(relations.related_of(id, &HashSet::new())?),
        );
        order.insert(id.clone(), json!(relations.parts_order_of(id)?));
        may_order.insert(id.clone(), json!(relations.may_order_parts(id)?));
    }
    Ok(json!({
        "parts": parts,
        "closed": in_closed,
        "related": related,
        "order": order,
        "mayOrder": may_order,
    }))
}

#[test]
fn parts_read_as_the_dart_core_reads_them() -> TestResult {
    use std::collections::HashSet;
    let dir = fixtures().join("parts");
    let expected = read_json(&dir.join("parts.json"))?;
    let closed: HashSet<String> = expected["closed"]
        .as_array()
        .ok_or("closed")?
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    assert!(!closed.is_empty());
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let entries = log("parts")?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(reads.len() > 5);
    let watched: Vec<String> = reads[0]["mayOrder"]
        .as_object()
        .ok_or("mayOrder")?
        .keys()
        .cloned()
        .collect();
    assert!(watched.len() > 5);
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let ours = parts_json(&store, &watched, &closed)?;
        for key in ["parts", "closed", "related", "order", "mayOrder"] {
            assert_eq!(ours[key], read[key], "{key} after {length} entries");
        }
    }
    Ok(())
}

/// The generator's `grooming` scenario (obf-1209).
fn write_grooming(store: &Store) -> Built {
    use oldbrainfix_core::app_link::AppLink;
    use oldbrainfix_core::help_notes;
    use oldbrainfix_core::logins::Logins;
    use oldbrainfix_core::person_notes::PersonNotes;
    use oldbrainfix_core::text_format::MARKDOWN;
    use oldbrainfix_core::{Grooming, GroomingGroup};
    use std::collections::HashSet;
    let places = Places::new(store);
    let notes = Notes::new(store);
    let checklists = Checklists::new(store);
    let shopping = ShoppingLists::new(store);
    let logins = Logins::new(store);
    let grooming = Grooming::new(store);
    let keep = places.add_area("From Keep")?.id;
    let secrets = places.add_area("Secrets")?.id;
    let diary = places.add_area("Diary")?.id;
    let family = store.share(&places.add_area("Family")?.id)?;
    let card = notes.capture("Library card 0815", Some(&keep), None)?.id;
    let license = notes.capture("License ABC-123", Some(&keep), None)?.id;
    for id in [&card, &license] {
        store.append(id, import_keys::IMPORT_AREA, Some(&keep), None)?;
    }
    notes.capture("License ABC-123", Some(&secrets), None)?;
    notes.capture("License ABC-123\r\n", None, None)?;
    Routines::new(store).spawn(
        &license,
        &schedule(Day::new(2026, 2, 1), &[at(9, 0)?], None)?,
    )?;
    let link = AppLink::Note(license.clone()).url();
    let pointing = notes
        .capture_as(&format!("See [the license]({link})"), MARKDOWN, None, None)?
        .id;
    notes.amend_as(&pointing, &format!("[Again]({link})"), MARKDOWN)?;
    for lines in [["Socks", "Shirt"], ["Socks", "Shirt"], ["Socks", "Towel"]] {
        let id = notes.capture("Packing", None, None)?.id;
        checklists.make(&id)?;
        for line in lines {
            checklists.add(&id, line, None, false)?;
        }
    }
    for (password, address) in [
        ("secret", "mail.example"),
        ("secret", "mail.example"),
        ("other", "mail.example"),
        ("secret", "shop.example"),
    ] {
        let id = notes.capture("Mail", None, None)?.id;
        logins.make(&id)?;
        logins.set_username(&id, Some("ada"))?;
        logins.set_password(&id, Some(password))?;
        logins.set_addresses(&id, &[address])?;
    }
    notes.capture("Milk", Some(&family), None)?;
    notes.capture("Milk", Some(&family), None)?;
    notes.capture("Headache", Some(&diary), None)?;
    jump(Duration::days(1));
    notes.capture("Headache", Some(&diary), None)?;
    notes.capture("", None, None)?;
    let empty_list = notes.capture("", None, None)?.id;
    checklists.make(&empty_list)?;
    let trip = notes.capture("Trip", None, None)?.id;
    checklists.make(&trip)?;
    checklists.check(&checklists.add(&trip, "Socks", None, false)?)?;
    let groceries = notes.capture("Groceries", None, None)?.id;
    shopping.make(&groceries)?;
    let milk = shopping.add(&groceries, "Milk", &berlin)?;
    // A time set, as a new Line is Once (obf-1356): Milk stays struck.
    shopping.set_reappear(&milk, Reappear::After(1, ReappearUnit::Week))?;
    shopping.check(&milk, &berlin)?;
    let shorter = notes
        .capture(
            "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs",
            None,
            None,
        )?
        .id;
    notes.capture(
        "Garden plan\nTomatoes by the wall\nBeans along the fence\nHerbs\nWater at seven",
        None,
        None,
    )?;
    Routines::new(store).spawn(
        &shorter,
        &schedule(Day::new(2026, 2, 2), &[at(8, 0)?], None)?,
    )?;
    let plan = AppLink::Note(shorter.clone()).url();
    notes.capture_as(&format!("See [the plan]({plan})"), MARKDOWN, None, None)?;
    notes.capture("Recipes\nPancakes: flour, milk, eggs", Some(&secrets), None)?;
    notes.capture(
        "Recipes (conflicted copy 2026-08-18)\nPancakes: flour",
        None,
        None,
    )?;
    notes.capture("Packing list\nSocks\nShirt", None, None)?;
    notes.capture("Packing list 18-08-2026 (conflict 2)\nSocks", None, None)?;
    notes.capture(
        "Lighthouse budget\nBrandt carpentry quote, scaffolding rental, Kessler permit, Juniper lane",
        None,
        None,
    )?;
    notes.capture(
        "Call Brandt about the scaffolding\nKessler permit due, Juniper lane access, lighthouse paint",
        None,
        None,
    )?;
    for (password, address) in [
        ("old", "https://www.bank.example/login"),
        ("new", "bank.example"),
    ] {
        let id = notes.capture("Bank", None, None)?.id;
        logins.make(&id)?;
        logins.set_username(&id, Some("ada"))?;
        logins.set_password(&id, Some(password))?;
        logins.set_addresses(&id, &[address])?;
    }
    checklists.make(&notes.capture("Holiday\nPack", None, None)?.id)?;
    notes.capture("Holiday\nFlights booked", None, None)?;
    places.add_topic(&places.add_area("Hobbies")?.id, "Knitting")?;
    places.add_topic(&diary, "Dreams")?;
    places.add_topic(&secrets, "Codes")?;
    let receipts = places.add_area("Old receipts")?.id;
    notes.trash(&notes.capture("Receipt 2019", Some(&receipts), None)?.id)?;
    let bikes = places.add_area("Bikes")?.id;
    let tyre = notes.capture("Tyre pressure", Some(&bikes), None)?.id;
    notes.merge(&tyre, &notes.capture("Bicycle repair", None, None)?.id)?;
    let help = help_notes::area_id("ada");
    store.append(&help, place_keys::TYPE, Some(place_keys::TYPE_AREA), None)?;
    store.append(&help, place_keys::NAME, Some("Old Brain Fix"), None)?;
    PersonNotes::new(store).make_people_area("People", None)?;
    // Persons (obf-1274): two with every field the same, one with another
    // phone number.
    let persons = PersonNotes::new(store);
    for phone in ["0171 5550123", "0171 5550123", "030 1234567"] {
        let id = notes.capture("Anna Schmidt", None, None)?.id;
        persons.make(&id)?;
        persons.set_phones(
            &id,
            &[oldbrainfix_core::person_notes::PersonPhone {
                label: String::new(),
                number: phone.to_string(),
            }],
        )?;
    }
    // Persons that are one (obf-1282): by a phone number, then an email
    // address, one Ben of another number, and two without either, the
    // last working at Acme.
    for (i, (name, phone, email)) in [
        ("Ben Weber", Some("+49 171 5550199"), None),
        ("ben  weber", Some("0171 5550199"), Some("ben@example.org")),
        ("Ben Weber", None, Some("BEN@example.org")),
        ("Ben Weber", Some("0172 5550111"), None),
        ("Carla", None, None),
        ("Carla", None, None),
    ]
    .into_iter()
    .enumerate()
    {
        let id = notes.capture(name, None, None)?.id;
        persons.make(&id)?;
        let phones: Vec<_> = phone
            .map(|number| oldbrainfix_core::person_notes::PersonPhone {
                label: String::new(),
                number: number.to_string(),
            })
            .into_iter()
            .collect();
        persons.set_phones(&id, &phones)?;
        let emails: Vec<_> = email
            .map(|address| oldbrainfix_core::person_notes::PersonEmail {
                label: String::new(),
                address: address.to_string(),
            })
            .into_iter()
            .collect();
        persons.set_emails(&id, &emails)?;
        let company = (i == 5).then_some("Acme");
        persons.set_text(&id, oldbrainfix_core::person_notes::keys::COMPANY, company)?;
    }
    let none = HashSet::new();
    let locked = HashSet::from([secrets]);
    let search = || -> Result<Vec<GroomingGroup>, Box<dyn std::error::Error>> {
        Ok(grooming
            .search(&berlin, &none, &locked, &|| false)?
            .ok_or("stopped")?)
    };
    // As the generator's reads before and after Do it, each read with
    // each section on its own (obf-1271).
    search()?;
    for section in oldbrainfix_core::GroomingSection::ALL {
        grooming.search_in(&berlin, &none, &locked, &HashSet::from([section]), &|| {
            false
        })?;
    }
    for group in search()? {
        match &group {
            GroomingGroup::Duplicates(duplicates) => {
                grooming.keep_duplicate(duplicates, &berlin)?;
            }
            GroomingGroup::Junk(junk) => {
                grooming.trash_junk(junk, &berlin)?;
            }
            GroomingGroup::ImportArea(_)
            | GroomingGroup::SameName(_)
            | GroomingGroup::SamePerson(_) => {}
            GroomingGroup::OlderVersions(_) | GroomingGroup::OneSubject(_) => {
                grooming.merge_group(&group)?;
            }
            GroomingGroup::EmptyPlaces { places } => {
                grooming.delete_empty(&group, places, &none, &locked)?;
            }
        }
    }
    search()?;
    Ok(())
}

/// The groups Grooming finds as the generator's `_groomingOf` lists them.
fn grooming_json(groups: &[oldbrainfix_core::GroomingGroup]) -> Value {
    use oldbrainfix_core::GroomingGroup;
    let ids = |notes: &[Note]| notes.iter().map(|n| n.id.clone()).collect::<Vec<_>>();
    Value::Array(
        groups
            .iter()
            .map(|group| match group {
                GroomingGroup::Duplicates(d) => json!({
                    "kind": "duplicates",
                    "keep": d.keep,
                    "notes": ids(&d.notes),
                }),
                GroomingGroup::Junk(j) => json!({
                    "kind": "junk",
                    "junk": j.kind.name(),
                    "notes": ids(&j.notes),
                }),
                GroomingGroup::ImportArea(a) => json!({
                    "kind": "importArea",
                    "area": a.area_id,
                    "name": a.name,
                    "count": a.count,
                    "since": dart_iso(a.since),
                }),
                GroomingGroup::OlderVersions(v) => json!({
                    "kind": "olderVersions",
                    "why": v.why.name(),
                    "keep": v.keep,
                    "notes": ids(&v.notes),
                }),
                GroomingGroup::OneSubject(o) => json!({
                    "kind": "oneSubject",
                    "why": o.why.name(),
                    "keep": o.keep,
                    "notes": ids(&o.notes),
                }),
                GroomingGroup::SameName(same) => json!({
                    "kind": "sameName",
                    "keep": same.keep,
                    "other": same.other,
                }),
                GroomingGroup::SamePerson(same) => json!({
                    "kind": "samePerson",
                    "keep": same.keep,
                    "notes": ids(&same.notes),
                }),
                GroomingGroup::EmptyPlaces { places } => json!({
                    "kind": "emptyPlaces",
                    "places": places,
                }),
            })
            .collect(),
    )
}

#[test]
fn grooming_finds_and_does_what_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::{DeviceSettings, Grooming, GroomingGroup, GroomingSection};
    use std::collections::HashSet;
    let expected = read_json(&fixtures().join("grooming").join("grooming.json"))?;
    let locked: HashSet<String> = expected["locked"]
        .as_array()
        .ok_or("locked")?
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    assert_eq!(locked.len(), 1);
    let none = HashSet::new();
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let entries = log("grooming")?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert_eq!(reads.len(), 2);
    // The ticked sections as the Dart core keeps them (obf-1271).
    {
        let setting = expected["setting"].as_str().ok_or("setting")?;
        let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
        store.set_local_setting("groomingSections", setting)?;
        let settings = DeviceSettings::new(&store);
        let ticked = settings.grooming_sections()?;
        assert_eq!(
            ticked,
            HashSet::from([GroomingSection::Junk, GroomingSection::Versions])
        );
        settings.set_grooming_sections(&ticked)?;
        assert_eq!(
            store.local_setting("groomingSections")?.as_deref(),
            Some(setting)
        );
    }
    let mut done = Vec::new();
    for (i, read) in reads.iter().enumerate() {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let grooming = Grooming::new(&store);
        let groups = grooming
            .search(&berlin, &none, &locked, &|| false)?
            .ok_or("stopped")?;
        assert_eq!(
            grooming_json(&groups),
            read["groups"],
            "after {length} entries"
        );
        // Each section on its own (obf-1271).
        for section in GroomingSection::ALL {
            let shown = HashSet::from([section]);
            let alone = grooming
                .search_in(&berlin, &none, &locked, &shown, &|| false)?
                .ok_or("stopped")?;
            assert_eq!(
                grooming_json(&alone),
                read["sections"][section.name()],
                "{} after {length} entries",
                section.name()
            );
        }
        if i > 0 {
            continue;
        }
        // Do it on what the first read found, as the generator did.
        for group in &groups {
            match group {
                GroomingGroup::Duplicates(group) => {
                    done.push(grooming.keep_duplicate(group, &berlin)?);
                }
                GroomingGroup::Junk(group) => {
                    done.push(grooming.trash_junk(group, &berlin)?);
                }
                GroomingGroup::ImportArea(_)
                | GroomingGroup::SameName(_)
                | GroomingGroup::SamePerson(_) => {}
                GroomingGroup::OlderVersions(_) | GroomingGroup::OneSubject(_) => {
                    done.push(grooming.merge_group(group)?);
                }
                GroomingGroup::EmptyPlaces { places } => {
                    done.push(grooming.delete_empty(group, places, &none, &locked)?);
                }
            }
        }
    }
    assert_eq!(json!(done), expected["done"]);
    Ok(())
}

/// The generator's `merge-kinds` scenario (obf-1236).
fn write_merge_kinds(store: &Store) -> Built {
    merge_kinds_reads(store)?;
    Ok(())
}

/// Writes the generator's `merge-kinds` scenario into `store` and reads
/// what its `_mergeKinds` reads, at the same points, as `merge_kinds.json`
/// holds it.
fn merge_kinds_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::checklists::keys as line_keys;
    use oldbrainfix_core::logins::Logins;
    use oldbrainfix_core::text_format::{CODE, MARKDOWN};
    use oldbrainfix_core::{BoxState, Boxes, StoredText};
    let notes = Notes::new(store);
    let checklists = Checklists::new(store);
    let shopping = ShoppingLists::new(store);
    let logins = Logins::new(store);
    let home = Places::new(store).add_area("Home")?.id;
    let list = |text: &str, shop: bool| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(text, Some(&home), None)?.id;
        if shop {
            shopping.make(&id)?;
        } else {
            checklists.make(&id)?;
        }
        Ok(id)
    };
    let login = |text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(text, None, None)?.id;
        logins.make(&id)?;
        Ok(id)
    };
    let plain = notes.capture("Plain", None, None)?.id;
    let code = notes.capture_as("fn main() {}", CODE, None, None)?.id;
    let packing = list("Packing\nSocks\nShirts\n  Blue", false)?;
    let more = list("More\nTent\n  Pegs\n✓ Lamp", false)?;
    let groceries = list("Groceries\nMilk\nBread\nCheese", true)?;
    let market = list("Market\nmilk \nEggs\nBREAD\ncheese", true)?;
    let bank = login("Bank\nuser: Ann\nhttps://www.bank.example/login")?;
    let same = login("Bank again\nuser:  ann \nhttps://bank.EXAMPLE/")?;
    let stranger = login("Bank\nuser: ben\nhttps://bank.example")?;
    let reps = notes.capture("Push-ups", None, None)?.id;
    Tallies::new(store).add_field(&reps, "Reps", "", None, None)?;
    let sport = notes.capture("Sport", None, None)?.id;
    Sessions::new(store).make(&sport, std::slice::from_ref(&reps), 1, SessionRule::Rolling)?;
    let named = [
        ("plain", &plain),
        ("code", &code),
        ("packing", &packing),
        ("more", &more),
        ("groceries", &groceries),
        ("market", &market),
        ("bank", &bank),
        ("same", &same),
        ("stranger", &stranger),
        ("reps", &reps),
        ("sport", &sport),
    ];
    let mut may_merge = serde_json::Map::new();
    for (a, a_id) in named {
        let mut into = serde_json::Map::new();
        for (b, b_id) in named {
            if a != b {
                into.insert(b.into(), json!(notes.may_merge_into(a_id, b_id)?));
            }
        }
        may_merge.insert(a.into(), Value::Object(into));
    }
    let mut kind_merges = serde_json::Map::new();
    for (name, id) in named {
        kind_merges.insert(name.into(), json!(notes.kind_merges(id)?));
    }
    let mut steps = Vec::new();
    let mut step = |name: &str| -> Built {
        let mut lists = serde_json::Map::new();
        for id in [&packing, &more] {
            let lines = checklists.by_note(id)?.map(|c| c.lines).unwrap_or_default();
            let shown: Vec<String> = lines
                .iter()
                .map(|l| {
                    format!(
                        "{}{}{}",
                        if l.in_group() { "  " } else { "" },
                        l.text,
                        if l.checked { " ✓" } else { "" }
                    )
                })
                .collect();
            lists.insert(id.clone(), json!(shown));
        }
        let mut lines = serde_json::Map::new();
        for id in store.entities_of_type(line_keys::TYPE_LINE)? {
            let f = store.current_fields(&id)?;
            lines.insert(
                id,
                json!({
                    "text": StoredText::read(f.get(line_keys::TEXT)).text,
                    "note": f.get(line_keys::NOTE),
                    "order": f.get(line_keys::ORDER),
                    "from": f.get(line_keys::FROM),
                    "checked": f.get(line_keys::CHECKED).is_some(),
                    "indent": f.get(line_keys::INDENT) == Some("true"),
                    "reappear": f.get(oldbrainfix_core::shopping_lists::keys::REAPPEAR),
                }),
            );
        }
        steps.push(json!({"step": name, "lists": lists, "lines": lines}));
        Ok(())
    };

    step("made")?;
    let bought = shopping
        .by_note(&groceries, &berlin)?
        .ok_or("groceries")?
        .lines;
    let marked = shopping.by_note(&market, &berlin)?.ok_or("market")?.lines;
    // A time set, as a new Line is Once (obf-1356): they stay struck.
    for line in [&bought[0], &bought[2], &marked[3]] {
        shopping.set_reappear(&line.id, Reappear::After(1, ReappearUnit::Week))?;
        shopping.check(&line.id, &berlin)?;
    }
    notes.merge(&more, &packing)?;
    step("checklist merged")?;
    notes.merge(&market, &groceries)?;
    step("shopping list merged")?;
    checklists.add(&more, "Added later", None, false)?;
    notes.undo_merge(&more)?;
    step("checklist undone")?;
    notes.undo_merge(&market)?;
    step("shopping list undone")?;
    let c = list("C\nSea", false)?;
    let b = list("B\nBee", false)?;
    let a = list("A\nAy", false)?;
    notes.merge(&a, &b)?;
    notes.merge(&b, &c)?;
    step("chained")?;
    notes.undo_merge(&b)?;
    step("middle undone")?;
    notes.undo_merge(&a)?;
    step("first undone")?;
    notes.merge_all([&a, &b], &c)?;
    step("merged at once")?;
    notes.undo_merge_all([&a, &b])?;
    step("undone at once")?;
    // A Plain Note into a list gives its lines as Lines (obf-1350).
    let trip = notes.capture("Trip\n\n  Torch \nmilk", None, None)?.id;
    notes.merge(&trip, &packing)?;
    step("plain note merged")?;
    notes.undo_merge(&trip)?;
    step("plain note undone")?;
    let buy = notes.capture("Eggs\nmilk", None, None)?.id;
    notes.merge(&buy, &groceries)?;
    step("plain note into a shopping list")?;
    // A Checklist and a Shopping List into each other (obf-1351).
    let party = list("Party\nSnacks\n  Chips\nCups", false)?;
    let cups = checklists
        .by_note(&party)?
        .and_then(|c| c.lines.last().map(|l| l.id.clone()))
        .ok_or("Cups")?;
    checklists.check(&cups)?;
    notes.merge(&party, &groceries)?;
    step("checklist into a shopping list")?;
    notes.undo_merge(&party)?;
    step("checklist back")?;
    let stall = list("Stall\nApples\nPears", true)?;
    notes.merge(&stall, &packing)?;
    step("shopping list into a checklist")?;
    notes.undo_merge(&stall)?;
    step("shopping list back")?;

    let note = notes.capture("Notes", None, None)?.id;
    let rust = notes.amend(&note, "let x = 1;")?.id;
    let words = notes.amend(&note, "Some **words**")?.id;
    let python = notes.capture("print(1)", None, None)?.id;
    notes.merge(&python, &note)?;
    notes.set_format(&rust, CODE)?;
    notes.set_code_language(&rust, Some("source.rust"))?;
    notes.set_format(&python, CODE)?;
    notes.set_code_language(&python, Some("source.python"))?;
    notes.set_format(&words, MARKDOWN)?;
    let sections: Vec<Value> = notes
        .sections(&note)?
        .into_iter()
        .map(|s| {
            json!({
                "id": s.id,
                "text": s.text,
                "textFormat": s.text_format,
                "codeLanguage": s.code_language,
            })
        })
        .collect();

    let mut splits = Vec::new();
    let mut split = |id: &str, start: usize, end: usize| -> Built {
        let made = notes.split_to_own_note(id, start, end)?;
        let left = match notes.section_by_id(id)? {
            Some(section) => Some(section.text),
            None => notes.by_id(id)?.map(|n| n.text),
        };
        splits.push(json!({
            "from": id,
            "made": {
                "id": made.id,
                "text": made.text,
                "shown": made.shown_text(),
                "textFormat": made.text_format,
                "codeLanguage": made.code_language,
                "place": made.place,
                "hidden": store.is_marked_hidden_from_ai(&made.id)?,
            },
            "left": left,
        }));
        Ok(())
    };
    let calls = notes.capture(
        "Shopping\nMilk\nEggs\n\nCall Mum\n\nBread",
        Some(&home),
        None,
    )?;
    let call = calls.text.find("Call").ok_or("Call")?;
    split(&calls.id, call, call + 8)?;
    let tasks = notes.capture_as(
        "Tâsks 🧠 ☐ first\n\n- ☐ Paint\n- ☐ Fix door\n\nDone",
        MARKDOWN,
        None,
        None,
    )?;
    let last = &tasks.boxes.last().ok_or("a Box")?.id;
    Boxes::new(store).tick(&tasks.id, last, BoxState::Done)?;
    split(
        &tasks.id,
        tasks.text.find("- ").ok_or("- ")?,
        tasks.text.find("\n\nDone").ok_or("Done")?,
    )?;
    let project = notes.capture("Project", Some(&home), None)?.id;
    let fns = notes.amend(&project, "fn a() {}\n\nfn b() {}")?.id;
    notes.set_format(&fns, CODE)?;
    notes.set_code_language(&fns, Some("source.rust"))?;
    let code2 = notes.section_by_id(&fns)?.ok_or("the Amend")?.text;
    split(&fns, code2.find("fn b").ok_or("fn b")?, code2.len())?;
    let tail = notes.capture("Merged in\nTail", None, None)?.id;
    notes.merge(&tail, &project)?;
    split(&tail, 0, 9)?;
    let secret = notes.capture("Secret\nPin 1234", None, None)?;
    store.set_hidden_from_ai(&secret.id, true)?;
    split(&secret.id, 7, secret.text.len())?;
    Ok(json!({
        "mayMerge": may_merge,
        "kindMerges": kind_merges,
        "steps": steps,
        "sections": sections,
        "splits": splits,
    }))
}

#[test]
fn notes_merge_by_kind_and_split_as_the_dart_core_has_it() -> TestResult {
    let expected = read_json(&fixtures().join("merge-kinds").join("merge_kinds.json"))?;
    let store = writer_store()?;
    let ours = merge_kinds_reads(&store)?;
    for key in ["mayMerge", "kindMerges", "sections", "splits"] {
        assert_eq!(ours[key], expected[key], "{key}");
    }
    let steps = ours["steps"].as_array().ok_or("steps")?;
    let theirs = expected["steps"].as_array().ok_or("steps")?;
    assert_eq!(steps.len(), theirs.len());
    for (ours, theirs) in steps.iter().zip(theirs) {
        assert_eq!(ours, theirs, "{}", theirs["step"]);
    }
    Ok(())
}

/// The German words of the built-in categories, as the generator's
/// `_germanCategoryWords`.
fn german_category_words() -> oldbrainfix_core::account_categories::ShownWords {
    use oldbrainfix_core::account_categories::keys;
    use oldbrainfix_core::account_notes::keys::TRANSFER_CATEGORY;
    [
        (TRANSFER_CATEGORY, "Umbuchung"),
        (keys::INCOME, "Einkommen"),
        (keys::RENT, "Miete"),
        (keys::FOOD, "Lebensmittel"),
        (keys::TRANSPORT, "Verkehr"),
        (keys::HEALTH, "Gesundheit"),
        (keys::INSURANCE, "Versicherungen"),
        (keys::LEISURE, "Freizeit"),
        (keys::SHOPPING, "Einkäufe"),
    ]
    .into_iter()
    .map(|(v, w)| (v.to_string(), w.to_string()))
    .collect()
}

/// What `store` reads of the person's categories and payee rules, as the
/// generator's `_categoriesOf` (obf-1246).
fn categories_of(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_categories::{AccountCategories, ShownWords, keys};
    use oldbrainfix_core::account_notes::keys::TRANSFER_CATEGORY;
    let probes = [
        TRANSFER_CATEGORY,
        keys::FOOD,
        keys::INCOME,
        "Pets",
        "Bread",
        "Unknown",
        "oldbrainfix.unknown",
    ];
    let payees = [
        "REWE ", "Rewe", "Bakery", "Market", "Savings", "Bus", "Shop", "Upper", "lines", "",
    ];
    let typed = [
        "",
        " transfer ",
        "oldbrainfix.transfer",
        "Umbuchung",
        "FOOD",
        "lebensmittel",
        "Groceries",
        "pets",
        "Animals",
        "Bread",
        "Garden",
        "oldbrainfix.food",
        "Two\nlines",
    ];
    let categories = AccountCategories::new(store);
    let list = categories.categories()?;
    let en = ShownWords::new();
    let de = german_category_words();
    let mut names = Vec::new();
    let mut names_de = Vec::new();
    for c in &list {
        names.push(categories.name_of(&c.value, &en)?);
        names_de.push(categories.name_of(&c.value, &de)?);
    }
    let mut name_of = serde_json::Map::new();
    for v in probes {
        name_of.insert(v.into(), json!(categories.name_of(v, &en)?));
    }
    let mut for_payee = serde_json::Map::new();
    for p in payees {
        for_payee.insert(p.into(), json!(categories.category_for_payee(p)?));
    }
    let (mut values, mut values_de) = (serde_json::Map::new(), serde_json::Map::new());
    let (mut may_add, mut may_add_de) = (serde_json::Map::new(), serde_json::Map::new());
    let mut may_rename = serde_json::Map::new();
    for t in typed {
        values.insert(t.into(), json!(categories.category_value(t, &en)?));
        values_de.insert(t.into(), json!(categories.category_value(t, &de)?));
        may_add.insert(t.into(), json!(categories.may_add(t, &en)?));
        may_add_de.insert(t.into(), json!(categories.may_add(t, &de)?));
        may_rename.insert(t.into(), json!(categories.may_rename(keys::FOOD, t, &en)?));
    }
    Ok(json!({
        "categories": list
            .iter()
            .map(|c| json!({"value": c.value, "name": c.name}))
            .collect::<Vec<_>>(),
        "names": names,
        "namesDe": names_de,
        "nameOf": name_of,
        "rules": categories
            .payee_rules()?
            .iter()
            .map(|r| json!({"payee": r.payee, "category": r.category}))
            .collect::<Vec<_>>(),
        "forPayee": for_payee,
        "values": values,
        "valuesDe": values_de,
        "mayAdd": may_add,
        "mayAddDe": may_add_de,
        "mayRename": may_rename,
    }))
}

/// The generator's `account-categories` scenario (obf-1246), with the
/// lengths of the log at its reads.
fn account_categories_steps(store: &Store) -> Result<Vec<usize>, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_categories::{AccountCategories, ShownWords, keys};
    use oldbrainfix_core::account_notes::keys::TRANSFER_CATEGORY;
    use oldbrainfix_core::person_settings::keys::ENTITY;
    let categories = AccountCategories::new(store);
    let en = ShownWords::new();
    let de = german_category_words();
    let mut reads = Vec::new();
    let mut read = || -> Result<(), Box<dyn std::error::Error>> {
        reads.push(store.all_entries()?.len());
        Ok(())
    };
    let refused = |done: oldbrainfix_core::Result<()>| -> Built {
        assert!(done.is_err(), "refused");
        Ok(())
    };
    read()?;
    categories.add_category("Pets", &en)?;
    read()?;
    categories.rename_category(keys::FOOD, " Groceries ", &en)?;
    read()?;
    categories.rename_category(keys::FOOD, "Food", &en)?;
    read()?;
    categories.rename_category(keys::RENT, "Rent", &en)?;
    read()?;
    let before = store.all_entries()?.len();
    for name in ["", "Two\nlines", "oldbrainfix.x", "PETS", " TRANSFER "] {
        refused(categories.add_category(name, &en))?;
    }
    refused(categories.add_category("umbuchung", &de))?;
    refused(categories.add_category("Lebensmittel", &de))?;
    refused(categories.rename_category(keys::FOOD, "rent", &en))?;
    refused(categories.rename_category(keys::FOOD, "Pets", &en))?;
    refused(categories.rename_category(TRANSFER_CATEGORY, "Moved", &en))?;
    assert_eq!(store.all_entries()?.len(), before);
    read()?;
    categories.remember_category(Some("REWE "), Some("Food"), &en)?;
    read()?;
    categories.remember_category(Some("Rewe"), Some("food"), &en)?;
    read()?;
    categories.remember_category(Some("Bakery"), Some(" Bread "), &en)?;
    read()?;
    categories.remember_category(Some("Market"), Some("FOOD"), &en)?;
    categories.remember_category(Some("Savings"), Some("Transfer"), &en)?;
    read()?;
    categories.remove_category(keys::FOOD)?;
    read()?;
    categories.remove_payee_rule("BAKERY")?;
    read()?;
    store.append(
        ENTITY,
        keys::CATEGORIES,
        Some(
            r#"[1,{"value":"Pets","name":"Animals"},{"value":"Pets"},{"value":"oldbrainfix.transfer"},{"value":" "},{"name":"x"},{"value":"Car","name":""},"x",{"value":"Bread","name":"Loaf"},{"value":"a\nb"}]"#,
        ),
        None,
    )?;
    store.append(ENTITY, &keys::payee_rule("Upper"), Some("Pets"), None)?;
    store.append(ENTITY, &keys::payee_rule("lines"), Some("a\nb"), None)?;
    read()?;
    categories.add_category("Boat", &en)?;
    read()?;
    categories.remove_payee_rule("Upper")?;
    read()?;
    Ok(reads)
}

/// The generator's `account-categories` scenario (obf-1246).
fn write_account_categories(store: &Store) -> Built {
    account_categories_steps(store)?;
    Ok(())
}

#[test]
fn the_persons_categories_and_payee_rules_read_as_the_dart_core_reads_them() -> TestResult {
    let dir = fixtures().join("account-categories");
    let expected = read_json(&dir.join("account_categories.json"))?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    // The replay reads at the same lengths of the log.
    let lengths: Vec<usize> = account_categories_steps(&writer_store()?)?;
    let theirs: Vec<usize> = reads
        .iter()
        .filter_map(|r| r["entries"].as_u64())
        .map(|n| n as usize)
        .collect();
    assert_eq!(lengths, theirs);
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let reader = || Store::in_memory(Box::new(move || now), || Ok(writer_key()));
    let entries = log("account-categories")?;
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = reader()?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let mut want = read.clone();
        if let Some(want) = want.as_object_mut() {
            want.remove("entries");
        }
        assert_eq!(categories_of(&store)?, want, "after {length} entries");
    }
    // With the rule of the writer's second Device, paired as its own,
    // and Ben's list and rules, which count for nothing.
    let store = reader()?;
    for entry in &entries {
        store.insert(entry)?;
    }
    insert_lines(&store, &dir.join("desk.jsonl"))?;
    insert_lines(&store, &dir.join("ben.jsonl"))?;
    store.remember_device(&oldbrainfix_core::PairedDevice {
        id: expected["desk"].as_str().ok_or("desk")?.to_string(),
        name: "Desk".to_string(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: parse_time("2026-01-02T12:00:00.000Z")?,
        shared: false,
    })?;
    let ben = expected["ben"].as_str().ok_or("ben")?;
    assert!(store.all_entries()?.iter().any(|e| e.device == ben));
    assert_eq!(categories_of(&store)?, expected["foreign"]);
    Ok(())
}

/// The inputs of the generator's `account-statements` scenario, in the
/// order its `_statementInputs` holds them.
const STATEMENT_INPUTS: [&str; 12] = [
    "camt053-02.xml",
    "camt053-08.xml",
    "sparkasse-utf8.csv",
    "sparkasse-1252.csv",
    "usd-comma.csv",
    "tab-slash.csv",
    "sparkasse-short.csv",
    "not-camt.xml",
    "one-column.csv",
    "dkb.csv",
    "dkb-overlap.csv",
    "camt053-details.xml",
];

/// The probes of the generator's `_amountProbes`, `_dateProbes`,
/// `_camtAmountProbes` and `_columnProbes`.
const STATEMENT_AMOUNTS: [&str; 23] = [
    "-12,50",
    "12,50-",
    "+3",
    "1.234,56 €",
    "1,234.56",
    "1'234.50 EUR",
    "1 234,5",
    "1.234",
    "1.234.567",
    "12,501",
    "12,5000",
    "12,5011",
    ".5",
    "1.5",
    "",
    "abc",
    "1.2,3,4",
    "--1",
    "+1-",
    "1-2",
    "10000000000000",
    "10000000000000,01",
    "٣",
];
const STATEMENT_DATES: [&str; 18] = [
    " 2026-01-05 ",
    "2026-01-05T10:00:00Z",
    "2026-01-05 10:00",
    "2026-01-05X",
    "05.01.2026 10:00",
    "5.1.2026",
    "05.01.26",
    "31.2.2026",
    "5.1.026",
    "5/1/2026",
    "13/1/2026",
    "5/1/26",
    "1.2.3.4",
    "2026-1-5",
    "2024-02-29",
    "2025-02-29",
    "５.1.2026",
    "",
];
const STATEMENT_CAMT_AMOUNTS: [&str; 9] = [
    "12.50",
    " 7 ",
    "4.500",
    "1.005",
    ".5",
    "5.",
    "-5",
    "1,5",
    "1000000000000000.00",
];
const STATEMENT_COLUMNS: [&str; 16] = [
    r#"{"date":" Tag ","amount":"Betrag","payee":""}"#,
    r#"{"date":"Tag","amount":"Betrag","text":null,"x":1}"#,
    r#"{"amount":"Betrag","date":"Tag","payee":"Name","text":"Zweck"}"#,
    "",
    "[]",
    r#""x""#,
    r#"{"date":"Tag"}"#,
    r#"{"date":"","amount":"Betrag"}"#,
    r#"{"date":"Tag","amount":1}"#,
    r#"{"date":"Tag","amount":"Betrag","payee":2}"#,
    r#"{"amount":"Betrag","date":"Tag","payeeIn":"Von","payeeOut":"An","reference":"Ref","status":"Status","text":["Zweck"," Info ","","Zweck"]}"#,
    r#"{"amount":"Betrag","date":"Tag","payee":"Name","payeeOut":"An"}"#,
    r#"{"amount":"Betrag","date":"Tag","payee":"Name","payeeIn":null}"#,
    r#"{"amount":"Betrag","date":"Tag","text":["Zweck",1]}"#,
    r#"{"amount":"Betrag","date":"Tag","text":{}}"#,
    r#"{"amount":"Betrag","date":"Tag","status":true}"#,
];

/// What the generator's `account-statements` scenario searches for once
/// its statements are in (obf-1362), its `_transactionQueries`.
const TRANSACTION_QUERIES: [&str; 19] = [
    "",
    "Stadtwerke",
    "müller",
    "REWE",
    "Gehalt",
    "SAL-2026-03",
    "e2e-strom",
    "M-4711",
    "DE98ZZZ",
    "MOBIL-0815",
    "Ausgang",
    "Mandatsreferenz",
    "Wertstellung",
    "54,99",
    "-54.99",
    "kranz kaffee",
    "parkplatz 40,00",
    "Buchhandlung",
    "Oma",
];

/// The searches of the generator's `account-statements` scenario
/// (obf-1362, ADR 0090), its `_transactionSearch`: what [`Search`] finds
/// with and without the bank details, reading every Note finding the
/// same, and what DKB's own search finds, before and after an Account not
/// Mine is added and a Transaction added, edited and removed; what
/// `find_notes` and `read_transactions` with a search hand out while the
/// AI reads the bank details and once it does not, and with DKB Hidden
/// from AI.
fn transaction_search(store: &Store, dkb: &str) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_categories::ShownWords;
    use oldbrainfix_core::account_notes::AccountNotes;
    use oldbrainfix_core::account_statements::AccountStatements;
    use oldbrainfix_core::ai_tools::ToolContent;
    let notes = Notes::new(store);
    let accounts = AccountNotes::new(store);
    let statements = AccountStatements::new(store);
    let english = ShownWords::new();
    let ids = |found: Vec<Note>| found.into_iter().map(|n| n.id).collect::<Vec<_>>();
    let searched = || -> Result<Value, Box<dyn std::error::Error>> {
        let mut out = serde_json::Map::new();
        for (key, details) in [("notes", true), ("withoutDetails", false)] {
            let mut by = serde_json::Map::new();
            for q in TRANSACTION_QUERIES {
                let indexed = ids(Search::new(store)
                    .reading_bank_details(details)
                    .notes(q, None)?);
                let scanned = ids(Search::scanning(store)
                    .reading_bank_details(details)
                    .notes(q, None)?);
                assert_eq!(indexed, scanned, "{key}: {q:?}");
                by.insert(q.to_string(), json!(indexed));
            }
            out.insert(key.to_string(), Value::Object(by));
        }
        for (key, details) in [("matching", true), ("matchingWithoutDetails", false)] {
            let mut by = serde_json::Map::new();
            for q in TRANSACTION_QUERIES {
                let found: Vec<String> = accounts
                    .transactions_matching(dkb, q, &english, details)?
                    .into_iter()
                    .map(|t| t.id)
                    .collect();
                by.insert(q.to_string(), json!(found));
            }
            out.insert(key.to_string(), Value::Object(by));
        }
        Ok(Value::Object(out))
    };
    let text = |name: &str, args: &Value| {
        store
            .read_tool(name, args, &berlin)
            .content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect::<Vec<_>>()
            .join("\n")
    };
    let asked = || -> Result<Value, Box<dyn std::error::Error>> {
        let mut transactions = serde_json::Map::new();
        for q in ["mobil", "ausgang", "parkplatz", ""] {
            let args = json!({"note": dkb, "search": q});
            transactions.insert(q.to_string(), json!(text("read_transactions", &args)));
        }
        let words = json!({"words": ["MOBIL-0815", "Stadtwerke", "SAL-2026-03", "Wertstellung"]});
        Ok(json!({
            "aiReadsDetails": statements.ai_reads_details()?,
            "findNotes": text("find_notes", &words),
            "readTransactions": transactions,
        }))
    };
    let before = searched()?;
    let on = asked()?;
    statements.set_ai_reads_details(false)?;
    let off = asked()?;
    let held = notes.capture("Anna savings", None, None)?.id;
    accounts.make(&held, "EUR")?;
    accounts.set_mine(&held, false)?;
    accounts.add(
        &held,
        Day::new(2026, 4, 12),
        5000,
        Some("Oma Erna"),
        None,
        None,
    )?;
    let late = accounts.add(
        dkb,
        Day::new(2026, 4, 12),
        -1990,
        Some("Buchladen"),
        None,
        Some("Roman"),
    )?;
    accounts.edit_transaction(
        &late.id,
        Day::new(2026, 4, 12),
        -1990,
        Some("Buchhandlung"),
        None,
        Some("Roman"),
    )?;
    let stadtwerke = accounts
        .transactions(dkb)?
        .into_iter()
        .find(|t| t.payee.as_deref() == Some("Stadtwerke"))
        .ok_or("no Stadtwerke")?;
    accounts.trash_transaction(&stadtwerke.id)?;
    let after = searched()?;
    store.set_hidden_from_ai(dkb, true)?;
    let hidden = asked()?;
    store.set_hidden_from_ai(dkb, false)?;
    Ok(json!({
        "before": before,
        "aiOn": on,
        "aiOff": off,
        "after": after,
        "hidden": hidden,
    }))
}

/// A statement's row as the generator's `_statementRow` writes it.
fn statement_row(r: &oldbrainfix_core::account_statements::StatementRow) -> Value {
    json!({
        "date": r.date.to_string(),
        "amount": r.amount,
        "payee": r.payee,
        "text": r.text,
        "reference": r.reference,
        "details": r.details.iter().map(|(n, v)| json!([n, v])).collect::<Vec<_>>(),
    })
}

/// A statement's rows as the generator's `_statementRows` writes them.
fn statement_rows(r: &oldbrainfix_core::account_statements::StatementRows) -> Value {
    use oldbrainfix_core::account_statements::StatementKind;
    json!({
        "statement": match r.kind {
            StatementKind::Camt => "camt",
            StatementKind::Csv => "csv",
        },
        "rows": r.rows.iter().map(statement_row).collect::<Vec<_>>(),
        "refused": r.refused,
        "pending": r.pending,
        "otherCurrency": r.other_currency,
        "columns": r.columns.as_ref().map(|c| c.encode()),
    })
}

/// What reading a file gives, as the generator's `_statementReading`
/// writes it.
fn statement_reading(reading: &oldbrainfix_core::account_statements::StatementReading) -> Value {
    use oldbrainfix_core::account_statements::StatementReading;
    match reading {
        StatementReading::Ready(rows) => {
            let mut out = statement_rows(rows);
            out["kind"] = json!("ready");
            out
        }
        StatementReading::Table(t) => {
            let preview = t
                .suggested
                .columns()
                .and_then(|c| t.preview(&c))
                .map(|row| statement_row(&row));
            json!({
                "kind": "table",
                "separator": t.separator.to_string(),
                "columns": t.columns,
                "suggested": {
                    "date": t.suggested.date,
                    "amount": t.suggested.amount,
                    "payeeOut": t.suggested.payee_out,
                    "payeeIn": t.suggested.payee_in,
                    "text": t.suggested.text,
                    "status": t.suggested.status,
                    "reference": t.suggested.reference,
                },
                "preview": preview,
            })
        }
        StatementReading::NoStatement => json!({"kind": "none"}),
    }
}

/// Writes the generator's `account-statements` scenario (obf-1247) into
/// `store`, its inputs read from the fixture, and reads what its
/// `_accountStatements` reads, as `account_statements.json` holds it.
fn account_statements_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_categories::{AccountCategories, keys as category_keys};
    use oldbrainfix_core::account_notes::AccountNotes;
    use oldbrainfix_core::account_statements::{
        self as statements, AccountStatements, ImportColumns, StatementReading, StatementRows,
        keys as statement_keys,
    };
    use oldbrainfix_core::ai_tools::ToolContent;
    use oldbrainfix_core::person_settings::keys as setting_keys;
    use std::cell::RefCell;
    type Steps = Vec<Value>;
    let dir = fixtures().join("account-statements").join("inputs");
    let notes = Notes::new(store);
    let accounts = AccountNotes::new(store);
    let reader = AccountStatements::new(store);
    let giro = notes.capture("Giro", None, None)?.id;
    accounts.make(&giro, "EUR")?;
    let checking = notes.capture("Checking", None, None)?.id;
    accounts.make(&checking, "USD")?;
    let cash = notes.capture("Cash", None, None)?.id;
    accounts.make(&cash, "EUR")?;
    AccountCategories::new(store).set_payee_rule("REWE Markt GmbH", Some(category_keys::FOOD))?;
    let names = RefCell::new(vec![
        (giro.clone(), "Giro"),
        (checking.clone(), "Checking"),
        (cash.clone(), "Cash"),
    ]);
    let name = |id: &str| {
        names
            .borrow()
            .iter()
            .find(|(i, _)| i == id)
            .map(|(_, n)| *n)
    };
    let mut steps: Steps = Vec::new();
    let read = |steps: &mut Steps,
                account: &str,
                file: &str|
     -> Result<StatementReading, Box<dyn std::error::Error>> {
        let reading = reader.read(account, &std::fs::read(dir.join(file))?)?;
        let mut step = statement_reading(&reading);
        step["read"] = json!(file);
        step["account"] = json!(name(account));
        steps.push(step);
        Ok(reading)
    };
    let imported = |steps: &mut Steps,
                    account: &str,
                    rows: &StatementRows|
     -> Result<Vec<String>, Box<dyn std::error::Error>> {
        let done = reader.import_rows(account, rows)?;
        steps.push(json!({
            "imported": name(account),
            "added": done.added,
            "skipped": done.skipped,
            "refused": done.refused,
            "pending": done.pending,
            "otherCurrency": done.other_currency,
            "entries": store.all_entries()?.len(),
        }));
        Ok(done.added)
    };
    let ready = |reading: StatementReading| -> Result<StatementRows, Box<dyn std::error::Error>> {
        match reading {
            StatementReading::Ready(rows) => Ok(rows),
            _ => Err("not ready".into()),
        }
    };
    let chosen = |reading: StatementReading,
                  columns: Option<ImportColumns>|
     -> Result<StatementRows, Box<dyn std::error::Error>> {
        let StatementReading::Table(t) = reading else {
            return Err("no table".into());
        };
        let c = columns
            .or_else(|| t.suggested.columns())
            .ok_or("no columns")?;
        Ok(t.rows_with(&c))
    };
    let january = ready(read(&mut steps, &giro, "camt053-02.xml")?)?;
    imported(&mut steps, &giro, &january)?;
    let again = ready(read(&mut steps, &giro, "camt053-02.xml")?)?;
    imported(&mut steps, &giro, &again)?;
    let february = ready(read(&mut steps, &giro, "camt053-08.xml")?)?;
    imported(&mut steps, &giro, &february)?;
    let csv = chosen(read(&mut steps, &giro, "sparkasse-utf8.csv")?, None)?;
    imported(&mut steps, &giro, &csv)?;
    let march = ready(read(&mut steps, &giro, "sparkasse-1252.csv")?)?;
    let added = imported(&mut steps, &giro, &march)?;
    reader.undo_import(&added)?;
    steps.push(json!({"undone": added, "entries": store.all_entries()?.len()}));
    let march = ready(read(&mut steps, &giro, "sparkasse-1252.csv")?)?;
    imported(&mut steps, &giro, &march)?;
    read(&mut steps, &giro, "sparkasse-short.csv")?;
    let usd = chosen(read(&mut steps, &checking, "usd-comma.csv")?, None)?;
    imported(&mut steps, &checking, &usd)?;
    let columns = ImportColumns::of(
        "Datum",
        "Betrag",
        Some("Name"),
        Some("Name"),
        &[],
        None,
        None,
    );
    let tab = chosen(read(&mut steps, &cash, "tab-slash.csv")?, columns)?;
    imported(&mut steps, &cash, &tab)?;
    read(&mut steps, &cash, "tab-slash.csv")?;
    read(&mut steps, &giro, "not-camt.xml")?;
    read(&mut steps, &giro, "one-column.csv")?;
    // A value written before obf-1362 still reads, and an import by it
    // writes nothing new.
    store.append(
        setting_keys::ENTITY,
        &statement_keys::import_columns(&cash),
        Some(r#"{"amount":"Betrag","date":"Datum","payee":"Name","text":"Memo"}"#),
        None,
    )?;
    let old = ready(read(&mut steps, &cash, "tab-slash.csv")?)?;
    imported(&mut steps, &cash, &old)?;
    let dkb = notes.capture("DKB", None, None)?.id;
    accounts.make(&dkb, "EUR")?;
    names.borrow_mut().push((dkb.clone(), "DKB"));
    accounts.add(
        &dkb,
        Day::new(2026, 3, 29),
        -250,
        Some("Café Kranz"),
        None,
        None,
    )?;
    accounts.add(&dkb, Day::new(2026, 3, 26), -4120, Some("Rewe"), None, None)?;
    let StatementReading::Table(march) = read(&mut steps, &dkb, "dkb.csv")? else {
        return Err("no table".into());
    };
    let suggested = march.suggested.columns().ok_or("no columns")?;
    let text: Vec<&str> = suggested
        .text
        .iter()
        .map(String::as_str)
        .chain(["Umsatztyp"])
        .collect();
    let texts = ImportColumns::of(
        &suggested.date,
        &suggested.amount,
        suggested.payee_out.as_deref(),
        suggested.payee_in.as_deref(),
        &text,
        suggested.status.as_deref(),
        suggested.reference.as_deref(),
    )
    .ok_or("no columns")?;
    steps.push(json!({
        "columns": texts.encode(),
        "preview": march.preview(&texts).map(|row| statement_row(&row)),
    }));
    imported(&mut steps, &dkb, &march.rows_with(&suggested))?;
    let overlap = ready(read(&mut steps, &dkb, "dkb-overlap.csv")?)?;
    imported(&mut steps, &dkb, &overlap)?;
    let april = ready(read(&mut steps, &dkb, "camt053-details.xml")?)?;
    imported(&mut steps, &dkb, &april)?;
    let transactions_read = || {
        let out = store.read_tool("read_transactions", &json!({"note": dkb}), &berlin);
        out.content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect::<Vec<_>>()
            .join("\n")
    };
    let hidden = transactions_read();
    reader.set_ai_reads_details(true)?;
    let handed = transactions_read();
    steps.push(json!({
        "readTransactions": hidden,
        "aiReadsDetails": reader.ai_reads_details()?,
        "readTransactionsOn": handed,
    }));
    let mut held = serde_json::Map::new();
    for (id, name) in names.borrow().iter() {
        let transactions: Vec<Value> = accounts
            .transactions(id)?
            .iter()
            .map(|t| {
                json!({
                    "id": t.id,
                    "date": t.date.to_string(),
                    "amount": t.amount,
                    "payee": t.payee,
                    "category": t.category,
                    "text": t.text,
                    "reference": t.reference,
                    "details": t.details.iter().map(|(n, v)| json!([n, v])).collect::<Vec<_>>(),
                })
            })
            .collect();
        held.insert(
            name.to_string(),
            json!({
                "balance": accounts.balance(id)?,
                "columns": reader.import_columns(id)?.map(|c| c.encode()),
                "transactions": transactions,
            }),
        );
    }
    let mut decoded = serde_json::Map::new();
    for file in STATEMENT_INPUTS {
        decoded.insert(
            file.to_string(),
            json!(statements::decode(&std::fs::read(dir.join(file))?)),
        );
    }
    let mut amounts = serde_json::Map::new();
    for currency in ["EUR", "KWD", "JPY"] {
        let read: serde_json::Map<String, Value> = STATEMENT_AMOUNTS
            .iter()
            .map(|p| {
                (
                    p.to_string(),
                    json!(statements::csv_amount(p, Some(currency))),
                )
            })
            .collect();
        amounts.insert(currency.to_string(), Value::Object(read));
    }
    let mut dates = serde_json::Map::new();
    for month_first in [false, true] {
        let read: serde_json::Map<String, Value> = STATEMENT_DATES
            .iter()
            .map(|p| {
                let day = statements::csv_date(p, month_first).map(|d| d.to_string());
                (p.to_string(), json!(day))
            })
            .collect();
        dates.insert(month_first.to_string(), Value::Object(read));
    }
    let camt_amounts: serde_json::Map<String, Value> = STATEMENT_CAMT_AMOUNTS
        .iter()
        .map(|p| {
            (
                p.to_string(),
                json!(statements::camt_amount(p, Some("EUR"))),
            )
        })
        .collect();
    let stored: serde_json::Map<String, Value> = STATEMENT_COLUMNS
        .iter()
        .map(|p| {
            let read = ImportColumns::read(Some(p)).map(|c| c.encode());
            (p.to_string(), json!(read))
        })
        .collect();
    let search = transaction_search(store, &dkb)?;
    Ok(json!({
        "steps": steps,
        "accounts": held,
        "decoded": decoded,
        "amounts": amounts,
        "dates": dates,
        "camtAmounts": camt_amounts,
        "storedColumns": stored,
        "search": search,
    }))
}

/// The generator's `account-statements` scenario (obf-1247).
fn write_account_statements(store: &Store) -> Built {
    account_statements_reads(store)?;
    Ok(())
}

#[test]
fn bank_statements_read_and_import_as_the_dart_core_has_them() -> TestResult {
    let expected = read_json(
        &fixtures()
            .join("account-statements")
            .join("account_statements.json"),
    )?;
    let ours = account_statements_reads(&writer_store()?)?;
    let steps = ours["steps"].as_array().ok_or("steps")?;
    let theirs = expected["steps"].as_array().ok_or("steps")?;
    assert_eq!(steps.len(), theirs.len());
    for (ours, theirs) in steps.iter().zip(theirs) {
        assert_eq!(ours, theirs);
    }
    assert_eq!(ours, expected);
    Ok(())
}

/// Writes the generator's `calendar-files` scenario (obf-1407) into
/// `store`, its files read from the fixture, and reads what its
/// `_calendarFiles` reads, as `calendar_files.json` holds it.
fn calendar_files_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::calendar_files::{CalendarFiles, is_calendar_file};
    let dir = fixtures().join("calendar-files").join("inputs");
    let notes = Notes::new(store);
    let routines = Routines::new(store);
    let files = CalendarFiles::new(store);
    let work = Places::new(store).add_area("Work")?.id;
    let trip = notes.capture("Trip", Some(&work), None)?.id;
    let later = notes.capture("Later", None, None)?.id;
    let daily = schedule(
        Day::new(2026, 1, 1),
        &[at(8, 0)?, at(20, 0)?],
        Some("FREQ=DAILY"),
    )?;
    routines.create("Pills", &daily)?;
    let mut steps: Vec<Value> = Vec::new();
    let mut step = |file: &str, note: &str| -> Result<Vec<String>, Box<dyn std::error::Error>> {
        let bytes = std::fs::read(dir.join(file))?;
        let events = files.read(&bytes, &berlin)?;
        let made = files.import_into(note, &bytes, &berlin)?;
        let events = events.map(|events| {
            events
                .iter()
                .map(|e| {
                    json!({
                        "rule": e.rule.as_ref().map(Recurrence::format),
                        "skip": e.skip.map(|s| s.name()),
                        "start": e.start.map(|s| s.key()),
                        "text": e.text,
                        "title": e.title,
                        "uid": e.uid,
                        "zone": e.zone,
                    })
                })
                .collect::<Vec<Value>>()
        });
        steps.push(json!({
            "entries": store.all_entries()?.len(),
            "events": events,
            "file": file,
            "made": made,
        }));
        Ok(made)
    };
    step("google.ics", &trip)?;
    step("google.ics", &trip)?;
    let made = step("outlook.ics", &later)?;
    routines.trash_note(made.first().ok_or("the dentist")?)?;
    step("outlook.ics", &later)?;
    step("own.ics", &trip)?;
    step("no-calendar.ics", &trip)?;
    let told: Vec<bool> = [
        ("Trip.ICS", "application/octet-stream"),
        ("invite", "Text/Calendar; method=REQUEST"),
        ("ics", "application/octet-stream"),
        ("trip.ics.pdf", "application/pdf"),
    ]
    .iter()
    .map(|(name, media_type)| is_calendar_file(name, media_type))
    .collect();
    Ok(json!({ "calendarFiles": told, "steps": steps }))
}

/// The generator's `calendar-files` scenario (obf-1407).
fn write_calendar_files(store: &Store) -> Built {
    calendar_files_reads(store)?;
    Ok(())
}

#[test]
fn calendar_files_read_and_import_as_the_dart_core_has_them() -> TestResult {
    let expected = read_json(
        &fixtures()
            .join("calendar-files")
            .join("calendar_files.json"),
    )?;
    let ours = calendar_files_reads(&writer_store()?)?;
    let steps = ours["steps"].as_array().ok_or("steps")?;
    let theirs = expected["steps"].as_array().ok_or("steps")?;
    assert_eq!(steps.len(), theirs.len());
    for (ours, theirs) in steps.iter().zip(theirs) {
        assert_eq!(ours, theirs);
    }
    assert_eq!(ours, expected);
    Ok(())
}

/// The generator's `accounts` scenario (obf-1245).
fn write_accounts(store: &Store) -> Built {
    accounts_reads(store)?;
    Ok(())
}

/// Writes the generator's `accounts` scenario into `store` and reads what
/// its `_accounts` reads, at the same points, as `accounts.json` holds it.
fn accounts_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_notes::{
        self, AccountMonth, AccountNotes, AccountTransaction, MAX_AMOUNT, account_currencies, keys,
        transaction_keys,
    };
    use oldbrainfix_core::note_kinds::NoteKind;
    let notes = Notes::new(store);
    let accounts = AccountNotes::new(store);
    let giro = notes
        .capture("Giro\nThe current account at the bank", None, None)?
        .id;
    let yen = notes.capture("Tokyo trip", None, None)?.id;
    let dinar = notes.capture("Kuwait", None, None)?.id;
    let old = notes.capture("Old book", None, None)?.id;
    let plain = notes.capture("Buy bread", None, None)?.id;
    let packing = notes.capture("Packing", None, None)?.id;
    Checklists::new(store).make(&packing)?;
    let all = [&giro, &yen, &dinar, &old, &plain, &packing];
    let transaction = |t: &AccountTransaction| {
        json!({
            "id": t.id,
            "note": t.note_id,
            "date": t.date.to_string(),
            "amount": t.amount,
            "payee": t.payee,
            "category": t.category,
            "text": t.text,
            "written": dart_iso(t.written),
            "trashed": t.is_trashed,
            "transfer": t.is_transfer(),
        })
    };
    let month = |m: &AccountMonth| {
        json!({
            "month": m.month,
            "income": m.income,
            "spending": m.spending,
            "categories": m
                .categories
                .iter()
                .map(|(category, sum)| json!({"category": category, "sum": sum}))
                .collect::<Vec<_>>(),
        })
    };
    let totals = |ids: &[&str]| -> Result<Value, Box<dyn std::error::Error>> {
        Ok(json!(
            accounts
                .totals(ids.iter().copied())?
                .iter()
                .map(|t| json!({"currency": t.currency, "balance": t.balance}))
                .collect::<Vec<_>>()
        ))
    };
    let mut steps: Vec<Value> = Vec::new();
    let mut step = |name: &str| -> Result<(), Box<dyn std::error::Error>> {
        let mut read = serde_json::Map::new();
        for id in all {
            let account = accounts
                .by_note(id)?
                .map(|a| json!({"currency": a.currency, "decimals": a.decimals()}));
            read.insert(
                id.clone(),
                json!({
                    "kind": kind_name(NoteKind::of(store, id)?),
                    "mayMake": accounts.may_make(id)?,
                    "mayAddTo": accounts.may_add_to(id)?,
                    "account": account,
                    "transactions": accounts.transactions(id)?.iter().map(transaction).collect::<Vec<_>>(),
                    "balance": accounts.balance(id)?,
                    "months": accounts.months(id, None, None)?.iter().map(month).collect::<Vec<_>>(),
                }),
            );
        }
        let ids = accounts.accounts()?;
        let refs: Vec<&str> = ids.iter().map(String::as_str).collect();
        steps.push(json!({
            "step": name,
            "notes": read,
            "accounts": ids,
            "totals": totals(&refs)?,
        }));
        Ok(())
    };
    step("notes")?;
    accounts.make(&giro, "EUR")?;
    accounts.make(&yen, "JPY")?;
    accounts.make(&dinar, "KWD")?;
    accounts.make(&old, "EUR")?;
    step("made")?;
    let mut refused: Vec<&str> = Vec::new();
    let mut refuse = |what: &'static str, result: oldbrainfix_core::Result<()>| {
        if result.is_err() {
            refused.push(what);
        }
    };
    let day = Day::new;
    refuse("lower case", accounts.make(&plain, "eur"));
    refuse("four letters", accounts.make(&plain, "EURO"));
    refuse("no currency", accounts.make(&plain, ""));
    refuse("made twice", accounts.make(&giro, "EUR"));
    refuse("a Checklist", accounts.make(&packing, "EUR"));
    refuse(
        "a Plain Note",
        accounts
            .add(&plain, day(2026, 1, 5), 100, None, None, None)
            .map(drop),
    );
    refuse(
        "beyond 10^15",
        accounts
            .add(&giro, day(2026, 1, 5), MAX_AMOUNT + 1, None, None, None)
            .map(drop),
    );
    refuse(
        "two lines",
        accounts
            .add(
                &giro,
                day(2026, 1, 5),
                100,
                Some("Bakery\nSecond"),
                None,
                None,
            )
            .map(drop),
    );
    let salary = accounts.add(
        &giro,
        day(2026, 1, 31),
        250000,
        Some("Employer"),
        Some("Salary"),
        None,
    )?;
    let bread = accounts.add(
        &giro,
        day(2026, 2, 2),
        -350,
        Some(" Bakery "),
        Some("Food"),
        Some("Rye bread"),
    )?;
    let apples = accounts.add(
        &giro,
        day(2026, 2, 2),
        -120,
        Some("Market"),
        Some("🍎"),
        None,
    )?;
    let moved = accounts.add(
        &giro,
        day(2026, 2, 10),
        -50000,
        None,
        Some(keys::TRANSFER_CATEGORY),
        Some("To savings"),
    )?;
    let wide = accounts.add(&giro, day(2026, 2, 12), -999, None, Some("\u{FF21}"), None)?;
    let late = accounts.add(
        &giro,
        day(2026, 1, 3),
        MAX_AMOUNT,
        Some("Lottery"),
        Some(""),
        None,
    )?;
    accounts.add(&yen, day(2026, 3, 1), -1500, Some("Ramen"), None, None)?;
    accounts.add(&dinar, day(2026, 3, 1), 12345, None, None, None)?;
    accounts.add(&old, day(2025, 12, 31), -MAX_AMOUNT, None, None, None)?;
    step("added")?;
    accounts.edit_transaction(
        &bread.id,
        day(2026, 2, 3),
        -380,
        Some("Bakery"),
        Some("Food"),
        None,
    )?;
    accounts.trash_transaction(&apples.id)?;
    step("changed")?;
    accounts.restore_transaction(&apples.id)?;
    accounts.trash_transaction(&late.id)?;
    refuse(
        "a removed one changed",
        accounts.edit_transaction(&late.id, day(2026, 1, 3), 1, None, None, None),
    );
    refuse(
        "one not removed restored",
        accounts.restore_transaction(&bread.id),
    );
    refuse("no Transaction", accounts.trash_transaction(&giro));
    step("restored")?;
    // Values as no app writes them.
    let raw = |id: &str, fields: &[(&str, &str)]| {
        store.batch(|| {
            for (key, value) in fields {
                store.append(id, key, Some(value), None)?;
            }
            Ok(())
        })
    };
    let of = |note: &str, date: &str, amount: &str| -> Vec<(&str, String)> {
        vec![
            (
                transaction_keys::TYPE,
                transaction_keys::TYPE_TRANSACTION.into(),
            ),
            (transaction_keys::NOTE, note.into()),
            (transaction_keys::DATE, date.into()),
            (transaction_keys::AMOUNT, amount.into()),
        ]
    };
    let raw_of = |id: &str, note: &str, date: &str, amount: &str| {
        let fields = of(note, date, amount);
        let fields: Vec<(&str, &str)> = fields.iter().map(|(k, v)| (*k, v.as_str())).collect();
        raw(id, &fields)
    };
    raw_of("transaction:dot", &giro, "2026-02-20", "1.5")?;
    raw_of("transaction:zeros", &giro, "2026-02-20", "007")?;
    raw_of("transaction:minus-zero", &giro, "2026-02-20", "-0")?;
    raw_of(
        "transaction:beyond",
        &giro,
        "2026-02-20",
        "1000000000000001",
    )?;
    raw_of("transaction:no-day", &giro, "2026-02-30", "100")?;
    raw(
        "transaction:empty",
        &[
            (transaction_keys::TYPE, transaction_keys::TYPE_TRANSACTION),
            (transaction_keys::NOTE, &giro),
        ],
    )?;
    raw_of("transaction:plain", &plain, "2026-02-20", "100")?;
    raw_of("transaction:zero", &dinar, "2026-02-20", "0")?;
    raw(&old, &[(keys::CURRENCY, "euro")])?;
    step("raw")?;
    let wide = accounts.transaction_by_id(&wide.id)?.ok_or("wide")?;
    let mut ranges = serde_json::Map::new();
    for (name, from, until) in [
        ("february", Some(day(2026, 2, 1)), Some(day(2026, 2, 28))),
        ("from", Some(day(2026, 2, 3)), None),
        ("until", None, Some(day(2026, 1, 31))),
        ("none", Some(day(2027, 1, 1)), None),
    ] {
        let months: Vec<Value> = accounts
            .months(&giro, from, until)?
            .iter()
            .map(month)
            .collect();
        ranges.insert(name.into(), json!(months));
    }
    // The Finances page's "This month" of every Note (obf-1283).
    let mut month_totals = serde_json::Map::new();
    for d in [
        day(2025, 12, 1),
        day(2026, 1, 15),
        day(2026, 2, 28),
        day(2026, 3, 1),
        day(2027, 1, 1),
    ] {
        let read: Vec<Value> = accounts
            .month_totals(all.iter().map(|id| id.as_str()), d)?
            .iter()
            .map(|t| {
                json!({
                    "currency": t.currency,
                    "income": t.income,
                    "spending": t.spending,
                    "left": t.left(),
                    "mostSpent": t
                        .most_spent
                        .iter()
                        .map(|(c, s)| json!({"category": c, "sum": s}))
                        .collect::<Vec<_>>(),
                })
            })
            .collect();
        month_totals.insert(d.to_string(), json!(read));
    }
    let currencies = [Some("EUR"), Some("JPY"), Some("KWD"), Some("XYZ"), None];
    let shown = [
        0,
        1,
        -1,
        5,
        -5,
        99,
        100,
        -100,
        123456,
        -123456,
        MAX_AMOUNT,
        -MAX_AMOUNT,
        i64::MAX,
        i64::MIN,
    ];
    let mut formatted = Vec::new();
    for currency in currencies {
        for amount in shown {
            formatted.push(json!({
                "currency": currency,
                "amount": amount,
                "point": account_notes::format_amount(amount, currency, "."),
                "comma": account_notes::format_amount(amount, currency, ","),
            }));
        }
    }
    let typed = [
        "0",
        "1",
        "-1",
        "+5",
        "01",
        "007",
        "-0",
        "1.",
        ".5",
        "1.5",
        "1,5",
        "-1.25",
        "1.234",
        "1.234,56",
        "1 000",
        " 12 ",
        "12a",
        "",
        "-",
        "+",
        "١٢",
        "1000000000000000",
        "1000000000000001",
        "-1000000000000000",
        "-1000000000000001",
        "10000000000000.00",
        "10000000000000.01",
        "1000000000000000000000000000000000000000",
    ];
    let mut parsed = Vec::new();
    for currency in currencies {
        for text in typed {
            parsed.push(json!({
                "currency": currency,
                "typed": text,
                "amount": account_notes::parse_amount(text, currency),
            }));
        }
    }
    let mut stored = serde_json::Map::new();
    for value in [
        "0",
        "-0",
        "12",
        "-12",
        "012",
        "+12",
        "1.5",
        " 1",
        "",
        "1000000000000000",
        "1000000000000001",
        "-1000000000000000",
        "-1000000000000001",
        "99999999999999999999",
    ] {
        stored.insert(value.into(), json!(account_notes::amount_of(Some(value))));
    }
    let limit = i64::MAX;
    let held = json!({
        "over": account_notes::sum_held([limit, 1]),
        "under": account_notes::sum_held([-limit - 1, -1]),
        "sum": account_notes::sum_held([limit, limit, -1]),
        "down": account_notes::sum_held([-limit, -limit, 1]),
        "back": account_notes::sum_held([limit, 1, -10]),
    });
    let decimals_table: serde_json::Map<String, Value> = account_currencies::DECIMALS
        .iter()
        .map(|(code, d)| ((*code).to_string(), json!(d)))
        .collect();
    let regions: serde_json::Map<String, Value> = account_currencies::REGIONS
        .iter()
        .map(|(region, code)| ((*region).to_string(), json!(code)))
        .collect();
    let mut for_region = serde_json::Map::new();
    for region in ["DE", "de", "dE", "JP", "KW", "XX", "", "DEU", "ü"] {
        for_region.insert(region.into(), json!(account_currencies::for_region(region)));
    }
    let mut decimals = serde_json::Map::new();
    for code in ["EUR", "JPY", "KWD", "CLF", "XYZ", "eur", ""] {
        decimals.insert(code.into(), json!(account_currencies::decimals(Some(code))));
    }
    let mut code_of = serde_json::Map::new();
    for typed in [" eur ", "Eur", "EURO", "E1R", "", "ÄBC", "ｅｕｒ"] {
        code_of.insert(typed.into(), json!(account_currencies::code_of(typed)));
    }
    // The totals as the Dart core reads them, before the dinar account
    // is made someone else's below.
    let totals_before = json!({
        "giro and dinar": totals(&[&giro, &dinar])?,
        "twice": totals(&[&giro, &giro, &plain])?,
        "none": totals(&[])?,
    });
    // Bank accounts a Person holds (obf-1363, ADR 0092): the IBAN, BIC
    // and holder, Mine, a currency given later, search by IBAN.
    let bank = {
        use oldbrainfix_core::account_notes::{AccountDetails, ibans};
        use oldbrainfix_core::person_notes::PersonNotes;
        let details =
            |iban: Option<&str>, bic: Option<&str>, holder: Option<&str>| AccountDetails {
                iban: iban.map(str::to_string),
                bic: bic.map(str::to_string),
                holder: holder.map(str::to_string),
            };
        let mut refused: Vec<&str> = Vec::new();
        let mut refuse = |what: &'static str, result: oldbrainfix_core::Result<()>| {
            if result.is_err() {
                refused.push(what);
            }
        };
        let anna = PersonNotes::new(store).add("Anna Weber", None)?;
        let held = accounts.add_bank_account(
            &anna,
            "",
            &details(
                Some("de89 3704 0044 0532 0130 00"),
                Some("cobadeffxxx"),
                Some(" Anna Weber "),
            ),
        )?;
        let named = accounts.add_bank_account(
            &anna,
            "Sparkasse",
            &details(Some("DE88 3704 0044 0532 0130 00"), None, None),
        )?;
        accounts.set_details(
            &giro,
            &details(Some("GB82 WEST 1234 5698 7654 32"), None, Some("Ann")),
        )?;
        accounts.set_mine(&dinar, false)?;
        refuse(
            "nothing to hold",
            accounts
                .add_bank_account(&anna, "", &details(None, None, None))
                .map(drop),
        );
        refuse(
            "a holder of two lines",
            accounts
                .add_bank_account(&anna, "", &details(Some("DE89"), None, Some("Anna\nWeber")))
                .map(drop),
        );
        refuse(
            "no Person",
            accounts
                .add_bank_account(&plain, "", &details(Some("DE89"), None, None))
                .map(drop),
        );
        refuse("Mine of no Account", accounts.set_mine(&plain, false));
        accounts.add(&held, day(2026, 3, 2), -2500, Some("Anna"), None, None)?;
        refuse("yen once it holds one", accounts.set_currency(&held, "JPY"));
        accounts.set_currency(&held, "EUR")?;
        refuse("a currency twice", accounts.set_currency(&held, "CHF"));
        refuse("a currency it has", accounts.set_currency(&giro, "USD"));
        accounts.set_mine(&held, true)?;
        // Values as no app writes them.
        store.append(
            &old,
            keys::IBAN,
            Some(" de89 3704 0044 0532 0130 00\n"),
            None,
        )?;
        store.append(&yen, keys::MINE, Some("no"), None)?;
        let none = HashSet::new();
        let mut read = serde_json::Map::new();
        for id in all.iter().copied().chain([&held, &named]) {
            let value = match accounts.by_note(id)? {
                None => Value::Null,
                Some(a) => {
                    let holders: Vec<Value> = accounts
                        .holders_of(id, &none)?
                        .iter()
                        .map(|h| json!({"person": h.person.id, "name": h.name}))
                        .collect();
                    json!({
                        "currency": a.currency,
                        "iban": a.iban,
                        "ibanValid": a.iban_valid(),
                        "bic": a.bic,
                        "holder": a.holder,
                        "mine": a.is_mine,
                        "maySetCurrency": accounts.may_set_currency(id, None)?,
                        "holders": holders,
                    })
                }
            };
            read.insert(id.clone(), value);
        }
        let all_accounts = accounts.all_accounts()?;
        let all_refs: Vec<&str> = all_accounts.iter().map(String::as_str).collect();
        let held_by: Vec<Value> = accounts
            .accounts_held_by(&anna, &none)?
            .iter()
            .map(|a| json!({"note": a.note.id, "iban": a.account.iban}))
            .collect();
        let mut search = serde_json::Map::new();
        for query in [
            "DE89 3704 0044 0532 0130 00",
            "de89370400440532013000",
            "gb82 west",
            "0532 0130",
            "DE88370400440532013000",
            "DE89 37040044",
        ] {
            let found: Vec<String> = Search::new(store)
                .notes(query, None)?
                .into_iter()
                .map(|n| n.id)
                .collect();
            search.insert(query.into(), json!(found));
        }
        let iban_reads: Vec<Value> = [
            "DE89 3704 0044 0532 0130 00",
            "de89370400440532013000",
            "DE88 3704 0044 0532 0130 00",
            "GB82 WEST 1234 5698 7654 32",
            "NO9386011117947",
            " de89\u{a0}3704\u{2003}0044\t0532 0130 00 ",
            "DE89 3704 0044 0532 0130 0é",
            "DE89 3704 0044 0532 0130 0\u{1F600}",
            "ｄｅ89 3704",
            "89DE 3704 0044 0532 0130 00",
            "DE89",
            "",
        ]
        .iter()
        .map(|typed| {
            json!({
                "typed": typed,
                "compact": ibans::compact(typed),
                "grouped": ibans::grouped(typed),
                "valid": ibans::is_valid(typed),
            })
        })
        .collect();
        json!({
            "refused": refused,
            "notes": read,
            "accounts": accounts.accounts()?,
            "allAccounts": all_accounts,
            "totals": totals(&all_refs)?,
            "heldBy": held_by,
            "search": search,
            "ibans": iban_reads,
        })
    };
    // Payment cards kept in an Account (obf-1379, ADR 0093): the number,
    // expiry, name on the card and code, the number masked, checked by
    // Luhn and found by its last four digits only.
    let card = {
        use oldbrainfix_core::account_notes::{CardDetails, cards};
        let details = |number: Option<&str>,
                       expiry: Option<&str>,
                       name_on_card: Option<&str>,
                       code: Option<&str>| CardDetails {
            number: number.map(str::to_string),
            expiry: expiry.map(str::to_string),
            name_on_card: name_on_card.map(str::to_string),
            code: code.map(str::to_string),
        };
        let mut refused: Vec<&str> = Vec::new();
        let mut refuse = |what: &'static str, result: oldbrainfix_core::Result<()>| {
            if result.is_err() {
                refused.push(what);
            }
        };
        let visa = accounts.add_card(
            " Visa ",
            "EUR",
            &details(
                Some("4111 1111 1111 1111"),
                Some("05/27"),
                Some(" ADA LOVELACE "),
                Some(" 737 "),
            ),
        )?;
        let nameless = accounts.add_card(
            "",
            "USD",
            &details(Some("4012-8888-8888-1881"), None, None, None),
        )?;
        accounts.set_card(
            &giro,
            &details(
                Some("5555 5555 5555 4444"),
                Some("2025-12"),
                Some("Ann"),
                Some("8642"),
            ),
        )?;
        accounts.set_card(
            &visa,
            &details(
                Some("4111 1111 1111 1112"),
                Some("5/2027"),
                Some("ADA LOVELACE"),
                None,
            ),
        )?;
        refuse(
            "nothing to name it by",
            accounts
                .add_card(" ", "EUR", &details(None, None, None, Some("123")))
                .map(drop),
        );
        refuse(
            "no currency code",
            accounts
                .add_card("Visa", "eur", &details(None, None, None, None))
                .map(drop),
        );
        refuse(
            "a number too short",
            accounts.set_card(&giro, &details(Some("4111 1111 111"), None, None, None)),
        );
        refuse(
            "a number with a letter",
            accounts.set_card(
                &giro,
                &details(Some("4111 1111 1111 111O"), None, None, None),
            ),
        );
        refuse(
            "a month 13",
            accounts.set_card(&giro, &details(None, Some("13/27"), None, None)),
        );
        refuse(
            "a name of two lines",
            accounts.set_card(&giro, &details(None, None, Some("Ann\nB"), None)),
        );
        refuse(
            "a code of two lines",
            accounts.set_card(&giro, &details(None, None, None, Some("1\n2"))),
        );
        refuse(
            "no Account",
            accounts.set_card(
                &plain,
                &details(Some("4111 1111 1111 1111"), None, None, None),
            ),
        );
        // Values as no app writes them.
        store.append(&yen, keys::CARD_NUMBER, Some(" 4111 1111 1111 1111 "), None)?;
        store.append(&dinar, keys::CARD_NUMBER, Some("4111"), None)?;
        store.append(&dinar, keys::CARD_EXPIRY, Some("2027-13"), None)?;
        store.append(&old, keys::CARD_EXPIRY, Some(" 2027-05 "), None)?;
        store.append(&plain, keys::CARD_NUMBER, Some("4111111111111111"), None)?;
        let mut read = serde_json::Map::new();
        for id in all.iter().copied().chain([&visa, &nameless]) {
            let value = match accounts.by_note(id)? {
                None => Value::Null,
                Some(a) => {
                    let card = match &a.card {
                        None => Value::Null,
                        Some(c) => {
                            let expired: Vec<bool> =
                                [day(2026, 3, 1), day(2027, 5, 31), day(2027, 6, 1)]
                                    .into_iter()
                                    .map(|d| c.is_expired(d))
                                    .collect();
                            json!({
                                "number": c.number,
                                "lastFour": c.last_four(),
                                "masked": c.masked(),
                                "luhnValid": c.luhn_valid(),
                                "expiry": c.expiry,
                                "expired": expired,
                                "nameOnCard": c.name_on_card,
                                "code": c.code,
                            })
                        }
                    };
                    json!({
                        "text": notes.by_id(id)?.map(|n| n.text),
                        "mine": a.is_mine,
                        "mayChangeCard": accounts.may_change_card(id)?,
                        "card": card,
                    })
                }
            };
            read.insert(id.clone(), value);
        }
        let mut search = serde_json::Map::new();
        for query in [
            "1112",
            "4444",
            "1881",
            "1111",
            "4111111111111112",
            "4111 1111 1111 1112",
            "\u{2022}\u{2022}\u{2022}\u{2022} 1881",
            "737",
            "8642",
            "ADA LOVELACE",
        ] {
            let found: Vec<String> = Search::new(store)
                .notes(query, None)?
                .into_iter()
                .map(|n| n.id)
                .collect();
            search.insert(query.into(), json!(found));
        }
        let numbers: Vec<Value> = [
            "4111 1111 1111 1111",
            "4111-1111-1111-1112",
            "4012888888881881",
            "5555 5555 5555 4444",
            "3782 822463 10005",
            "411111111111",
            "4111111111111111111",
            "4111 1111 111",
            "41111111111111111111",
            "4111 1111 1111 111O",
            "\u{ff14}\u{ff11}\u{ff11}\u{ff11} 1111 1111 1111",
            "\u{664}\u{661}\u{661}\u{661} 1111 1111 1111",
            "4111\u{a0}1111\u{2003}1111\t1111",
            "4111.1111.1111.1111",
            "4111 1111 1111 1111 \u{1F600}",
            "-",
            "",
        ]
        .iter()
        .map(|typed| {
            let number = cards::number_of(typed);
            json!({
                "typed": typed,
                "number": number,
                "luhnValid": cards::is_luhn_valid(typed),
                "lastFour": number.as_deref().map(cards::last_four),
                "masked": number.as_deref().map(cards::masked),
                "grouped": number.as_deref().map(cards::grouped),
            })
        })
        .collect();
        let expiries: Vec<Value> = [
            "05/27",
            " 5 / 27 ",
            "5/2027",
            "12/2030",
            "2027-05",
            " 2027-05 ",
            "2027-5",
            "13/27",
            "00/27",
            "2027-13",
            "05/7",
            "05/027",
            "005/27",
            "05-27",
            "1/1/27",
            "May 2027",
            "\u{ff10}\u{ff15}/27",
            "05/\u{1F600}",
            "\u{1F600}27-05",
            "",
        ]
        .iter()
        .map(|typed| {
            let expired: Vec<bool> = [day(2026, 12, 31), day(2027, 5, 31), day(2027, 6, 1)]
                .into_iter()
                .map(|d| cards::is_expired(typed, d))
                .collect();
            json!({
                "typed": typed,
                "expiry": cards::expiry_of(typed),
                "shown": cards::shown_expiry(typed),
                "expired": expired,
            })
        })
        .collect();
        json!({
            "refused": refused,
            "notes": read,
            "accounts": accounts.accounts()?,
            "search": search,
            "numbers": numbers,
            "expiries": expiries,
        })
    };
    Ok(json!({
        "steps": steps,
        "refused": refused,
        "wide": transaction(&wide),
        "ids": [salary.id, moved.id],
        "ranges": ranges,
        "monthTotals": month_totals,
        "totals": totals_before,
        "formatted": formatted,
        "parsed": parsed,
        "stored": stored,
        "held": held,
        "decimalsTable": decimals_table,
        "regions": regions,
        "forRegion": for_region,
        "decimals": decimals,
        "codeOf": code_of,
        "bank": bank,
        "card": card,
    }))
}

#[test]
fn accounts_read_and_write_as_the_dart_core_has_them() -> TestResult {
    let expected = read_json(&fixtures().join("accounts").join("accounts.json"))?;
    let store = writer_store()?;
    let ours = accounts_reads(&store)?;
    let steps = ours["steps"].as_array().ok_or("steps")?;
    let theirs = expected["steps"].as_array().ok_or("steps")?;
    assert_eq!(steps.len(), theirs.len());
    for (ours, theirs) in steps.iter().zip(theirs) {
        assert_eq!(ours, theirs, "{}", theirs["step"]);
    }
    for key in [
        "refused",
        "wide",
        "ids",
        "ranges",
        "monthTotals",
        "totals",
        "formatted",
        "parsed",
        "stored",
        "held",
        "decimalsTable",
        "regions",
        "forRegion",
        "decimals",
        "codeOf",
        "bank",
        "card",
    ] {
        assert_eq!(ours[key], expected[key], "{key}");
    }
    let keys = |v: &Value| -> Vec<String> {
        v.as_object()
            .map(|o| o.keys().cloned().collect())
            .unwrap_or_default()
    };
    let (mut ours, mut theirs) = (keys(&ours), keys(&expected));
    ours.sort();
    theirs.sort();
    assert_eq!(ours, theirs);
    Ok(())
}

/// The generator's `person-join` scenario (obf-1281).
fn write_person_join(store: &Store) -> Built {
    person_join_reads(store)?;
    Ok(())
}

/// Writes the generator's `person-join` scenario into `store` and reads
/// what its `_personJoin` reads, as `person_join.json` holds it.
fn person_join_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::person_join::{JoinPick, PersonJoin, fields};
    use oldbrainfix_core::person_notes::{
        Birthday, PersonAddress, PersonEmail, PersonNotes, PersonPhone, keys,
    };
    use oldbrainfix_core::relations::{Relations, kinds};
    use oldbrainfix_core::routines::keys as routine_keys;
    let notes = Notes::new(store);
    let persons = PersonNotes::new(store);
    let join = PersonJoin::new(store);
    let relations = Relations::new(store);
    let person = |text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(text, None, None)?.id;
        persons.make(&id)?;
        Ok(id)
    };
    let phone = |label: &str, number: &str| PersonPhone {
        label: label.into(),
        number: number.into(),
    };

    let anna = person("Anna Schmidt\nYoga #friends")?;
    let anni = person("Anni\nNeighbour #Street")?;
    persons.set_text(&anna, keys::GIVEN_NAME, Some("Anna"))?;
    persons.set_text(&anni, keys::GIVEN_NAME, Some("Anna"))?;
    persons.set_text(&anni, keys::FAMILY_NAME, Some("Schmidt"))?;
    persons.set_text(&anna, keys::COMPANY, Some("Rosengarten"))?;
    persons.set_text(&anni, keys::COMPANY, Some("Gartenbau"))?;
    persons.set_phones(&anna, &[phone("mobile", "0171 1")])?;
    persons.set_phones(&anni, &[phone("", "01711"), phone("work", "030 2")])?;
    persons.set_emails(
        &anni,
        &[PersonEmail {
            label: String::new(),
            address: "Anni@Example.org".into(),
        }],
    )?;
    persons.set_addresses(
        &anni,
        &[PersonAddress {
            label: "home".into(),
            street: "Rosenweg 1".into(),
            locality: "Berlin".into(),
            ..PersonAddress::default()
        }],
    )?;
    persons.set_birthday(
        &anni,
        Some(Birthday {
            year: None,
            month: 5,
            day: 3,
        }),
    )?;
    let call = Routines::new(store).spawn(
        &anni,
        &Schedule::new(Day::new(2026, 3, 1), &[], None).ok_or("a schedule")?,
    )?;
    let tally = notes.capture("Coffee", None, None)?.id;
    relations.relate(&tally, &anni, kinds::MET, "")?;
    let book = notes.capture("Book", None, None)?.id;
    relations.relate(&anni, &book, kinds::RELATED, "")?;
    relations.relate(&anna, &anni, kinds::RELATED, "")?;
    let linking = notes.capture("See", None, None)?.id;
    notes.set_format(&linking, "markdown")?;
    notes.edit(&linking, &format!("See [her](oldbrainfix://note/{anni})"))?;
    let plain = notes.capture("Anna", None, None)?.id;

    let state = |ids: &[&String]| -> Result<Value, Box<dyn std::error::Error>> {
        let mut out = serde_json::Map::new();
        for id in ids {
            let note = notes.by_id(id)?;
            let person = persons.by_note(id)?.map(|p| {
                json!({
                    "givenName": p.given_name,
                    "familyName": p.family_name,
                    "company": p.company,
                    "birthday": p.birthday.map(|b| b.value()),
                    "phones": p.phones.iter().map(PersonPhone::to_json).collect::<Vec<_>>(),
                    "emails": p.emails.iter().map(PersonEmail::to_json).collect::<Vec<_>>(),
                    "addresses": p.addresses.iter().map(PersonAddress::to_json).collect::<Vec<_>>(),
                })
            });
            let held: Vec<Value> = relations
                .held_by(id)?
                .into_iter()
                .map(|r| json!({"id": r.id, "kind": r.kind, "target": r.target}))
                .collect();
            let birthdays: Vec<String> = persons
                .birthday_routines(id)?
                .into_iter()
                .map(|r| r.id)
                .collect();
            out.insert(
                (*id).clone(),
                json!({
                    "text": note.as_ref().map(|n| n.text.clone()),
                    "trashed": note.as_ref().map(|n| n.is_trashed()),
                    "person": person,
                    "relations": held,
                    "birthdayRoutines": birthdays,
                }),
            );
        }
        out.insert(
            "call".into(),
            json!(store.current(&call.id, routine_keys::NOTE)?),
        );
        let tally_targets: Vec<String> = relations
            .held_by(&tally)?
            .into_iter()
            .map(|r| r.target)
            .collect();
        out.insert("tally".into(), json!(tally_targets));
        out.insert(
            "linking".into(),
            json!(notes.by_id(&linking)?.map(|n| n.text)),
        );
        Ok(Value::Object(out))
    };

    let mut reads = serde_json::Map::new();
    reads.insert(
        "mayJoin".into(),
        json!({
            "pair": join.may_join(&anna, &anni)?,
            "self": join.may_join(&anna, &anna)?,
            "plain": join.may_join(&anna, &plain)?,
        }),
    );
    let differences: Vec<Value> = join
        .differences(&anna, &anni)?
        .iter()
        .map(|d| {
            json!({
                "field": d.field,
                "left": d.left,
                "right": d.right,
                "offersBoth": d.offers_both(),
            })
        })
        .collect();
    reads.insert("differences".into(), json!(differences));
    let picks = BTreeMap::from([
        (fields::NAME.to_string(), JoinPick::Both),
        (fields::DESCRIPTION.to_string(), JoinPick::Left),
        (keys::COMPANY.to_string(), JoinPick::Right),
    ]);
    let done = join.join(&anna, &anni, &picks)?;
    let writes: Vec<Value> = done
        .writes
        .iter()
        .map(|w| {
            json!({
                "entity": w.entity,
                "field": w.field,
                "before": w.before,
                "after": w.after,
            })
        })
        .collect();
    reads.insert(
        "done".into(),
        json!({
            "keep": done.keep,
            "gone": done.gone,
            "writes": writes,
            "birthdayChanged": done.birthday_changed,
            "birthdayBefore": done.birthday_before,
        }),
    );
    reads.insert("joined".into(), state(&[&anna, &anni])?);
    reads.insert("mayUndo".into(), json!(join.may_undo(&done)?));
    join.undo(&done)?;
    reads.insert("undone".into(), state(&[&anna, &anni])?);
    reads.insert("mayUndoAgain".into(), json!(join.may_undo(&done)?));
    let copy = person("Anna Schmidt\nYoga #friends")?;
    persons.set_text(&copy, keys::GIVEN_NAME, Some("Anna"))?;
    persons.set_text(&copy, keys::COMPANY, Some("Rosengarten"))?;
    reads.insert(
        "copyDifferences".into(),
        json!(join.differences(&anna, &copy)?.len()),
    );
    join.join(&anna, &copy, &BTreeMap::new())?;
    reads.insert("copied".into(), state(&[&anna, &copy])?);
    Ok(Value::Object(reads))
}

#[test]
fn a_join_of_two_persons_reads_as_the_dart_core_has_it() -> TestResult {
    let expected = read_json(&fixtures().join("person-join").join("person_join.json"))?;
    let store = writer_store()?;
    let ours = person_join_reads(&store)?;
    assert_eq!(ours, expected);
    Ok(())
}

/// The generator's `persons` scenario (obf-1241).
fn write_persons(store: &Store) -> Built {
    persons_reads(store)?;
    Ok(())
}

/// Writes the generator's `persons` scenario into `store` and reads what
/// its `_persons` reads, at the same points, as `persons.json` holds it.
fn persons_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::note_kinds::NoteKind;
    use oldbrainfix_core::person_notes::{
        Birthday, PersonAddress, PersonEmail, PersonNotes, PersonPhone, birthday_schedule, keys,
    };
    use oldbrainfix_core::relations::Relations;
    use oldbrainfix_core::routines::keys as routine_keys;
    let notes = Notes::new(store);
    let persons = PersonNotes::new(store);
    let anna = notes
        .capture("Anna Schmidt\nMet at the yoga class", None, None)?
        .id;
    let ben = notes.capture("Ben", None, None)?.id;
    let plain = notes
        .capture("Call Anna about the yoga class", None, None)?
        .id;
    let mut steps: Vec<Value> = Vec::new();
    let mut step = |name: &str| -> Result<(), Box<dyn std::error::Error>> {
        let mut read = serde_json::Map::new();
        for id in [&anna, &ben, &plain] {
            let person = persons.by_note(id)?.map(|p| {
                json!({
                    "prefix": p.prefix,
                    "givenName": p.given_name,
                    "middleName": p.middle_name,
                    "familyName": p.family_name,
                    "suffix": p.suffix,
                    "birthday": p.birthday.map(|b| json!({"year": b.year, "month": b.month, "day": b.day})),
                    "birthdayValue": p.birthday.map(|b| b.value()),
                    "phones": p.phones.iter().map(PersonPhone::to_json).collect::<Vec<_>>(),
                    "emails": p.emails.iter().map(PersonEmail::to_json).collect::<Vec<_>>(),
                    "addresses": p.addresses.iter().map(PersonAddress::to_json).collect::<Vec<_>>(),
                    "company": p.company,
                    "role": p.role,
                    "website": p.website,
                    "photo": p.photo,
                    "searchTexts": p.search_texts(),
                })
            });
            read.insert(
                id.clone(),
                json!({
                    "kind": kind_name(NoteKind::of(store, id)?),
                    "mayMake": persons.may_make(id)?,
                    "mayChange": persons.may_change(id)?,
                    "offersPeopleArea": persons.offers_people_area(id)?,
                    "place": store.current(id, note_keys::PLACE)?,
                    "person": person,
                }),
            );
        }
        // The birthday Routines (obf-1243), trashed or not, by id.
        let mut routines = serde_json::Map::new();
        for (id, f) in store.current_fields_of_type(routine_keys::TYPE_ROUTINE)? {
            let note = f.get(routine_keys::NOTE);
            if note != Some(anna.as_str()) && note != Some(ben.as_str()) {
                continue;
            }
            routines.insert(
                id,
                json!({
                    "note": note,
                    "start": f.get(routine_keys::START),
                    "times": f.get(routine_keys::TIMES),
                    "rule": f.get(routine_keys::RULE),
                    "birthday": f.get(routine_keys::BIRTHDAY),
                    "trashed": f.get(routine_keys::TRASHED).is_some(),
                }),
            );
        }
        let mut birthday_routines = serde_json::Map::new();
        for id in [&anna, &ben] {
            let ids: Vec<String> = persons
                .birthday_routines(id)?
                .into_iter()
                .map(|r| r.id)
                .collect();
            birthday_routines.insert(id.clone(), json!(ids));
        }
        steps.push(json!({
            "step": name,
            "notes": read,
            "routines": routines,
            "birthdayRoutines": birthday_routines,
        }));
        Ok(())
    };
    let mut refused: Vec<&str> = Vec::new();
    let mut refuse = |what: &'static str, result: oldbrainfix_core::Result<()>| {
        if result.is_err() {
            refused.push(what);
        }
    };
    let phone = |label: &str, number: &str| PersonPhone {
        label: label.into(),
        number: number.into(),
    };
    let email = |label: &str, address: &str| PersonEmail {
        label: label.into(),
        address: address.into(),
    };

    step("captured")?;
    persons.make(&anna)?;
    step("anna made")?;
    persons.set_text(&anna, keys::PREFIX, Some(" Dr. "))?;
    persons.set_text(&anna, keys::GIVEN_NAME, Some("Anna"))?;
    persons.set_text(&anna, keys::MIDDLE_NAME, Some("Maria"))?;
    persons.set_text(&anna, keys::FAMILY_NAME, Some("Schmidt"))?;
    persons.set_text(&anna, keys::SUFFIX, Some(""))?;
    persons.set_text(&anna, keys::COMPANY, Some("Rosengarten GmbH"))?;
    persons.set_text(&anna, keys::ROLE, Some("Gärtnerin"))?;
    persons.set_text(&anna, keys::WEBSITE, Some("https://rosengarten.example"))?;
    persons.set_birthday(
        &anna,
        Some(Birthday {
            year: Some(1980),
            month: 5,
            day: 3,
        }),
    )?;
    persons.set_phones(
        &anna,
        &[
            phone(" mobile ", "+49 171 5550123 "),
            phone("", "030 1234"),
            phone("mobile", "+49 171 5550123"),
            phone("fax", "  "),
        ],
    )?;
    persons.set_emails(
        &anna,
        &[
            email("work", "anna@rosengarten.example"),
            email("say \"hi\" \\", "anna.\u{201c}home\u{201d}@example.org"),
            email("old", " "),
        ],
    )?;
    persons.set_addresses(
        &anna,
        &[
            PersonAddress {
                label: "home".into(),
                street: " Lindenweg 4 \n \nc/o Meier".into(),
                postal_code: "10115".into(),
                locality: "Berlin".into(),
                country: "DE".into(),
                ..PersonAddress::default()
            },
            PersonAddress {
                label: "empty".into(),
                ..PersonAddress::default()
            },
        ],
    )?;
    step("anna set")?;
    persons.set_text(&anna, keys::GIVEN_NAME, Some("Anna"))?;
    let phones = persons.by_note(&anna)?.ok_or("anna")?.phones;
    persons.set_phones(&anna, &phones)?;
    step("anna set again")?;
    persons.make(&ben)?;
    persons.set_birthday(
        &ben,
        Some(Birthday {
            year: None,
            month: 2,
            day: 29,
        }),
    )?;
    step("ben made")?;
    persons.make_people_area("People", Some(&anna))?;
    let mut areas = serde_json::Map::new();
    for area in Places::new(store).areas()? {
        areas.insert(area.name.clone(), json!({"icon": area.icon}));
    }
    step("area made")?;
    refuse("field", persons.set_text(&anna, keys::PHOTO, Some("x")));
    refuse("two lines", persons.set_phones(&anna, &[phone("", "1\n2")]));
    refuse(
        "no day",
        persons.set_birthday(
            &anna,
            Some(Birthday {
                year: None,
                month: 2,
                day: 30,
            }),
        ),
    );
    refuse("photo", persons.set_photo(&anna, Some("abc")));
    store.append(&ben, keys::PHONES, Some("not json"), None)?;
    store.append(
        &ben,
        keys::EMAILS,
        Some(r#"{"address":"ben@example.org"}"#),
        None,
    )?;
    store.append(
        &ben,
        keys::ADDRESSES,
        Some(r#"[1,{"locality":"Hamburg","postal_code":20095,"x":true},{"label":"x"}]"#),
        None,
    )?;
    store.append(&ben, keys::BIRTHDAY, Some("1981-02-29"), None)?;
    step("ben as no app writes")?;
    store.append(&ben, keys::BIRTHDAY, Some("--13-01"), None)?;
    step("ben no month")?;
    store.append(&ben, keys::BIRTHDAY, Some("--02-29"), None)?;
    persons.to_plain(&ben)?;
    step("ben plain")?;
    persons.make(&ben)?;
    step("ben made again")?;
    // The birthday Routine (obf-1243): deleted, it stays deleted until the
    // birthday changes; moved, it keeps the times the user gave it.
    let routines = Routines::new(store);
    let annas = persons
        .birthday_routines(&anna)?
        .pop()
        .ok_or("anna's birthday routine")?
        .id;
    routines.trash(&annas)?;
    step("anna routine trashed")?;
    let born = |year: Option<i32>, month: u32, day: u32| Birthday { year, month, day };
    persons.set_birthday(&anna, Some(born(Some(1980), 5, 3)))?;
    step("anna same birthday")?;
    persons.set_birthday(&anna, Some(born(Some(1980), 6, 14)))?;
    step("anna birthday changed")?;
    let moved = persons
        .birthday_routines(&anna)?
        .pop()
        .ok_or("anna's new birthday routine")?;
    routines.reschedule(
        &moved.id,
        &birthday_schedule(
            born(None, 6, 14),
            i32::try_from(moved.schedule.start.year)?,
            &[at(9, 0)?],
        )?,
    )?;
    step("anna routine timed")?;
    persons.set_birthday(&anna, Some(born(None, 7, 1)))?;
    step("anna birthday without year")?;
    persons.set_birthday(&anna, None)?;
    step("anna birthday taken off")?;
    let bens = persons
        .birthday_routines(&ben)?
        .pop()
        .ok_or("ben's birthday routine")?;
    let ben_occurrences: Vec<String> = bens
        .between(Day::new(2027, 1, 1), Day::new(2028, 12, 31))
        .iter()
        .map(|o| o.key())
        .collect();
    let may_merge = json!({
        "anna into ben": notes.may_merge_into(&anna, &ben)?,
        "ben into anna": notes.may_merge_into(&ben, &anna)?,
        "plain into anna": notes.may_merge_into(&plain, &anna)?,
        "kindMerges": notes.kind_merges(&anna)?,
    });
    let search = Search::new(store);
    let mut found = serde_json::Map::new();
    for query in [
        "rosengarten",
        "5550123",
        "anna@rosengarten",
        "maria",
        "gärtnerin",
        "lindenweg",
        "hamburg",
    ] {
        let ids: Vec<String> = search
            .notes(query, None)?
            .into_iter()
            .map(|n| n.id)
            .collect();
        found.insert(query.to_string(), json!(ids));
    }
    // "Met with …" (obf-1244): a Tally of meeting Anna, holding "met" to
    // her; "Carla" made a Person for it, with a Tally of meeting her;
    // refused: a Plain Note and a name without words.
    let tallies = Tallies::new(store);
    let met_anna = tallies.make_met_with_person(&anna, "Met with", "Met", None)?;
    let carla = persons.add(" Carla ", None)?;
    let met_carla = tallies.make_met_with_person(&carla, "Treffen mit ", "Getroffen", None)?;
    refuse(
        "met plain",
        tallies
            .make_met_with_person(&plain, "Met with", "Met", None)
            .map(|_| ()),
    );
    refuse("no name", persons.add("  ", None).map(|_| ()));
    let carla_note = notes.by_id(&carla)?.ok_or("carla")?;
    let mut met_tallies = serde_json::Map::new();
    for id in [&met_anna, &met_carla] {
        let fields: Vec<Value> = tallies
            .by_note(id)?
            .ok_or("a Tally")?
            .fields
            .iter()
            .map(|f| json!([f.name, f.check]))
            .collect();
        let relations: Vec<Value> = Relations::new(store)
            .held_by(id)?
            .iter()
            .map(|r| json!({"kind": r.kind, "note": r.note, "target": r.target}))
            .collect();
        met_tallies.insert(
            id.clone(),
            json!({
                "text": notes.by_id(id)?.ok_or("a Note")?.text,
                "fields": fields,
                "relations": relations,
            }),
        );
    }
    let met_with = json!({
        "carla": {
            "kind": kind_name(NoteKind::of(store, &carla)?),
            "text": carla_note.text,
            "unsorted": carla_note.is_unsorted(),
        },
        "tallies": met_tallies,
    });
    Ok(json!({
        "steps": steps,
        "refused": refused,
        "area": areas,
        "mayMerge": may_merge,
        "search": found,
        "benOccurrences": ben_occurrences,
        "metWith": met_with,
    }))
}

/// The vCard samples of the generator's `_vcardSamples`, as
/// `vcards.json` holds them (obf-1242).
fn vcard_samples() -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let fixture = read_json(&fixtures().join("vcards.json"))?;
    Ok(fixture["samples"]
        .as_array()
        .ok_or("samples")?
        .iter()
        .filter_map(|s| s["text"].as_str().map(str::to_string))
        .collect())
}

#[test]
fn vcards_read_and_write_as_the_dart_core_has_them() -> TestResult {
    use oldbrainfix_core::vcards;
    let fixture = read_json(&fixtures().join("vcards.json"))?;
    for sample in fixture["samples"].as_array().ok_or("samples")? {
        let about = sample["about"].as_str().ok_or("about")?;
        let read = vcards::read(sample["text"].as_str().ok_or("text")?);
        let cards: Vec<Value> = read.cards.iter().map(|c| c.to_json()).collect();
        assert_eq!(json!(cards), sample["cards"], "{about}");
        assert_eq!(json!(read.skipped), sample["skipped"], "{about}");
        assert_eq!(
            vcards::write(&read.cards),
            sample["written"].as_str().ok_or("written")?,
            "{about}"
        );
    }
    let latin = &fixture["latin1"];
    for (bytes, text) in [("bytes", "text"), ("latinBytes", "latinText")] {
        let raw = BASE64.decode(latin[bytes].as_str().ok_or("bytes")?)?;
        assert_eq!(vcards::decode(&raw), latin[text].as_str().ok_or("text")?);
    }
    Ok(())
}

/// The generator's `person-cards` scenario (obf-1242).
fn write_person_cards(store: &Store) -> Built {
    person_cards_reads(store)?;
    Ok(())
}

/// Writes the generator's `person-cards` scenario into `store` and reads
/// what its `_personCards` reads, as `person_cards.json` holds it.
fn person_cards_reads(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::person_notes::{PEOPLE_ICON, PersonNotes};
    use oldbrainfix_core::vcards::{self, PersonCards};
    let samples = vcard_samples()?;
    let text = |i: usize| samples.get(i).cloned().ok_or("a sample");
    let cards = PersonCards::new(store);
    let places = Places::new(store);
    let area_name = |id: Option<&str>| -> Result<Value, Box<dyn std::error::Error>> {
        Ok(match id {
            Some(id) => json!(places.area_by_id(id)?.map(|a| a.name)),
            None => Value::Null,
        })
    };
    let mut both = vcards::read(&text(0)?).cards;
    both.extend(vcards::read(&text(1)?).cards);
    let first = cards.add(&both, "People")?;
    let zoo = places.add_area("Zoo")?;
    places.set_icon(&zoo.id, Some(PEOPLE_ICON))?;
    let second = cards.add(&vcards::read(&text(2)?).cards, "Personen")?;
    let none = cards.add(&[], "Nobody")?;
    let first_id = first.persons.first().ok_or("a first Person")?;
    let first_name = cards.card_of(first_id)?.ok_or("its card")?.name;
    let mut again_cards = vcards::read(&text(0)?).cards;
    again_cards.push(vcards::PersonCard {
        name: first_name,
        emails: vec![oldbrainfix_core::person_notes::PersonEmail {
            label: String::new(),
            address: "again@example.org".to_string(),
        }],
        ..vcards::PersonCard::default()
    });
    let again = cards.add(&again_cards, "People")?;
    let persons = cards.persons()?;
    let mut all = Vec::new();
    let mut listed = Vec::new();
    for id in &persons {
        let card = cards.card_of(id)?;
        listed.push(json!({
            "card": card.as_ref().map(|c| c.to_json()),
            "area": area_name(store.current(id, note_keys::PLACE)?.as_deref())?,
            "birthdayRoutines": PersonNotes::new(store).birthday_routines(id)?.len(),
        }));
        all.extend(card);
    }
    let mut areas = serde_json::Map::new();
    for a in places.areas()? {
        areas.insert(a.name, json!(a.icon));
    }
    Ok(json!({
        "first": {"area": area_name(first.area_id.as_deref())?, "made": first.persons.len()},
        "second": {"area": area_name(second.area_id.as_deref())?, "made": second.persons.len()},
        "none": {"area": none.area_id, "made": none.persons.len()},
        "again": {
            "area": area_name(again.area_id.as_deref())?,
            "made": again.persons.len(),
            "updated": again.updated.len(),
        },
        "areas": areas,
        "peopleArea": cards.people_area()?.map(|a| a.name),
        "persons": listed,
        "written": vcards::write(&all),
    }))
}

#[test]
fn person_cards_are_made_and_written_as_the_dart_core_has_them() -> TestResult {
    let expected = read_json(&fixtures().join("person-cards").join("person_cards.json"))?;
    let store = writer_store()?;
    let ours = person_cards_reads(&store)?;
    for key in [
        "first",
        "second",
        "none",
        "areas",
        "peopleArea",
        "persons",
        "written",
    ] {
        assert_eq!(ours[key], expected[key], "{key}");
    }
    Ok(())
}

#[test]
fn persons_read_and_write_as_the_dart_core_has_them() -> TestResult {
    let expected = read_json(&fixtures().join("persons").join("persons.json"))?;
    let store = writer_store()?;
    let ours = persons_reads(&store)?;
    for key in [
        "refused",
        "area",
        "mayMerge",
        "search",
        "benOccurrences",
        "metWith",
    ] {
        assert_eq!(ours[key], expected[key], "{key}");
    }
    let steps = ours["steps"].as_array().ok_or("steps")?;
    let theirs = expected["steps"].as_array().ok_or("steps")?;
    assert_eq!(steps.len(), theirs.len());
    for (ours, theirs) in steps.iter().zip(theirs) {
        assert_eq!(ours, theirs, "{}", theirs["step"]);
    }
    Ok(())
}

/// The generator's `place-merge` scenario (obf-1221).
fn write_place_merge(store: &Store) -> Built {
    use oldbrainfix_core::{Grooming, GroomingGroup};
    use std::collections::HashSet;
    let places = Places::new(store);
    let notes = Notes::new(store);
    let garden = places.add_area("Garden")?.id;
    let beds = places.add_topic(&garden, "Beds")?.id;
    notes.capture("Roses", Some(&beds), None)?;
    let arrived = arrived_area(store, "garden ")?;
    let their_beds = arrived_topic(store, &arrived, " BEDS")?;
    let tools = places.add_topic(&arrived, "Tools")?.id;
    notes.capture("Tulips", Some(&their_beds), None)?;
    notes.capture("Spade", Some(&tools), None)?;
    notes.capture("Seeds", Some(&arrived), None)?;
    let old = notes.capture("Old plan", Some(&arrived), None)?.id;
    notes.trash(&old)?;
    store.set_hidden_from_ai(&arrived, true)?;
    store.share(&places.add_area("Club")?.id)?;
    store.share(&arrived_area(store, "club")?)?;
    arrived_area(store, "CLUB")?;
    let vault = places.add_area("Vault")?.id;
    arrived_area(store, "vault")?;
    let work = places.add_area("Work")?.id;
    places.add_topic(&work, "Calls")?;
    arrived_topic(store, &work, "calls")?;
    let none = HashSet::new();
    let locked = HashSet::from([vault]);
    let search = || -> Result<Vec<GroomingGroup>, Box<dyn std::error::Error>> {
        Ok(Grooming::new(store)
            .search(&berlin, &none, &locked, &|| false)?
            .ok_or("stopped")?)
    };
    // As the generator's reads before and after Do it.
    search()?;
    for group in search()? {
        if let GroomingGroup::SameName(same) = group
            && same.mergeable
        {
            places.merge_place(&same.other, &same.keep)?;
        }
    }
    search()?;
    Ok(())
}

/// The places of one name Grooming finds, as the generator's
/// `_sameNamesOf` lists them.
fn same_names_json(groups: &[oldbrainfix_core::GroomingGroup]) -> Value {
    use oldbrainfix_core::GroomingGroup;
    Value::Array(
        groups
            .iter()
            .filter_map(|group| match group {
                GroomingGroup::SameName(same) => Some(json!({
                    "keep": same.keep,
                    "other": same.other,
                    "area": same.area_id,
                    "name": same.name,
                    "mergeable": same.mergeable,
                })),
                _ => None,
            })
            .collect(),
    )
}

#[test]
fn places_of_one_name_are_found_and_merged_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::{Grooming, GroomingGroup};
    use std::collections::HashSet;
    let expected = read_json(&fixtures().join("place-merge").join("place_merge.json"))?;
    let locked: HashSet<String> = expected["locked"]
        .as_array()
        .ok_or("locked")?
        .iter()
        .filter_map(Value::as_str)
        .map(str::to_string)
        .collect();
    assert_eq!(locked.len(), 1);
    let none = HashSet::new();
    let now = parse_time("2026-01-03T00:00:00.000Z")?;
    let entries = log("place-merge")?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert_eq!(reads.len(), 2);
    let mut done = Vec::new();
    for (i, read) in reads.iter().enumerate() {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let groups = Grooming::new(&store)
            .search(&berlin, &none, &locked, &|| false)?
            .ok_or("stopped")?;
        assert_eq!(
            same_names_json(&groups),
            read["groups"],
            "after {length} entries"
        );
        if i > 0 {
            continue;
        }
        // Do it on what the first read found, as the generator did.
        let places = Places::new(&store);
        for group in &groups {
            if let GroomingGroup::SameName(same) = group
                && same.mergeable
            {
                places.merge_place(&same.other, &same.keep)?;
                done.push(json!([same.other, same.keep]));
            }
        }
    }
    assert_eq!(json!(done), expected["done"]);
    Ok(())
}

/// Writes the Topic `name` into `area` as `Places::add_topic` does, past
/// its check, as the generator's `_arrivedTopic`. Its id.
fn arrived_topic(store: &Store, area: &str, name: &str) -> oldbrainfix_core::Result<String> {
    store.batch(|| {
        let id = format!("topic:{}", store.new_id()?);
        store.append(&id, place_keys::TYPE, Some(place_keys::TYPE_TOPIC), None)?;
        store.append(&id, place_keys::AREA, Some(area), None)?;
        store.append(&id, place_keys::NAME, Some(name), None)?;
        Ok(id)
    })
}

/// Writes the Area `name` as `Places::add_area` does, past its check
/// (obf-1220): one with a name another Area has, as it may arrive from
/// elsewhere, as the generator's `_arrivedArea`. Its id.
fn arrived_area(store: &Store, name: &str) -> oldbrainfix_core::Result<String> {
    store.batch(|| {
        let id = format!("area:{}", store.new_id()?);
        store.append(&id, place_keys::TYPE, Some(place_keys::TYPE_AREA), None)?;
        store.append(&id, place_keys::NAME, Some(name), None)?;
        Ok(id)
    })
}

/// The starter Areas of the generator's `area-order-shown` scenario as
/// it shows them: in German.
fn german_area(area: &oldbrainfix_core::places::Area) -> String {
    match area.starter.as_deref() {
        Some("household") => "Haushalt",
        Some("work") => "Arbeit",
        Some("car") => "Auto",
        Some("health") => "Gesundheit",
        _ => area.name.as_str(),
    }
    .to_string()
}

/// The generator's `area-order-shown` scenario (#280).
fn write_area_order_shown(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    let places = Places::new(store);
    let settings = PersonSettings::new(store);
    let starter = |slug: &str| oldbrainfix_core::places::starter_id(place_keys::TYPE_AREA, slug);
    places.plant_starter_set(&["household", "work", "car", "health"])?;
    // "Bike" beside "bike", as it may arrive from elsewhere (obf-1220).
    for name in ["bike", "Bike", "İnbox", "Zoo", "ΣΑΣ", "σας"] {
        arrived_area(store, name)?;
    }
    for name in ["～", "😀"] {
        places.add_area(name)?;
    }
    Notes::new(store).capture("Oil change", Some(&starter("car")), None)?;
    settings.move_area_by(&starter("work"), 0, german_area)?;
    settings.set_area_order_by(&[starter("work")], german_area)?;
    settings.move_area_by(&starter("household"), 1, german_area)?;
    places.add_area("Banana")?;
    places.add_area("apple")?;
    store.share(&starter("car"))?;
    places.add_area("avocado")?;
    Ok(())
}

#[test]
fn the_areas_read_by_the_name_shown_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let path = fixtures().join("area-order-shown").join("area_order.json");
    let expected = read_json(&path)?;
    let reads = expected["reads"].as_array().ok_or("reads")?;
    assert!(!reads.is_empty());
    let entries = log("area-order-shown")?;
    for read in reads {
        let length = read["entries"].as_u64().ok_or("entries")? as usize;
        let store = Store::in_memory(Box::new(chrono::Utc::now), || Ok(writer_key()))?;
        for entry in &entries[..length] {
            store.insert(entry)?;
        }
        let settings = PersonSettings::new(&store);
        let ids = |areas: Vec<oldbrainfix_core::places::Area>| -> Vec<String> {
            areas.into_iter().map(|a| a.id).collect()
        };
        let stored = ids(settings.areas_in_order()?);
        assert_eq!(json!(stored), read["stored"], "after {length} entries");
        let shown = ids(settings.areas_in_order_by(german_area)?);
        assert_eq!(json!(shown), read["shown"], "after {length} entries");
    }
    Ok(())
}

/// The texts of the generator's `help` scenario, English or German.
fn help_texts(german: bool) -> oldbrainfix_core::HelpTexts<'static> {
    oldbrainfix_core::HelpTexts {
        area_name: "Old Brain Fix".into(),
        whats_new_title: Box::new(move |v| {
            if german {
                format!("Neu in {v}")
            } else {
                format!("What's new in {v}")
            }
        }),
        whats_new_guide: if german {
            "In der Anleitung"
        } else {
            "In the guide"
        }
        .into(),
    }
}

/// The What's new the `help` scenarios bundle, as the generator's
/// `_helpBundle`.
fn help_bundle() -> oldbrainfix_core::WhatsNew {
    let mut bundle = oldbrainfix_core::WhatsNew::new();
    for (v, en, de) in [
        ("0.5.0", "Added\n• More.", "Neu\n• Mehr."),
        ("0.4.0", "Added\n• Help Notes.", "Neu\n• Hilfe-Notizen."),
        ("0.4.1", "Fixed\n• A thing.", "Behoben\n• Eine Sache."),
    ] {
        let by_lang = [
            ("en".to_string(), en.to_string()),
            ("de".to_string(), de.to_string()),
        ];
        bundle.insert(v.into(), by_lang.into());
    }
    // 0.5.0's links to the guide (obf-1248), as the generator's.
    if let Some(notes) = bundle.get_mut("0.5.0") {
        notes.insert(
            "guide:en".into(),
            "calendar-apps#see-your-family-calendar-on-the-agenda See your family calendar on the Agenda\n\
             routines-and-agenda#use-your-calendar Use [your] calendar"
                .into(),
        );
        notes.insert(
            "guide:de".into(),
            "calendar-apps#deinen-familienkalender-in-der-agenda-sehen Deinen Familienkalender in der Agenda sehen"
                .into(),
        );
    }
    bundle
}

/// What the `help` scenario made at each step, as `help.json` holds it.
fn write_help_steps(store: &Store) -> Result<Vec<Vec<String>>, Box<dyn std::error::Error>> {
    use oldbrainfix_core::OwnProfile;
    use oldbrainfix_core::help_notes::{self, HelpNotes};
    let bundle = help_bundle();
    OwnProfile::new(store).apply_defaults("Ada", None)?;
    let help = HelpNotes::new(store);
    let mut made = Vec::new();
    let mut make = |version: &str, fresh: bool, german: bool| -> Built {
        let lang = if german { "de" } else { "en" };
        made.push(help.make_due(version, fresh, lang, &help_texts(german), &bundle)?);
        Ok(())
    };
    make("0.4.0", true, false)?;
    make("0.4.0", true, false)?;
    let person = OwnProfile::new(store).get()?.ok_or("a Profile")?.id;
    make("0.4.1", false, true)?;
    Notes::new(store).trash(&help_notes::whats_new_id(&person, "0.4.1"))?;
    store.remove_local_setting(help_notes::VERSION_SETTING)?;
    make("0.4.1", false, false)?;
    Places::new(store).delete_area(&help_notes::area_id(&person), NotesGo::Trash)?;
    make("0.5.0", false, false)?;
    Ok(made)
}

/// The generator's `help` scenario (#180).
fn write_help(store: &Store) -> Built {
    write_help_steps(store).map(drop)
}

/// The generator's `help-aliases` scenario (obf-1222): the computer's
/// help Notes, the phone's arriving under its Profile id, the phone's
/// Profile taken over (`profile.json`) and the aliases joined twice; then
/// the kept Area deleted, a Note still filed in the alias's Area that is
/// gone, and the aliases joined twice again.
fn write_help_aliases(store: &Store) -> Built {
    use oldbrainfix_core::OwnProfile;
    use oldbrainfix_core::help_notes::{self, HelpNotes};
    use oldbrainfix_core::text_format::{self, StoredText};
    let joiner = joiner_key().public_key();
    let own = OwnProfile::new(store);
    own.apply_defaults("Ada", None)?;
    own.take(None, &joiner)?;
    let bundle = help_bundle();
    let help = HelpNotes::new(store);
    help.make_due("0.4.1", false, "en", &help_texts(false), &bundle)?;
    let person = own.get()?.ok_or("a Profile")?.id;
    let tips = Places::new(store).add_topic(&help_notes::area_id(&person), "Tips")?;
    Notes::new(store).capture("Ask about backups", Some(&tips.id), None)?;
    // What the phone wrote under its Profile id, as it arrives.
    let phone = "000000000000000000000000000000f1";
    let area = help_notes::area_id(phone);
    store.append(&area, place_keys::TYPE, Some(place_keys::TYPE_AREA), None)?;
    store.append(&area, place_keys::NAME, Some("Old Brain Fix"), None)?;
    store.append(
        &area,
        place_keys::COLOUR,
        Some(help_notes::AREA_COLOUR),
        None,
    )?;
    store.append(&area, place_keys::ICON, Some(help_notes::AREA_ICON), None)?;
    for v in ["0.4.0", "0.5.0"] {
        let id = help_notes::whats_new_id(phone, v);
        let en = &bundle[v]["en"];
        let text = format!("What's new in {v}\n\n{en}");
        let text = StoredText::of(text_format::PLAIN, &text, text_format::VERSION).encode();
        store.append(&id, note_keys::TYPE, Some(note_keys::TYPE_NOTE), None)?;
        store.append(
            &id,
            note_keys::CAPTURED,
            Some("2026-01-01T09:00:00.000Z"),
            None,
        )?;
        store.append(&id, note_keys::TEXT, Some(&text), None)?;
        store.append(&id, note_keys::PLACE, Some(&area), None)?;
    }
    let profile = read_json(&fixtures().join("help-aliases").join("profile.json"))?;
    own.take(Some(&profile), &joiner)?;
    let none = std::collections::HashSet::new();
    assert!(help.join_aliases(&none)?);
    assert!(!help.join_aliases(&none)?);
    Places::new(store).delete_area(&area, NotesGo::Unsorted)?;
    let late = "note:late";
    let text = StoredText::of(text_format::PLAIN, "Read the guide", text_format::VERSION).encode();
    store.append(late, note_keys::TYPE, Some(note_keys::TYPE_NOTE), None)?;
    store.append(
        late,
        note_keys::CAPTURED,
        Some("2026-01-01T09:30:00.000Z"),
        None,
    )?;
    store.append(late, note_keys::TEXT, Some(&text), None)?;
    let mine = help_notes::area_id(&person);
    store.append(late, note_keys::PLACE, Some(&mine), None)?;
    assert!(help.join_aliases(&none)?);
    assert!(!help.join_aliases(&none)?);
    Ok(())
}

#[test]
fn the_help_notes_made_are_the_dart_cores() -> TestResult {
    let expected = read_json(&fixtures().join("help").join("help.json"))?;
    let made = write_help_steps(&writer_store()?)?;
    assert_eq!(json!({ "made": made }), expected);
    Ok(())
}

/// The generator's `edits` scenario: what the desktop writes beyond the
/// others.
fn write_edits(store: &Store) -> Built {
    let notes = Notes::new(store);
    let places = Places::new(store);
    let home = places.add_area("Hom")?;
    places.rename(&home.id, "Home")?;
    places.set_colour(&home.id, Some("00838F"))?;
    places.set_icon(&home.id, Some("home"))?;
    let post = places.add_topic(&home.id, "Post")?;
    let bills = places.add_topic(&home.id, "Bils")?;
    places.rename(&bills.id, "Bills")?;
    let junk = places.add_topic(&home.id, "Junk")?;
    let empty = places.add_topic(&home.id, "Empty")?;
    let errands = places.add_area("Errands")?;
    places.set_colour(&errands.id, Some("C62828"))?;
    places.set_icon(&errands.id, Some("shopping"))?;
    places.set_colour(&errands.id, None)?;
    places.set_icon(&errands.id, None)?;
    let shop = places.add_topic(&errands.id, "Shop")?;
    let garage = places.add_area("Garage")?;
    let tools = places.add_topic(&garage.id, "Tools")?;
    let plumber = notes.capture("Call the plumber", None, Some(Duration::minutes(10)))?;
    let plants = notes.capture("Water the plants", None, Some(Duration::minutes(30)))?;
    let hour = Some(Notes::default_nudge());
    let passport = notes.capture("Renew the passport", None, hour)?;
    notes.capture("Pay the rent", Some(&bills.id), hour)?;
    notes.capture("Old flyer", Some(&junk.id), hour)?;
    notes.capture("Buy stamps", Some(&shop.id), hour)?;
    notes.capture("Return the drill", Some(&errands.id), hour)?;
    notes.capture("Oil the saw", Some(&tools.id), hour)?;
    notes.capture("Sweep the floor", Some(&garage.id), hour)?;
    notes.file(&plumber.id, &post.id)?;
    notes.file(&plumber.id, &bills.id)?;
    notes.file(&plants.id, &post.id)?;
    notes.file(&passport.id, &post.id)?;
    store.append(
        &passport.id,
        note_keys::SPAWNED,
        Some(&dart_iso(utc(2026, 1, 1, 12)?)),
        None,
    )?;
    places.delete_topic(&post.id, NotesGo::Unsorted)?;
    places.delete_topic(&bills.id, NotesGo::Area)?;
    places.delete_topic(&junk.id, NotesGo::Trash)?;
    places.delete_topic(&empty.id, NotesGo::Unsorted)?;
    places.delete_area(&errands.id, NotesGo::Trash)?;
    places.delete_area(&garage.id, NotesGo::Unsorted)?;
    let keys = notes.capture("Spare keys at the neighbours", Some(&home.id), None)?;
    notes.amend(&keys.id, "Back by Friday")?;
    let holiday = notes.capture("Neighbours on holiday", None, None)?;
    notes.merge(&keys.id, &holiday.id)?;
    notes.undo_merge(&keys.id)?;
    let glasses = notes.capture("Reading glasses at the office", None, None)?;
    notes.file(&glasses.id, &home.id)?;
    notes.unfile(&glasses.id)?;
    Ok(())
}

/// The generator's `_importFolder`: the folder the `import` scenario
/// imports, as an app hands it over.
fn import_folder() -> Result<Vec<ImportFile>, Box<dyn std::error::Error>> {
    let file = |name: &str, modified: Option<DateTime<Utc>>, bytes: Vec<u8>| ImportFile {
        name: name.into(),
        modified,
        bytes,
    };
    let text = |name: &str, modified: Option<DateTime<Utc>>, text: &str| {
        file(name, modified, text.as_bytes().to_vec())
    };
    let evening = Utc
        .with_ymd_and_hms(2024, 11, 5, 17, 30, 0)
        .single()
        .ok_or("a valid date")?
        + Duration::milliseconds(123);
    let new_year = Some(utc(2025, 1, 1, 0)?);
    let mut shopping = vec![0xef, 0xbb, 0xbf];
    shopping.extend("# Shopping\r\n- **milk** and ~~bread~~\r\n- ☐ eggs\r\n".as_bytes());
    let mut muller = b"Herr M".to_vec();
    muller.push(0xfc);
    muller.extend(b"ller ");
    muller.push(0x80);
    muller.extend(b" 12,50\r\n");
    Ok(vec![
        file("Shopping.md", Some(utc(2025, 3, 1, 8)?), shopping),
        text(
            "dentist.txt",
            Some(evening),
            "Tuesday 9:00\nbring the X-ray\n",
        ),
        file("Müller.txt", Some(evening), muller),
        text("😀.txt", new_year, "emoji"),
        text("～.txt", new_year, "tilde"),
        text(
            "notes/Ideas 2*3.md",
            None,
            "> *quoted*\n`code` [link](https://x.org)",
        ),
        text("later.txt", Some(utc(2030, 1, 1, 0)?), "Written later"),
        text("Empty.md", Some(utc(2025, 2, 1, 0)?), ""),
        text(".hidden.md", new_year, "hidden"),
        file("photo.png", new_year, vec![0x89, 0x50, 0x4e, 0x47]),
        file("wide.txt", new_year, vec![0xff, 0xfe, 0x41, 0x00]),
        file("big.txt", new_year, vec![0x61; MAX_FILE_BYTES + 1]),
    ])
}

/// Where the generator's `import` scenario picked the folder it fills
/// in, and another one.
const IMPORT_FROM: &str = "content://tree/primary%3ANotes";
const IMPORT_OTHER: &str = "content://tree/primary%3AOther";

/// What the Imports of the generator's `import` scenario came to, and
/// what it found of earlier Imports (obf-1078).
type ImportSteps = (Vec<ImportSummary>, Vec<Option<EarlierImport>>);

/// The Imports of the generator's `import` scenario, with what each came
/// to.
fn import_into(store: &Store) -> Result<Vec<ImportSummary>, Box<dyn std::error::Error>> {
    Ok(import_steps(store)?.0)
}

/// The steps of the generator's `import` scenario.
fn import_steps(store: &Store) -> Result<ImportSteps, Box<dyn std::error::Error>> {
    let own = Places::new(store).add_area("From Notes")?.id;
    let imports = Imports::new(store);
    let folder = import_folder()?;
    let mut made = vec![
        imports.folder("From Notes", &folder)?,
        imports.folder("From Notes", &folder[8..10])?,
        imports.folder("From Notes", &folder[1..2])?,
    ];
    let at = |i: usize| folder.get(i).cloned().ok_or("a file");
    let picked = Imports::new(store)
        .from_source(IMPORT_FROM)
        .folder("From Notes", &[at(0)?, at(1)?, at(2)?, at(5)?])?;
    let area = picked.area_id.clone().unwrap_or_default();
    made.push(picked);
    let paths: Vec<&str> = folder.iter().map(|f| f.name.as_str()).collect();
    let mut earlier = vec![
        imports.earlier(ImportSourceKind::Folder, IMPORT_FROM, &paths)?,
        imports.earlier(ImportSourceKind::Folder, IMPORT_OTHER, &paths)?,
        imports.earlier(ImportSourceKind::Keep, IMPORT_FROM, &paths)?,
    ];
    let notes = Notes::new(store);
    let with_path = |path: &str| -> Result<String, Box<dyn std::error::Error>> {
        for note in notes.inside(&area)? {
            if store.current(&note.id, import_keys::SOURCE)?.as_deref() == Some(path) {
                return Ok(note.id);
            }
        }
        Err(format!("no Note of {path}").into())
    };
    notes.file(&with_path("dentist.txt")?, &own)?;
    notes.trash(&with_path("Müller.txt")?)?;
    let shopping = at(0)?;
    let ideas = at(5)?;
    made.push(
        Imports::new(store)
            .from_source(IMPORT_FROM)
            .filling_in(&area)
            .folder(
                "From Notes",
                &[
                    ImportFile {
                        bytes: b"# Shopping\nchanged".to_vec(),
                        ..shopping
                    },
                    at(1)?,
                    at(2)?,
                    at(3)?,
                    at(4)?,
                    ImportFile {
                        name: ideas.name.replace('/', "\\"),
                        ..ideas
                    },
                    at(6)?,
                ],
            )?,
    );
    earlier.push(imports.earlier(ImportSourceKind::Folder, IMPORT_FROM, &paths)?);
    made.push(
        Imports::new(store)
            .from_source(IMPORT_OTHER)
            .filling_in(&area)
            .folder("From Notes", &[at(3)?])?,
    );
    Ok((made, earlier))
}

/// What an earlier Import found came to, as the generator's
/// `_earlierJson` writes it.
fn earlier_json(e: &Option<EarlierImport>) -> Value {
    match e {
        None => Value::Null,
        Some(e) => json!({
            "areaId": e.area_id,
            "areaName": e.area_name,
            "at": dart_iso(e.at),
            "held": e.held,
        }),
    }
}

#[test]
fn earlier_imports_are_found_as_the_dart_core_finds_them() -> TestResult {
    let store = writer_store()?;
    let (_, earlier) = import_steps(&store)?;
    let found: Vec<Value> = earlier.iter().map(earlier_json).collect();
    let expected = read_json(&fixtures().join("import").join("earlier.json"))?;
    assert_eq!(json!({ "earlier": found }), expected);
    Ok(())
}

/// The generator's `import` scenario.
fn write_import(store: &Store) -> Built {
    import_into(store)?;
    Ok(())
}

/// A document handed to an Import, with what the Dart core read it as.
type Document = (ImportFile, Option<Value>);

/// The documents the generator's `import-formats` scenario imports, in
/// the order it handed them over, read back from what it wrote: each its
/// name, when it was last changed and its bytes from `inputs/`, with what
/// the Dart core read it as.
fn documents() -> Result<Vec<Document>, Box<dyn std::error::Error>> {
    let dir = fixtures().join("import-formats");
    let listed = read_json(&dir.join("documents.json"))?;
    let mut out = Vec::new();
    for document in listed["documents"]
        .as_array()
        .ok_or("documents.json lists documents")?
    {
        let name = document["name"].as_str().ok_or("a name")?;
        let modified = match document["modified"].as_str() {
            Some(at) => Some(parse_time(at)?),
            None => None,
        };
        let file = ImportFile {
            name: name.into(),
            modified,
            bytes: std::fs::read(dir.join("inputs").join(name))?,
        };
        out.push((file, document.get("read").cloned()));
    }
    Ok(out)
}

/// The Import of the generator's `import-formats` scenario.
fn import_formats_into(store: &Store) -> Result<Vec<ImportSummary>, Box<dyn std::error::Error>> {
    let files: Vec<ImportFile> = documents()?.into_iter().map(|(file, _)| file).collect();
    Ok(vec![Imports::new(store).folder("From Documents", &files)?])
}

/// The generator's `import-formats` scenario.
fn write_import_formats(store: &Store) -> Built {
    import_formats_into(store)?;
    Ok(())
}

#[test]
fn documents_of_other_tools_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::import_formats::{self, ImportFormat};
    let mut checked = 0;
    for (file, read) in documents()? {
        let extension = file
            .name
            .rsplit_once('.')
            .map(|(_, e)| e.to_ascii_lowercase())
            .unwrap_or_default();
        let format = ImportFormat::of_extension(&extension);
        let Some(format) = format else {
            assert_eq!(read, None, "{}", file.name);
            continue;
        };
        let text = String::from_utf8(file.bytes)?;
        let ours = import_formats::read(format, &text);
        let theirs = read.ok_or("the Dart core read it")?;
        assert_eq!(
            json!({ "text": ours.text, "title": ours.title }),
            theirs,
            "{}",
            file.name
        );
        checked += 1;
    }
    assert_eq!(checked, 7);
    Ok(())
}

/// The generator's `_keepTakeout`: the Takeout the `keep` scenario
/// imports, as an app hands its entries over.
fn keep_takeout() -> Vec<ImportFile> {
    let file = |name: &str, bytes: Vec<u8>| ImportFile {
        name: name.into(),
        modified: None,
        bytes,
    };
    let text = |name: &str, text: &str| file(name, text.as_bytes().to_vec());
    vec![
        text("Takeout/archive_browser.html", "<html></html>"),
        text(
            "Takeout/Fit/Walk.json",
            r#"{"title":"Walk","createdTimestampUsec":1709280000000000}"#,
        ),
        text(
            "Takeout/Keep/Labels.txt",
            "Errands\nHome Garden\n2024\nshopping\n",
        ),
        text(
            "Takeout/Keep/Dentist.json",
            concat!(
                r#"{"color":"DEFAULT","isTrashed":false,"isPinned":true,"#,
                r#""isArchived":false,"#,
                r#""textContent":"Tuesday 9:00\nbring the X-ray #errands","#,
                r#""textContentHtml":"<p dir=\"ltr\">Tuesday 9:00</p>","#,
                r#""title":"Dentist","userEditedTimestampUsec":1717320600000000,"#,
                r#""createdTimestampUsec":1709280000000250,"#,
                r#""labels":[{"name":"Errands"},{"name":"Home Garden"},"#,
                r#"{"name":"2024"}],"#,
                r#""attachments":[{"filePath":"1a2b3c.png","mimetype":"image/png"},"#,
                r#"{"filePath":"4d5e6f.jpeg","mimetype":"image/jpeg"},"#,
                r#"{"filePath":"gone.jpg","mimetype":"image/jpeg"},"#,
                r#"{"filePath":"7a8b9c.3gp","mimetype":"audio/3gpp"}]}"#,
            ),
        ),
        text(
            "Takeout/Keep/Dentist.html",
            "<html><body>Dentist</body></html>",
        ),
        file("Takeout/Keep/1a2b3c.png", KEEP_PNG.to_vec()),
        file("Takeout/Keep/4d5e6f.jpg", vec![0xff, 0xd8, 0xff, 0xd9]),
        file("Takeout/Keep/7a8b9c.3gp", vec![0, 0, 0, 0x18]),
        text(
            "Takeout/Keep/Groceries.json",
            concat!(
                r#"{"color":"GREEN","isTrashed":false,"isPinned":false,"#,
                r#""isArchived":false,"title":"Groceries","#,
                r#""userEditedTimestampUsec":1736510400000000,"#,
                r#""createdTimestampUsec":1730827800000000,"#,
                r#""listContent":[{"textHtml":"Milk","text":"Milk","isChecked":true},"#,
                r#"{"textHtml":"Eggs","text":"Eggs","isChecked":false},"#,
                r#"{"text":"Über-Brot","isChecked":false},"#,
                r#"{"text":" ","isChecked":true}],"#,
                r#""labels":[{"name":"shopping"}]}"#,
            ),
        ),
        text(
            "Takeout/Keep/Locker.json",
            concat!(
                r#"{"isTrashed":false,"isArchived":true,"title":"","#,
                r#""textContent":"Locker code 4711\n","#,
                r#""userEditedTimestampUsec":1692081900000000,"#,
                r#""createdTimestampUsec":0}"#,
            ),
        ),
        text(
            "Takeout/Keep/Old idea.json",
            concat!(
                r#"{"isTrashed":true,"title":"Old idea","textContent":"gone","#,
                r#""userEditedTimestampUsec":1692081900000000,"#,
                r#""createdTimestampUsec":1692081900000000}"#,
            ),
        ),
        text("Takeout/Keep/Broken.json", r#"{"title":"Broken","#),
    ]
}

/// The generator's `_keepPng`: a PNG of one transparent pixel.
const KEEP_PNG: [u8; 67] = [
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
    0x89, 0x00, 0x00, 0x00, 0x0a, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
    0x42, 0x60, 0x82,
];

/// The Import of the generator's `keep` scenario.
fn keep_into(store: &Store) -> Result<Vec<ImportSummary>, Box<dyn std::error::Error>> {
    Ok(vec![
        Imports::new(store)
            .from_source("content://downloads/takeout.zip")
            .keep("From Google Keep", &keep_takeout())?,
    ])
}

/// The generator's `keep` scenario.
fn write_keep(store: &Store) -> Built {
    keep_into(store)?;
    Ok(())
}

/// The Imports of the generator's `passwords` scenario (obf-1199): each
/// file it wrote under `inputs/`, in the order `passwords.json` lists
/// them, into an Area named after it; then the Area of the first made
/// one for passwords.
fn passwords_into(store: &Store) -> Result<Vec<ImportSummary>, Box<dyn std::error::Error>> {
    let dir = fixtures().join("passwords");
    let listed = read_json(&dir.join("passwords.json"))?;
    let mut made = Vec::new();
    for name in listed["files"]
        .as_array()
        .ok_or("passwords.json lists files")?
    {
        let name = name.as_str().ok_or("a file's name")?;
        let stem = name.rsplit_once('.').map_or(name, |(stem, _)| stem);
        let file = ImportFile {
            name: name.into(),
            modified: None,
            bytes: std::fs::read(dir.join("inputs").join(name))?,
        };
        made.push(Imports::new(store).passwords(&format!("From {stem}"), &file)?);
    }
    if let Some(area) = made.first().and_then(|s| s.area_id.clone()) {
        oldbrainfix_core::logins::Logins::new(store).make_passwords_area_of(&area)?;
    }
    Ok(made)
}

/// The generator's `passwords` scenario.
fn write_passwords(store: &Store) -> Built {
    passwords_into(store)?;
    Ok(())
}

#[test]
fn passwords_are_imported_as_the_dart_core_imports_them() -> TestResult {
    use oldbrainfix_core::note_kinds;
    let store = writer_store()?;
    let imports: Vec<Value> = passwords_into(&store)?
        .iter()
        .map(|s| {
            json!({
                "areaId": s.area_id,
                "export": s.password_export.map(|e| e.name()),
                "noSecret": s.no_secret,
                "notLogin": s.not_login,
                "notPasswords": s.not_passwords,
                "notText": s.not_text,
                "notes": s.notes,
                "skipped": s.skipped(),
                "tooLarge": s.too_large,
            })
        })
        .collect();
    let logins_of = oldbrainfix_core::logins::Logins::new(&store);
    let mut ids = store.entities_of_type(oldbrainfix_core::notes::keys::TYPE_NOTE)?;
    ids.sort();
    let mut logins = Vec::new();
    for id in ids {
        let (Some(login), Some(note)) = (logins_of.by_note(&id)?, Notes::new(&store).by_id(&id)?)
        else {
            continue;
        };
        logins.push(json!({
            "addresses": login.addresses,
            "area": note.place,
            "description": note_kinds::description(&note.text),
            "id": id,
            "name": note_kinds::name(&note.text),
            "oneTimeCode": login.one_time_code,
            "password": login.password,
            "username": login.username,
        }));
    }
    let expected = read_json(&fixtures().join("passwords").join("passwords.json"))?;
    assert_eq!(imports.len(), 7);
    assert_eq!(json!(imports), expected["imports"]);
    assert_eq!(json!(logins), expected["logins"]);
    Ok(())
}

/// What an Import came to, as the generator's `_summary` writes it.
fn summary_json(s: &ImportSummary) -> Value {
    json!({
        "already": s.already,
        "areaId": s.area_id,
        "checklists": s.checklists,
        "missing": s.missing,
        "notPhoto": s.not_photo,
        "notText": s.not_text,
        "notes": s.notes,
        "photos": s.photos,
        "skipped": s.skipped(),
        "tooLarge": s.too_large,
        "trashed": s.trashed,
    })
}

#[test]
fn imports_come_to_what_the_dart_core_says() -> TestResult {
    type Into = fn(&Store) -> Result<Vec<ImportSummary>, Box<dyn std::error::Error>>;
    let scenarios: [(&str, Into); 3] = [
        ("import", import_into),
        ("import-formats", import_formats_into),
        ("keep", keep_into),
    ];
    for (scenario, into) in scenarios {
        let store = writer_store()?;
        let summaries: Vec<Value> = into(&store)?.iter().map(summary_json).collect();
        let expected = read_json(&fixtures().join(scenario).join(format!("{scenario}.json")))?;
        assert_eq!(json!({ "imports": summaries }), expected, "{scenario}");
    }
    Ok(())
}

/// The generator's `_photo`: a small JPEG, different for every `n`, with
/// an APP0, an Exif APP1, an ICC APP2 and a comment before its tables and
/// scan.
fn photo(n: u8) -> Vec<u8> {
    let segment = |marker: u8, body: &[u8]| {
        let length = (body.len() + 2) as u16;
        let mut out = vec![0xFF, marker];
        out.extend_from_slice(&length.to_be_bytes());
        out.extend_from_slice(body);
        out
    };
    let mut out = vec![0xFF, 0xD8];
    out.extend(segment(0xE0, b"JFIF\0"));
    out.extend(segment(0xE1, b"Exif\0\0GPS 52.5N 13.4E"));
    out.extend(segment(0xE2, b"ICC_PROFILE"));
    out.extend(segment(0xFE, b"taken by the fixture"));
    out.extend(segment(0xDB, &[0, n, n, n]));
    out.extend([0xFF, 0xDA, 0x00, 0x03, n, 1, 2, 3, n, 0xFF, 0xD9]);
    out
}

/// The generator's `_recording`.
fn recording(n: u8) -> Vec<u8> {
    let mut out = format!("RIFF voice {n} WAVE").into_bytes();
    out.extend([0, n, 255]);
    out
}

/// The generator's `media` scenario.
fn write_media(store: &Store) -> Built {
    let notes = Notes::new(store);
    let receipt = notes.capture_with("", None, None, &[photo(1)], &[])?;
    notes.set_photo_text(&receipt.id, &receipt.photos[0], "  RECEIPT\nTotal 12,50  ")?;
    let voice = notes.capture_with(
        "Groceries",
        None,
        Some(Duration::minutes(10)),
        &[],
        &[recording(1)],
    )?;
    notes.set_transcript(&voice.id, &voice.recordings[0], " Milk, eggs and bread ")?;
    notes.add_photo(&voice.id, &photo(1))?;
    let shed = notes.capture_with("Shed", None, None, &[photo(2), photo(3)], &[recording(2)])?;
    let key = notes.add_photo(&shed.id, &photo(4))?;
    notes.add_recording(&shed.id, &recording(3))?;
    notes.set_transcript(&shed.id, &shed.recordings[0], "")?;
    notes.set_photo_text(&shed.id, &shed.photos[0], "")?;
    let dentist = notes.capture("Dentist", None, None)?;
    let card = notes.capture_with("", None, None, &[photo(5)], &[])?;
    notes.set_photo_text(&card.id, &card.photos[0], "Dr. Müller, Tuesday 9:00")?;
    notes.merge(&card.id, &dentist.id)?;
    let memo = notes.capture_with("", None, None, &[], &[recording(4)])?;
    notes.merge(&memo.id, &dentist.id)?;
    let binned = notes.capture_with("Old flyer", None, None, &[photo(6)], &[recording(5)])?;
    notes.trash(&binned.id)?;
    let elsewhere = format!("photo:{}", "ab".repeat(32));
    store.append(&dentist.id, &elsewhere, Some(note_keys::ADDED), None)?;
    notes.set_photo_text(&shed.id, &key, "Spare key under the pot")?;
    notes.remove_photo(&receipt.id, &receipt.photos[0])?;
    notes.remove_photo(&card.id, &card.photos[0])?;
    notes.remove_recording(&voice.id, &voice.recordings[0])?;
    notes.capture_with("", None, None, &[photo(7)], &[])?;
    let hum = notes.capture_with("", None, None, &[], &[recording(6)])?;
    notes.set_transcript(&hum.id, &hum.recordings[0], "")?;
    let bike = notes.capture_with("Bike", None, None, &[photo(8)], &[recording(7)])?;
    let (frame, lock) = (&bike.photos[0], &bike.recordings[0]);
    notes.set_photo_text(&bike.id, frame, "Frame no. 4711")?;
    notes.set_transcript(&bike.id, lock, "Lock code is one two")?;
    notes.merge(&bike.id, &hum.id)?;
    notes.set_transcript(&bike.id, lock, "Lock code 1234")?;
    let plumber = notes.capture_with("", None, None, &[photo(9)], &[recording(8), recording(9)])?;
    notes.set_photo_text(&plumber.id, &plumber.photos[0], "SALE")?;
    notes.set_transcript(&plumber.id, &plumber.recordings[0], "")?;
    let call = "\n  Call the plumber  \r\nabout the leak\n";
    notes.set_transcript(&plumber.id, &plumber.recordings[1], call)?;
    let ordered = notes.capture_with("", None, None, &[], &[recording(10), recording(11)])?;
    let swapped = notes.capture_with("", None, None, &[], &[recording(11), recording(10)])?;
    for note in [&ordered, &swapped] {
        notes.set_transcript(&note.id, &ordered.recordings[0], "Ten")?;
        notes.set_transcript(&note.id, &ordered.recordings[1], "Eleven")?;
    }
    let ferns = notes.capture_with("", None, None, &[], &[recording(12)])?;
    notes.set_transcript(&ferns.id, &ferns.recordings[0], "Water the ferns")?;
    notes.remove_recording(&ferns.id, &ferns.recordings[0])?;
    // Texts versions before obf-1234 kept beside files, moved once.
    let kept = notes.capture_with("Kept", None, None, &[photo(63)], &[recording(63)])?;
    store.append(
        &kept.id,
        &note_keys::ocr(&kept.photos[0]),
        Some(" Gate 4 "),
        None,
    )?;
    store.append(
        &kept.id,
        &note_keys::transcript(&kept.recordings[0]),
        Some("Meet at gate four"),
        None,
    )?;
    store.append(&kept.id, &note_keys::photo(&kept.photos[0]), None, None)?;
    let quiet = notes.capture_with("", None, None, &[], &[recording(64)])?;
    store.append(
        &quiet.id,
        &note_keys::transcript(&quiet.recordings[0]),
        Some(""),
        None,
    )?;
    let formatted = notes.capture_as(
        "**Plan**",
        oldbrainfix_core::text_format::MARKDOWN,
        None,
        None,
    )?;
    let plan = notes.attach_file(
        &formatted.id,
        &oldbrainfix_core::NewFile {
            name: "plan.txt",
            media_type: "",
            bytes: b"1. *step*",
            pages: None,
        },
    )?;
    store.append(
        &formatted.id,
        &note_keys::file_text(&plan),
        Some("1. *step*"),
        None,
    )?;
    store.append(&formatted.id, &note_keys::file(&plan), None, None)?;
    let script = notes.capture_as("echo hi", oldbrainfix_core::text_format::CODE, None, None)?;
    let shot = notes.add_photo(&script.id, &photo(64))?;
    store.append(&script.id, &note_keys::ocr(&shot), Some("# done"), None)?;
    let later = notes.capture_with("", None, None, &[photo(65)], &[])?;
    store.append(
        &later.id,
        note_keys::TEXT,
        Some(r#"{"format":"later","v":1,"text":"Later"}"#),
        None,
    )?;
    store.append(
        &later.id,
        &note_keys::ocr(&later.photos[0]),
        Some("Not mine"),
        None,
    )?;
    notes.move_extracted_texts(&berlin)?;
    notes.move_extracted_texts(&berlin)?;
    store.drop_removed_blobs()?;
    Ok(())
}

/// A zipped file the generator's `attachments` scenario attaches, as it
/// wrote it out under `inputs/`.
fn input(name: &str) -> Result<Vec<u8>, Box<dyn std::error::Error>> {
    Ok(std::fs::read(
        fixtures().join("attachments").join("inputs").join(name),
    )?)
}

/// The generator's `attachments` scenario.
fn write_attachments(store: &Store) -> Built {
    use oldbrainfix_core::NewFile;
    use oldbrainfix_core::file_text::{self, FileKind, FileReading};
    let file = |name, media_type, bytes, pages| NewFile {
        name,
        media_type,
        bytes,
        pages,
    };
    let notes = Notes::new(store);
    let papers = Places::new(store).add_area("Papers")?.id;
    let empty = input("Empty.docx")?;
    let lease = notes.capture_with_files(
        "Lease",
        Some(&papers),
        None,
        &[],
        &[],
        &[
            file(
                "Lease.pdf",
                "application/pdf",
                b"%PDF-1.4 the lease",
                Some(2),
            ),
            file("Scan.pdf", "", b"%PDF-1.4 a scan", Some(40)),
            file("notes.md", "", b"# Notes\r\nKeys: 2  \r\n", None),
            file("plan.dwg", "", b"AC1032 plan", None),
            file("Empty.docx", "", &empty, None),
        ],
    )?;
    let hash = |i: usize| lease.attachments[i].hash.clone();
    let (pdf, md, docx) = (hash(0), hash(2), hash(4));
    notes.set_attachment_text(&lease.id, &pdf, "  Rent due \r\n\r\n\r\n on the first ")?;
    let md_bytes = store.file(&md).ok_or("the Markdown file")?;
    if let FileReading::Text(text) = file_text::read(FileKind::Text, &md_bytes) {
        notes.set_attachment_text(&lease.id, &md, &text)?;
    }
    notes.set_attachment_text(&lease.id, &docx, "")?;
    let brief = input("Brief.odt")?;
    let letter = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[file(
            "Brief.odt",
            "application/vnd.oasis.opendocument.text",
            &brief,
            None,
        )],
    )?;
    let odt = &letter.attachments[0];
    let odt_bytes = store.file(&odt.hash).ok_or("the text")?;
    if let FileReading::Text(text) = file_text::read(odt.kind(), &odt_bytes) {
        notes.set_attachment_text(&letter.id, &odt.hash, &text)?;
    }
    let costs = input("Costs.xlsx")?;
    let bills = notes.capture_with_files(
        "Bills",
        Some(&papers),
        None,
        &[],
        &[],
        &[
            file("Costs.xlsx", "", &costs, None),
            file("power.txt", "", b"Power bill March", None),
        ],
    )?;
    let (xlsx, txt) = (
        bills.attachments[0].hash.clone(),
        bills.attachments[1].hash.clone(),
    );
    notes.set_attachment_text(&bills.id, &xlsx, "Costs\nRent\t950.5")?;
    notes.set_attachment_text(&bills.id, &txt, "Power bill March")?;
    notes.remove_attachment(&bills.id, &txt)?;
    let target = notes.capture("Moving", None, None)?;
    let ods = input("Plan.ods")?;
    let plan = notes.capture_with_files(
        "",
        None,
        None,
        &[],
        &[],
        &[file("Plan.ods", "", &ods, None)],
    )?;
    notes.merge(&plan.id, &target.id)?;
    notes.attach_file(
        &target.id,
        &file("boxes.csv", "application/octet-stream", b"box;room", None),
    )?;
    let gone = notes.capture_with_files(
        "Old",
        None,
        None,
        &[],
        &[],
        &[file("old.txt", "", b"old", None)],
    )?;
    notes.trash(&gone.id)?;
    store.append(
        &lease.id,
        &note_keys::file(&"c".repeat(64)),
        Some(concat!(
            r#"{"name":"C:\\x\\inv\u202Efdp.exe","pages":-1,"size":3.0,"#,
            r#""type":"Application/X-Thing; a=b"}"#
        )),
        None,
    )?;
    let mail = notes.capture_with_files(
        "Your invoice",
        None,
        None,
        &[],
        &[],
        &[
            file("Invoice.pdf", "application/pdf", b"%PDF-1.4 Invoice", None),
            file("Terms.pdf", "application/pdf", b"%PDF-1.4 Terms", None),
            file("Report.pdf", "application/pdf", b"%PDF-1.4 Report", None),
        ],
    )?;
    notes.set_attachment_pages(&mail.id, &mail.attachments[0].hash, 3)?;
    let terms = &mail.attachments[1].hash;
    notes.set_attachment_pages(&mail.id, terms, 11)?;
    notes.move_attachment(&mail.id, terms, &bills.id)?;
    notes.move_attachment(&bills.id, &xlsx, &letter.id)?;
    let one = |text: &str, name: &'static str, bytes: &'static [u8]| {
        notes.capture_with_files(text, None, None, &[], &[], &[file(name, "", bytes, None)])
    };
    let again = one("Boxes again", "again.csv", b"box;room")?;
    notes.move_attachment(&again.id, &again.attachments[0].hash, &target.id)?;
    notes.note_of_attachment(&lease.id, &md)?;
    let ticket = one("Ticket", "ticket.txt", b"Seat 12")?;
    notes.merge(&ticket.id, &lease.id)?;
    notes.note_of_attachment(&ticket.id, &ticket.attachments[0].hash)?;
    let secret = one("Secret", "secret.txt", b"Not for AI")?;
    store.set_hidden_from_ai(&secret.id, true)?;
    notes.note_of_attachment(&secret.id, &secret.attachments[0].hash)?;
    Ok(())
}

#[test]
fn attached_files_are_kept_as_the_dart_core_keeps_them() -> TestResult {
    let dir = tempfile::tempdir()?;
    let store = Store::open(
        &dir.path().join("oldbrainfix.db"),
        Box::new(Utc::now),
        || Ok(writer_key()),
    )?;
    write_attachments(&store)?;
    let ours = files(&dir.path().join("files"))?;
    let theirs = files(&fixtures().join("attachments").join("files"))?;
    assert!(!theirs.is_empty());
    // The trashed Note's file stays until the trash is purged; the removed
    // one is gone in both.
    assert_eq!(ours, theirs);
    Ok(())
}

/// The files under `dir` of a scenario's folder, by name.
/// A file's name and bytes.
type Named = (String, Vec<u8>);

fn files(dir: &Path) -> Result<Vec<Named>, Box<dyn std::error::Error>> {
    let mut out = Vec::new();
    if dir.is_dir() {
        for entry in std::fs::read_dir(dir)? {
            let path = entry?.path();
            let name = path.file_name().map(|n| n.to_string_lossy().into_owned());
            out.push((name.ok_or("a file name")?, std::fs::read(&path)?));
        }
    }
    out.sort();
    Ok(out)
}

#[test]
fn photos_and_recordings_are_kept_as_the_dart_core_keeps_them() -> TestResult {
    let dir = tempfile::tempdir()?;
    let store = Store::open(
        &dir.path().join("oldbrainfix.db"),
        Box::new(Utc::now),
        || Ok(writer_key()),
    )?;
    write_media(&store)?;
    for sub in ["photos", "audio"] {
        let ours = files(&dir.path().join(sub))?;
        let theirs = files(&fixtures().join("media").join(sub))?;
        assert!(!theirs.is_empty(), "{sub}");
        assert_eq!(ours, theirs, "{sub}");
    }
    // The photos the import from Google Keep keeps.
    let dir = tempfile::tempdir()?;
    let store = Store::open(
        &dir.path().join("oldbrainfix.db"),
        Box::new(Utc::now),
        || Ok(writer_key()),
    )?;
    write_keep(&store)?;
    let ours = files(&dir.path().join("photos"))?;
    let theirs = files(&fixtures().join("keep").join("photos"))?;
    assert_eq!(theirs.len(), 2);
    assert_eq!(ours, theirs);
    Ok(())
}

#[test]
fn every_scenario_written_here_is_the_dart_cores_log_byte_for_byte() -> TestResult {
    let writers: [(&str, Writer); 54] = [
        ("account-categories", write_account_categories),
        ("account-statements", write_account_statements),
        ("accounts", write_accounts),
        ("added-grammars", write_added_grammars),
        ("area-order", write_area_order),
        ("area-order-shown", write_area_order_shown),
        ("attachments", write_attachments),
        ("boxes", write_boxes),
        ("calendar-files", write_calendar_files),
        ("checklist-agenda", write_checklist_agenda),
        ("checklist-routines", write_checklist_routines),
        ("checklists", write_checklists),
        ("done-trash", write_done_trash),
        ("edits", write_edits),
        ("favourites", write_favourites),
        ("features", write_features),
        ("formats", write_formats),
        ("frogs", write_frogs),
        ("grooming", write_grooming),
        ("help", write_help),
        ("help-aliases", write_help_aliases),
        ("hidden-from-ai", write_hidden_from_ai),
        ("history", write_history),
        ("import", write_import),
        ("import-formats", write_import_formats),
        ("keep", write_keep),
        ("list-switch", write_list_switch),
        ("markdown", write_markdown),
        ("markers", write_markers),
        ("media", write_media),
        ("merge-kinds", write_merge_kinds),
        ("not-today", write_not_today),
        ("notes", write_notes),
        ("own-sounds", write_own_sounds),
        ("parts", write_parts),
        ("passwords", write_passwords),
        ("person-cards", write_person_cards),
        ("person-join", write_person_join),
        ("persons", write_persons),
        ("place-merge", write_place_merge),
        ("places", write_places),
        ("quiet-day", write_quiet_day),
        ("relations", write_relations),
        ("rings", write_rings),
        ("routine-pauses", write_routine_pauses),
        ("routines", write_routines),
        ("sections", write_sections),
        ("session-legacy", write_session_legacy),
        ("session-swap", write_session_swap),
        ("sessions", write_sessions),
        ("shopping-lists", write_shopping_lists),
        ("tallies", write_tallies),
        ("topic-icons", write_topic_icons),
        ("trash", write_trash),
    ];
    assert_eq!(writers.map(|(s, _)| s), SCENARIOS);
    for (scenario, write) in writers {
        let store = writer_store()?;
        write(&store)?;
        let ours: Vec<String> = store
            .all_entries()?
            .iter()
            .map(|e| serde_json::to_string(&e.wire()))
            .collect::<Result<_, _>>()?;
        let text = std::fs::read_to_string(fixtures().join(scenario).join("log.jsonl"))?;
        let theirs: Vec<&str> = text.lines().filter(|l| !l.is_empty()).collect();
        assert_eq!(ours.len(), theirs.len(), "{scenario}: entry count");
        for (i, (ours, theirs)) in ours.iter().zip(&theirs).enumerate() {
            assert_eq!(ours, theirs, "{scenario}: line {}", i + 1);
        }
    }
    Ok(())
}

// ------------------------------------------------------------- Routines

/// The European wall clock the generator's `_europe` keeps.
fn berlin(utc: DateTime<Utc>) -> NaiveDateTime {
    utc.with_timezone(&chrono_tz::Europe::Berlin).naive_local()
}

fn at(hour: u32, minute: u32) -> Result<ClockTime, Box<dyn std::error::Error>> {
    Ok(ClockTime::new(hour, minute).ok_or("a time of day")?)
}

fn schedule(
    start: Day,
    times: &[ClockTime],
    rule: Option<&str>,
) -> Result<Schedule, Box<dyn std::error::Error>> {
    let rule = rule.map(Recurrence::parse).transpose()?;
    Ok(Schedule::new(start, times, rule).ok_or("a schedule")?)
}

fn daily() -> Option<Recurrence> {
    Some(Recurrence::every(Frequency::Daily, 1))
}

/// The generator's `routines` scenario.
fn write_routines(store: &Store) -> Built {
    let notes = Notes::new(store);
    let routines = Routines::new(store);
    let day = Day::new;
    let pills = notes.capture("Take the pills", None, None)?;
    let three = [at(20, 0)?, at(8, 0)?, at(14, 0)?];
    let medication_schedule = Schedule::new(day(2026, 1, 1), &three, daily()).ok_or("daily")?;
    let medication = routines.spawn(&pills.id, &medication_schedule)?;
    routines.set_renag(&medication.id, Some(Duration::minutes(5)))?;
    routines.set_escalation(&medication.id, Some(3))?;
    routines.spawn(
        &pills.id,
        &schedule(day(2026, 3, 1), &[], Some("FREQ=MONTHLY;BYDAY=1SU"))?,
    )?;
    let plants = notes.capture("Water the plants", None, Some(Duration::minutes(30)))?;
    let weekends = schedule(day(2026, 1, 3), &[], Some("FREQ=WEEKLY;BYDAY=SA,SU"))?;
    let weekend = routines.spawn(&plants.id, &weekends)?;
    routines.reschedule(&weekend.id, &weekends)?;
    let dentist = notes.capture("Dentist", None, None)?;
    let skipped_hour = routines.spawn(
        &dentist.id,
        &schedule(day(2026, 3, 29), &[at(2, 30)?], None)?,
    )?;
    routines.spawn(
        &dentist.id,
        &schedule(day(2026, 10, 25), &[at(2, 30)?], None)?,
    )?;
    let night = routines.create(
        "  Night meds  ",
        &schedule(
            day(2026, 1, 1),
            &[at(23, 0)?],
            Some("FREQ=DAILY;INTERVAL=2"),
        )?,
    )?;
    routines.set_renag(&night.id, Some(Duration::minutes(15)))?;
    routines.set_renag(&night.id, None)?;
    let month_end = Some("FREQ=MONTHLY;BYMONTHDAY=-1");
    let rent = routines.create(
        "Pay the rent",
        &schedule(day(2026, 1, 31), &[at(9, 0)?], month_end)?,
    )?;
    routines.reschedule(
        &rent.id,
        &schedule(day(2026, 1, 31), &[at(9, 0)?, at(18, 0)?], month_end)?,
    )?;
    let o = |d: Day, t: Option<ClockTime>| Occurrence::new(d, t);
    routines.mark_done(&medication.id, &o(day(2026, 3, 28), Some(at(8, 0)?)), None)?;
    routines.mark_done(
        &medication.id,
        &o(day(2026, 3, 28), Some(at(14, 0)?)),
        Some(utc(2026, 3, 28, 15)?),
    )?;
    routines.mark_done(&medication.id, &o(day(2026, 3, 29), Some(at(8, 0)?)), None)?;
    routines.unmark_done(&medication.id, &o(day(2026, 3, 29), Some(at(8, 0)?)))?;
    routines.mark_done(&weekend.id, &o(day(2026, 10, 24), None), None)?;
    let habit = routines.create(
        "Old habit",
        &Schedule::new(day(2026, 1, 1), &[], daily()).ok_or("daily")?,
    )?;
    routines.trash(&habit.id)?;
    let stretch = routines.create(
        "Stretch",
        &schedule(
            day(2026, 1, 2),
            &[at(7, 30)?],
            Some("FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;WKST=SU"),
        )?,
    )?;
    routines.trash(&stretch.id)?;
    routines.restore(&stretch.id)?;
    let walk = notes.capture("Walk the dog", None, None)?;
    routines.spawn(
        &walk.id,
        &Schedule::new(day(2026, 1, 1), &[at(7, 0)?], daily()).ok_or("daily")?,
    )?;
    routines.trash_note(&walk.id)?;
    routines.restore_note(&walk.id)?;
    let flyer = notes.capture("Flyer for the fair", None, None)?;
    routines.spawn(&flyer.id, &schedule(day(2026, 4, 1), &[at(10, 0)?], None)?)?;
    // Left behind as "Delete only the Note" did before #262.
    store.batch(|| notes.trash(&flyer.id))?;
    let car = notes.capture("Car inspection", None, None)?;
    routines.spawn(&car.id, &schedule(day(2026, 5, 1), &[], None)?)?;
    routines.trash_note(&car.id)?;
    notes.capture("Unsorted thought", None, Some(Duration::minutes(10)))?;
    notes.capture("Another thought", None, None)?;
    // Heads-ups (obf-1046), as the generator sets them.
    routines.set_heads_ups(&medication.id, &[1440, 20])?;
    routines.set_heads_ups(&weekend.id, &[30, 1440, 2880])?;
    routines.set_heads_ups(&skipped_hour.id, &[20, 60])?;
    // In spring, away from the autumn days the GUI's tests ring this log on.
    let train = routines.create(
        "Night train",
        &schedule(day(2026, 3, 29), &[at(23, 0)?], None)?,
    )?;
    routines.set_heads_ups(&train.id, &[1440])?;
    let haircut = routines.create("Haircut", &schedule(day(2026, 4, 2), &[at(9, 0)?], None)?)?;
    routines.set_heads_ups(&haircut.id, &[2880, 1440])?;
    routines.mark_done(&haircut.id, &o(day(2026, 4, 2), Some(at(9, 0)?)), None)?;
    store.append(
        &heads_up_keys::of(&night.id),
        heads_up_keys::HEADS_UPS,
        Some("0020,abc,15,+5, 5,43201,1440,15,-3,"),
        None,
    )?;
    Ok(())
}

fn iso(at: Option<DateTime<Utc>>) -> Value {
    json!(at.map(dart_iso))
}

fn wall(moment: &WallMoment) -> String {
    format!("{}T{}", moment.day, moment.time)
}

fn routine_json(r: &Routine) -> Value {
    let done: serde_json::Map<String, Value> = r
        .done
        .iter()
        .map(|(k, v)| (k.clone(), json!(dart_iso(*v))))
        .collect();
    json!({
        "id": r.id,
        "noteId": r.note_id,
        "start": r.schedule.start.to_string(),
        "times": r.schedule.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
        "rule": r.schedule.rule.as_ref().map(Recurrence::format),
        "done": done,
        "renag": r.renag.map(|d| d.num_minutes()),
        "escalation": r.escalation,
        "scheduledAt": iso(r.scheduled_at),
        "trashed": iso(r.trashed),
        "trashedWith": r.trashed_with,
        "reminder": r.is_reminder(),
    })
}

fn rows_json(rows: &[AgendaRow]) -> Value {
    json!(
        rows.iter()
            .map(|r| json!([
                r.routine.id,
                r.occurrence.key(),
                r.note.as_ref().map(|n| n.id.clone()),
                iso(r.done()),
            ]))
            .collect::<Vec<_>>()
    )
}

/// What this core makes of the `routines` log at one held moment, in the
/// shape of a check in the generator's `alarms.json`.
fn check_json(store: &Store, local: &Value) -> Result<Value, Box<dyn std::error::Error>> {
    for (key, value) in local.as_object().ok_or("local settings")? {
        store.set_local_setting(key, value.as_str().ok_or("a setting")?)?;
    }
    let now = store.now();
    let alarms = Alarms::new(store);
    let agenda = Routines::new(store).agenda(&berlin)?;
    let plan = alarms.plan(&berlin)?;
    let missed = alarms.missed(&berlin)?;
    let nudge = alarms.nudge(&berlin)?;
    let heads_ups = alarms.heads_ups(&berlin)?;
    let later = now + Duration::hours(3);
    let mut open_of = serde_json::Map::new();
    for note in Notes::new(store).all()? {
        let open: Vec<Value> = alarms
            .open_of(&note.id, &berlin)?
            .iter()
            .map(|o| json!([o.routine.id, o.occurrence.key(), o.missed]))
            .collect();
        open_of.insert(note.id, json!(open));
    }
    let today_by_note: Vec<Value> = Routines::new(store)
        .today_by_note(&berlin)?
        .iter()
        .map(|(id, rows)| json!([id, rows_json(rows)]))
        .collect();
    Ok(json!({
        "now": dart_iso(now),
        "local": local,
        "today": agenda.today.to_string(),
        "agenda": {
            "today": rows_json(&agenda.today_rows),
            "tomorrow": rows_json(&agenda.tomorrow_rows),
        },
        "alarmCount": plan.len(),
        "alarms": plan.iter().take(40).map(|a| json!({
            "id": a.id(),
            "kind": a.kind.name(),
            "routine": a.routine_id,
            "occurrence": a.occurrence.key(),
            "at": dart_iso(a.at),
            "wall": a.wall.as_ref().map(wall),
            "renag": a.renag.num_minutes(),
            "escalation": a.escalation,
            "escalatesAt": iso(a.escalates_at()),
            "ends": wall(&a.ends),
            "endsAt": dart_iso(a.ends_at),
            "text": a.text,
            "wordless": a.wordless.name(),
            "firesAfterNow": iso(a.fires_after(now)),
            // Quiet Hours silence it unless it escalates (obf-1045).
            "quiet": a.quiet.map(|q| q.to_string()),
            "silentAfterNow": a.fires_after(now).map(|f| a.silent_at(f, &berlin)),
            // This Device's sound, null for the app's own (obf-1255).
            "sound": a.sound,
        })).collect::<Vec<_>>(),
        // Heads-ups before the Occurrences (obf-1046).
        "headsUpCount": heads_ups.len(),
        "headsUps": heads_ups.iter().take(40).map(|h| json!({
            "id": h.id(),
            "routine": h.routine_id,
            "occurrence": h.occurrence.key(),
            "minutes": h.minutes,
            "at": dart_iso(h.at),
            "wall": wall(&h.wall),
            "start": wall(&h.start),
            "text": h.text,
            "wordless": h.wordless.name(),
            "quiet": h.quiet.map(|q| q.to_string()),
            "silent": h.silent_at(&berlin),
        })).collect::<Vec<_>>(),
        "missed": {
            "count": missed.count(),
            "nextChange": iso(missed.next_change),
            "routines": missed.routines.iter().map(|m| json!({
                "routine": m.routine.id,
                "note": m.note.as_ref().map(|n| n.id.clone()),
                "missed": m.missed.iter()
                    .map(|o| json!([o.occurrence.key(), dart_iso(o.missed_at)]))
                    .collect::<Vec<_>>(),
            })).collect::<Vec<_>>(),
        },
        "nudge": nudge.map(|n| json!({
            "notes": n.note_ids,
            "at": dart_iso(n.at),
            "since": iso(n.since),
            "firesAfterLater": dart_iso(n.fires_after(later, &berlin)),
        })),
        "recentlyDone": alarms.recently_done(&berlin)?.iter()
            .map(|(id, o)| json!([id, o.key()]))
            .collect::<Vec<_>>(),
        "openOf": open_of,
        "todayByNote": today_by_note,
    }))
}

#[test]
fn routines_and_their_alarms_come_to_what_the_dart_core_says() -> TestResult {
    let expected = read_json(&fixtures().join("routines").join("alarms.json"))?;
    let read_at = read_json(&fixtures().join("routines").join("expected.json"))?;
    let store = load("routines", read_at["now"].as_str().ok_or("now")?)?;
    let routines = Routines::new(&store);
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut every = Vec::new();
    for id in &ids {
        if let Some(routine) = routines.by_id(id)? {
            every.push(routine_json(&routine));
        }
    }
    assert_eq!(json!(every), expected["routines"]);
    let all: Vec<String> = routines.all()?.into_iter().map(|r| r.id).collect();
    assert_eq!(json!(all), expected["all"]);
    let trashed: Vec<String> = routines.trashed()?.into_iter().map(|r| r.id).collect();
    assert_eq!(json!(trashed), expected["trashed"]);
    let mut heads_ups_of = serde_json::Map::new();
    for id in &ids {
        heads_ups_of.insert(id.clone(), json!(routines.heads_ups(id)?));
    }
    assert_eq!(Value::Object(heads_ups_of), expected["headsUpsOf"]);
    let mut of_note = serde_json::Map::new();
    for note in Notes::new(&store).all()? {
        let ids: Vec<String> = routines
            .of_note(&note.id)?
            .into_iter()
            .map(|r| r.id)
            .collect();
        of_note.insert(note.id, json!(ids));
    }
    assert_eq!(Value::Object(of_note), expected["ofNote"]);
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 5);
    for check in checks {
        let store = load("routines", check["now"].as_str().ok_or("now")?)?;
        let ours = check_json(&store, &check["local"])?;
        for key in [
            "today",
            "agenda",
            "alarmCount",
            "alarms",
            "headsUpCount",
            "headsUps",
            "missed",
            "nudge",
            "recentlyDone",
            "openOf",
            "todayByNote",
        ] {
            assert_eq!(ours[key], check[key], "{} {key}", check["now"]);
        }
    }
    Ok(())
}

// ---------------------------------------------------------------- Frogs

/// The European wall clock `days` days on, as the generator's `_frogDay`.
fn frog_day(days: i64) -> impl Fn(DateTime<Utc>) -> NaiveDateTime {
    move |utc| berlin(utc) + Duration::days(days)
}

/// The generator's `frogs` scenario.
fn write_frogs(store: &Store) -> Built {
    let notes = Notes::new(store);
    let frogs = Frogs::new(store);
    let spawn = |text: &str| -> Result<Frog, Box<dyn std::error::Error>> {
        Ok(frogs.spawn(&notes.capture(text, None, None)?.id)?)
    };
    let cupboard = spawn("Clean out the cupboard")?;
    let windows = spawn("Wash the windows")?;
    spawn("Sort out the old DVDs")?;
    let gate = notes.capture("Fix the gate", None, None)?;
    frogs.spawn(&gate.id)?;
    frogs.spawn(&gate.id)?;
    let shed = spawn("Paint the shed")?;
    frogs.pick_today(&frog_day(0))?;
    frogs.pick_today(&frog_day(0))?;
    frogs.another(&frog_day(0), &cupboard.id)?;
    frogs.mark_done(&windows.id, None)?;
    frogs.pick_today(&frog_day(0))?;
    frogs.unmark_done(&windows.id)?;
    frogs.mark_done(&windows.id, Some(utc(2026, 1, 1, 18)?))?;
    frogs.pick_today(&frog_day(1))?;
    frogs.trash(&shed.id)?;
    frogs.pick_today(&frog_day(1))?;
    frogs.restore(&shed.id)?;
    notes.trash(&gate.id)?;
    frogs.pick_today(&frog_day(2))?;
    notes.capture("Unsorted thought", None, None)?;
    Ok(())
}

fn frog_json(frog: &Frog) -> Value {
    json!({
        "id": frog.id,
        "noteId": frog.note_id,
        "spawned": dart_iso(frog.spawned),
        "done": iso(frog.done),
        "trashed": iso(frog.trashed),
    })
}

fn frog_ids(frogs: &[Frog]) -> Value {
    json!(frogs.iter().map(|f| f.id.clone()).collect::<Vec<_>>())
}

#[test]
fn frogs_and_todays_pick_come_to_what_the_dart_core_says() -> TestResult {
    let expected = read_json(&fixtures().join("frogs").join("frogs.json"))?;
    let read_at = read_json(&fixtures().join("frogs").join("expected.json"))?;
    let store = load("frogs", read_at["now"].as_str().ok_or("now")?)?;
    let frogs = Frogs::new(&store);
    let mut ids = store.entities_of_type("frog")?;
    ids.sort();
    let mut every = Vec::new();
    for id in &ids {
        if let Some(frog) = frogs.by_id(id)? {
            every.push(frog_json(&frog));
        }
    }
    assert_eq!(json!(every), expected["frogs"]);
    assert_eq!(frog_ids(&frogs.open()?), expected["open"]);
    assert_eq!(frog_ids(&frogs.done()?), expected["done"]);
    assert_eq!(frog_ids(&frogs.rotation()?), expected["rotation"]);
    let mut of_note = serde_json::Map::new();
    for note in Notes::new(&store).all()? {
        of_note.insert(note.id.clone(), frog_ids(&frogs.of_note(&note.id)?));
    }
    assert_eq!(Value::Object(of_note), expected["ofNote"]);
    let before = store.all_entries()?.len();
    let mut sections = Vec::new();
    for days in -1..=2 {
        let today = frogs.today(&frog_day(days))?;
        sections.push(json!({
            "today": today.today.to_string(),
            "shown": frog_ids(&today.shown),
            "eaten": today.eaten,
            "canSwap": today.can_swap,
            "visible": today.visible,
        }));
    }
    assert_eq!(json!(sections), expected["today"]);
    assert_eq!(store.all_entries()?.len(), before, "today writes nothing");
    Ok(())
}

// ------------------------------------------------------------- Sessions

/// The generator's `sessions` scenario.
fn write_sessions(store: &Store) -> Built {
    let notes = Notes::new(store);
    let tallies = Tallies::new(store);
    let sessions = Sessions::new(store);
    let tally =
        |name: &str, unit: &str, target: f64| -> Result<String, Box<dyn std::error::Error>> {
            let id = notes.capture(name, None, None)?.id;
            tallies.add_field(&id, name, unit, Some(target), None)?;
            Ok(id)
        };
    let targets = |id: &str| -> Result<BTreeMap<String, f64>, Box<dyn std::error::Error>> {
        Ok(tallies.by_note(id)?.ok_or("a Tally")?.targets())
    };
    let push_ups = tally("Push-ups", "times", 20.0)?;
    let sit_ups = tally("Sit-ups", "times", 25.0)?;
    let bridge = tally("Half bridge", "times", 15.0)?;
    let wall_sit = tally("Wall sit", "s", 60.0)?;
    let plank = tally("Plank", "s", 45.0)?;
    let pages = tally("Reading", "pages", 12.0)?;
    let video = tally("Media time", "h", 3600.0)?;
    let every_day = |times: &[ClockTime]| -> Result<Schedule, Box<dyn std::error::Error>> {
        Ok(Schedule::new(Day::new(2026, 1, 1), times, daily()).ok_or("a schedule")?)
    };
    let pool = |ids: &[&String]| -> Vec<String> { ids.iter().map(|id| (*id).clone()).collect() };
    let sport = sessions.create(
        "Sport",
        &every_day(&[at(7, 0)?])?,
        &pool(&[&push_ups, &sit_ups, &bridge, &wall_sit, &plank]),
        3,
        SessionRule::Rolling,
    )?;
    sessions.set_count_on(sport.note_id(), 6, Some(1))?;
    // A second Routine of the Note runs the same Session (#191).
    let evening = Routines::new(store)
        .spawn(sport.note_id(), &every_day(&[at(19, 0)?])?)?
        .id;
    let learn = sessions.create(
        "Learn",
        &every_day(&[])?,
        &pool(&[&pages, &video, &push_ups]),
        1,
        SessionRule::Least,
    )?;
    let stretch = sessions.create(
        "Stretch",
        &every_day(&[at(18, 0)?])?,
        &pool(&[&bridge, &wall_sit, &plank, &sit_ups]),
        2,
        SessionRule::Random,
    )?;
    tallies.add(&pages, &BTreeMap::new(), "Novel", None)?;
    sessions.pick_today(&frog_day(0))?;
    sessions.pick_today(&frog_day(0))?;
    let morning = Occurrence::new(Day::new(2026, 1, 1), Some(at(7, 0)?));
    sessions.another(sport.id(), &morning, &sit_ups)?;
    sessions.record(sport.id(), &morning, &push_ups, &targets(&push_ups)?, "")?;
    sessions.record(sport.id(), &morning, &wall_sit, &targets(&wall_sit)?, "")?;
    sessions.record(sport.id(), &morning, &bridge, &BTreeMap::new(), "Shaky")?;
    let dusk = Occurrence::new(Day::new(2026, 1, 1), Some(at(19, 0)?));
    let late = sessions
        .on(&evening, &dusk)?
        .picks
        .first()
        .ok_or("a pick")?
        .note_id
        .clone();
    sessions.record(&evening, &dusk, &late, &BTreeMap::new(), "Late")?;
    let all_day = Occurrence::new(Day::new(2026, 1, 1), None);
    let first = sessions
        .on(learn.id(), &all_day)?
        .picks
        .first()
        .ok_or("a pick")?
        .note_id
        .clone();
    sessions.record(learn.id(), &all_day, &first, &targets(&first)?, "")?;
    let evening = Occurrence::new(Day::new(2026, 1, 1), Some(at(18, 0)?));
    Routines::new(store).mark_done(stretch.id(), &evening, None)?;
    sessions.pick_today(&frog_day(1))?;
    let next = Occurrence::new(Day::new(2026, 1, 2), Some(at(7, 0)?));
    let done = sessions.record(sport.id(), &next, &sit_ups, &BTreeMap::new(), "Too much")?;
    tallies.trash_entry(&done.id)?;
    notes.trash(&plank)?;
    sessions.pick_today(&frog_day(1))?;
    sessions.pick_today(&frog_day(2))?;
    sessions.pick_today(&frog_day(4))?;
    Routines::new(store).create("Walk the dog", &every_day(&[at(8, 0)?])?)?;
    notes.capture("Unsorted thought", None, None)?;
    Ok(())
}

/// The generator's `session-swap` scenario.
fn write_session_swap(store: &Store) -> Built {
    use oldbrainfix_core::sessions::keys::pick;
    let notes = Notes::new(store);
    let tallies = Tallies::new(store);
    let sessions = Sessions::new(store);
    let tally = |name: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(name, None, None)?.id;
        tallies.add_field(&id, name, "times", Some(10.0), None)?;
        Ok(id)
    };
    let none = BTreeMap::new();
    let push_ups = tally("Push-ups")?;
    let bridge = tally("Half bridge")?;
    let every_day =
        Schedule::new(Day::new(2026, 1, 1), &[at(7, 0)?], daily()).ok_or("a schedule")?;
    let sport = sessions.create(
        "Sport",
        &every_day,
        &[push_ups.clone(), bridge.clone()],
        2,
        SessionRule::Rolling,
    )?;
    sessions.pick_today(&frog_day(0))?;
    let morning = Occurrence::new(Day::new(2026, 1, 1), Some(at(7, 0)?));
    sessions.record(sport.id(), &morning, &bridge, &none, "Shaky")?;
    let march = tally("Long march")?;
    sessions.set_pool(
        sport.note_id(),
        &[push_ups.clone(), bridge.clone(), march.clone()],
    )?;
    sessions.another(sport.id(), &morning, &push_ups)?;
    sessions.record(sport.id(), &morning, &march, &none, "Slow")?;
    // As another Device of the user's writes its first pick, having
    // shown the day before it synced.
    let first = format!("{push_ups},{bridge}");
    store.append(sport.id(), &pick(&morning), Some(&first), None)?;
    sessions.pick_today(&frog_day(1))?;
    let next = Occurrence::new(Day::new(2026, 1, 2), Some(at(7, 0)?));
    sessions.another(sport.id(), &next, &march)?;
    sessions.record(sport.id(), &next, &bridge, &none, "Better")?;
    let lost = format!("{push_ups},{march}");
    store.append(sport.id(), &pick(&next), Some(&lost), None)?;
    sessions.pick_today(&frog_day(1))?;
    sessions.pick_today(&frog_day(1))?;
    Ok(())
}

/// The generator's `session-legacy` scenario: Sessions as an older
/// version wrote them, the setup on the Routine (ADR 0039).
fn write_session_legacy(store: &Store) -> Built {
    use oldbrainfix_core::sessions::keys::{COUNT, POOL, RULE, count_on};
    let notes = Notes::new(store);
    let tallies = Tallies::new(store);
    let sessions = Sessions::new(store);
    let routines = Routines::new(store);
    let tally = |name: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(name, None, None)?.id;
        tallies.add_field(&id, name, "times", Some(10.0), None)?;
        Ok(id)
    };
    let every_day = |times: &[ClockTime]| -> Result<Schedule, Box<dyn std::error::Error>> {
        Ok(Schedule::new(Day::new(2026, 1, 1), times, daily()).ok_or("a schedule")?)
    };
    // A Session as an older version spawned it, its setup on the Routine.
    let old = |note: &str,
               schedule: &Schedule,
               pool: &str,
               count: &str,
               rule: &str,
               counts: &[(u32, &str)]|
     -> Result<String, Box<dyn std::error::Error>> {
        let routine = routines.spawn_with(note, schedule, |id| {
            store.append(id, POOL, Some(pool), None)?;
            store.append(id, COUNT, Some(count), None)?;
            for (weekday, value) in counts {
                store.append(id, &count_on(*weekday), Some(value), None)?;
            }
            store.append(id, RULE, Some(rule), None)?;
            Ok(())
        })?;
        Ok(routine.id)
    };
    let push_ups = tally("Push-ups")?;
    let sit_ups = tally("Sit-ups")?;
    let bridge = tally("Half bridge")?;
    let pages = tally("Reading")?;
    let sport = notes.capture("Sport", None, None)?.id;
    old(
        &sport,
        &every_day(&[at(7, 0)?])?,
        &format!("{push_ups},{sit_ups},{bridge}"),
        "3",
        "rolling",
        &[(6, "1")],
    )?;
    let stretch = notes.capture("Stretch", None, None)?.id;
    let evening = every_day(&[at(18, 0)?])?;
    old(
        &stretch,
        &evening,
        &format!("{bridge},{sit_ups}"),
        "2",
        "random",
        &[],
    )?;
    let later = every_day(&[at(20, 0)?])?;
    let pool = format!("{sit_ups},{bridge},{push_ups}");
    old(&stretch, &later, &pool, "1", "least", &[])?;
    let last = every_day(&[at(21, 0)?])?;
    routines.trash(&old(&stretch, &last, &push_ups, "1", "rolling", &[])?)?;
    let learn = notes.capture("Learn", None, None)?.id;
    old(&learn, &every_day(&[])?, &pages, "1", "rolling", &[])?;
    sessions.pick_today(&frog_day(0))?;
    sessions.set_count(&learn, 2)?;
    sessions.set_pool(&learn, &[pages.clone(), push_ups.clone()])?;
    routines.spawn(&learn, &every_day(&[at(12, 0)?])?)?;
    let yoga = notes.capture("Yoga", None, None)?.id;
    old(
        &yoga,
        &every_day(&[at(6, 0)?])?,
        &bridge,
        "1",
        "rolling",
        &[],
    )?;
    sessions.unmake(&yoga)?;
    // Without words, titled a Session by its Routine (obf-1389).
    let blank = notes.capture("", None, None)?.id;
    old(
        &blank,
        &every_day(&[at(9, 0)?])?,
        &push_ups,
        "1",
        "rolling",
        &[],
    )?;
    sessions.pick_today(&frog_day(1))?;
    Ok(())
}

#[test]
fn sessions_and_their_picks_come_to_what_the_dart_core_says() -> TestResult {
    for scenario in ["history", "session-legacy", "session-swap", "sessions"] {
        sessions_come_to_what_the_dart_core_says(scenario)?;
    }
    Ok(())
}

fn sessions_come_to_what_the_dart_core_says(scenario: &str) -> TestResult {
    use oldbrainfix_core::SessionSetup;
    use oldbrainfix_core::note_kinds::NoteKind;
    let expected = read_json(&fixtures().join(scenario).join("sessions.json"))?;
    let read_at = read_json(&fixtures().join(scenario).join("expected.json"))?;
    let store = load(scenario, read_at["now"].as_str().ok_or("now")?)?;
    let sessions = Sessions::new(&store);
    let routines = Routines::new(&store);
    let counts_of = |setup: &SessionSetup| -> serde_json::Map<String, Value> {
        setup
            .counts
            .iter()
            .map(|(weekday, count)| (weekday.to_string(), json!(count)))
            .collect()
    };
    let mut note_ids = store.entities_of_type(note_keys::TYPE_NOTE)?;
    note_ids.sort();
    let mut kinds = serde_json::Map::new();
    let mut setups = Vec::new();
    for id in &note_ids {
        kinds.insert(id.clone(), json!(kind_name(NoteKind::of(&store, id)?)));
        let Some(setup) = sessions.setup_of(id)? else {
            continue;
        };
        let runs: Vec<String> = sessions
            .of_note(id)?
            .iter()
            .map(|s| s.id().to_string())
            .collect();
        let mut past = Vec::new();
        for days_on in [0, 4] {
            let shown: Vec<Value> = sessions
                .runs(id, &frog_day(days_on))?
                .into_iter()
                .map(|run| {
                    let picks: Vec<Value> = run
                        .picks
                        .iter()
                        .map(|(note, done)| json!({"noteId": note, "done": done}))
                        .collect();
                    json!({
                        "routine": run.routine_id,
                        "occurrence": run.occurrence.key(),
                        "picks": picks,
                    })
                })
                .collect();
            past.push(json!(shown));
        }
        setups.push(json!({
            "noteId": id,
            "pool": setup.pool,
            "count": setup.count,
            "counts": counts_of(&setup),
            "rule": setup.rule.name(),
            "heldBy": setup.held_by,
            "runs": runs,
            "picksFrom": sessions.pool(&setup)?,
            "pastRuns": past,
        }));
    }
    assert_eq!(Value::Object(kinds), expected["kinds"], "{scenario}");
    assert_eq!(json!(setups), expected["setups"], "{scenario}");
    let mut every = Vec::new();
    for s in sessions.all()? {
        every.push(json!({
            "id": s.id(),
            "noteId": s.routine.note_id,
            "pool": s.setup.pool,
            "count": s.setup.count,
            "counts": counts_of(&s.setup),
            "rule": s.setup.rule.name(),
            "picksFrom": sessions.pool(&s.setup)?,
            "choices": sessions.choices(s.id())?,
        }));
    }
    assert_eq!(json!(every), expected["sessions"], "{scenario}");
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut all = Vec::new();
    for id in &ids {
        if let Some(routine) = routines.by_id(id)? {
            all.push(routine_json(&routine));
        }
    }
    assert_eq!(json!(all), expected["routines"]);
    let before = store.all_entries()?.len();
    let mut days = Vec::new();
    for days_on in -1..=4 {
        let mut shown = Vec::new();
        for o in sessions.today(&frog_day(days_on))? {
            let picks: Vec<Value> = o
                .picks
                .iter()
                .map(|p| {
                    let targets: serde_json::Map<String, Value> = p
                        .tally
                        .as_ref()
                        .map(|t| t.targets())
                        .unwrap_or_default()
                        .into_iter()
                        .map(|(field, target)| (field, tally_number(Some(target))))
                        .collect();
                    json!({
                        "noteId": p.note_id,
                        "text": p.note.as_ref().map(|n| n.text.clone()),
                        "targets": targets,
                        "entries": p.entries.iter().map(|e| e.id.clone()).collect::<Vec<_>>(),
                    })
                })
                .collect();
            shown.push(json!({
                "session": o.session.id(),
                "occurrence": o.occurrence.key(),
                "picks": picks,
                "canSwap": o.can_swap,
                "complete": o.complete(),
            }));
        }
        days.push(json!(shown));
    }
    assert_eq!(json!(days), expected["today"], "{scenario}");
    assert_eq!(store.all_entries()?.len(), before, "today writes nothing");
    Ok(())
}

// -------------------------------------------------------------- History

/// The generator's `history` scenario.
fn write_history(store: &Store) -> Built {
    use oldbrainfix_core::routines::keys::DONE_PREFIX;
    let notes = Notes::new(store);
    let routines = Routines::new(store);
    let lists = Checklists::new(store);
    let tallies = Tallies::new(store);
    let sessions = Sessions::new(store);
    let on = |day: i64, time: Option<ClockTime>| Occurrence::new(Day::new(2026, 1, day), time);
    let wall =
        |day: i64, hour: u32, minute: u32| -> Result<DateTime<Utc>, Box<dyn std::error::Error>> {
            Ok(instant_of(
                Day::new(2026, 1, day),
                at(hour, minute)?,
                &berlin,
            ))
        };
    let every_day =
        |times: &[ClockTime], rule: &str| schedule(Day::new(2026, 1, 1), times, Some(rule));
    let pills = routines
        .create(
            "Take the pills",
            &every_day(&[at(8, 0)?, at(20, 0)?], "FREQ=DAILY")?,
        )?
        .id;
    let gym = notes.capture("Gym bag\nTowel\nShoes", None, None)?.id;
    lists.make(&gym)?;
    let bag = routines
        .spawn(&gym, &every_day(&[at(18, 0)?], "FREQ=DAILY;COUNT=14")?)?
        .id;
    let line = |text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(&gym)?.ok_or("a Checklist")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let check = |text: &str, day: i64, off: bool| -> Built {
        let when = RoutineOccurrence {
            routine_id: bag.clone(),
            occurrence: on(day, Some(at(18, 0)?)),
        };
        if off {
            lists.uncheck_for(&line(text)?, &when)?;
        } else {
            lists.check_for(&line(text)?, &when)?;
        }
        Ok(())
    };
    let push_ups = notes.capture("Push-ups", None, None)?.id;
    tallies.add_field(&push_ups, "Push-ups", "times", Some(20.0), None)?;
    let sport = sessions
        .create(
            "Sport",
            &every_day(&[at(7, 0)?], "FREQ=DAILY;UNTIL=20260110")?,
            std::slice::from_ref(&push_ups),
            1,
            SessionRule::Rolling,
        )?
        .id()
        .to_string();
    let bank = routines
        .create(
            "Call the bank",
            &schedule(Day::new(2026, 1, 3), &[at(10, 0)?], None)?,
        )?
        .id;
    let passport = routines
        .create(
            "Renew the passport",
            &schedule(Day::new(2026, 1, 6), &[], None)?,
        )?
        .id;
    routines.create(
        "Dentist",
        &schedule(Day::new(2026, 3, 29), &[at(2, 30)?], None)?,
    )?;
    let plants = routines
        .create("Water the plants", &every_day(&[], "FREQ=DAILY")?)?
        .id;
    routines.mark_done(&pills, &on(1, Some(at(8, 0)?)), Some(wall(1, 8, 30)?))?;
    routines.mark_done(&plants, &on(1, None), Some(wall(1, 9, 30)?))?;
    // 21:00 on the 1st.
    jump(Duration::hours(10));
    routines.mark_done(&pills, &on(1, Some(at(20, 0)?)), None)?;
    check("Towel", 1, false)?;
    check("Shoes", 1, false)?;
    // 08:00 on the 2nd.
    jump(Duration::hours(11));
    let targets = tallies.by_note(&push_ups)?.ok_or("a Tally")?.targets();
    sessions.record(&sport, &on(2, Some(at(7, 0)?)), &push_ups, &targets, "")?;
    routines.mark_done(&pills, &on(2, Some(at(8, 0)?)), Some(wall(2, 7, 45)?))?;
    jump(Duration::hours(3));
    routines.trash(&plants)?;
    // 10:00 on the 3rd.
    jump(Duration::hours(23));
    routines.mark_done(&pills, &on(2, Some(at(20, 0)?)), None)?;
    check("Towel", 2, false)?;
    let none = BTreeMap::new();
    sessions.record(&sport, &on(3, Some(at(7, 0)?)), &push_ups, &none, "Slow")?;
    // 10:00 on the 4th.
    jump(Duration::days(1));
    routines.mark_done(&pills, &on(4, Some(at(8, 0)?)), None)?;
    // As another Device or a modified app would.
    for key in ["2026-01-04T13:00", "2026-1-4", "2026-02-20T08:00"] {
        store.append(
            &pills,
            &format!("{DONE_PREFIX}{key}"),
            Some("2026-01-04T12:00:00.000Z"),
            None,
        )?;
    }
    check("Towel", 3, false)?;
    check("Shoes", 3, false)?;
    check("Shoes", 3, true)?;
    // Noon on the 5th, while 08:00 is not Done yet.
    jump(Duration::days(1) + Duration::hours(2));
    routines.reschedule(
        &pills,
        &every_day(&[at(9, 0)?], "FREQ=DAILY;UNTIL=20260125")?,
    )?;
    jump(Duration::days(2));
    routines.trash(&pills)?;
    jump(Duration::days(1));
    routines.restore(&pills)?;
    // Noon on the 9th.
    jump(Duration::days(1));
    routines.mark_done(&pills, &on(9, Some(at(9, 0)?)), None)?;
    routines.mark_done(&passport, &on(6, None), None)?;
    sessions.record(&sport, &on(8, Some(at(7, 0)?)), &push_ups, &none, "Late")?;
    sessions.record(&sport, &on(9, Some(at(7, 0)?)), &push_ups, &none, "Again")?;
    check("Towel", 8, false)?;
    check("Shoes", 8, false)?;
    let call = on(3, Some(at(10, 0)?));
    routines.mark_done(&bank, &call, Some(wall(3, 9, 50)?))?;
    routines.unmark_done(&bank, &call)?;
    Ok(())
}

fn adherence_json(a: &Adherence) -> Value {
    json!({"done": a.done, "missed": a.missed, "share": a.share()})
}

/// A history as the generator's `_history` lists it.
fn history_json(h: &RoutineHistory) -> Value {
    let days: Vec<Value> = h
        .last_seven_days
        .iter()
        .map(|d| json!([d.day.to_string(), d.done, d.missed, d.open, d.is_empty()]))
        .collect();
    let first_week: Vec<String> = h
        .between(Day::new(2026, 1, 1), Day::new(2026, 1, 7))
        .iter()
        .map(|e| e.occurrence.key())
        .collect();
    let entries: Vec<Value> = h
        .entries
        .iter()
        .map(|e| {
            json!({
                "occurrence": e.occurrence.key(),
                "status": e.status.name(),
                "start": dart_iso(e.start),
                "missedAt": dart_iso(e.missed_at),
                "doneAt": iso(e.done_at),
                "snoozedUntil": iso(e.snoozed_until),
                "timing": e.timing().map(DoneTiming::name),
            })
        })
        .collect();
    json!({
        "today": h.today.to_string(),
        "weekStart": h.week_start,
        "currentStreak": h.current_streak,
        "longestStreak": h.longest_streak,
        "lastSevenDays": days,
        "thisWeek": adherence_json(&h.this_week),
        "thisMonth": adherence_json(&h.this_month),
        "last30Days": adherence_json(&h.last_30_days),
        "january": adherence_json(&h.adherence(Day::new(2026, 1, 1), Day::new(2026, 1, 31))),
        "firstWeek": first_week,
        "entries": entries,
    })
}

#[test]
fn routine_histories_come_to_what_the_dart_core_says() -> TestResult {
    let dir = fixtures().join("history");
    let expected = read_json(&dir.join("history.json"))?;
    let read_at = read_json(&dir.join("expected.json"))?;
    let store = load("history", read_at["now"].as_str().ok_or("now")?)?;
    let routines = Routines::new(&store);
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut spans = serde_json::Map::new();
    let mut every = Vec::new();
    for id in &ids {
        let of: Vec<Value> = schedule_spans(&store.history(id)?)
            .iter()
            .map(|s| {
                json!({
                    "from": dart_iso(s.from),
                    "until": iso(s.until),
                    "start": s.schedule.start.to_string(),
                    "times": s.schedule.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
                    "rule": s.schedule.rule.as_ref().map(Recurrence::format),
                })
            })
            .collect();
        spans.insert(id.clone(), json!(of));
        if let Some(routine) = routines.by_id(id)? {
            every.push(routine_json(&routine));
        }
    }
    assert_eq!(Value::Object(spans), expected["spans"]);
    assert_eq!(json!(every), expected["routines"]);
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 4);
    for check in checks {
        let now = check["now"].as_str().ok_or("now")?;
        let store = load("history", now)?;
        for (key, value) in check["local"].as_object().ok_or("local")? {
            store.set_local_setting(key, value.as_str().ok_or("a setting")?)?;
        }
        let week_start = u32::try_from(check["weekStart"].as_u64().ok_or("weekStart")?)?;
        let streaks = oldbrainfix_core::DeviceSettings::new(&store).streaks_on()?;
        assert_eq!(json!(streaks), check["streaksOn"], "{now}");
        let routines = Routines::new(&store);
        let mut shown = 0;
        for id in &ids {
            let Some(routine) = routines.by_id(id)? else {
                continue;
            };
            let history = routines.history(&routine, &berlin, week_start)?;
            assert_eq!(history_json(&history), check["histories"][id], "{now} {id}");
            shown += 1;
        }
        let held = check["histories"].as_object().ok_or("histories")?;
        assert_eq!(shown, held.len(), "{now}");
    }
    Ok(())
}

// ------------------------------------------------------------ Not today

/// The generator's `not-today` scenario.
fn write_not_today(store: &Store) -> Built {
    use oldbrainfix_core::routines::keys;
    let routines = Routines::new(store);
    let on = |day: i64, time: Option<ClockTime>| Occurrence::new(Day::new(2026, 1, day), time);
    let daily = |times: &[ClockTime]| schedule(Day::new(2026, 1, 1), times, Some("FREQ=DAILY"));
    let (seven, eight, ten) = (Some(at(7, 0)?), Some(at(8, 0)?), Some(at(10, 0)?));
    let stretch = routines.create("Stretch", &daily(&[at(7, 0)?])?)?.id;
    let bins = routines
        .create(
            "Take out the bins",
            &schedule(
                Day::new(2026, 1, 2),
                &[at(8, 0)?],
                Some("FREQ=WEEKLY;BYDAY=FR"),
            )?,
        )?
        .id;
    let call = routines
        .create(
            "Call the bank",
            &schedule(Day::new(2026, 1, 3), &[at(10, 0)?], None)?,
        )?
        .id;
    let walk = routines.create("Walk", &daily(&[])?)?.id;
    let every_other =
        |time: ClockTime| schedule(Day::new(2026, 1, 1), &[time], Some("FREQ=DAILY;INTERVAL=2"));
    let plants = routines
        .create("Water the plants", &every_other(at(18, 0)?)?)?
        .id;
    routines.mark_done(&stretch, &on(2, seven), None)?;
    routines.skip(&stretch, &on(3, seven), None)?;
    routines.tomorrow(&walk, &on(2, None), None)?;
    routines.skip(&walk, &on(5, None), None)?;
    routines.unskip(&walk, &on(5, None))?;
    // 09:00 on the 2nd: the bins wait a day, and then another.
    jump(Duration::hours(22));
    routines.tomorrow(&bins, &on(2, eight), None)?;
    routines.skip(&call, &on(3, ten), None)?;
    jump(Duration::days(1));
    routines.tomorrow(&bins, &on(3, eight), None)?;
    routines.tomorrow(&call, &on(3, ten), None)?;
    Alarms::new(store).apply_skip(&stretch, &on(6, seven).key(), utc_at(2026, 1, 3, 9, 30)?)?;
    let six_pm = Some(at(18, 0)?);
    routines.skip(&plants, &on(1, six_pm), None)?;
    routines.tomorrow(&plants, &on(3, six_pm), None)?;
    routines.mark_done(&plants, &on(3, six_pm), None)?;
    routines.reschedule(&plants, &every_other(at(19, 0)?)?)?;
    // As no app writes them.
    let raw = |id: &str, field: &str, value: &str| store.append(id, field, Some(value), None);
    raw(
        &stretch,
        &format!("{}Rude", keys::SKIP_PREFIX),
        "2026-01-03T09:00:00.000Z tomorrow",
    )?;
    raw(&stretch, &keys::skip(&on(7, seven)), "Rude")?;
    raw(
        &stretch,
        &keys::skip(&on(8, seven)),
        "2026-02-30T09:00:00.000Z tomorrow",
    )?;
    raw(
        &stretch,
        &keys::skip(&on(9, seven)),
        "2026-01-03T09:00:00.000123Z later",
    )?;
    raw(
        &bins,
        &format!("{}2026-01-06T03:00", keys::SKIP_PREFIX),
        "2026-01-03T09:00:00.000Z tomorrow",
    )?;
    Ok(())
}

fn not_today_rows(rows: &[AgendaRow]) -> Value {
    json!(
        rows.iter()
            .map(|r| json!([
                r.routine.id,
                r.occurrence.key(),
                iso(r.done()),
                iso(r.skipped()),
                r.moved(),
            ]))
            .collect::<Vec<_>>()
    )
}

fn not_today_adherence(a: &Adherence) -> Value {
    json!({"done": a.done, "missed": a.missed, "skipped": a.skipped, "share": a.share()})
}

/// What this core makes of the `not-today` log at one held moment, in
/// the shape of a check in the generator's `not_today.json`.
fn not_today_check(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let now = store.now();
    let routines = Routines::new(store);
    let alarms = Alarms::new(store);
    let agenda = routines.agenda(&berlin)?;
    let missed = alarms.missed(&berlin)?;
    let mut open_of = serde_json::Map::new();
    for note in Notes::new(store).all()? {
        let open: Vec<Value> = alarms
            .open_of(&note.id, &berlin)?
            .iter()
            .map(|o| json!([o.routine.id, o.occurrence.key(), o.missed]))
            .collect();
        open_of.insert(note.id, json!(open));
    }
    let mut today_by_note = serde_json::Map::new();
    for (id, rows) in routines.today_by_note(&berlin)? {
        today_by_note.insert(id, not_today_rows(&rows));
    }
    let mut histories = Vec::new();
    for r in routines.all()? {
        let h = routines.history(&r, &berlin, oldbrainfix_core::history::MONDAY)?;
        histories.push(json!({
            "routine": r.id,
            "currentStreak": h.current_streak,
            "longestStreak": h.longest_streak,
            "lastSevenDays": h.last_seven_days.iter().map(|d| json!([
                d.day.to_string(), d.done, d.missed, d.open, d.skipped, d.is_empty(),
            ])).collect::<Vec<_>>(),
            "thisWeek": not_today_adherence(&h.this_week),
            "thisMonth": not_today_adherence(&h.this_month),
            "entries": h.entries.iter().map(|e| json!([
                e.occurrence.key(),
                e.status.name(),
                dart_iso(e.missed_at),
                iso(e.done_at),
                iso(e.skipped_at),
                e.moved,
            ])).collect::<Vec<_>>(),
        }));
    }
    Ok(json!({
        "now": dart_iso(now),
        "agenda": {
            "today": not_today_rows(&agenda.today_rows),
            "tomorrow": not_today_rows(&agenda.tomorrow_rows),
        },
        "alarms": alarms.plan(&berlin)?.iter().map(|a| json!([
            a.id(), dart_iso(a.at), dart_iso(a.ends_at), a.fires_after(now).is_some(),
        ])).collect::<Vec<_>>(),
        "missed": {
            "count": missed.count(),
            "nextChange": iso(missed.next_change),
            "routines": missed.routines.iter().map(|m| {
                let mut row = vec![json!(m.routine.id)];
                row.extend(m.missed.iter().map(|o| json!([o.occurrence.key(), dart_iso(o.missed_at)])));
                Value::Array(row)
            }).collect::<Vec<_>>(),
        },
        "openOf": open_of,
        "recentlyDone": alarms.recently_done(&berlin)?.iter()
            .map(|(id, o)| json!([id, o.key()]))
            .collect::<Vec<_>>(),
        "todayByNote": today_by_note,
        "histories": histories,
    }))
}

#[test]
fn skips_and_moved_occurrences_come_to_what_the_dart_core_says() -> TestResult {
    let expected = read_json(&fixtures().join("not-today").join("not_today.json"))?;
    let read_at = read_json(&fixtures().join("not-today").join("expected.json"))?;
    let store = load("not-today", read_at["now"].as_str().ok_or("now")?)?;
    let routines = Routines::new(&store);
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut every = Vec::new();
    for id in &ids {
        let Some(r) = routines.by_id(id)? else {
            continue;
        };
        let skipped: serde_json::Map<String, Value> = r
            .skipped
            .iter()
            .map(|(k, v)| (k.clone(), json!(dart_iso(*v))))
            .collect();
        every.push(json!({
            "id": r.id,
            "skipped": skipped,
            "tomorrow": r.tomorrow,
            "moved": r.moved.iter().map(Occurrence::key).collect::<Vec<_>>(),
            "between": r.between(Day::new(2026, 1, 1), Day::new(2026, 1, 10))
                .iter().map(Occurrence::key).collect::<Vec<_>>(),
            "firstFrom": r.first_from(Day::new(2026, 1, 4)).map(|o| o.key()),
        }));
    }
    assert_eq!(json!(every), expected["routines"]);
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 3);
    for check in checks {
        let now = check["now"].as_str().ok_or("now")?;
        let ours = not_today_check(&load("not-today", now)?)?;
        for key in [
            "agenda",
            "alarms",
            "missed",
            "openOf",
            "recentlyDone",
            "todayByNote",
            "histories",
        ] {
            assert_eq!(ours[key], check[key], "{now} {key}");
        }
    }
    Ok(())
}

// ------------------------------------------------------------ Quiet day

/// The generator's `quiet-day` scenario (obf-1044).
fn write_quiet_day(store: &Store) -> Built {
    use oldbrainfix_core::PersonSettings;
    use oldbrainfix_core::person_settings::keys;
    let routines = Routines::new(store);
    routines.create(
        "Take the pills",
        &schedule(
            Day::new(2026, 1, 1),
            &[at(8, 0)?, at(20, 0)?],
            Some("FREQ=DAILY"),
        )?,
    )?;
    routines.create(
        "Stretch",
        &schedule(
            Day::new(2026, 1, 5),
            &[at(9, 0)?],
            Some("FREQ=WEEKLY;BYDAY=MO"),
        )?,
    )?;
    routines.create(
        "Walk",
        &schedule(Day::new(2026, 1, 1), &[], Some("FREQ=DAILY"))?,
    )?;
    let dentist = routines
        .create(
            "Dentist",
            &schedule(Day::new(2026, 1, 7), &[at(10, 0)?], None)?,
        )?
        .id;
    routines.set_heads_ups(&dentist, &[60, 1440])?;
    Notes::new(store).capture("Call Grandma back", None, None)?;
    let settings = PersonSettings::new(store);
    // Tuesday the 6th, 13:00: quiet until midnight.
    jump(Duration::days(5) + Duration::hours(2));
    settings.quiet_today(&berlin)?;
    settings.quiet_today(&berlin)?;
    // Thursday the 8th, 08:00: quiet, and ended at 14:00.
    jump(Duration::hours(43));
    settings.quiet_today(&berlin)?;
    jump(Duration::hours(6));
    settings.end_quiet_day(&berlin)?;
    settings.end_quiet_day(&berlin)?;
    // As no app writes them.
    let raw = |field: &str, value: &str| store.append(keys::ENTITY, field, Some(value), None);
    raw(&format!("{}2026-1-9", keys::QUIET_DAY_PREFIX), keys::ON)?;
    raw(&keys::quiet_day(Day::new(2026, 1, 10)), "Rude")?;
    raw(
        &keys::quiet_day(Day::new(2026, 1, 11)),
        "2026-01-11T12:00:00.000Z later",
    )?;
    Ok(())
}

fn quiet_day_adherence(a: &Adherence) -> Value {
    json!({"done": a.done, "missed": a.missed, "skipped": a.skipped, "share": a.share()})
}

fn quiet_day_rows(rows: &[AgendaRow]) -> Value {
    json!(
        rows.iter()
            .map(|r| json!([
                r.routine.id,
                r.occurrence.key(),
                iso(r.done()),
                iso(r.skipped())
            ]))
            .collect::<Vec<_>>()
    )
}

/// What this core makes of the `quiet-day` log at one held moment, in
/// the shape of a check in the generator's `quiet_day.json`.
fn quiet_day_check(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::PersonSettings;
    let now = store.now();
    let routines = Routines::new(store);
    let alarms = Alarms::new(store);
    let agenda = routines.agenda(&berlin)?;
    let missed = alarms.missed(&berlin)?;
    let mut open_of = serde_json::Map::new();
    for note in Notes::new(store).all()? {
        let open: Vec<Value> = alarms
            .open_of(&note.id, &berlin)?
            .iter()
            .map(|o| json!([o.routine.id, o.occurrence.key(), o.missed]))
            .collect();
        open_of.insert(note.id, json!(open));
    }
    let mut histories = Vec::new();
    for r in routines.all()? {
        let h = routines.history(&r, &berlin, oldbrainfix_core::history::MONDAY)?;
        histories.push(json!({
            "routine": r.id,
            "thisWeek": quiet_day_adherence(&h.this_week),
            "thisMonth": quiet_day_adherence(&h.this_month),
            "entries": h.entries.iter().map(|e| json!([
                e.occurrence.key(),
                e.status.name(),
                dart_iso(e.missed_at),
                iso(e.done_at),
                iso(e.skipped_at),
            ])).collect::<Vec<_>>(),
        }));
    }
    let nudge = alarms.nudge(&berlin)?.map(|n| {
        json!({
            "at": dart_iso(n.at),
            "since": iso(n.since),
            "own": n.anchors.iter().map(|a| dart_iso(a.due)).collect::<Vec<_>>(),
        })
    });
    Ok(json!({
        "now": dart_iso(now),
        "quietUntil": iso(PersonSettings::new(store).quiet_until(&berlin)?),
        "agenda": {
            "today": quiet_day_rows(&agenda.today_rows),
            "tomorrow": quiet_day_rows(&agenda.tomorrow_rows),
        },
        "alarms": alarms.plan(&berlin)?.iter().map(|a| json!([
            a.id(),
            dart_iso(a.at),
            a.wall.as_ref().map(wall),
            dart_iso(a.ends_at),
            iso(a.fires_after(now)),
            iso(a.escalates_at()),
        ])).collect::<Vec<_>>(),
        "headsUps": alarms.heads_ups(&berlin)?.iter()
            .map(|h| json!([h.id(), dart_iso(h.at)]))
            .collect::<Vec<_>>(),
        "nudge": nudge,
        "missed": {
            "count": missed.count(),
            "nextChange": iso(missed.next_change),
            "routines": missed.routines.iter().map(|m| {
                let mut row = vec![json!(m.routine.id)];
                row.extend(m.missed.iter().map(|o| json!([o.occurrence.key(), dart_iso(o.missed_at)])));
                Value::Array(row)
            }).collect::<Vec<_>>(),
        },
        "openOf": open_of,
        "recentlyDone": alarms.recently_done(&berlin)?.iter()
            .map(|(id, o)| json!([id, o.key()]))
            .collect::<Vec<_>>(),
        "histories": histories,
    }))
}

// ------------------------------------------------------- Routine pauses

/// The generator's `routine-pauses` scenario (obf-1378).
fn write_routine_pauses(store: &Store) -> Built {
    use oldbrainfix_core::person_settings::keys::ENTITY;
    use oldbrainfix_core::routine_pauses::keys;
    let routines = Routines::new(store);
    let pills = routines
        .create(
            "Take the pills",
            &schedule(
                Day::new(2026, 1, 1),
                &[at(8, 0)?, at(20, 0)?],
                Some("FREQ=DAILY"),
            )?,
        )?
        .id;
    routines.set_heads_ups(&pills, &[60])?;
    let stretch = routines
        .create(
            "Stretch",
            &schedule(
                Day::new(2026, 1, 5),
                &[at(9, 0)?],
                Some("FREQ=WEEKLY;BYDAY=MO"),
            )?,
        )?
        .id;
    routines.set_heads_ups(&stretch, &[60])?;
    let walk = routines
        .create(
            "Walk",
            &schedule(Day::new(2026, 1, 1), &[], Some("FREQ=DAILY"))?,
        )?
        .id;
    let dentist = routines
        .create(
            "Dentist",
            &schedule(Day::new(2026, 1, 7), &[at(10, 0)?], None)?,
        )?
        .id;
    // Tuesday the 6th, 09:00: the pills until Friday, the walk until
    // Unpause.
    jump(Duration::days(4) + Duration::hours(22));
    routines.pause(&pills, Some(Day::new(2026, 1, 9)), &berlin)?;
    routines.pause(&pills, Some(Day::new(2026, 1, 9)), &berlin)?;
    routines.pause(&walk, None, &berlin)?;
    // A Reminder is never paused: nothing is written.
    assert!(routines.pause(&dentist, None, &berlin).is_err());
    // As no app writes them.
    store.append(ENTITY, &keys::pause(&stretch), Some("2026-1-12"), None)?;
    store.append(ENTITY, &keys::pause(&stretch), Some("Rude"), None)?;
    // Thursday the 8th, 13:00: the walk unpaused, the pills now until
    // Saturday.
    jump(Duration::days(2) + Duration::hours(4));
    routines.unpause(&walk, &berlin)?;
    routines.unpause(&walk, &berlin)?;
    routines.pause(&pills, Some(Day::new(2026, 1, 10)), &berlin)?;
    Ok(())
}

fn routine_pause_json(p: Option<oldbrainfix_core::RoutinePause>) -> Value {
    p.map_or(Value::Null, |p| {
        json!([
            dart_iso(p.from),
            p.back_on.map(|d| d.to_string()),
            iso(p.ended)
        ])
    })
}

fn routine_pauses_adherence(a: &Adherence) -> Value {
    json!({"done": a.done, "missed": a.missed, "skipped": a.skipped})
}

/// What this core makes of the `routine-pauses` log at one held moment,
/// in the shape of a check in the generator's `pauses.json`.
fn routine_pauses_check(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let now = store.now();
    let routines = Routines::new(store);
    let alarms = Alarms::new(store);
    let agenda = routines.agenda(&berlin)?;
    let missed = alarms.missed(&berlin)?;
    let rows = |rows: &[AgendaRow]| {
        json!(
            rows.iter()
                .map(|r| json!([r.routine.id, r.occurrence.key(), iso(r.done())]))
                .collect::<Vec<_>>()
        )
    };
    let mut pause_of = serde_json::Map::new();
    let mut histories = Vec::new();
    for r in routines.all()? {
        pause_of.insert(
            r.id.clone(),
            routine_pause_json(routines.pause_of(&r.id, &berlin)?),
        );
        let h = routines.history(&r, &berlin, oldbrainfix_core::history::MONDAY)?;
        histories.push(json!({
            "routine": r.id,
            "thisWeek": routine_pauses_adherence(&h.this_week),
            "thisMonth": routine_pauses_adherence(&h.this_month),
            "entries": h.entries.iter()
                .map(|e| json!([e.occurrence.key(), e.status.name()]))
                .collect::<Vec<_>>(),
        }));
    }
    let mut open_of = serde_json::Map::new();
    for note in Notes::new(store).all()? {
        let open: Vec<Value> = alarms
            .open_of(&note.id, &berlin)?
            .iter()
            .map(|o| json!([o.routine.id, o.occurrence.key(), o.missed]))
            .collect();
        open_of.insert(note.id, json!(open));
    }
    let ask = store.ask_tool("list_routines", &json!({}), &berlin, &mut None)?;
    let [oldbrainfix_core::ai_tools::ToolContent::Text(ask)] = &ask.content[..] else {
        return Err("no text".into());
    };
    Ok(json!({
        "now": dart_iso(now),
        "pauseOf": pause_of,
        "agenda": {
            "today": rows(&agenda.today_rows),
            "tomorrow": rows(&agenda.tomorrow_rows),
        },
        "alarms": alarms.plan(&berlin)?.iter()
            .map(|a| json!([a.id(), dart_iso(a.at), dart_iso(a.ends_at)]))
            .collect::<Vec<_>>(),
        "headsUps": alarms.heads_ups(&berlin)?.iter()
            .map(|h| json!([h.id(), dart_iso(h.at)]))
            .collect::<Vec<_>>(),
        "missed": {
            "count": missed.count(),
            "nextChange": iso(missed.next_change),
            "routines": missed.routines.iter().map(|m| {
                let mut row = vec![json!(m.routine.id)];
                row.extend(m.missed.iter().map(|o| json!([o.occurrence.key(), dart_iso(o.missed_at)])));
                Value::Array(row)
            }).collect::<Vec<_>>(),
        },
        "openOf": open_of,
        "recentlyDone": alarms.recently_done(&berlin)?.iter()
            .map(|(id, o)| json!([id, o.key()]))
            .collect::<Vec<_>>(),
        "histories": histories,
        "ask": ask,
    }))
}

/// The generator's `rings` scenario (obf-1256).
fn write_rings(store: &Store) -> Built {
    use oldbrainfix_core::routines::keys as routine_keys;
    let routines = Routines::new(store);
    let daily = Some("FREQ=DAILY");
    let pills = routines
        .create(
            "Take the pills",
            &schedule(Day::new(2026, 1, 1), &[at(8, 0)?, at(20, 0)?], daily)?,
        )?
        .id;
    routines.set_sound(&pills, Some("marimba"))?;
    routines.set_sound(&pills, Some("marimba"))?;
    let door = routines
        .create(
            "Lock the door",
            &schedule(Day::new(2026, 1, 1), &[at(21, 0)?], daily)?,
        )?
        .id;
    routines.set_escalation(&door, Some(2))?;
    routines.set_sound(&door, Some("urgent"))?;
    routines.set_renag(&door, Some(Duration::minutes(5)))?;
    routines.create(
        "Water the plants",
        &schedule(Day::new(2026, 1, 1), &[at(18, 0)?], daily)?,
    )?;
    let walk = routines
        .create("Walk", &schedule(Day::new(2026, 1, 1), &[], daily)?)?
        .id;
    routines.set_sound(&walk, Some("bell"))?;
    routines.set_sound(&walk, None)?;
    let stretch = routines
        .create(
            "Stretch",
            &schedule(Day::new(2026, 1, 2), &[at(9, 0)?], daily)?,
        )?
        .id;
    routines.set_sound(&stretch, Some("pulse"))?;
    routines.set_renag(&stretch, Some(Duration::minutes(20)))?;
    routines.set_escalation(&stretch, Some(1))?;
    // As a later version writes it.
    store.append(&stretch, routine_keys::RING_VERSION, Some("2"), None)?;
    Ok(())
}

#[test]
fn rings_come_to_what_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::alarms::shipped_sound_of;
    use oldbrainfix_core::routines::SHIPPED_SOUNDS;
    let expected = read_json(&fixtures().join("rings").join("rings.json"))?;
    let read_at = read_json(&fixtures().join("rings").join("expected.json"))?;
    assert_eq!(json!(SHIPPED_SOUNDS), expected["shippedSounds"]);
    let store = load("rings", read_at["now"].as_str().ok_or("now")?)?;
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut read = Vec::new();
    for id in &ids {
        if let Some(r) = Routines::new(&store).by_id(id)? {
            read.push(json!({
                "id": r.id,
                "sound": r.sound,
                "renagMinutes": r.renag.map(|d| d.num_minutes()),
                "escalation": r.escalation,
                "ringNewer": r.ring_newer,
            }));
        }
    }
    assert_eq!(json!(read), expected["routines"]);
    let pairs = expected["shippedSoundOf"]
        .as_array()
        .ok_or("shippedSoundOf")?;
    assert!(pairs.len() > 10);
    for pair in pairs {
        let planned = pair[0].as_str();
        assert_eq!(json!(shipped_sound_of(planned)), pair[1], "{planned:?}");
    }
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 2);
    for check in checks {
        let now = check["now"].as_str().ok_or("now")?;
        let store = load("rings", now)?;
        for (key, value) in check["local"].as_object().ok_or("local settings")? {
            store.set_local_setting(key, value.as_str().ok_or("a setting")?)?;
        }
        let plan = Alarms::new(&store).plan(&berlin)?;
        assert_eq!(json!(plan.len()), check["alarmCount"], "{now}");
        let mut sounds = serde_json::Map::new();
        for id in &ids {
            let mut named: Vec<Option<String>> = Vec::new();
            for a in plan.iter().filter(|a| &a.routine_id == id) {
                if !named.contains(&a.sound) {
                    named.push(a.sound.clone());
                }
            }
            sounds.insert(id.clone(), json!(named));
        }
        assert_eq!(Value::Object(sounds), check["sounds"], "{now}");
        // Each Routine's Re-nag intervals, as first named (obf-1257).
        let mut renags = serde_json::Map::new();
        for id in &ids {
            let mut named: Vec<i64> = Vec::new();
            for a in plan.iter().filter(|a| &a.routine_id == id) {
                if !named.contains(&a.renag.num_minutes()) {
                    named.push(a.renag.num_minutes());
                }
            }
            renags.insert(id.clone(), json!(named));
        }
        assert_eq!(Value::Object(renags), check["renags"], "{now}");
        let alarms: Vec<Value> = plan
            .iter()
            .take(40)
            .map(|a| {
                json!({
                    "id": a.id(),
                    "escalation": a.escalation,
                    "renagMinutes": a.renag.num_minutes(),
                    "quiet": a.quiet.map(|q| q.to_string()),
                    "silent": a.silent_at(a.at, &berlin),
                    "sound": a.sound,
                    "shipped": shipped_sound_of(a.sound.as_deref()),
                })
            })
            .collect();
        assert_eq!(json!(alarms), check["alarms"], "{now}");
    }
    Ok(())
}

/// The bytes of an `.m4a` as a sound of one's own holds them, as the
/// generator's `_ownSound` (obf-1258).
fn own_sound(tail: &str) -> Vec<u8> {
    let mut bytes = vec![0, 0, 0, 0x18];
    bytes.extend_from_slice(b"ftypM4A ");
    bytes.extend_from_slice(&[0, 0, 0, 0]);
    bytes.extend_from_slice(tail.as_bytes());
    bytes
}

/// The generator's `own-sounds` scenario (obf-1258).
fn write_own_sounds(store: &Store) -> Built {
    use oldbrainfix_core::AreaRole;
    use oldbrainfix_core::routines::keys as routine_keys;
    use oldbrainfix_core::signing::device_id_from_key;
    let routines = Routines::new(store);
    let at_hour = |hour: u32| schedule(Day::new(2026, 1, 1), &[at(hour, 0)?], Some("FREQ=DAILY"));
    let pills = routines.create("Take the pills", &at_hour(8)?)?.id;
    routines.set_own_sound(
        &pills,
        &own_sound("pills"),
        Some("C:\\x\\Pills\u{202E}.m4a"),
        4000,
    )?;
    routines.set_own_sound(&pills, &own_sound("pills"), None, 1)?;
    let door = routines.create("Lock the door", &at_hour(21)?)?.id;
    routines.set_own_sound(&door, &own_sound("door"), None, 2500)?;
    routines.set_own_sound(&door, &own_sound("door, picked"), Some("Door.m4a"), 29999)?;
    let walk = routines.create("Walk", &at_hour(10)?)?.id;
    routines.set_own_sound(&walk, &own_sound("walk"), None, 1000)?;
    routines.set_sound(&walk, Some("bell"))?;
    let water = routines.create("Water the plants", &at_hour(18)?)?.id;
    routines.set_own_sound(&water, &own_sound("pills"), None, 4000)?;
    routines.set_sound(&water, None)?;
    // As a later version writes it, its bytes never here.
    let odd = routines.create("Stretch", &at_hour(9)?)?.id;
    let hash = "e".repeat(64);
    store.append(
        &odd,
        &routine_keys::sound_file(&hash),
        Some(r#"{"ms":3.5,"name":"/x/../y\u0007z.m4a "}"#),
        None,
    )?;
    store.append(
        &odd,
        routine_keys::SOUND,
        Some(&format!("{}{hash}", routine_keys::OWN_SOUND_PREFIX)),
        None,
    )?;
    let family = store.share(&Places::new(store).add_area("Family")?.id)?;
    let ben = device_id_from_key(&restored_key().public_key());
    store.invite(&family, &ben, AreaRole::Member, &ben)?;
    let note = Notes::new(store)
        .capture("Feed the cat", Some(&family), None)?
        .id;
    let cat = routines.spawn(&note, &at_hour(7)?)?.id;
    routines.set_own_sound(&cat, &own_sound("cat"), Some("Cat.m4a"), 2000)?;
    Ok(())
}

/// Each Routine of `store` read as the generator's `_ownSounds` reads it.
fn own_sounds_read(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut read = Vec::new();
    for id in &ids {
        if let Some(r) = Routines::new(store).by_id(id)? {
            read.push(json!({
                "id": r.id,
                "sound": r.sound,
                "ownSound": r.own_sound.map(|o| json!({
                    "hash": o.hash,
                    "name": o.name,
                    "ms": o.ms,
                })),
                "ringNewer": r.ring_newer,
            }));
        }
    }
    Ok(json!(read))
}

/// The sounds each Routine of `store` names over the whole plan, as first
/// named.
fn own_sounds_planned(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let plan = Alarms::new(store).plan(&berlin)?;
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut sounds = serde_json::Map::new();
    for id in &ids {
        let mut named: Vec<Option<String>> = Vec::new();
        for a in plan.iter().filter(|a| &a.routine_id == id) {
            if !named.contains(&a.sound) {
                named.push(a.sound.clone());
            }
        }
        sounds.insert(id.clone(), json!(named));
    }
    Ok(Value::Object(sounds))
}

fn own_sounds_blobs(store: &Store, expected: &Value, side: &str) -> TestResult {
    assert_eq!(json!(store.missing_blobs()?), expected["missing"], "{side}");
    assert_eq!(json!(store.removed_blobs()?), expected["removed"], "{side}");
    Ok(())
}

#[test]
fn sounds_of_ones_own_come_to_what_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::PairedDevice;
    use oldbrainfix_core::routines::{OwnSound, own_sound_of};
    let dir = fixtures().join("own-sounds");
    let expected = read_json(&dir.join("own_sounds.json"))?;
    let read_at = read_json(&dir.join("expected.json"))?;
    let now = read_at["now"].as_str().ok_or("now")?;
    // With the bytes the generator kept, as its store held them.
    let with = load("own-sounds", now)?;
    let mut kept = Vec::new();
    for file in std::fs::read_dir(dir.join("sounds"))? {
        let path = file?.path();
        let hash = with.put_sound(&std::fs::read(&path)?)?;
        assert_eq!(path.file_name().and_then(|n| n.to_str()), Some(&*hash));
        kept.push(hash);
    }
    assert_eq!(kept.len(), 3);
    assert_eq!(own_sounds_read(&with)?, expected["routines"]);
    assert_eq!(own_sounds_planned(&with)?, expected["with"]["planned"]);
    own_sounds_blobs(&with, &expected["with"], "with the bytes")?;
    // The store written here keeps the same bytes, and only those.
    let writer = writer_store()?;
    write_own_sounds(&writer)?;
    for hash in &kept {
        assert_eq!(writer.sound(hash), with.sound(hash), "{hash}");
    }
    assert_eq!(json!(writer.missing_blobs()?), expected["with"]["missing"]);
    for removed in expected["with"]["removed"].as_array().ok_or("removed")? {
        let hash = removed
            .as_str()
            .ok_or("a ref")?
            .trim_start_matches("sound/");
        assert_eq!(writer.sound(hash), None, "{hash}");
    }
    // Without them, as on a Device they have not reached: the chime.
    let without = load("own-sounds", now)?;
    assert_eq!(
        own_sounds_planned(&without)?,
        expected["without"]["planned"]
    );
    own_sounds_blobs(&without, &expected["without"], "without the bytes")?;
    let pairs = expected["ownSoundOf"].as_array().ok_or("ownSoundOf")?;
    assert!(pairs.len() > 8);
    for pair in pairs {
        let named = pair[0].as_str();
        assert_eq!(json!(own_sound_of(named)), pair[1], "{named:?}");
    }
    let carriers = expected["carriers"].as_array().ok_or("carriers")?;
    assert!(carriers.len() > 20);
    for pair in carriers {
        let value = pair[0].as_str();
        let read = OwnSound::read(&"a".repeat(64), value);
        assert_eq!(
            json!({"name": read.name, "ms": read.ms, "value": read.value()}),
            pair[1],
            "{value:?}"
        );
    }

    // With the entries from elsewhere: the chime the writer's second
    // Device chose for the door meanwhile, and Ben's sound of his own on
    // the shared Routine, which counts for nothing.
    let at = parse_time("2026-01-03T00:00:00.000Z")?;
    let reader = Store::in_memory(Box::new(move || at), || Ok(writer_key()))?;
    reader.set_local_setting("author", "Ada")?;
    for entry in log("own-sounds")? {
        reader.insert(&entry)?;
    }
    insert_lines(&reader, &dir.join("desk.jsonl"))?;
    insert_lines(&reader, &dir.join("ben.jsonl"))?;
    reader.remember_device(&PairedDevice {
        id: expected["desk"].as_str().ok_or("desk")?.to_string(),
        name: "Desk".to_string(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: parse_time("2026-01-02T12:00:00.000Z")?,
        shared: false,
    })?;
    let ben = expected["ben"].as_str().ok_or("ben")?;
    assert!(reader.all_entries()?.iter().any(|e| e.device == ben));
    let before = &expected["before"];
    assert_eq!(own_sounds_read(&reader)?, before["routines"]);
    own_sounds_blobs(&reader, before, "before the next change")?;
    let theirs = std::fs::read_to_string(dir.join("ben.jsonl"))?
        .lines()
        .filter_map(|l| serde_json::from_str::<Value>(l).ok())
        .filter_map(|e| {
            e["field"]
                .as_str()?
                .strip_prefix("sound:")
                .map(str::to_string)
        })
        .next()
        .ok_or("Ben's sound")?;
    assert_eq!(
        json!(reader.knows_blob(&format!("sound/{theirs}"))?),
        before["knowsTheirs"]
    );
    // This Device's next change lets the sound left behind go.
    let mark = reader.current_seq()?;
    let door = expected["ids"]["door"].as_str().ok_or("door")?;
    Routines::new(&reader).set_sound(door, Some("bell"))?;
    assert_eq!(
        lines_after(&reader, mark)?,
        lines_of(&dir.join("next.jsonl"))?
    );
    assert_eq!(own_sounds_read(&reader)?, expected["after"]["routines"]);
    own_sounds_blobs(&reader, &expected["after"], "after the next change")
}

#[test]
fn routine_pauses_come_to_what_the_dart_core_says() -> TestResult {
    let dir = fixtures().join("routine-pauses");
    let expected = read_json(&dir.join("pauses.json"))?;
    let read_at = read_json(&dir.join("expected.json"))?;
    let store = load("routine-pauses", read_at["now"].as_str().ok_or("now")?)?;
    let pauses: serde_json::Map<String, Value> = Routines::new(&store)
        .pauses()?
        .by_routine
        .iter()
        .map(|(id, found)| {
            let found: Vec<Value> = found.iter().map(|p| routine_pause_json(Some(*p))).collect();
            (id.clone(), json!(found))
        })
        .collect();
    assert_eq!(Value::Object(pauses), expected["pauses"]);
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 4);
    for check in checks {
        let now = check["now"].as_str().ok_or("now")?;
        let ours = routine_pauses_check(&load("routine-pauses", now)?)?;
        for key in [
            "pauseOf",
            "agenda",
            "alarms",
            "headsUps",
            "missed",
            "openOf",
            "recentlyDone",
            "histories",
            "ask",
        ] {
            assert_eq!(ours[key], check[key], "{now} {key}");
        }
    }
    Ok(())
}

#[test]
fn quiet_days_come_to_what_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::PersonSettings;
    let expected = read_json(&fixtures().join("quiet-day").join("quiet_day.json"))?;
    let read_at = read_json(&fixtures().join("quiet-day").join("expected.json"))?;
    let store = load("quiet-day", read_at["now"].as_str().ok_or("now")?)?;
    let days: serde_json::Map<String, Value> = PersonSettings::new(&store)
        .quiet_days()?
        .ends
        .iter()
        .map(|(day, end)| (day.to_string(), iso(*end)))
        .collect();
    assert_eq!(Value::Object(days), expected["quietDays"]);
    let checks = expected["checks"].as_array().ok_or("checks")?;
    assert_eq!(checks.len(), 5);
    for check in checks {
        let now = check["now"].as_str().ok_or("now")?;
        let ours = quiet_day_check(&load("quiet-day", now)?)?;
        for key in [
            "quietUntil",
            "agenda",
            "alarms",
            "headsUps",
            "nudge",
            "missed",
            "openOf",
            "recentlyDone",
            "histories",
        ] {
            assert_eq!(ours[key], check[key], "{now} {key}");
        }
    }
    Ok(())
}

// -------------------------------------------------------------- Tallies

fn utc_at(
    y: i32,
    m: u32,
    d: u32,
    h: u32,
    min: u32,
) -> Result<DateTime<Utc>, Box<dyn std::error::Error>> {
    Ok(Utc
        .with_ymd_and_hms(y, m, d, h, min, 0)
        .single()
        .ok_or("a valid date")?)
}

/// Values by field id.
fn by_field(pairs: &[(&String, f64)]) -> BTreeMap<String, f64> {
    pairs.iter().map(|(k, v)| ((*k).clone(), *v)).collect()
}

// ----------------------------------------------------------- Checklists

/// The generator's `checklists` scenario.
fn write_checklists(store: &Store) -> Built {
    use oldbrainfix_core::checklists::keys;
    let notes = Notes::new(store);
    let lists = Checklists::new(store);
    let line = |note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(note)?.ok_or("a Checklist")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let trip = notes
        .capture(
            "Packing\r\nSocks\n  Blue\n\tRed\n\n✓ Passport\r   \nTent\n  ✓ Pegs",
            None,
            None,
        )?
        .id;
    lists.make(&trip)?;
    lists.check(&line(&trip, "Blue")?)?;
    lists.check(&line(&trip, "Red")?)?;
    lists.uncheck(&line(&trip, "Blue")?)?;
    lists.check(&line(&trip, "Tent")?)?;
    lists.add(&trip, "Torch", None, false)?;
    lists.add(&trip, "Map", Some(0), false)?;
    lists.add(&trip, "Green", Some(3), true)?;
    lists.rename(&line(&trip, "Red")?, "Red socks")?;
    lists.move_line(&line(&trip, "Torch")?, Some(&line(&trip, "Pegs")?))?;
    lists.move_line(&line(&trip, "Socks")?, None)?;
    lists.indent(&line(&trip, "Passport")?, true)?;
    lists.indent(&line(&trip, "Passport")?, false)?;
    lists.delete(&line(&trip, "Tent")?)?;
    let passport = line(&trip, "Passport")?;
    lists.delete(&passport)?;
    lists.restore(&passport)?;
    let odd = format!("line:{}", "f".repeat(32));
    store.append(&odd, keys::TYPE, Some(keys::TYPE_LINE), None)?;
    store.append(&odd, keys::NOTE, Some(&trip), None)?;
    let making = lists.by_note(&trip)?.ok_or("a Checklist")?.making;
    store.append(&odd, keys::MADE, Some(&making), None)?;
    let text = oldbrainfix_core::StoredText::plain("Odd").encode();
    store.append(&odd, keys::TEXT, Some(&text), None)?;
    store.append(&odd, keys::ORDER, Some("é"), None)?;
    lists.add(&trip, "Last", None, false)?;
    let shop = notes
        .capture("Shop\nOat milk\nEggs\n  Free range", None, None)?
        .id;
    lists.make(&shop)?;
    lists.check(&line(&shop, "Oat milk")?)?;
    lists.check(&line(&shop, "Eggs")?)?;
    lists.uncheck_all(&shop)?;
    lists.check(&line(&shop, "Free range")?)?;
    lists.to_plain(&shop)?;
    lists.make(&shop)?;
    notes.capture("Unsorted thought\nwith a second line", None, None)?;
    // Typed text made a Checklist (#309): every line a Line, unless the
    // first looks like a heading.
    let typed = notes.capture("Socks\n  Blue\n✓ Passport", None, None)?.id;
    lists.make_from_text(&typed)?;
    let weekly = notes.capture("# Weekly\nTowel", None, None)?.id;
    lists.make_from_text(&weekly)?;
    Ok(())
}

/// The generator's `checklist-routines` scenario.
fn write_checklist_routines(store: &Store) -> Built {
    use oldbrainfix_core::checklists::keys;
    let notes = Notes::new(store);
    let lists = Checklists::new(store);
    let routines = Routines::new(store);
    let line = |note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(note)?.ok_or("a Checklist")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let on = |routine: &str, day: i64, time: Option<ClockTime>| RoutineOccurrence {
        routine_id: routine.to_string(),
        occurrence: Occurrence::new(Day::new(2026, 1, day), time),
    };
    let every_day = |times: &[ClockTime]| -> Result<Schedule, Box<dyn std::error::Error>> {
        Ok(Schedule::new(Day::new(2026, 1, 1), times, daily()).ok_or("a schedule")?)
    };
    let gym = notes
        .capture(
            "Gym bag\nTowel\nShoes\n  Laces\n  Socks\nBottle",
            None,
            None,
        )?
        .id;
    lists.make(&gym)?;
    lists.check(&line(&gym, "Towel")?)?;
    let bag = routines
        .spawn(&gym, &every_day(&[at(7, 0)?, at(18, 0)?])?)?
        .id;
    let first = on(&bag, 1, Some(at(7, 0)?));
    lists.check_for(&line(&gym, "Towel")?, &first)?;
    lists.check_for(&line(&gym, "Laces")?, &first)?;
    lists.check_for(&line(&gym, "Socks")?, &first)?;
    lists.check_for(&line(&gym, "Bottle")?, &first)?;
    let second = on(&bag, 1, Some(at(18, 0)?));
    lists.check_for(&line(&gym, "Shoes")?, &second)?;
    lists.uncheck_for(&line(&gym, "Socks")?, &second)?;
    let third = on(&bag, 2, Some(at(7, 0)?));
    lists.check_for(&line(&gym, "Towel")?, &third)?;
    lists.uncheck_all_for(&gym, &third)?;
    let evening = Occurrence::new(Day::new(2026, 1, 2), Some(at(18, 0)?));
    routines.mark_done(&bag, &evening, None)?;
    lists.add(&gym, "Lock", None, false)?;
    lists.delete(&line(&gym, "Bottle")?)?;
    let passport = notes.capture("Passport\nPhoto\nForm", None, None)?.id;
    lists.make(&passport)?;
    let office = routines
        .spawn(&passport, &schedule(Day::new(2026, 1, 3), &[], None)?)?
        .id;
    lists.check_for(&line(&passport, "Photo")?, &on(&office, 3, None))?;
    lists.check_for(&line(&passport, "Form")?, &on(&office, 3, None))?;
    let tidy = notes.capture("Tidy\nDesk\nBin", None, None)?.id;
    lists.make(&tidy)?;
    let chores = routines.spawn(&tidy, &every_day(&[])?)?.id;
    lists.check_for(&line(&tidy, "Desk")?, &on(&chores, 1, None))?;
    lists.check_for(&line(&tidy, "Bin")?, &on(&chores, 1, None))?;
    lists.to_plain(&tidy)?;
    lists.make(&tidy)?;
    lists.check_for(&line(&tidy, "Bin")?, &on(&chores, 2, None))?;
    // As a modified app would.
    let second_day = Occurrence::new(Day::new(2026, 1, 2), None);
    let key = second_day.key();
    let prefix = keys::CHECK_PREFIX;
    for field in [
        format!("{prefix}{key}"),
        format!("{prefix}2026-1-2@{}", line(&tidy, "Desk")?),
        format!("{prefix}{key}@note:x"),
        keys::check_for(&second_day, &line(&passport, "Photo")?),
    ] {
        store.append(&chores, &field, Some("2026-01-02T09:00:00.000Z"), None)?;
    }
    let empty = notes.capture("Empty", None, None)?.id;
    lists.make(&empty)?;
    let idle = routines.spawn(&empty, &every_day(&[])?)?.id;
    let first_day = Occurrence::new(Day::new(2026, 1, 1), None);
    store.append(
        &idle,
        &keys::check_for(&first_day, "line:none"),
        Some("2026-01-01T09:00:00.000Z"),
        None,
    )?;
    routines.create("Walk the dog", &every_day(&[at(8, 0)?])?)?;
    notes.capture("Unsorted thought", None, None)?;
    Ok(())
}

/// The generator's `checklist-agenda` scenario.
fn write_checklist_agenda(store: &Store) -> Built {
    use oldbrainfix_core::checklists::keys;
    let notes = Notes::new(store);
    let lists = Checklists::new(store);
    let routines = Routines::new(store);
    let make = |text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let id = notes.capture(text, None, None)?.id;
        lists.make(&id)?;
        Ok(id)
    };
    let line = |note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(note)?.ok_or("a Checklist")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let trip = make("Before the trip\nTent\nTorch\n  Batteries\nMap")?;
    lists.check(&line(&trip, "Batteries")?)?;
    lists.check(&line(&trip, "Map")?)?;
    let someday = make("Someday\nPaint the shed")?;
    lists.set_on_agenda(&someday, ListOnAgenda::Off)?;
    let garden = make("Garden\nRake\nSeeds")?;
    lists.set_on_agenda(&garden, ListOnAgenda::Off)?;
    lists.set_on_agenda(&garden, ListOnAgenda::Lines)?;
    make("Done\n✓ All of it")?;
    make("Title only")?;
    let gym = make("Gym bag\nTowel")?;
    let every_day =
        Schedule::new(Day::new(2026, 1, 1), &[at(7, 0)?], daily()).ok_or("a schedule")?;
    routines.spawn(&gym, &every_day)?;
    let tidy = make("Tidy\nDesk")?;
    let once = routines.spawn(&tidy, &schedule(Day::new(2026, 1, 2), &[], None)?)?;
    routines.trash(&once.id)?;
    let old = make("Old list\nBox")?;
    notes.trash(&old)?;
    let merged = make("Merged\nCord")?;
    let kept = notes.capture("Kept", None, None)?.id;
    // As a version before obf-1236 merged any Kinds.
    store.append(&merged, note_keys::MERGED, Some(&kept), None)?;
    let packing = make("Packing\nSocks\nShirts")?;
    lists.set_on_agenda(&packing, ListOnAgenda::Count)?;
    let spare = make("Spare\n✓ Cord")?;
    lists.set_on_agenda(&spare, ListOnAgenda::Count)?;
    let books = make("Books\nNovel")?;
    lists.set_on_agenda(&books, ListOnAgenda::Count)?;
    lists.set_on_agenda(&books, ListOnAgenda::Lines)?;
    // As a modified app or a later version would write them: none is
    // "off" or "count", so each shows every open Line.
    for (note, value) in [(&garden, "OFF"), (&trip, "later"), (&books, "Count")] {
        let entity = format!("{}{note}", keys::AGENDA_PREFIX);
        store.append(&entity, keys::AGENDA, Some(value), None)?;
    }
    notes.capture("Unsorted thought", None, None)?;
    Ok(())
}

/// A Checklist as the generator's `_checklist` lists it.
fn checklist_json(list: &Checklist) -> Value {
    json!({
        "making": list.making,
        "lines": list.lines.iter().map(|l| json!({
            "id": l.id,
            "text": l.text,
            "checked": l.checked,
            "checkedAt": l.checked_at.map(dart_iso),
            "parent": l.parent,
            "order": l.order,
        })).collect::<Vec<_>>(),
        "checkedCount": list.checked_count(),
        "count": list.count(),
    })
}

/// The lines of text the generator's `_rows` reads as Lines.
const ROWS: [&str; 17] = [
    "",
    "   ",
    "Socks",
    "  Blue",
    "\tRed",
    " \u{a0}Nbsp",
    "\u{a0}Lead nbsp",
    "\u{2003}Em space",
    "\u{feff}Bom",
    "Trailing \u{3000}",
    "✓ Tent",
    "  ✓ Pegs",
    "✓",
    "✓ ",
    "✓x",
    "✓  Two spaces",
    "✓ ✓ Twice",
];

/// First lines of a typed text as they name a list, as the Dart
/// generator's `_headingRows` (#309).
const HEADING_ROWS: [&str; 19] = [
    "#",
    "# Weekly",
    "#\tTab",
    "## Two",
    "###### Six",
    "####### Seven",
    "#tag",
    "#\u{a0}Nbsp",
    "  # Indented",
    "    # Four spaces",
    "# Title #",
    "#  \u{3000}Wide ",
    "# Weekly:",
    "Shopping:",
    ":",
    "Milk: 2",
    "✓ Done:",
    "- Fruit:",
    "Fruit :\u{a0}",
];

/// Typed texts as they become a list, as the Dart generator's
/// `_listTexts` (#309).
const LIST_TEXTS: [&str; 10] = [
    "",
    "Socks",
    "Socks\nTent",
    "# Weekly\nSocks\n  Blue",
    "Shopping:\r\nMilk\r✓ Eggs",
    "\n# Weekly\nSocks",
    "  \nSocks",
    "- Socks\n- ✓ Tent",
    "## Trip\n- Map\n  - Pen",
    "✓ Socks\n  Blue",
];

/// Lines of a formatted text, as the Dart generator's `_markdownRows`.
const MARKDOWN_ROWS: [&str; 23] = [
    "- Socks",
    "  - Blue",
    "* Tent",
    "\t+ ✓ Pegs",
    "+",
    "- ",
    "-Knife",
    "1. Map",
    "123456789. Big",
    "1234567890. Too long",
    "12) Paren",
    "1.",
    "> Torch",
    ">Close",
    ">",
    "   > Three spaces",
    "    > Four spaces",
    "> - Both",
    "- > Both",
    "# Heading",
    "**Bold**",
    "- \u{a0}Nbsp",
    "-\tTab",
];

#[test]
fn checklists_and_their_lines_come_to_what_the_dart_core_says() -> TestResult {
    for scenario in [
        "checklist-agenda",
        "checklist-routines",
        "checklists",
        "done-trash",
        "history",
        "keep",
        "list-switch",
    ] {
        checklists_come_to_what_the_dart_core_says(scenario)?;
    }
    Ok(())
}

fn checklists_come_to_what_the_dart_core_says(scenario: &str) -> TestResult {
    use oldbrainfix_core::checklists::{
        heading_name, list_of_text, order, parse_line, parse_line_in, split_lines,
    };
    let dir = fixtures().join(scenario);
    let expected = read_json(&dir.join("checklists.json"))?;
    let read_at = read_json(&dir.join("expected.json"))?;
    let store = load(scenario, read_at["now"].as_str().ok_or("now")?)?;
    let lists = Checklists::new(&store);
    let notes = Notes::new(&store);
    let mut ids = store.entities_of_type("note")?;
    ids.sort();
    let mut every = serde_json::Map::new();
    let mut plain = serde_json::Map::new();
    let mut may = serde_json::Map::new();
    for id in &ids {
        may.insert(id.clone(), json!(lists.may_make(id)?));
        if let Some(list) = lists.by_note(id)? {
            every.insert(id.clone(), checklist_json(&list));
            let title = notes.by_id(id)?.ok_or("the Note")?.text;
            plain.insert(id.clone(), json!(Checklists::plain_text(&title, &list)));
        }
    }
    assert_eq!(Value::Object(every), expected["lists"]);
    // The one-pass read gives what each Note's own read does.
    let at_once = lists.of_notes(&ids)?;
    for (id, list) in &at_once {
        assert_eq!(Some(list), lists.by_note(id)?.as_ref(), "{id}");
    }
    let keys: Vec<&String> = at_once.keys().collect();
    assert_eq!(json!(keys), expected["ofNotes"]);
    assert_eq!(Value::Object(may), expected["mayMake"]);
    assert_eq!(Value::Object(plain), expected["plain"]);
    // Today's Agenda, and each Note's "Show on the Agenda" choice.
    let agenda: Vec<Value> = lists
        .agenda_rows()?
        .iter()
        .map(|r| {
            let l = &r.list;
            json!({"note": l.note_id, "open": l.open_count(), "count": l.count(), "shows": r.shows.code()})
        })
        .collect();
    assert_eq!(json!(agenda), expected["agenda"], "{scenario}");
    // On the day of the last write and the day after (#276).
    let europe = frog_day(0);
    let europe: &oldbrainfix_core::schedule::WallClock = &europe;
    for moment in expected["checkedToday"].as_array().ok_or("checkedToday")? {
        let now = moment["now"].as_str().ok_or("now")?;
        let store = load(scenario, now)?;
        let today = Day::today(parse_time(now)?, europe);
        let rows: Vec<Value> = Checklists::new(&store)
            .agenda_rows_with(Some(europe))?
            .iter()
            .map(|r| {
                let l = &r.list;
                let checked: Vec<&str> = l
                    .lines
                    .iter()
                    .filter(|line| line.checked_on(today, europe))
                    .map(|line| line.id.as_str())
                    .collect();
                json!({"note": l.note_id, "open": l.open_count(), "shows": r.shows.code(), "checkedToday": checked})
            })
            .collect();
        assert_eq!(json!(rows), moment["rows"], "{scenario} at {now}");
    }
    let mut shows = serde_json::Map::new();
    let mut applies = serde_json::Map::new();
    for id in &ids {
        shows.insert(id.clone(), json!(lists.on_agenda(id)?.code()));
        applies.insert(id.clone(), json!(lists.may_show_on_agenda(id)?));
    }
    assert_eq!(Value::Object(shows), expected["onAgenda"], "{scenario}");
    assert_eq!(
        Value::Object(applies),
        expected["mayShowOnAgenda"],
        "{scenario}"
    );
    let rows: Vec<Value> = ROWS
        .iter()
        .map(|row| match parse_line(row) {
            None => Value::Null,
            Some(l) => json!({"text": l.text, "indent": l.indent, "checked": l.checked}),
        })
        .collect();
    assert_eq!(json!(rows), expected["rows"]);
    let markdown_rows: Vec<Value> = ROWS
        .iter()
        .chain(MARKDOWN_ROWS.iter())
        .map(|row| match parse_line_in(row, true) {
            None => Value::Null,
            Some(l) => json!({"text": l.text, "indent": l.indent, "checked": l.checked}),
        })
        .collect();
    assert_eq!(json!(markdown_rows), expected["markdownRows"]);
    let names: Vec<Option<String>> = ROWS
        .iter()
        .chain(MARKDOWN_ROWS.iter())
        .chain(HEADING_ROWS.iter())
        .map(|row| heading_name(row))
        .collect();
    assert_eq!(json!(names), expected["headingNames"]);
    let mut of_text = Vec::new();
    for text in LIST_TEXTS {
        for markdown in [false, true] {
            let (name, lines) = list_of_text(text, markdown);
            let lines: Vec<Value> = lines
                .iter()
                .map(|l| json!({"text": l.text, "indent": l.indent, "checked": l.checked}))
                .collect();
            of_text.push(json!({"name": name, "lines": lines}));
        }
    }
    assert_eq!(json!(of_text), expected["listsOfText"]);
    assert_eq!(
        json!(split_lines("a\r\nb\rc\n\nd\r\r\n")),
        expected["split"]
    );
    for (key, after) in expected["after"].as_object().ok_or("after")? {
        assert_eq!(json!(order::after(key)), *after, "after {key}");
    }
    for triple in expected["between"].as_array().ok_or("between")? {
        let a = triple[0].as_str().ok_or("a")?;
        let b = triple[1].as_str().ok_or("b")?;
        assert_eq!(json!(order::between(a, b)), triple[2], "{a} {b}");
    }
    for (key, valid) in expected["valid"].as_object().ok_or("valid")? {
        assert_eq!(json!(order::is_valid(Some(key))), *valid, "{key}");
    }
    // With a Routine: what is Done, the Lines as checked for each
    // Occurrence, and the Occurrence each Checklist is on.
    let routines = Routines::new(&store);
    let mut routine_ids = store.entities_of_type("routine")?;
    routine_ids.sort();
    let mut all = Vec::new();
    let mut occurrences = serde_json::Map::new();
    for id in &routine_ids {
        let Some(routine) = routines.by_id(id)? else {
            continue;
        };
        all.push(routine_json(&routine));
        let mut by_key = serde_json::Map::new();
        for o in routine
            .schedule
            .between(Day::new(2026, 1, 1), Day::new(2026, 1, 4))
        {
            let at = RoutineOccurrence {
                routine_id: id.clone(),
                occurrence: o,
            };
            if let Some(list) = lists.for_occurrence(&at)? {
                by_key.insert(o.key(), checklist_json(&list));
            }
        }
        occurrences.insert(id.clone(), Value::Object(by_key));
    }
    assert_eq!(json!(all), expected["routines"], "{scenario}");
    assert_eq!(
        Value::Object(occurrences),
        expected["occurrences"],
        "{scenario}"
    );
    let before = store.all_entries()?.len();
    let mut days = Vec::new();
    for days_on in -1..=3 {
        let wall = frog_day(days_on);
        let mut now = serde_json::Map::new();
        for id in &ids {
            if lists.by_note(id)?.is_none() {
                continue;
            }
            let on = lists
                .occurrence_now(id, &wall)?
                .map(|on| json!([on.routine_id, on.occurrence.key()]));
            now.insert(id.clone(), on.unwrap_or(Value::Null));
        }
        let mut shown = serde_json::Map::new();
        for (id, list) in lists.of_notes_now(&ids, &wall)? {
            assert_eq!(Some(&list), lists.shown_now(&id, &wall)?.as_ref(), "{id}");
            shown.insert(id, checklist_json(&list));
        }
        days.push(json!({
            "occurrenceNow": Value::Object(now),
            "shownNow": Value::Object(shown),
        }));
    }
    assert_eq!(json!(days), expected["now"], "{scenario}");
    assert_eq!(store.all_entries()?.len(), before, "reading writes nothing");
    Ok(())
}

// ------------------------------------------------------- Shopping Lists

/// The generator's `list-switch` scenario.
fn write_list_switch(store: &Store) -> Built {
    let notes = Notes::new(store);
    let lists = ShoppingLists::new(store);
    let checklists = Checklists::new(store);
    let wall = frog_day(0);
    let line = |note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(note, &wall)?.ok_or("a Shopping List")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let trip = notes
        .capture("Trip\nPassport\n Socks\n✓ Tickets", None, None)?
        .id;
    checklists.make(&trip)?;
    notes.edit(&trip, "Trip\nfor the weekend")?;
    lists.switch_list(&trip, &wall)?;
    let shop = notes.capture("Shop\nMilk\nBread\nEggs", None, None)?.id;
    lists.make(&shop)?;
    lists.set_reappear(&line(&shop, "Bread")?, Reappear::Once)?;
    lists.check(&line(&shop, "Bread")?, &wall)?;
    // A time set, as a new Line is Once (obf-1356): Milk stays struck.
    lists.set_reappear(
        &line(&shop, "Milk")?,
        Reappear::After(1, ReappearUnit::Week),
    )?;
    lists.check(&line(&shop, "Milk")?, &wall)?;
    lists.switch_list(&shop, &wall)?;
    let hardware = notes.capture("Hardware\nNails\nGlue", None, None)?.id;
    lists.make(&hardware)?;
    lists.switch_list(&hardware, &wall)?;
    lists.switch_list(&hardware, &wall)?;
    let gym = notes.capture("Gym\nMondays and Thursdays", None, None)?.id;
    Tallies::new(store).add_field(&gym, "Reps", "reps", None, None)?;
    notes.capture("Call Ben\nabout the car", None, None)?;
    // Typed text made a Shopping List (#309): under a line ending in ":",
    // its Name, and every line a Line.
    let shopping = notes.capture("Shopping:\nFlour\nSugar", None, None)?.id;
    lists.make_from_text(&shopping)?;
    let typed = notes.capture("Soap\n✓ Sponge", None, None)?.id;
    lists.make_from_text(&typed)?;
    // Logins (obf-1195): made of a Plain Note's lines, and back.
    let logins = oldbrainfix_core::logins::Logins::new(store);
    let bank = notes
        .capture(
            "Bank\nuser: ada, pass: Kiwi-42\nhttps://bank.example\n\
             app: example.bank\nCard in the drawer",
            None,
            None,
        )?
        .id;
    logins.make(&bank)?;
    logins.set_one_time_code(&bank, Some("otpauth://totp/Bank?secret=JBSWY3DP"))?;
    logins.set_password(&bank, Some("Kiwi-43"))?;
    let mail = notes
        .capture_as(
            "# Mail\n**user:** ada\npass: ||a\\*b||",
            oldbrainfix_core::text_format::MARKDOWN,
            None,
            None,
        )?
        .id;
    logins.make(&mail)?;
    logins.to_plain(&mail)?;
    Ok(())
}

/// The name the Dart core's `NoteKind` has for `kind`.
fn kind_name(kind: oldbrainfix_core::note_kinds::NoteKind) -> &'static str {
    use oldbrainfix_core::note_kinds::NoteKind;
    match kind {
        NoteKind::Plain => "plain",
        NoteKind::Checklist => "checklist",
        NoteKind::ShoppingList => "shoppingList",
        NoteKind::Tally => "tally",
        NoteKind::Session => "session",
        NoteKind::Login => "login",
        NoteKind::Person => "person",
        NoteKind::Account => "account",
    }
}

#[test]
fn every_note_of_the_list_switch_log_is_of_the_kind_the_dart_core_says() -> TestResult {
    use oldbrainfix_core::note_kinds::{self, NoteKind};
    let dir = fixtures().join("list-switch");
    let expected = read_json(&dir.join("kinds.json"))?;
    let read_at = read_json(&dir.join("expected.json"))?;
    let store = load("list-switch", read_at["now"].as_str().ok_or("now")?)?;
    let mut ids = store.entities_of_type(note_keys::TYPE_NOTE)?;
    ids.sort();
    let mut kinds = serde_json::Map::new();
    for id in ids {
        let text = Notes::new(&store).by_id(&id)?.ok_or("the Note")?.text;
        let kind = kind_name(NoteKind::of(&store, &id)?);
        kinds.insert(
            id,
            json!({
                "kind": kind,
                "name": note_kinds::name(&text),
                "description": note_kinds::description(&text),
            }),
        );
    }
    assert_eq!(Value::Object(kinds), expected);
    Ok(())
}

/// The generator's `shopping-lists` scenario.
fn write_shopping_lists(store: &Store) -> Built {
    use oldbrainfix_core::checklists::keys;
    use oldbrainfix_core::shopping_lists::keys as shopping_keys;
    let notes = Notes::new(store);
    let lists = ShoppingLists::new(store);
    let wall = frog_day(0);
    let line = |note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
        let list = lists.by_note(note, &wall)?.ok_or("a Shopping List")?;
        Ok(list
            .lines
            .iter()
            .find(|l| l.text == text)
            .ok_or("a Line")?
            .id
            .clone())
    };
    let week = notes
        .capture(
            "Groceries\r\nMilk\n  Eggs\n\tTea\n\n✓ Bread\r   \nApples\nCoffee\nRice\nSalt",
            None,
            None,
        )?
        .id;
    lists.make(&week)?;
    for text in ["Milk", "Tea"] {
        lists.set_reappear(&line(&week, text)?, Reappear::FALLBACK)?;
    }
    // Marked, Bread is checked Once and so gone (obf-1356).
    lists.set_reappear(&line(&week, "Eggs")?, Reappear::Once)?;
    lists.set_reappear(
        &line(&week, "Apples")?,
        Reappear::After(2, ReappearUnit::Week),
    )?;
    lists.set_reappear(
        &line(&week, "Coffee")?,
        Reappear::After(3, ReappearUnit::Week),
    )?;
    lists.set_reappear(
        &line(&week, "Rice")?,
        Reappear::After(4, ReappearUnit::Week),
    )?;
    lists.set_reappear(
        &line(&week, "Rice")?,
        Reappear::After(4, ReappearUnit::Week),
    )?;
    for text in ["Milk", "Eggs", "Apples", "Coffee", "Rice"] {
        lists.check(&line(&week, text)?, &wall)?;
    }
    lists.add(&week, " MILK ", &wall)?;
    lists.add(&week, "tea", &wall)?;
    lists.add(&week, "Oat milk", &wall)?;
    lists.add_at(&week, "Butter", &wall, Some(1))?;
    lists.add_lines(&week, "Pasta\n\nFlour", &wall)?;
    lists.add(&week, "eggs", &wall)?;
    lists.check(&line(&week, "Eggs")?, &wall)?;
    lists.rename(&line(&week, "Oat milk")?, "Soy milk")?;
    let salt = line(&week, "Salt")?;
    lists.delete(&salt)?;
    lists.restore(&salt)?;
    lists.uncheck(&line(&week, "Rice")?, &wall)?;
    lists.check(&line(&week, "Rice")?, &wall)?;
    // As a modified app would.
    let making = lists
        .by_note(&week, &wall)?
        .ok_or("a Shopping List")?
        .making;
    let odd = [
        ("Odd five", Some("5"), true, "z1"),
        ("Odd blank", Some(""), true, "z2"),
        ("Odd garbled", None, false, "z3"),
        ("Odd key", Some("2w"), false, "é"),
    ];
    for (i, (text, reappear, checked, order)) in odd.into_iter().enumerate() {
        let id = format!("line:{}{i}", "e".repeat(31));
        store.append(&id, keys::TYPE, Some(keys::TYPE_LINE), None)?;
        store.append(&id, keys::NOTE, Some(&week), None)?;
        store.append(&id, keys::MADE, Some(&making), None)?;
        let text = oldbrainfix_core::StoredText::plain(text).encode();
        store.append(&id, keys::TEXT, Some(&text), None)?;
        store.append(&id, keys::ORDER, Some(order), None)?;
        if let Some(reappear) = reappear {
            store.append(&id, shopping_keys::REAPPEAR, Some(reappear), None)?;
        }
        if checked {
            lists.check(&id, &wall)?;
        }
    }
    store.append(
        &line(&week, "Odd garbled")?,
        keys::CHECKED,
        Some("garbled"),
        None,
    )?;
    // Late on a UTC evening, the next day in Europe.
    jump(Duration::hours(13) + Duration::minutes(30));
    lists.check(&line(&week, "Tea")?, &wall)?;
    // A week on, Bread is back and Tea not yet.
    jump(Duration::days(6) + Duration::hours(12));
    lists.add(&week, "bread", &wall)?;
    lists.check(&line(&week, "Bread")?, &wall)?;
    let hardware = notes.capture("Hardware\nNails\n✓ Glue", None, None)?.id;
    lists.make(&hardware)?;
    // A time set, as a new Line is Once (obf-1356): Nails stays struck.
    lists.set_reappear(&line(&hardware, "Nails")?, Reappear::FALLBACK)?;
    lists.check(&line(&hardware, "Nails")?, &wall)?;
    lists.to_plain(&hardware, &wall)?;
    lists.make(&hardware)?;
    lists.set_on_agenda(&hardware, ShoppingOnAgenda::Lines)?;
    let pharmacy = notes.capture("Pharmacy\nPlasters", None, None)?.id;
    lists.make(&pharmacy)?;
    lists.set_on_agenda(&pharmacy, ShoppingOnAgenda::Count)?;
    lists.set_on_agenda(&pharmacy, ShoppingOnAgenda::Off)?;
    let garden = notes.capture("Garden\nSeeds\nTwine", None, None)?.id;
    lists.make(&garden)?;
    lists.set_on_agenda(&garden, ShoppingOnAgenda::Count)?;
    lists.set_on_agenda(&garden, ShoppingOnAgenda::Count)?;
    let candles = notes.capture("Candles\nWicks", None, None)?.id;
    lists.make(&candles)?;
    // As a later version or a modified app would write it.
    store.append(
        &format!("{}{candles}", keys::AGENDA_PREFIX),
        shopping_keys::AGENDA,
        Some("later"),
        None,
    )?;
    let odd = notes.capture("Odd kind\nOne", None, None)?.id;
    store.append(&odd, keys::KIND, Some("shopping:a:b"), None)?;
    // On the 31st of January (#195): days, weeks, a month to the last of
    // February, a year, none, and none given a day after its check.
    jump(Duration::days(23));
    let pantry = notes
        .capture(
            "Pantry\nYeast\nFlour\nHoney\nSoap\nWax\nMatches",
            None,
            None,
        )?
        .id;
    lists.make(&pantry)?;
    for (text, time) in [
        ("Yeast", Reappear::After(3, ReappearUnit::Day)),
        ("Flour", Reappear::After(6, ReappearUnit::Week)),
        ("Honey", Reappear::After(1, ReappearUnit::Month)),
        ("Soap", Reappear::After(1, ReappearUnit::Year)),
    ] {
        lists.set_reappear(&line(&pantry, text)?, time)?;
    }
    // None set by hand, as a new Line is Once (obf-1356).
    for text in ["Wax", "Matches"] {
        lists.set_reappear(&line(&pantry, text)?, Reappear::Unset)?;
    }
    for text in ["Yeast", "Flour", "Honey", "Soap", "Wax", "Matches"] {
        lists.check(&line(&pantry, text)?, &wall)?;
    }
    lists.set_reappear(
        &line(&pantry, "Matches")?,
        Reappear::After(1, ReappearUnit::Day),
    )?;
    let errand = Routines::new(store).spawn(&week, &schedule(Day::new(2026, 1, 9), &[], None)?)?;
    let check = keys::check_for(
        &Occurrence::new(Day::new(2026, 1, 9), None),
        &line(&week, "Milk")?,
    );
    store.append(&errand.id, &check, Some("2026-01-09T09:00:00.000Z"), None)?;
    notes.capture("Unsorted thought", None, None)?;
    // Struck for the day (#276): a Line checked Once, gone, and Eggs, gone
    // since the 1st, brought back by its box.
    let rope = lists.add(&pantry, "Rope", &wall)?;
    lists.set_reappear(&rope, Reappear::Once)?;
    lists.check(&rope, &wall)?;
    let eggs = lists
        .by_note(&week, &wall)?
        .ok_or("a Shopping List")?
        .gone()
        .iter()
        .find(|l| l.text == "Eggs")
        .ok_or("the gone Eggs")?
        .id
        .clone();
    lists.uncheck(&eggs, &wall)?;
    // Checked again last, it follows the others, though made first.
    let yeast = line(&pantry, "Yeast")?;
    lists.uncheck(&yeast, &wall)?;
    lists.check(&yeast, &wall)?;
    // Moved by hand (#283): Soap before Eggs, so before the keys of the
    // struck Lines between Milk and Eggs, Tea to the top and Milk after
    // the open ones; before itself and where it is already, nothing.
    let errands = notes
        .capture("Errands\nMilk\nBread\nHam\nEggs\nTea\nSoap", None, None)?
        .id;
    lists.make(&errands)?;
    for text in ["Bread", "Ham"] {
        lists.set_reappear(
            &line(&errands, text)?,
            Reappear::After(1, ReappearUnit::Week),
        )?;
        lists.check(&line(&errands, text)?, &wall)?;
    }
    lists.move_line(
        &line(&errands, "Soap")?,
        &wall,
        Some(&line(&errands, "Eggs")?),
    )?;
    lists.move_line(
        &line(&errands, "Tea")?,
        &wall,
        Some(&line(&errands, "Milk")?),
    )?;
    lists.move_line(&line(&errands, "Milk")?, &wall, None)?;
    lists.move_line(
        &line(&errands, "Eggs")?,
        &wall,
        Some(&line(&errands, "Eggs")?),
    )?;
    lists.move_line(&line(&errands, "Milk")?, &wall, None)?;
    // Said into a list (#311): a voice capture with a typed line still
    // owing the items of its Transcript, and one transcribed since, which
    // added them once, its Transcript read out into its text.
    let market = notes.capture("Market\nFlour", None, None)?.id;
    lists.make(&market)?;
    let waiting = notes.capture_with("Sugar", None, None, &[], &[recording(31)])?;
    lists.add_voice_capture(&market, &waiting.id, &wall)?;
    let said = notes.capture_with("", None, None, &[], &[recording(32)])?;
    lists.add_voice_capture(&market, &said.id, &wall)?;
    notes.set_transcript(
        &said.id,
        &said.recordings[0],
        "Butter, flour und 1,5 Liter Milch.",
    )?;
    lists.add_owed_lines(&said.id, "Butter, flour und 1,5 Liter Milch.", &wall)?;
    // Transcribed before (obf-1234): its text holds the Transcript under
    // the header, whose items said are split, the header no Line; and a
    // typed line made a Line before the same words came as its
    // Transcript, whose items said come too.
    let heard = notes.capture_with("Honey", None, None, &[], &[recording(33)])?;
    notes.set_transcript(&heard.id, &heard.recordings[0], "Tea and jam")?;
    lists.add_voice_capture(&market, &heard.id, &wall)?;
    let typed = notes.capture_with("Rice and oats", None, None, &[], &[recording(34)])?;
    lists.add_voice_capture(&market, &typed.id, &wall)?;
    notes.set_transcript(&typed.id, &typed.recordings[0], "Rice and oats")?;
    lists.add_owed_lines(&typed.id, "Rice and oats", &wall)?;
    Ok(())
}

/// The values of the Device setting before #186 the generator's
/// `_oldShoppingAgenda` reads the Shopping Lists' Agenda rows with.
const OLD_SHOPPING_AGENDA: [Option<&str>; 6] = [
    None,
    Some("lines"),
    Some("back"),
    Some("open"),
    Some("off"),
    Some("sideways"),
];

/// What `read` gives with the old Device setting of #123 set to `old`, or
/// unset for none; unset again after, as the generator's
/// `_withOldShoppingAgenda`.
fn with_old_shopping_agenda(
    store: &Store,
    old: Option<&str>,
    read: impl FnOnce() -> Result<Value, Box<dyn std::error::Error>>,
) -> Result<Value, Box<dyn std::error::Error>> {
    const KEY: &str = "shoppingAgenda";
    match old {
        Some(old) => store.set_local_setting(KEY, old)?,
        None => store.remove_local_setting(KEY)?,
    }
    let out = read();
    store.remove_local_setting(KEY)?;
    out
}

/// Today's Shopping List rows as the generator's `_shoppingRows` lists
/// them.
fn shopping_rows_json(rows: &[ShoppingAgendaRow]) -> Value {
    json!(
        rows.iter()
            .map(|r| json!({
                "lines": r.lines.iter().map(|l| l.id.clone()).collect::<Vec<_>>(),
                "note": r.list.note_id,
                "shows": r.shows.code(),
            }))
            .collect::<Vec<_>>()
    )
}

/// A Shopping List as the generator's `_shoppingList` lists it.
fn shopping_list_json(list: &ShoppingList) -> Value {
    json!({
        "making": list.making,
        "lines": list.lines.iter().map(|l| json!({
            "id": l.id,
            "text": l.text,
            "reappear": l.reappear.code(),
            "struck": l.struck,
            "checkedAt": l.checked_at.map(dart_iso),
            "backOn": l.back_on.map(|d| d.to_string()),
            "backIn": l.back_in.map(|b| b.to_string()),
            "cameBackOn": l.came_back_on.map(|d| d.to_string()),
            "order": l.order,
        })).collect::<Vec<_>>(),
        "count": list.count(),
        "openCount": list.open_count(),
        "struckCount": list.struck_count(),
    })
}

#[test]
fn shopping_lists_come_to_what_the_dart_core_says() -> TestResult {
    for scenario in ["list-switch", "shopping-lists"] {
        shopping_lists_of_come_to_what_the_dart_core_says(scenario)?;
    }
    Ok(())
}

fn shopping_lists_of_come_to_what_the_dart_core_says(scenario: &str) -> TestResult {
    let dir = fixtures().join(scenario);
    let expected = read_json(&dir.join("shopping.json"))?;
    let wall = frog_day(0);
    // Each Shopping List at each moment, read with nothing written.
    let mut at = Vec::new();
    for moment in expected["at"].as_array().ok_or("at")? {
        let now = moment["now"].as_str().ok_or("now")?;
        let store = load(scenario, now)?;
        let lists = ShoppingLists::new(&store);
        let mut ids = store.entities_of_type("note")?;
        ids.sort();
        let before = store.all_entries()?.len();
        let mut shown = serde_json::Map::new();
        let mut plain = serde_json::Map::new();
        for (id, list) in lists.of_notes(&ids, &wall)? {
            assert_eq!(Some(&list), lists.by_note(&id, &wall)?.as_ref(), "{id}");
            let title = Notes::new(&store).by_id(&id)?.ok_or("the Note")?.text;
            plain.insert(id.clone(), json!(ShoppingLists::plain_text(&title, &list)));
            shown.insert(id, shopping_list_json(&list));
        }
        let mut agenda = serde_json::Map::new();
        for old in OLD_SHOPPING_AGENDA {
            let rows = with_old_shopping_agenda(&store, old, || {
                Ok(shopping_rows_json(&lists.agenda_rows(&wall)?))
            })?;
            agenda.insert(old.unwrap_or("none").to_string(), rows);
        }
        // The Lines checked today after the open ones (#276).
        let checked_today = shopping_rows_json(&lists.agenda_rows_with(&wall, true)?);
        assert_eq!(store.all_entries()?.len(), before, "reading writes nothing");
        at.push(json!({
            "now": now,
            "lists": shown,
            "plain": plain,
            "agenda": agenda,
            "checkedToday": checked_today,
        }));
    }
    assert_eq!(json!(at), expected["at"]);
    let read_at = read_json(&dir.join("expected.json"))?;
    let store = load(scenario, read_at["now"].as_str().ok_or("now")?)?;
    let lists = ShoppingLists::new(&store);
    let mut ids = store.entities_of_type("note")?;
    ids.sort();
    let mut is = serde_json::Map::new();
    let mut may = serde_json::Map::new();
    for id in &ids {
        is.insert(id.clone(), json!(lists.is_shopping_list(id)?));
        may.insert(id.clone(), json!(lists.may_make(id)?));
    }
    assert_eq!(Value::Object(is), expected["isShoppingList"]);
    assert_eq!(Value::Object(may), expected["mayMake"]);
    let mut on_agenda = serde_json::Map::new();
    for old in OLD_SHOPPING_AGENDA {
        let shows = with_old_shopping_agenda(&store, old, || {
            let mut shows = serde_json::Map::new();
            for id in &ids {
                if lists.is_shopping_list(id)? {
                    shows.insert(id.clone(), json!(lists.on_agenda(id)?.code()));
                }
            }
            Ok(Value::Object(shows))
        })?;
        on_agenda.insert(old.unwrap_or("none").to_string(), shows);
    }
    assert_eq!(Value::Object(on_agenda), expected["onAgenda"]);
    let mut may_show = serde_json::Map::new();
    for id in &ids {
        may_show.insert(id.clone(), json!(lists.may_show_on_agenda(id)?));
    }
    assert_eq!(Value::Object(may_show), expected["mayShowOnAgenda"]);
    // A check for an Occurrence makes no Routine of a Shopping List Done.
    let routines = Routines::new(&store);
    let mut routine_ids = store.entities_of_type("routine")?;
    routine_ids.sort();
    let mut all = Vec::new();
    for id in &routine_ids {
        if let Some(routine) = routines.by_id(id)? {
            all.push(routine_json(&routine));
        }
    }
    assert_eq!(json!(all), expected["routines"]);
    for (code, read) in expected["reappear"].as_object().ok_or("reappear")? {
        assert_eq!(json!(Reappear::read(Some(code)).code()), *read, "{code}");
    }
    for (text, key) in expected["names"].as_object().ok_or("names")? {
        assert_eq!(json!(ShoppingLists::name_key(text)), *key, "{text:?}");
    }
    // The voice captures that still owe a list the items said (#311).
    let mut owing = serde_json::Map::new();
    for id in &ids {
        if let Some(list) = lists.owed_to(id)? {
            owing.insert(id.clone(), json!(list));
        }
    }
    assert_eq!(Value::Object(owing), expected["owing"]);
    for (text, items) in expected["spoken"].as_object().ok_or("spoken")? {
        assert_eq!(json!(ShoppingLists::spoken_items(text)), *items, "{text:?}");
    }
    Ok(())
}

/// The generator's `tallies` scenario.
fn write_tallies(store: &Store) -> Built {
    let notes = Notes::new(store);
    let tallies = Tallies::new(store);
    let imperial = UnitSystem::Imperial;
    let gym = notes.capture("Gym", None, None)?.id;
    let reps = tallies.add_field(&gym, "Push-ups", "times", Some(20.0), None)?;
    let bench = tallies.add_field(
        &gym,
        "Bench press",
        "kg",
        Some(tally_units::to_base(135.0, "kg", imperial)),
        None,
    )?;
    let run = tallies.add_field(&gym, "Run", "km", None, Some(TallyRule::Max))?;
    let wall = tallies.add_field(&gym, "Wall sit", "min", Some(60.0), None)?;
    let temp = tallies.add_field(&gym, "Water", "°C", None, None)?;
    tallies.add(
        &gym,
        &by_field(&[(&reps, 20.0), (&bench, 60.0)]),
        "Morning",
        Some(utc(2025, 12, 29, 7)?),
    )?;
    tallies.add(
        &gym,
        &by_field(&[
            (&reps, 15.0),
            (&bench, 62.5),
            (&run, tally_units::to_base(3.1, "km", imperial)),
            (&temp, tally_units::to_base(-4.5, "°C", UnitSystem::Metric)),
        ]),
        "",
        Some(utc_at(2025, 12, 31, 23, 30)?),
    )?;
    let targets = tallies.by_note(&gym)?.ok_or("a Tally")?.targets();
    tallies.add(&gym, &targets, "", None)?;
    let evening = tallies.add(
        &gym,
        &by_field(&[(&reps, 30.0), (&run, 4000.0)]),
        "Evening with Tom",
        Some(utc_at(2026, 1, 1, 22, 59)?),
    )?;
    let changed = BTreeMap::from([
        (reps.clone(), Some(25.0)),
        (run.clone(), None),
        (wall.clone(), Some(45.0)),
    ]);
    tallies.edit_entry(
        &evening.id,
        &changed,
        Some("Evening"),
        Some(utc_at(2026, 1, 1, 23, 1)?),
    )?;
    let same = BTreeMap::from([(reps.clone(), Some(25.0))]);
    tallies.edit_entry(&evening.id, &same, Some("Evening"), None)?;
    let wrong = tallies.add(&gym, &by_field(&[(&reps, 999.0)]), "", None)?;
    tallies.trash_entry(&wrong.id)?;
    let back = tallies.add(&gym, &by_field(&[(&reps, 5.0)]), "Stairs", None)?;
    tallies.trash_entry(&back.id)?;
    tallies.restore_entry(&back.id)?;
    tallies.add(
        &gym,
        &by_field(&[(&reps, 40.0)]),
        "Planned",
        Some(utc(2026, 1, 10, 8)?),
    )?;
    tallies.rename_field(&gym, &reps, "Push-ups")?;
    tallies.rename_field(&gym, &reps, "Press-ups")?;
    tallies.set_unit(&gym, &bench, "g")?;
    tallies.set_target(&gym, &wall, None)?;
    tallies.set_rule(&gym, &run, TallyRule::Sum)?;
    tallies.hide_field(&gym, &temp)?;
    tallies.hide_field(&gym, &wall)?;
    tallies.restore_field(&gym, &wall)?;
    let reading = notes.capture("Reading", None, None)?.id;
    let pages = tallies.add_field(&reading, "Pages", "pages", None, None)?;
    tallies.add(
        &reading,
        &by_field(&[(&pages, 12.0)]),
        "",
        Some(utc(2025, 11, 30, 21)?),
    )?;
    let evenings = notes.capture("Evenings", None, None)?.id;
    // As a version before obf-1236 merged any Kinds.
    store.append(&reading, note_keys::MERGED, Some(&evenings), None)?;
    tallies.add(&evenings, &by_field(&[(&pages, 8.0)]), "Novel", None)?;
    let multiplies = oldbrainfix_core::tallies::keys::MULTIPLIES;
    let field_key = oldbrainfix_core::tallies::keys::field;
    // As #200 wrote a multiplier.
    let sets = tallies.add_field(&gym, "Sets", "", None, None)?;
    store.append(&gym, &field_key(&sets, multiplies), Some(&reps), None)?;
    let legacy = tallies.add(
        &gym,
        &by_field(&[(&reps, 10.0), (&sets, 3.0)]),
        "Sets",
        None,
    )?;
    tallies.add(&gym, &by_field(&[(&reps, 2.5), (&sets, 1.5)]), "", None)?;
    tallies.add(&gym, &by_field(&[(&reps, -3.0), (&sets, 0.5)]), "", None)?;
    tallies.add(
        &gym,
        &by_field(&[(&reps, 0.000003), (&sets, 0.5)]),
        "",
        None,
    )?;
    tallies.add(&gym, &by_field(&[(&sets, 4.0)]), "", None)?;
    let laps = tallies.add_field(&gym, "Laps", "laps", None, None)?;
    store.append(&gym, &field_key(&laps, multiplies), Some(&run), None)?;
    tallies.add(&gym, &by_field(&[(&run, 400.0), (&laps, 2.0)]), "", None)?;
    tallies.edit_entry_sets(
        &legacy.id,
        &BTreeMap::new(),
        Some(&[by_field(&[(&reps, 10.0)]), by_field(&[(&reps, 8.0)])]),
        None,
        None,
    )?;
    tallies.hide_field(&gym, &run)?;
    let odd = tallies.add_field(&gym, "Rounds", "", None, None)?;
    store.append(&gym, &field_key(&odd, multiplies), Some(&sets), None)?;
    let own = tallies.add_field(&gym, "Self", "", None, None)?;
    store.append(&gym, &field_key(&own, multiplies), Some(&own), None)?;
    let books = tallies.add_field(&evenings, "Books", "", None, None)?;
    store.append(
        &evenings,
        &field_key(&books, multiplies),
        Some(&pages),
        None,
    )?;
    tallies.add(
        &evenings,
        &by_field(&[(&pages, 8.0), (&books, 2.0)]),
        "",
        None,
    )?;
    let tally_keys = oldbrainfix_core::tallies::keys::BAR;
    // As an older app switches it (#264).
    let sets_key = oldbrainfix_core::tallies::keys::SETS;
    store.append(&gym, sets_key, Some("false"), None)?;
    store.append(&evenings, tally_keys, Some("fortnight"), None)?;
    store.append(&reading, tally_keys, Some("year"), None)?;
    let press = notes.capture("Bench", None, None)?.id;
    let weight = tallies.add_field(&press, "Weight", "kg", None, Some(TallyRule::Max))?;
    let times = tallies.add_field(&press, "Reps", "", Some(30.0), None)?;
    let warm = tallies.add_check(&press, "Warmed up", Some(2.0))?;
    // As an older app switches it: as many sets as the newest entry holds
    // (obf-1159).
    store.append(&press, sets_key, Some("true"), None)?;
    tallies.set_bar(&press, TallyPeriod::Week)?;
    let heavy = tallies.add_with(
        &press,
        &by_field(&[(&weight, 60.0), (&times, 10.0), (&warm, 1.0)]),
        &[
            by_field(&[(&weight, 65.0), (&times, 8.0)]),
            BTreeMap::new(),
            by_field(&[(&weight, 65.0), (&times, 6.0)]),
        ],
        "Heavy",
        Some(utc(2025, 12, 30, 18)?),
        |_| Ok(()),
    )?;
    tallies.add(
        &press,
        &by_field(&[(&weight, 50.0), (&times, 12.0)]),
        "",
        Some(utc(2026, 1, 2, 18)?),
    )?;
    tallies.add(&press, &by_field(&[(&warm, 1.0)]), "", None)?;
    tallies.edit_entry_sets(
        &heavy.id,
        &BTreeMap::from([(times.clone(), Some(9.0))]),
        Some(&[by_field(&[(&weight, 70.0), (&times, 5.0)])]),
        None,
        None,
    )?;
    // As a modified app would.
    let light = tallies.add(
        &press,
        &by_field(&[(&weight, 40.0), (&times, 15.0)]),
        "",
        None,
    )?;
    store.append(&light.id, &format!("v02:{times}"), Some("1"), None)?;
    store.append(&light.id, &format!("v1:{times}"), Some("2"), None)?;
    store.append(&light.id, &format!("v5:{times}"), Some("4"), None)?;
    let set_value = oldbrainfix_core::tallies::keys::set_value;
    store.append(&light.id, &set_value(2, &warm), Some("1"), None)?;
    let rows = notes.capture("Rows", None, None)?.id;
    let pulls = tallies.add_field(&rows, "Pulls", "", Some(12.0), None)?;
    tallies.set_sets(&rows, 3)?;
    tallies.add_with(
        &rows,
        &by_field(&[(&pulls, 12.0)]),
        &[by_field(&[(&pulls, 10.0)])],
        "",
        Some(utc(2026, 1, 3, 18)?),
        |_| Ok(()),
    )?;
    let dips = notes.capture("Dips", None, None)?.id;
    let dipped = tallies.add_field(&dips, "Dips", "", None, None)?;
    store.append(&dips, sets_key, Some("true"), None)?;
    // As a modified app would: no number, read as the newest entry.
    let set_count = oldbrainfix_core::tallies::keys::SET_COUNT;
    store.append(&dips, set_count, Some("03"), None)?;
    tallies.add_with(
        &dips,
        &by_field(&[(&dipped, 10.0)]),
        &[by_field(&[(&dipped, 8.0)]), by_field(&[(&dipped, 6.0)])],
        "",
        None,
        |_| Ok(()),
    )?;
    let chins = notes.capture("Chins", None, None)?.id;
    tallies.add_field(&chins, "Chins", "", None, None)?;
    tallies.set_sets(&chins, 4)?;
    // An older app switches it off: the number no longer counts.
    store.append(&chins, sets_key, Some("false"), None)?;
    let steps = notes.capture("Steps", None, None)?.id;
    let count = tallies.add_field(&steps, "Steps", "steps", None, None)?;
    tallies.add(&steps, &by_field(&[(&count, 8000.0)]), "", None)?;
    notes.trash(&steps)?;
    notes.capture("Unsorted thought", None, None)?;
    // "Met with" (obf-1203): ticks back-dated, two on one day, one at
    // 00:30 on New Year's Day in Central Europe, one after most held
    // moments, a line alone, one removed, one a modified app made 0 and
    // one it made 2.
    let anna = tallies.make_met_with(" Anna ", "Met with ", " Met ", None)?;
    let met = tallies
        .by_note(&anna)?
        .ok_or("a Tally")?
        .fields
        .first()
        .ok_or("its field")?
        .id
        .clone();
    let tick = by_field(&[(&met, 1.0)]);
    for at in [
        utc(2025, 11, 30, 12)?,
        utc(2025, 12, 30, 18)?,
        utc_at(2025, 12, 31, 23, 30)?,
        utc(2026, 1, 2, 8)?,
        utc(2026, 1, 2, 20)?,
        utc(2026, 3, 1, 9)?,
    ] {
        tallies.add(&anna, &tick, "", Some(at))?;
    }
    tallies.add(&anna, &BTreeMap::new(), "Coffee", Some(utc(2026, 1, 3, 9)?))?;
    let gone = tallies.add(&anna, &tick, "", Some(utc(2026, 1, 3, 10)?))?;
    tallies.trash_entry(&gone.id)?;
    let value = oldbrainfix_core::tallies::keys::value;
    let zero = tallies.add(&anna, &tick, "", Some(utc(2026, 1, 4, 10)?))?;
    store.append(&zero.id, &value(&met), Some("0"), None)?;
    let two = tallies.add(&anna, &tick, "", Some(utc(2026, 1, 5, 10)?))?;
    store.append(&two.id, &value(&met), Some("2"), None)?;
    tallies.make_met_with("Ben", "Treffen mit", "Getroffen", None)?;
    // As a version before obf-1236 merged any Kinds (obf-1389).
    let host = notes.capture("", None, None)?.id;
    let laps = notes.capture("Laps", None, None)?.id;
    tallies.add_field(&laps, "Laps", "", None, None)?;
    store.append(&laps, note_keys::MERGED, Some(&host), None)?;
    Ok(())
}

/// A number as the side file holds it: as the log keeps it, or null.
fn tally_number(value: Option<f64>) -> Value {
    json!(value.and_then(tally_units::encode_number))
}

fn tally_entry_json(
    store: &Store,
    tally: &Tally,
    e: &TallyEntry,
) -> Result<Value, Box<dyn std::error::Error>> {
    let values: serde_json::Map<String, Value> = e
        .values
        .iter()
        .map(|(id, v)| (id.clone(), tally_number(Some(*v))))
        .collect();
    let counted: serde_json::Map<String, Value> = tally
        .fields
        .iter()
        .filter_map(|f| Some((f.id.clone(), json!(tally.counted_micro(e, &f.id)?))))
        .collect();
    let sets: Vec<Value> = tally
        .sets_of(e)
        .iter()
        .map(|set| {
            let row: serde_json::Map<String, Value> = set
                .iter()
                .map(|(id, v)| (id.clone(), tally_number(Some(*v))))
                .collect();
            Value::Object(row)
        })
        .collect();
    Ok(json!({
        "id": e.id,
        "noteId": e.note_id,
        "at": dart_iso(e.at),
        "values": values,
        "counted": counted,
        "sets": sets,
        "line": e.line,
        "trashed": iso(e.trashed),
        "author": store.author_of(&e.id)?.map(|p| p.id),
    }))
}

/// The generator's `_units`.
fn units_json() -> Value {
    const VALUES: [f64; 7] = [-40.0, 0.0, 1.0, 2.5, 135.0, 1234.5678, 3725.4];
    const TYPED: [&str; 13] = [
        "1:30",
        "1,5",
        "-4",
        "12",
        "0.25",
        "1:75",
        "2:00:00",
        "-0:30",
        "abc",
        "1e3",
        "",
        "1.",
        "1000000001",
    ];
    let number = |v: f64| json!(tally_units::encode_number(v));
    let mut units = Vec::new();
    for unit in KNOWN.iter().map(|k| k.code).chain(["pages"]) {
        for system in UnitSystem::ALL {
            let kind = tally_units::kind_of(unit);
            units.push(json!({
                "unit": unit,
                "system": system.name(),
                "kind": kind.name(),
                "rule": tally_units::default_rule(kind).name(),
                "shownUnit": tally_units::shown_unit(unit, system),
                "toBase": VALUES.iter().map(|v| number(tally_units::to_base(*v, unit, system))).collect::<Vec<_>>(),
                "fromBase": VALUES.iter().map(|v| number(tally_units::from_base(*v, unit, system))).collect::<Vec<_>>(),
                "shown": VALUES.iter().map(|v| tally_units::format_shown(*v, unit, system, ",")).collect::<Vec<_>>(),
                "read": TYPED.iter().map(|t| json!(tally_units::parse_shown(t, unit, system).and_then(tally_units::encode_number))).collect::<Vec<_>>(),
            }));
        }
    }
    let kept = [
        20.0,
        -3.5,
        0.1 + 0.2,
        5.0 * 1609.344,
        0.0000004,
        0.0000006,
        -0.0000006,
        1e9,
        1e9 + 1.0,
        f64::NAN,
    ];
    let read_back = [
        "8046.72",
        "-3.5",
        "0",
        "-0",
        "1.",
        "01",
        "1.50",
        "1e3",
        " 1",
        "1.0000001",
        "1000000000.000001",
        "1000000000",
        "",
    ];
    let regions: serde_json::Map<String, Value> = ["US", "us", "LR", "MM", "GB", "DE", ""]
        .iter()
        .map(|r| {
            (
                r.to_string(),
                json!(tally_units::system_for_region(Some(r)).name()),
            )
        })
        .collect();
    json!({
        "units": units,
        "kept": kept.iter().map(|v| number(*v)).collect::<Vec<_>>(),
        "readBack": read_back.iter().map(|t| json!(tally_units::decode_micro(Some(t)))).collect::<Vec<_>>(),
        "regions": regions,
    })
}

#[test]
fn tallies_and_their_charts_come_to_what_the_dart_core_says() -> TestResult {
    for scenario in ["done-trash", "history", "list-switch", "persons", "tallies"] {
        tallies_come_to_what_the_dart_core_says(scenario)?;
    }
    Ok(())
}

fn tallies_come_to_what_the_dart_core_says(scenario: &str) -> TestResult {
    let expected = read_json(&fixtures().join(scenario).join("tallies.json"))?;
    let read_at = read_json(&fixtures().join(scenario).join("expected.json"))?;
    let store = load(scenario, read_at["now"].as_str().ok_or("now")?)?;
    let tallies = Tallies::new(&store);
    let mut note_ids = store.entities_of_type(note_keys::TYPE_NOTE)?;
    note_ids.sort();
    let mut every = serde_json::Map::new();
    let mut settings = serde_json::Map::new();
    let mut entries = serde_json::Map::new();
    let mut mine = serde_json::Map::new();
    let mut removed = serde_json::Map::new();
    let me = PersonFilter {
        me: true,
        ..PersonFilter::default()
    };
    for id in &note_ids {
        let Some(tally) = tallies.by_note(id)? else {
            continue;
        };
        let fields: Vec<Value> = tally
            .fields
            .iter()
            .map(|f| {
                json!({
                    "id": f.id,
                    "noteId": f.note_id,
                    "name": f.name,
                    "unit": f.unit,
                    "kind": f.kind().name(),
                    "target": tally_number(f.target),
                    "rule": f.rule.name(),
                    "hidden": f.hidden,
                    "check": f.check,
                    "multiplies": f.multiplies,
                    "hasEntries": f.has_entries,
                    "added": dart_iso(f.added),
                })
            })
            .collect();
        every.insert(id.clone(), json!(fields));
        settings.insert(
            id.clone(),
            json!({
                "bar": tally.bar.name(),
                "countsInSets": tally.counts_in_sets(),
                "sets": tally.sets,
            }),
        );
        let mut listed = Vec::new();
        for e in tallies.entries(id, &PersonFilter::default())? {
            listed.push(tally_entry_json(&store, &tally, &e)?);
        }
        entries.insert(id.clone(), json!(listed));
        let own: Vec<String> = tallies
            .entries(id, &me)?
            .into_iter()
            .map(|e| e.id)
            .collect();
        mine.insert(id.clone(), json!(own));
        let mut gone = Vec::new();
        for e in tallies.removed_entries(id)? {
            gone.push(tally_entry_json(&store, &tally, &e)?);
        }
        removed.insert(id.clone(), json!(gone));
    }
    assert_eq!(Value::Object(every), expected["tallies"], "{scenario}");
    assert_eq!(Value::Object(settings), expected["settings"], "{scenario}");
    let all: Vec<String> = tallies.all()?.into_iter().map(|t| t.note_id).collect();
    assert_eq!(json!(all), expected["all"]);
    assert_eq!(Value::Object(entries), expected["entries"]);
    assert_eq!(Value::Object(mine), expected["mine"]);
    assert_eq!(Value::Object(removed), expected["removed"]);
    let before = store.all_entries()?.len();
    let mut charts = serde_json::Map::new();
    for tally in tallies.all()? {
        let mut by_field = serde_json::Map::new();
        for field in &tally.fields {
            let mut by_period = serde_json::Map::new();
            for period in TallyPeriod::ALL {
                let bars: Vec<Value> = tallies
                    .chart(
                        &tally.note_id,
                        &field.id,
                        Some(period),
                        &berlin,
                        &PersonFilter::default(),
                    )?
                    .into_iter()
                    .map(|b| {
                        json!({
                            "start": b.start.to_string(),
                            "end": b.end.to_string(),
                            "value": tally_number(b.value),
                            "entries": b.entries,
                        })
                    })
                    .collect();
                by_period.insert(period.name().to_string(), json!(bars));
            }
            by_field.insert(field.id.clone(), Value::Object(by_period));
        }
        charts.insert(tally.note_id.clone(), Value::Object(by_field));
    }
    assert_eq!(Value::Object(charts), expected["charts"], "{scenario}");
    // When each Check field was last ticked and how often this week,
    // month and year, at each moment (obf-1203).
    let mut moments = Vec::new();
    for moment in expected["checkMoments"].as_array().ok_or("checkMoments")? {
        moments.push(parse_time(moment.as_str().ok_or("a moment")?)?);
    }
    let mut checks = serde_json::Map::new();
    for tally in tallies.all()? {
        let entries = tallies.entries(&tally.note_id, &PersonFilter::default())?;
        let mut by_field = serde_json::Map::new();
        for field in tally.fields.iter().filter(|f| f.check) {
            let mut at = Vec::new();
            for now in &moments {
                let last = tally.last_check(&field.id, &entries, *now, &berlin);
                let mut counts = serde_json::Map::new();
                for week_start in [1, 6, 7] {
                    let c = tally.check_counts(&field.id, &entries, *now, &berlin, week_start);
                    counts.insert(
                        week_start.to_string(),
                        json!({"week": c.week, "month": c.month, "year": c.year}),
                    );
                }
                at.push(json!({
                    "now": dart_iso(*now),
                    "last": last.map(|l| l.day.to_string()),
                    "daysAgo": last.map(|l| l.days_ago),
                    "counts": counts,
                }));
            }
            by_field.insert(field.id.clone(), json!(at));
        }
        if !by_field.is_empty() {
            checks.insert(tally.note_id.clone(), Value::Object(by_field));
        }
    }
    assert_eq!(Value::Object(checks), expected["checks"], "{scenario}");
    assert_eq!(store.all_entries()?.len(), before, "reading writes nothing");
    assert_eq!(units_json(), expected["units"]);
    Ok(())
}

#[test]
fn rules_schedules_and_instants_come_out_as_the_dart_core_has_them() -> TestResult {
    let fixture = read_json(&fixtures().join("schedules.json"))?;
    let simple_json = |s: Option<SimpleRepeat>| {
        json!(s.map(|s| json!({
            "kind": match s.kind {
                RepeatKind::Once => "once",
                RepeatKind::Every => "every",
                RepeatKind::Weekdays => "weekdays",
                RepeatKind::MonthDay => "monthDay",
                RepeatKind::MonthWeekday => "monthWeekday",
            },
            "every": s.every,
            "unit": format!("{:?}", s.unit).to_lowercase(),
            "weekdays": s.weekdays.iter().collect::<Vec<_>>(),
            "monthDay": s.month_day,
            "nth": s.nth.map(|n| n.to_string()),
            "end": format!("{:?}", s.end()).to_lowercase(),
            "count": s.count,
            "until": s.until.map(|d| d.to_string()),
            "rule": s.to_rule().map(|r| r.format()),
        })))
    };
    for case in fixture["rules"].as_array().ok_or("rules")? {
        let text = case["text"].as_str().ok_or("text")?;
        let ours = match Recurrence::parse(text) {
            Ok(rule) => json!({
                "text": text,
                "format": rule.format(),
                "times": rule.times().map(|t| t.iter().map(ToString::to_string).collect::<Vec<_>>()),
                "simple": simple_json(SimpleRepeat::of(Some(&rule))),
            }),
            Err(e) => json!({"text": text, "error": e.message, "source": e.source}),
        };
        assert_eq!(&ours, case, "{text:?}");
    }
    assert_eq!(simple_json(SimpleRepeat::of(None)), fixture["simpleOnce"]);
    for case in fixture["schedules"].as_array().ok_or("schedules")? {
        let s = |k: &str| case[k].as_str().ok_or(format!("{k} is text"));
        let times: Vec<ClockTime> = case["times"]
            .as_array()
            .ok_or("times")?
            .iter()
            .filter_map(|t| t.as_str().and_then(ClockTime::parse))
            .collect();
        let start = Day::parse(s("start")?).ok_or("start")?;
        let from = Day::parse(s("from")?).ok_or("from")?;
        let to = Day::parse(s("to")?).ok_or("to")?;
        let schedule = schedule(start, &times, case["rule"].as_str())?;
        let keys =
            |list: Vec<Occurrence>| json!(list.iter().map(Occurrence::key).collect::<Vec<_>>());
        let day_times: Vec<String> = schedule
            .day_times()
            .iter()
            .map(ToString::to_string)
            .collect();
        assert_eq!(json!(day_times), case["dayTimes"], "{case}");
        assert_eq!(keys(schedule.between(from, to)), case["between"], "{case}");
        assert_eq!(keys(schedule.next(from, 8)), case["next"], "{case}");
    }
    for case in fixture["days"].as_array().ok_or("days")? {
        let n: Vec<i64> = serde_json::from_value(case["in"].clone())?;
        let [y, m, d] = n[..] else {
            return Err("three numbers".into());
        };
        let day = Day::new(y, m, d);
        assert_eq!(json!(day.to_string()), case["day"]);
        assert_eq!(json!(day.weekday()), case["weekday"]);
    }
    for case in fixture["instants"].as_array().ok_or("instants")? {
        let day = Day::parse(case[0].as_str().ok_or("day")?).ok_or("a day")?;
        let time = ClockTime::parse(case[1].as_str().ok_or("time")?).ok_or("a time")?;
        assert_eq!(
            json!(dart_iso(instant_of(day, time, &berlin))),
            case[2],
            "{case}"
        );
    }
    for case in fixture["quiet"].as_array().ok_or("quiet")? {
        let hours = case[0].as_str().ok_or("hours")?;
        let (start, end) = hours.split_once('-').ok_or("from-to")?;
        let quiet = QuietHours {
            start: ClockTime::parse(start).ok_or("start")?,
            end: ClockTime::parse(end).ok_or("end")?,
        };
        let instant = parse_time(case[1].as_str().ok_or("instant")?)?;
        assert_eq!(
            json!(dart_iso(quiet.defer(instant, &berlin))),
            case[2],
            "{case}"
        );
    }
    Ok(())
}

#[test]
fn calendar_files_and_the_list_by_name_come_out_as_the_dart_core_has_them() -> TestResult {
    let fixture = read_json(&fixtures().join("ics.json"))?;
    let stamp = parse_time(fixture["stamp"].as_str().ok_or("stamp")?)?;
    let mut routines = Vec::new();
    let mut texts = BTreeMap::new();
    for case in fixture["routines"].as_array().ok_or("routines")? {
        let s = |k: &str| case[k].as_str().ok_or(format!("{k} is text"));
        let times: Vec<ClockTime> = case["times"]
            .as_array()
            .ok_or("times")?
            .iter()
            .filter_map(|t| t.as_str().and_then(ClockTime::parse))
            .collect();
        let start = Day::parse(s("start")?).ok_or("start")?;
        let id = s("id")?.to_string();
        texts.insert(id.clone(), s("text")?.to_string());
        routines.push(bare_routine(
            &id,
            schedule(start, &times, case["rule"].as_str())?,
        ));
    }
    let text_of = |r: &Routine| texts.get(&r.id).cloned().unwrap_or_default();
    for file in fixture["files"].as_array().ok_or("files")? {
        let ids: Vec<&str> = file["routines"]
            .as_array()
            .ok_or("ids")?
            .iter()
            .filter_map(Value::as_str)
            .collect();
        let picked: Vec<&Routine> = ids
            .iter()
            .filter_map(|id| routines.iter().find(|r| r.id == *id))
            .collect();
        assert_eq!(picked.len(), ids.len());
        let ours = routines_ics(picked, text_of, stamp, DEFAULT_ALL_DAY_FROM);
        assert_eq!(ours, file["ics"].as_str().ok_or("ics")?, "{ids:?}");
    }
    let ids = |list: Vec<Routine>| json!(list.into_iter().map(|r| r.id).collect::<Vec<_>>());
    assert_eq!(
        ids(routines_by_name(routines.clone(), text_of)),
        fixture["byName"]
    );
    let mut names = BTreeMap::new();
    let mut listed = Vec::new();
    for pair in fixture["names"].as_array().ok_or("names")? {
        let id = pair[0].as_str().ok_or("id")?;
        names.insert(id.to_string(), pair[1].as_str().ok_or("name")?.to_string());
        listed.push(bare_routine(id, schedule(Day::new(2026, 1, 1), &[], None)?));
    }
    let name_of = |r: &Routine| names.get(&r.id).cloned().unwrap_or_default();
    assert_eq!(
        ids(routines_by_name(listed, name_of)),
        fixture["namesByName"]
    );
    Ok(())
}

/// A Routine with `id` on `schedule` and nothing else, as the generator
/// builds them for calendar files.
fn bare_routine(id: &str, schedule: Schedule) -> Routine {
    Routine {
        id: id.to_string(),
        note_id: format!("note:{id}"),
        schedule,
        done: BTreeMap::new(),
        renag: None,
        escalation: None,
        sound: None,
        own_sound: None,
        ring_newer: false,
        scheduled_at: None,
        trashed: None,
        trashed_with: None,
        skipped: BTreeMap::new(),
        tomorrow: Default::default(),
        moved: Vec::new(),
    }
}

// ------------------------------------------------------------ LAN sync

#[test]
fn pair_codes_are_written_and_read_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::lan::{decode_pair_code, encode_pair_code, pair_code_needs_update};
    let fixture = read_json(&fixtures().join("pair_codes.json"))?;
    for code in fixture["codes"].as_array().ok_or("codes")? {
        let s = |k: &str| code[k].as_str().ok_or(format!("{k} is text"));
        let host: std::net::Ipv4Addr = s("host")?.parse()?;
        let port = u16::try_from(code["port"].as_u64().ok_or("port")?)?;
        let fingerprint = hex::decode(s("fingerprint")?)?;
        assert_eq!(
            encode_pair_code(host, port, s("pin")?, &fingerprint, false),
            s("full")?
        );
        assert_eq!(
            encode_pair_code(host, port, s("pin")?, &fingerprint, true),
            s("typed")?
        );
        let full = decode_pair_code(s("full")?).ok_or("a code")?;
        assert_eq!(
            (full.host.as_str(), full.port, full.pin.as_str()),
            (s("host")?, port, s("pin")?)
        );
        assert_eq!(full.fingerprint, fingerprint);
        let typed = decode_pair_code(s("typed")?).ok_or("a code")?;
        assert_eq!(typed.fingerprint, fingerprint[..8]);
    }
    for (typed, code) in fixture["typedAs"].as_object().ok_or("typedAs")? {
        assert_eq!(
            decode_pair_code(typed),
            decode_pair_code(code.as_str().ok_or("a code")?)
        );
    }
    for invalid in fixture["invalid"].as_array().ok_or("invalid")? {
        let invalid = invalid.as_str().ok_or("text")?;
        assert_eq!(decode_pair_code(invalid), None, "{invalid}");
        assert!(!pair_code_needs_update(invalid), "{invalid}");
    }
    // Version 1 says none; a later one starts with its version (ADR 0034).
    for newer in fixture["newer"].as_array().ok_or("newer")? {
        let newer = newer.as_str().ok_or("text")?;
        assert_eq!(decode_pair_code(newer), None, "{newer}");
        assert!(pair_code_needs_update(newer), "{newer}");
    }
    for code in fixture["codes"].as_array().ok_or("codes")? {
        for kind in ["full", "typed"] {
            assert!(!pair_code_needs_update(
                code[kind].as_str().ok_or("a code")?
            ));
        }
    }
    Ok(())
}

/// Addresses typed by hand for a paired Device (#267), read or refused
/// as the Dart core does.
#[test]
fn addresses_by_hand_are_read_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::pairing::HandAddress;
    let fixture = read_json(&fixtures().join("pair_codes.json"))?;
    for item in fixture["addresses"].as_array().ok_or("addresses")? {
        let typed = item["typed"].as_str().ok_or("typed is text")?;
        let read = HandAddress::parse(typed);
        assert_eq!(
            read.as_ref().map(|a| a.host.as_str()),
            item["host"].as_str(),
            "{typed}"
        );
        assert_eq!(
            read.as_ref().and_then(|a| a.port).map(u64::from),
            item["port"].as_u64(),
            "{typed}"
        );
        assert_eq!(
            read.as_ref().map(HandAddress::text).as_deref(),
            item["text"].as_str(),
            "{typed}"
        );
    }
    Ok(())
}

/// The generator's `ask-changes` fixture (obf-1288): the change tools of
/// the phone's Ask are the AI port's of the same names, word for word,
/// since obf-1355 every one of them, the phone's model is told the
/// desktop's `SYSTEM`, and each call drafts the same changes into the AI
/// Task, with the same outputs, as the AI port's tool does here, each
/// call noted as the chat notes it (obf-1418); what the Dart core refuses
/// is refused here too.
#[test]
fn the_change_tools_of_the_phones_ask_draft_as_the_ai_port_does() -> TestResult {
    use oldbrainfix_core::ai_tools::{ToolContent, tools};
    use oldbrainfix_core::ask::SYSTEM;
    let dir = fixtures().join("ask-changes");
    let fixture = read_json(&dir.join("ask_changes.json"))?;
    let text = |v: &Value| -> Result<String, Box<dyn std::error::Error>> {
        Ok(v.as_str().ok_or(format!("{v} is text"))?.to_string())
    };
    assert_eq!(text(&fixture["system"])?, SYSTEM);
    let port = tools();
    let phone = fixture["tools"].as_array().ok_or("tools")?;
    // Every change tool of the port (obf-1355).
    let changes = port
        .iter()
        .filter(|t| t.pointer("/annotations/readOnlyHint") == Some(&Value::Bool(false)))
        .count();
    assert_eq!(phone.len(), changes);
    assert_eq!(phone.len(), 65);
    for tool in phone {
        let mut same = port
            .iter()
            .find(|t| t["name"] == tool["name"])
            .cloned()
            .ok_or(format!("no tool {}", tool["name"]))?;
        if let Some(fields) = same.as_object_mut() {
            fields.remove("annotations");
        }
        assert_eq!(&same, tool);
    }
    let now = parse_time(&text(&fixture["now"])?)?;
    let mut store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
    store.set_local_setting("author", "Ada")?;
    insert_lines(&store, &dir.join("notes.jsonl"))?;
    counted_ids(&mut store, 0xa00);
    let task = store.open_ai_task()?;
    assert_eq!(task, text(&fixture["task"])?);
    let drafted = |store: &Store| -> Result<Vec<String>, Box<dyn std::error::Error>> {
        let set = store.pending_set(&task)?;
        Ok(set
            .iter()
            .flat_map(|s| s.drafts())
            .map(|d| d.entity.clone())
            .collect())
    };
    let calls = fixture["calls"].as_array().ok_or("calls")?;
    assert!(calls.len() > 40);
    for call in calls {
        let name = text(&call["name"])?;
        let waited = drafted(&store)?.len();
        let (said, failed) = match store.ai_tool(&task, &name, &call["args"], &berlin) {
            Ok(out) => (
                out.content
                    .iter()
                    .filter_map(|c| match c {
                        ToolContent::Text(t) => Some(t.as_str()),
                        ToolContent::Jpeg(_) => None,
                    })
                    .collect::<Vec<_>>()
                    .join("\n"),
                out.is_error,
            ),
            Err(e) => (e.to_string(), true),
        };
        if !failed {
            store.note_ask_call(&drafted(&store)?.split_off(waited))?;
        }
        assert_eq!(
            json!(failed),
            call["isError"],
            "{name} {} {said}",
            call["args"]
        );
        // Why one is refused is said in each core's words.
        if !failed {
            assert_eq!(said, text(&call["text"])?, "{name} {}", call["args"]);
        }
    }
    let set = store.pending_set(&task)?.ok_or("the AI Task")?;
    let file: Value = serde_json::from_str(&set.encode()?)?;
    assert_eq!(file["changes"], fixture["changes"]);
    Ok(())
}

/// The generator's `ask-tools` fixture (obf-1192, ADR 0063): every tool
/// of Ask hands out the same bytes as the Dart core's for the same store,
/// Hidden from AI left out alike, and the model is told the same.
#[test]
fn the_tools_of_ask_answer_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::ai_tools::{ToolContent, read_tools};
    use oldbrainfix_core::ask::{
        AskError, Protocol, Provider, READ_SYSTEM, Reply, answer_again, answer_now, checked,
        linked_notes, models_of, models_request, offered_models, read_first, search_first,
        url_allowed,
    };
    let dir = fixtures().join("ask-tools");
    let fixture = read_json(&dir.join("ask_tools.json"))?;
    let text = |v: &Value| -> Result<String, Box<dyn std::error::Error>> {
        Ok(v.as_str().ok_or(format!("{v} is text"))?.to_string())
    };
    let ids = |v: &Value| -> Vec<String> {
        v.as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .map(str::to_string)
            .collect()
    };
    let now = parse_time(&text(&fixture["now"])?)?;
    let store = Store::in_memory(Box::new(move || now), || Ok(writer_key()))?;
    insert_lines(&store, &dir.join("notes.jsonl"))?;

    assert_eq!(text(&fixture["system"])?, READ_SYSTEM);
    assert_eq!(fixture["tools"], json!(read_tools()));
    assert_eq!(
        text(&fixture["searchFirst"])?,
        search_first("Wo ist mein Pass? 🛂")
    );
    assert_eq!(
        text(&fixture["answerNow"])?,
        answer_now("Where is my \"passport\"?")
    );
    assert_eq!(
        text(&fixture["answerAgain"])?,
        answer_again("Wie kannst du mir helfen?")
    );
    let first: Vec<String> = fixture["calls"]
        .as_array()
        .ok_or("calls")?
        .iter()
        .take(4)
        .filter_map(|c| c["args"]["id"].as_str().map(str::to_string))
        .collect();
    assert_eq!(text(&fixture["readFirst"])?, read_first(&first));
    assert_eq!(
        text(&fixture["askNow"])?,
        berlin(now).format("%Y-%m-%d %H:%M, %A").to_string()
    );
    for item in fixture["checked"].as_array().ok_or("checked")? {
        let read = ids(&item["read"]);
        let (shown, unchecked) = checked(&text(&item["text"])?, &read);
        assert_eq!(shown, text(&item["checked"])?, "{item}");
        assert_eq!(json!(unchecked), item["unchecked"], "{item}");
        assert_eq!(linked_notes(&shown), ids(&item["linked"]), "{item}");
    }
    for (url, allowed) in fixture["urls"].as_object().ok_or("urls")? {
        assert_eq!(json!(url_allowed(url)), *allowed, "{url}");
    }
    // Listing the provider's models (obf-1249).
    let models = &fixture["models"];
    let requests = models["requests"].as_array().ok_or("models requests")?;
    assert_eq!(requests.len(), 3);
    for item in requests {
        let provider = Provider {
            protocol: Protocol::from_name(item["protocol"].as_str()),
            url: text(&item["url"])?,
            model: String::new(),
            key: text(&item["key"])?,
            thinks: false,
        };
        let request = models_request(&provider);
        let headers: Vec<Value> = request
            .headers
            .iter()
            .map(|(name, value)| json!([name, value]))
            .collect();
        assert_eq!(
            json!({"url": request.url, "headers": headers, "body": request.body}),
            item["request"],
            "{item}"
        );
    }
    let replies = models["replies"].as_array().ok_or("models replies")?;
    assert!(replies.len() >= 10);
    for item in replies {
        let reply = Reply {
            status: item["status"]
                .as_u64()
                .and_then(|s| u16::try_from(s).ok())
                .ok_or("status")?,
            body: text(&item["body"])?,
        };
        match models_of(&reply) {
            Ok(listed) => assert_eq!(json!(listed), item["models"], "{item}"),
            Err(AskError::Key(message)) => {
                assert_eq!(item["error"], "key", "{item}");
                assert_eq!(message, text(&item["message"])?, "{item}");
            }
            Err(AskError::Provider(status, message)) => {
                assert_eq!(item["error"], "provider", "{item}");
                assert_eq!(status, reply.status, "{item}");
                assert_eq!(message, text(&item["message"])?, "{item}");
            }
            Err(AskError::Unreadable(_)) => assert_eq!(item["error"], "unreadable", "{item}"),
            Err(other) => return Err(format!("{other:?} for {item}").into()),
        }
    }
    for item in models["offered"].as_array().ok_or("models offered")? {
        assert_eq!(
            offered_models(&ids(&item["listed"]), &ids(&item["removed"])),
            ids(&item["offered"]),
            "{item}"
        );
    }
    let calls = fixture["calls"].as_array().ok_or("calls")?;
    assert!(calls.len() > 40);
    for call in calls {
        let name = text(&call["name"])?;
        let out = store.read_tool(&name, &call["args"], &berlin);
        let said: Vec<&str> = out
            .content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect();
        assert_eq!(
            said.join("\n"),
            text(&call["output"])?,
            "{name} {}",
            call["args"]
        );
        assert_eq!(
            json!(out.is_error),
            call["isError"],
            "{name} {}",
            call["args"]
        );
        // A Login's secrets are handed out by no tool (obf-1195).
        for secret in ["Tiger-Lily-58", "OTTERSECRET", "PASSKEYSECRET"] {
            assert!(
                !said.join("\n").contains(secret),
                "{name} {} {secret}",
                call["args"]
            );
        }
        // No entry of a Tally Hidden from AI is read (obf-1225).
        if name == "read_tally_entries" {
            assert!(!said.join("\n").contains("81.5"), "{}", call["args"]);
        }
        // Nor anything of an Account Hidden from AI (obf-1245).
        assert!(
            !said.join("\n").contains("Yen savings"),
            "{name} {}",
            call["args"]
        );
        // Ask's list_notes hands out titles, never a text, nor what is
        // Hidden from AI (obf-1224).
        if name == "list_notes" {
            for text in [
                "blue folder",
                "kiwi-42",
                "Mornings in the park",
                "Rent is due",
                "desk drawer",
                "Kidney",
            ] {
                assert!(
                    !said.join("\n").contains(text),
                    "{name} {} {text}",
                    call["args"]
                );
            }
        }
    }
    // The user guide in the language of the app (obf-1223).
    let guide = fixture["guide"].as_array().ok_or("guide")?;
    assert!(guide.len() >= 10);
    for call in guide {
        let language = text(&call["language"])?;
        let out = store.read_tool_in("read_guide", &call["args"], &berlin, &language);
        let said: Vec<&str> = out
            .content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect();
        assert_eq!(
            said.join("\n"),
            text(&call["output"])?,
            "{language} {}",
            call["args"]
        );
        assert_eq!(
            json!(out.is_error),
            call["isError"],
            "{language} {}",
            call["args"]
        );
    }
    // A box's section of the compendium, long ones cut (obf-1336).
    let compendium = fixture["compendium"].as_array().ok_or("compendium")?;
    assert!(compendium.len() >= 10);
    for call in compendium {
        let language = text(&call["language"])?;
        let out = store.read_tool_in("read_compendium", &call["args"], &berlin, &language);
        let said: Vec<&str> = out
            .content
            .iter()
            .filter_map(|c| match c {
                ToolContent::Text(t) => Some(t.as_str()),
                ToolContent::Jpeg(_) => None,
            })
            .collect();
        assert_eq!(
            said.join("\n"),
            text(&call["output"])?,
            "{language} {}",
            call["args"]
        );
        assert_eq!(
            json!(out.is_error),
            call["isError"],
            "{language} {}",
            call["args"]
        );
    }
    // Both languages' cuts are among them, the English one for French.
    for cut in [
        "/de/compendium/capture-and-sort.html#",
        "/en/compendium/formatted-text",
    ] {
        assert!(
            compendium
                .iter()
                .any(|c| c["output"].as_str().unwrap_or_default().contains(cut)),
            "{cut}"
        );
    }
    Ok(())
}

#[test]
fn files_and_values_of_a_later_version_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::Error;
    use oldbrainfix_core::backup::{Problem, read_header};
    use oldbrainfix_core::folder::later_file;
    use oldbrainfix_core::sent::OpenError;
    use oldbrainfix_core::store::later_setting;
    let fixture = read_json(&fixtures().join("later_formats.json"))?;
    let store = Store::in_memory(Box::new(Utc::now), || Ok(writer_key()))?;
    for (file, opens) in fixture["sentItems"].as_object().ok_or("sentItems")? {
        let got = match store.open_sent_item(file.as_bytes())? {
            Ok(_) => "opened",
            Err(OpenError::NeedsUpdate) => "needsUpdate",
            Err(OpenError::NotASentItem) => "notASentItem",
            Err(OpenError::NotForUs) => "notForUs",
            Err(other) => return Err(format!("{file}: {other:?}").into()),
        };
        assert_eq!(Some(got), opens.as_str(), "{file}");
    }
    let dir = tempfile::tempdir()?;
    for (n, (line, reads)) in fixture["backupHeaders"]
        .as_object()
        .ok_or("backupHeaders")?
        .iter()
        .enumerate()
    {
        let path = dir.path().join(format!("later{n}.obfbackup"));
        std::fs::write(&path, format!("{line}\n"))?;
        let got = match read_header(&path) {
            Ok(Some(_)) => "header",
            Ok(None) => "none",
            Err(Error::Backup(Problem::NeedsUpdate)) => "needsUpdate",
            Err(e) => return Err(format!("{line}: {e}").into()),
        };
        assert_eq!(Some(got), reads.as_str(), "{line}");
    }
    for (plain, later) in fixture["folderFiles"].as_object().ok_or("folderFiles")? {
        assert_eq!(
            Some(later_file(plain.as_bytes())),
            later.as_bool(),
            "{plain}"
        );
    }
    for (value, later) in fixture["settings"].as_object().ok_or("settings")? {
        assert_eq!(Some(later_setting(value)), later.as_bool(), "{value}");
    }
    Ok(())
}

#[test]
fn key_records_travel_as_the_dart_core_writes_them() -> TestResult {
    use oldbrainfix_core::KeyRecord;
    let fixture = read_json(&fixtures().join("keys.json"))?;
    let record = KeyRecord::make(&writer_key());
    assert_eq!(record.to_json(), fixture["record"]);
    assert!(KeyRecord::from_json(&fixture["record"]).is_some_and(|r| r.valid()));
    assert!(KeyRecord::from_json(&fixture["claimed"]).is_some_and(|r| !r.valid()));
    Ok(())
}

/// The joiner's key: seed bytes 33 to 64.
fn joiner_key() -> SigningKey {
    let mut seed = [0u8; 32];
    for (i, b) in seed.iter_mut().enumerate() {
        *b = i as u8 + 33;
    }
    SigningKey::from_seed(seed)
}

/// One Device of the sync fixture: its log, the keys it holds and its
/// blobs, the clock held at `now`.
fn sync_device(
    name: &str,
    key: fn() -> SigningKey,
    now: &str,
) -> Result<Store, Box<dyn std::error::Error>> {
    fixture_device("sync", name, key, now)
}

/// One Device of a two-Device fixture under `scenario`.
fn fixture_device(
    scenario: &str,
    name: &str,
    key: fn() -> SigningKey,
    now: &str,
) -> Result<Store, Box<dyn std::error::Error>> {
    let dir = fixtures().join(scenario);
    let now = parse_time(now)?;
    let store = Store::in_memory(Box::new(move || now), move || Ok(key()))?;
    store.set_local_setting("author", "Ada")?;
    let text = std::fs::read_to_string(dir.join(format!("{name}.jsonl")))?;
    for line in text.lines().filter(|l| !l.is_empty()) {
        store.insert(&serde_json::from_str(line)?)?;
    }
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings[name].as_array().ok_or("settings")? {
        store.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    for kind in ["photo", "audio"] {
        let sub = if kind == "photo" { "photos" } else { "audio" };
        for (hash, bytes) in files(&dir.join(name).join(sub))? {
            assert!(store.put_blob(kind, &hash, &bytes)?, "{name} {hash}");
        }
    }
    Ok(store)
}

#[test]
fn a_sync_session_goes_as_the_dart_core_runs_it() -> TestResult {
    use oldbrainfix_core::lan::{answer_sync_with, apply_answer, sync_request};
    let dir = fixtures().join("sync");
    let mut expected = read_json(&dir.join("expected.json"))?;
    let now = expected["now"].as_str().ok_or("now")?.to_string();
    let host = sync_device("host", writer_key, &now)?;
    let joiner = sync_device("joiner", joiner_key, &now)?;
    let vector: std::collections::HashMap<String, i64> =
        serde_json::from_value(read_json(&dir.join("vector.json"))?)?;
    assert_eq!(serde_json::to_value(host.version_vector()?)?, json!(vector));

    // The joiner asks as the phone asks.
    let request = read_json(&dir.join("request.json"))?;
    assert_eq!(
        sync_request(&joiner, &vector, "Phone", &host.device_id()?, "246810")?,
        request
    );

    // The host answers as the Dart core answers, and keeps the
    // certificate the joiner proved it hosts with.
    let (answer, session) =
        answer_sync_with(&host, &request, "Desk", None, "246810")?.ok_or("an answer")?;
    assert_eq!(answer, read_json(&dir.join("answer.json"))?);
    assert_eq!(session.name, "Phone");
    let identity = joiner
        .held_tls_identity()?
        .ok_or("the joiner's certificate")?;
    assert_eq!(
        session.fingerprint,
        Some(hex::encode(&identity.fingerprint))
    );
    assert!(session.moment.is_some());
    assert_eq!(session.report.refused_count(), 0);

    // Both end up reading the same, with the kept Profile's backup key.
    let back = apply_answer(&joiner, &answer)?;
    // The joiner, still with the defaults, took the host's Profile over.
    let profiles = read_json(&dir.join("profile.json"))?;
    assert_eq!(profile_settings(&host)?, profiles["host"]);
    assert_eq!(profile_settings(&joiner)?, profiles["joiner"]);
    assert_eq!(back.profile.name(), "adopted");
    assert_eq!(back.name, "Desk");
    let held = read_json(&dir.join("backup_keys.json"))?;
    for (side, store) in [("host", &host), ("joiner", &joiner)] {
        assert_eq!(backup_settings(store)?, held[side], "{side}");
    }
    assert_eq!(host.recovery_code()?, joiner.recovery_code()?);
    assert!(!back.applied.is_empty());
    if let Some(map) = expected.as_object_mut() {
        map.remove("device");
    }
    for (side, store) in [("host", &host), ("joiner", &joiner)] {
        let mut actual = read(store)?;
        if let Some(map) = actual.as_object_mut() {
            map.remove("device");
        }
        assert_eq!(actual, expected, "{side}");
    }
    Ok(())
}

/// A client that checks the certificate as browsers do, with `cert` its
/// only root: what it accepts, webpki parsed and ring verified.
fn strict_get(port: u16, cert: Vec<u8>, pin: &str) -> Result<String, String> {
    use std::io::{Read, Write};
    use std::sync::Arc;
    let fail = |e: &dyn std::fmt::Display| e.to_string();
    let mut roots = rustls::RootCertStore::empty();
    roots
        .add(rustls::pki_types::CertificateDer::from(cert))
        .map_err(|e| fail(&e))?;
    #[expect(deprecated, reason = "the provider the LAN's server uses, as before")]
    let provider = Arc::new(rustls::crypto::ring::default_provider());
    let config = rustls::ClientConfig::builder_with_provider(provider)
        .with_safe_default_protocol_versions()
        .map_err(|e| fail(&e))?
        .with_root_certificates(roots)
        .with_no_client_auth();
    let name = rustls::pki_types::ServerName::try_from("oldbrainfix").map_err(|e| fail(&e))?;
    let conn = rustls::ClientConnection::new(Arc::new(config), name).map_err(|e| fail(&e))?;
    let sock = std::net::TcpStream::connect(("127.0.0.1", port)).map_err(|e| fail(&e))?;
    let mut tls = rustls::StreamOwned::new(conn, sock);
    use oldbrainfix_core::lan::{FORMAT_HEADER, OWN_FORMATS};
    write!(
        tls,
        "GET /vector HTTP/1.1\r\nHost: oldbrainfix\r\nX-Oldbrainfix-Pin: {pin}\r\n{FORMAT_HEADER}: {}\r\nContent-Length: 0\r\n\r\n",
        OWN_FORMATS.encode()
    )
    .map_err(|e| fail(&e))?;
    let mut text = String::new();
    // The host closes the connection after its answer.
    match tls.read_to_string(&mut text) {
        Ok(_) => Ok(text),
        Err(e) if !text.is_empty() => Ok(format!("{text}\n({e})")),
        Err(e) => Err(fail(&e)),
    }
}

#[test]
fn a_certificate_the_dart_core_made_serves_and_verifies_here() -> TestResult {
    use oldbrainfix_core::lan::Host;
    use std::net::{IpAddr, Ipv4Addr};
    let dir = fixtures().join("sync");
    let expected = read_json(&dir.join("expected.json"))?;
    let joiner = sync_device("joiner", joiner_key, expected["now"].as_str().ok_or("now")?)?;
    let identity = joiner
        .held_tls_identity()?
        .ok_or("the Dart core's certificate")?;
    assert_eq!(joiner.tls_identity()?, identity, "kept, not made anew");
    let request = read_json(&dir.join("request.json"))?;
    assert_eq!(
        request["fingerprint"],
        json!(hex::encode(&identity.fingerprint))
    );
    // Served here with its PKCS#8 key, ring signs the handshake; a client
    // taking the certificate as its root checks it whole.
    let host = Host::start(&identity, "246810", Some(IpAddr::V4(Ipv4Addr::LOCALHOST)))?;
    let port = host.port();
    let cert = identity.cert_der.clone();
    let client = std::thread::spawn(move || strict_get(port, cert, "246810"));
    let asked = host
        .wait_request(std::time::Duration::from_secs(30))
        .ok_or("no request came")?;
    let (response, _) = joiner.serve(&asked, "Phone")?;
    asked.reply(response);
    let text = client.join().map_err(|_| "the client")??;
    assert!(text.starts_with("HTTP/1.1 200"), "{text}");
    assert!(text.contains(&joiner.device_id()?), "{text}");
    Ok(())
}

#[test]
fn conflicts_are_found_and_picked_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::lan::{answer_sync, apply_answer, sync_request};
    let dir = fixtures().join("conflicts");
    let expected = read_json(&dir.join("expected.json"))?;
    let now = expected["now"].as_str().ok_or("now")?.to_string();
    let host = fixture_device("conflicts", "host", writer_key, &now)?;
    let joiner = fixture_device("conflicts", "joiner", joiner_key, &now)?;
    let vector: std::collections::HashMap<String, i64> =
        serde_json::from_value(read_json(&dir.join("vector.json"))?)?;
    let request = read_json(&dir.join("request.json"))?;
    assert_eq!(sync_request(&joiner, &vector, "Phone", "", "")?, request);

    // Both sides find the same Conflicts at import, and nothing is
    // written for them.
    let (answer, session) = answer_sync(&host, &request, "Desk")?.ok_or("an answer")?;
    assert_eq!(answer, read_json(&dir.join("answer.json"))?);
    let back = apply_answer(&joiner, &answer)?;
    let found = &expected["conflicts"];
    assert_eq!(&conflicts_json(&session.conflicts), found);
    assert_eq!(&conflicts_json(&back.conflicts), found);
    assert_eq!(&conflicts_json(&host.conflicts()?), found);
    assert_eq!(&conflicts_json(&joiner.conflicts()?), found);

    // The host picks as the Dart core picked, to the same entries.
    let mark = host.current_seq()?;
    for pick in expected["picks"].as_array().ok_or("picks")? {
        let entity = pick[0].as_str().ok_or("entity")?;
        let unit = pick[1].as_str().ok_or("unit")?;
        let index = pick[2].as_u64().ok_or("index")? as usize;
        let conflict = host.conflict_on(entity, unit)?.ok_or("a conflict")?;
        host.resolve_conflict(&conflict, &conflict.versions[index])?;
    }
    let ours: Vec<String> = host
        .entries_after(mark)?
        .iter()
        .map(|e| serde_json::to_string(&e.wire()))
        .collect::<Result<_, _>>()?;
    let text = std::fs::read_to_string(dir.join("picks.jsonl"))?;
    let theirs: Vec<&str> = text.lines().filter(|l| !l.is_empty()).collect();
    assert_eq!(ours, theirs);
    assert!(host.conflicts()?.is_empty());

    // A second session carries the picks over: nothing open on either.
    let request = sync_request(&joiner, &host.version_vector()?, "Phone", "", "")?;
    let (answer, _) = answer_sync(&host, &request, "Desk")?.ok_or("an answer")?;
    let back = apply_answer(&joiner, &answer)?;
    assert!(back.conflicts.is_empty());
    let mut after = expected["after"].clone();
    if let Some(map) = after.as_object_mut() {
        map.remove("device");
    }
    for (side, store) in [("host", &host), ("joiner", &joiner)] {
        let mut actual = read(store)?;
        if let Some(map) = actual.as_object_mut() {
            map.remove("device");
        }
        assert_eq!(actual, after, "{side}");
        // The renamed Line kept the version picked, and the later check
        // or uncheck of each Line stays.
        let mut found = Vec::new();
        for id in store.entities_of_type("note")? {
            if let Some(list) = Checklists::new(store).by_note(&id)? {
                found.push(checklist_json(&list));
            }
        }
        assert_eq!(found, [expected["checklist"].clone()], "{side}");
    }
    Ok(())
}

// --------------------------------------------------------- Folder sync

#[test]
fn messages_seal_key_ids_and_blob_names_come_out_as_the_dart_core_has_them() -> TestResult {
    use oldbrainfix_core::keys::{area_key_id, blob_name, seal, unseal};
    let fixture = read_json(&fixtures().join("crypto.json"))?;
    for case in fixture["sealed"].as_array().ok_or("sealed")? {
        let key: [u8; 32] = hex::decode(case["key"].as_str().ok_or("key")?)?
            .try_into()
            .map_err(|_| "a 32-byte key")?;
        let nonce: [u8; 24] = hex::decode(case["nonce"].as_str().ok_or("nonce")?)?
            .try_into()
            .map_err(|_| "a 24-byte nonce")?;
        let aad = case["aad"].as_str().ok_or("aad")?;
        let plain = case["plain"].as_str().ok_or("plain")?;
        let sealed = hex::decode(case["sealed"].as_str().ok_or("sealed")?)?;
        assert_eq!(seal(&key, plain.as_bytes(), aad, &nonce)?, sealed, "{aad}");
        assert_eq!(
            unseal(&key, &sealed, aad).as_deref(),
            Some(plain.as_bytes())
        );
    }
    let id = &fixture["keyId"];
    assert_eq!(
        area_key_id(&hex::decode(id["key"].as_str().ok_or("key")?)?),
        id["id"].as_str().ok_or("id")?
    );
    let name = &fixture["blobName"];
    assert_eq!(
        blob_name(
            &hex::decode(name["key"].as_str().ok_or("key")?)?,
            name["ref"].as_str().ok_or("ref")?
        ),
        name["name"].as_str().ok_or("name")?
    );
    Ok(())
}

/// Copies the folder the Dart core wrote into `to`, file for file.
fn copy_folder(from: &Path, to: &Path) -> TestResult {
    std::fs::create_dir_all(to)?;
    for entry in std::fs::read_dir(from)? {
        let entry = entry?;
        let path = entry.path();
        if path.is_dir() {
            copy_folder(&path, &to.join(entry.file_name()))?;
        } else {
            std::fs::copy(&path, to.join(entry.file_name()))?;
        }
    }
    Ok(())
}

/// Every file under `dir` with its bytes, by path.
fn tree(dir: &Path) -> Result<Vec<Named>, Box<dyn std::error::Error>> {
    let mut out = Vec::new();
    for entry in std::fs::read_dir(dir)? {
        let path = entry?.path();
        if path.is_dir() {
            let name = path.file_name().map(|n| n.to_string_lossy().into_owned());
            for (sub, bytes) in tree(&path)? {
                out.push((format!("{}/{sub}", name.clone().unwrap_or_default()), bytes));
            }
        } else {
            let name = path.file_name().map(|n| n.to_string_lossy().into_owned());
            out.push((name.unwrap_or_default(), std::fs::read(&path)?));
        }
    }
    out.sort();
    Ok(out)
}

/// The nonces the generator counted from 1001 on.
fn counted_nonces() -> impl FnMut() -> oldbrainfix_core::Result<[u8; 24]> {
    counted_nonces_after(1000)
}

/// The nonces the generator counted from `start` + 1 on.
fn counted_nonces_after(start: u64) -> impl FnMut() -> oldbrainfix_core::Result<[u8; 24]> {
    let mut n: u64 = start;
    move || {
        n += 1;
        Ok(std::array::from_fn(|i| ((n * 37 + i as u64) & 0xff) as u8))
    }
}

#[test]
fn the_folder_the_dart_core_wrote_is_read_here_and_written_the_same() -> TestResult {
    use oldbrainfix_core::folder::{LocalFolder, ROOT, folder_sync, random_nonce};
    let dir = fixtures().join("folder");
    let expected = read_json(&dir.join("expected.json"))?;
    let mut read_back = expected["read"].clone();
    let now = read_back["now"].as_str().ok_or("now")?.to_string();

    // The joiner holds the keys handed over at Pairing and reads what the
    // host put in the folder.
    let joiner = fixture_device("folder", "joiner", joiner_key, &now)?;
    let work = tempfile::tempdir()?;
    copy_folder(&dir.join(ROOT), &work.path().join(ROOT))?;
    let result = folder_sync(
        &joiner,
        &mut LocalFolder::new(work.path()),
        &mut random_nonce,
    )?;
    assert_eq!(
        result.applied.len() as u64,
        expected["applied"].as_u64().ok_or("applied")?
    );
    assert_eq!(
        result.blobs_in as u64,
        expected["blobsIn"].as_u64().ok_or("blobsIn")?
    );
    assert_eq!(result.unreadable, 0);
    assert_eq!(result.report.refused_count(), 0);
    // The backup key came in the host's keys file.
    assert_eq!(backup_settings(&joiner)?, expected["backupKey"]);
    // So did the host's Profile, renamed since they met.
    assert!(result.profile_changed);
    assert_eq!(
        profile_settings(&joiner)?,
        read_json(&dir.join("profile.json"))?["joiner"]
    );
    let mut actual = read(&joiner)?;
    if let Some(map) = actual.as_object_mut() {
        map.remove("device");
    }
    if let Some(map) = read_back.as_object_mut() {
        map.remove("device");
    }
    assert_eq!(actual, read_back);

    // The host writes the very same folder here, nonce for nonce.
    let host = fixture_device("folder", "host", writer_key, &now)?;
    let ours = tempfile::tempdir()?;
    let mut nonces = counted_nonces();
    let wrote = folder_sync(&host, &mut LocalFolder::new(ours.path()), &mut nonces)?;
    assert_eq!(
        wrote.entries_out as u64,
        expected["entriesOut"].as_u64().ok_or("entriesOut")?
    );
    assert_eq!(
        wrote.blobs_out as u64,
        expected["blobsOut"].as_u64().ok_or("blobsOut")?
    );
    let theirs = tree(&dir.join(ROOT))?;
    let mine = tree(&ours.path().join(ROOT))?;
    assert_eq!(
        mine.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>(),
        theirs.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>()
    );
    for ((name, a), (_, b)) in mine.iter().zip(&theirs) {
        assert!(a == b, "{name} differs");
    }
    Ok(())
}

// ------------------------------------------------------------- Bundles

/// The files inside the zip at `path` with their bytes, by name.
fn zip_files(path: &Path) -> Result<Vec<Named>, Box<dyn std::error::Error>> {
    use std::io::Read;
    let mut archive = zip::ZipArchive::new(std::fs::File::open(path)?)?;
    let mut out = Vec::new();
    for i in 0..archive.len() {
        let mut file = archive.by_index(i)?;
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)?;
        out.push((file.name()?.into_owned(), bytes));
    }
    out.sort();
    Ok(out)
}

/// The zip containers differ (each core's zip library writes its own
/// headers); the files inside are compared byte for byte.
#[test]
fn the_bundle_the_dart_core_wrote_is_read_here_and_written_the_same() -> TestResult {
    use oldbrainfix_core::bundle::{import_bundle, write_bundle};
    let dir = fixtures().join("bundle");
    let expected = read_json(&dir.join("expected.json"))?;
    let mut read_back = expected["read"].clone();
    let now = read_back["now"].as_str().ok_or("now")?.to_string();
    let theirs = dir.join("host.obfsync");

    let joiner = fixture_device("bundle", "joiner", joiner_key, &now)?;
    let host = fixture_device("bundle", "host", writer_key, &now)?;
    let got = import_bundle(&joiner, &theirs)?;
    assert_eq!(
        got.applied.len() as u64,
        expected["applied"].as_u64().ok_or("applied")?
    );
    assert_eq!(
        got.blobs_in as u64,
        expected["blobsIn"].as_u64().ok_or("blobsIn")?
    );
    assert_eq!(got.unreadable, 0);
    assert_eq!(got.report.refused_count(), 0);
    assert_eq!(got.from, host.device_id()?);
    // Both Profiles named by the user: "Which one is you?" waits.
    assert!(got.profile_changed);
    assert_eq!(
        profile_settings(&joiner)?,
        read_json(&dir.join("profile.json"))?["joiner"]
    );
    assert_eq!(
        joiner
            .local_setting(&format!("held:{}", host.device_id()?))?
            .as_deref(),
        expected["held"].as_str()
    );
    let mut actual = read(&joiner)?;
    if let Some(map) = actual.as_object_mut() {
        map.remove("device");
    }
    if let Some(map) = read_back.as_object_mut() {
        map.remove("device");
    }
    assert_eq!(actual, read_back);

    // The host writes the very same files for the joiner, nonce for nonce.
    let ours = tempfile::tempdir()?;
    let path = ours.path().join("host.obfsync");
    let mut nonces = counted_nonces_after(2000);
    let (entries, blobs) =
        write_bundle(&host, &path, Some(&joiner.device_id()?), &mut nonces)?.ok_or("a bundle")?;
    assert_eq!(
        entries as u64,
        expected["entries"].as_u64().ok_or("entries")?
    );
    assert_eq!(blobs as u64, expected["blobs"].as_u64().ok_or("blobs")?);
    let theirs = zip_files(&theirs)?;
    let mine = zip_files(&path)?;
    assert_eq!(
        mine.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>(),
        theirs.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>()
    );
    for ((name, a), (_, b)) in mine.iter().zip(&theirs) {
        assert!(a == b, "{name} differs");
    }
    Ok(())
}

// -------------------------------------------------------- Shared Areas

/// A clock held where a test puts it.
fn held_clock(
    at: &str,
) -> Result<std::sync::Arc<parking_lot::Mutex<DateTime<Utc>>>, Box<dyn std::error::Error>> {
    Ok(std::sync::Arc::new(parking_lot::Mutex::new(parse_time(
        at,
    )?)))
}

/// One Device of the `shared` fixture: the log `file`, the keys its side
/// of `settings.json` holds, on the held `clock`.
fn shared_device(
    file: &str,
    side: &str,
    key: fn() -> SigningKey,
    clock: &std::sync::Arc<parking_lot::Mutex<DateTime<Utc>>>,
) -> Result<Store, Box<dyn std::error::Error>> {
    let dir = fixtures().join("shared");
    let held = clock.clone();
    let store = Store::in_memory(Box::new(move || *held.lock()), move || Ok(key()))?;
    store.set_local_setting("author", "Ada")?;
    insert_lines(&store, &dir.join(file))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings[side].as_array().ok_or("settings")? {
        store.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    Ok(store)
}

fn insert_lines(store: &Store, path: &Path) -> TestResult {
    let text = std::fs::read_to_string(path)?;
    for line in text.lines().filter(|l| !l.is_empty()) {
        store.insert(&serde_json::from_str(line)?)?;
    }
    Ok(())
}

/// The entries `store` wrote after `mark`, as lines of the log files.
fn lines_after(store: &Store, mark: i64) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    Ok(store
        .entries_after(mark)?
        .iter()
        .map(|e| serde_json::to_string(&e.wire()))
        .collect::<Result<_, _>>()?)
}

fn lines_of(path: &Path) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    Ok(std::fs::read_to_string(path)?
        .lines()
        .filter(|l| !l.is_empty())
        .map(str::to_string)
        .collect())
}

/// What the roles of `area` come to on `store`, in the shape of the
/// generator's `_roles`.
fn roles_json(
    store: &Store,
    area: &str,
    ids: &[String],
) -> Result<Value, Box<dyn std::error::Error>> {
    let mut may = serde_json::Map::new();
    let mut authors = serde_json::Map::new();
    for id in ids {
        may.insert(id.clone(), json!(store.may_change(id)?));
        authors.insert(id.clone(), json!(store.author_of(id)?.map(|p| p.id)));
    }
    let mut people = Vec::new();
    for p in store.people(area)? {
        people.push(json!({
            "id": p.id,
            "name": store.person_shown(&p.id)?.name,
            "role": p.role.map(|r| r.name()),
            "devices": p.devices,
        }));
    }
    let mut ignored: Vec<String> = store.judged()?.ignored.iter().cloned().collect();
    ignored.sort();
    let mut routines = Vec::new();
    let mut ids_of = store.entities_of_type("routine")?;
    ids_of.sort();
    for id in ids_of {
        if let Some(r) = Routines::new(store).by_id(&id)? {
            routines.push(routine_json(&r));
        }
    }
    Ok(json!({
        "access": store.access_in(area, None)?.name(),
        "shared": store.is_shared(area)?,
        "people": people,
        "authors": authors,
        "mayChange": may,
        "mayManage": store.may_manage(Some(area))?,
        "ignored": ignored,
        "routines": routines,
    }))
}

/// The Profiles of other people `store` keeps, signed as received, as
/// the generator's `_people`.
fn people_json(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let mut out = serde_json::Map::new();
    for (key, value) in store.local_settings_with_prefix("person:")? {
        let held: Value = serde_json::from_str(&value)?;
        out.insert(key, held["profile"].clone());
    }
    Ok(Value::Object(out))
}

fn without_device(mut value: Value) -> Value {
    if let Some(map) = value.as_object_mut() {
        map.remove("device");
    }
    value
}

#[test]
fn a_shared_area_goes_as_the_dart_core_runs_it() -> TestResult {
    use oldbrainfix_core::lan::{
        Joining, answer_sync, answer_sync_inviting, apply_answer_as, sync_request, sync_request_as,
    };
    use oldbrainfix_core::{AreaRole, Invite, OwnProfile, PairedDevice};
    let dir = fixtures().join("shared");
    let expected = read_json(&dir.join("expected.json"))?;
    let at = |key: &str| -> Result<DateTime<Utc>, Box<dyn std::error::Error>> {
        Ok(parse_time(expected[key].as_str().ok_or("a time")?)?)
    };
    let clock = held_clock(expected["shareAt"].as_str().ok_or("shareAt")?)?;
    let mut ann = shared_device("before.jsonl", "host", writer_key, &clock)?;
    let ids = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(
        expected["ids"].as_u64().ok_or("ids")?,
    ));
    ann.set_id_maker(Box::new(move || {
        let n = ids.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
        Ok(format!("{n:032x}"))
    }));

    // Sharing the starter Household moves it and makes Ann its Manager,
    // to the same entries.
    let mark = ann.current_seq()?;
    let area = ann.share(&oldbrainfix_core::places::starter_id("area", "household"))?;
    assert_eq!(area, expected["area"].as_str().ok_or("area")?);
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("share.jsonl"))?
    );
    for pair in expected["keysAfterShare"].as_array().ok_or("keys")? {
        ann.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }

    // The invite session: Ben sends nothing of his own, Ann only the Area.
    *clock.lock() = at("sessionAt")?;
    let ben = shared_device("joiner.jsonl", "joiner", joiner_key, &clock)?;
    let ann_id = ann.device_id()?;
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann_id,
        "246810",
        Joining::Invited,
    )?;
    assert_eq!(request, read_json(&dir.join("request.json"))?);
    let invite = Invite {
        area: area.clone(),
        role: AreaRole::Member,
    };
    let (answer, session) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    assert_eq!(answer, read_json(&dir.join("answer.json"))?);
    assert_eq!(session.shared_area.as_deref(), Some(area.as_str()));
    let back = apply_answer_as(&ben, &answer, true, None)?;
    assert_eq!(back.shared_area.as_deref(), Some(area.as_str()));
    // A plain joiner is not answered by a host that invites.
    let plain = sync_request(&ben, &ann.version_vector()?, "Phone", &ann_id, "")?;
    assert!(answer_sync_inviting(&ann, &plain, "Desk", Some(&invite))?.is_none());
    let now = at("sessionAt")?;
    for (store, peer, name) in [
        (&ann, ben.device_id()?, "Phone"),
        (&ben, ann_id.clone(), "Desk"),
    ] {
        store.remember_device(&PairedDevice {
            id: peer,
            name: name.into(),
            fingerprint: String::new(),
            host: None,
            port: None,
            last_sync: now,
            shared: true,
        })?;
    }
    let after_invite = &expected["afterInvite"];
    assert_eq!(without_device(read(&ann)?), after_invite["host"]);
    assert_eq!(without_device(read(&ben)?), after_invite["joiner"]);
    assert_eq!(people_json(&ann)?, after_invite["hostPeople"]);
    assert_eq!(people_json(&ben)?, after_invite["joinerPeople"]);

    // Ann gives Ben a name and picture for herself alone: the same
    // entries, every view shows them, and they never reach Ben.
    *clock.lock() = at("overrideAt")?;
    let overridden = &expected["override"];
    let ben_id = overridden["person"].as_str().ok_or("person")?;
    let mark = ann.current_seq()?;
    ann.set_override_name(ben_id, "Benny")?;
    ann.set_override_picture(ben_id, Some(&std::fs::read(dir.join("override.jpg"))?))?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("override.jsonl"))?
    );
    assert_eq!(json!(ann.person_shown(ben_id)?.name), overridden["shown"]);
    assert_eq!(json!(ann.person_theirs(ben_id)?.name), overridden["theirs"]);

    // Ann makes a Checklist in the Area and takes it off her own Agenda:
    // the same entries, kept like an Override.
    *clock.lock() = at("agendaAt")?;
    let agenda_ids = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(
        expected["agendaIds"].as_u64().ok_or("agendaIds")?,
    ));
    ann.set_id_maker(Box::new(move || {
        let n = agenda_ids.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
        Ok(format!("{n:032x}"))
    }));
    let mark = ann.current_seq()?;
    let trip = Notes::new(&ann)
        .capture("Trip\nTent\nTorch", Some(&area), None)?
        .id;
    assert_eq!(trip, expected["agendaNote"].as_str().ok_or("agendaNote")?);
    Checklists::new(&ann).make(&trip)?;
    Checklists::new(&ann).set_on_agenda(&trip, ListOnAgenda::Off)?;
    let groceries = Notes::new(&ann)
        .capture("Groceries\nMilk\nEggs", Some(&area), None)?
        .id;
    assert_eq!(
        groceries,
        expected["agendaShopping"]
            .as_str()
            .ok_or("agendaShopping")?
    );
    ShoppingLists::new(&ann).make(&groceries)?;
    ShoppingLists::new(&ann).set_on_agenda(&groceries, ShoppingOnAgenda::Lines)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("agenda.jsonl"))?
    );

    // Ann renames herself and syncs through a shared folder: the
    // Household's Profiles go sealed under its key, as the Dart core
    // sealed them, and Ben reads hers.
    *clock.lock() = at("folderAt")?;
    OwnProfile::new(&ann).rename("Ann Lovelace")?;
    let mut folder = oldbrainfix_core::folder::MemoryFolder::default();
    let mut nonces = counted_nonces_after(2000);
    oldbrainfix_core::folder::folder_sync(&ann, &mut folder, &mut nonces)?;
    let after_folder = &expected["afterFolder"];
    let file = after_folder["profilesFile"].as_str().ok_or("a file")?;
    assert_eq!(
        oldbrainfix_core::folder::SyncFolder::read(&folder, "keys", file)?,
        Some(std::fs::read(dir.join(file))?)
    );
    let taken = oldbrainfix_core::folder::folder_sync(
        &ben,
        &mut folder,
        &mut oldbrainfix_core::folder::random_nonce,
    )?;
    assert!(taken.profile_changed);
    assert_eq!(people_json(&ben)?, after_folder["joinerPeople"]);

    // Ann removes the place and the calendar event from her Note in the
    // Area and edits her Amend of a private Note: the same entries. Ben, a
    // Member, may not remove its Bluetooth device nor edit Ann's Amend in
    // the Area, and writes nothing when he tries.
    *clock.lock() = at("capturedAt")?;
    let toner = expected["capturedNote"].as_str().ok_or("capturedNote")?;
    let hot = expected["editedSection"].as_str().ok_or("editedSection")?;
    let litres = expected["refusedSection"]
        .as_str()
        .ok_or("refusedSection")?;
    let mark = ann.current_seq()?;
    Notes::new(&ann).remove_captured(toner, CapturedDetail::Place)?;
    Notes::new(&ann).remove_captured(toner, CapturedDetail::Event)?;
    Notes::new(&ann).edit_section(hot, "The hot one, it drips")?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("captured.jsonl"))?
    );
    let mark = ben.current_seq()?;
    assert!(!Notes::new(&ben).may_remove_captured(toner, CapturedDetail::Device)?);
    assert!(
        Notes::new(&ben)
            .remove_captured(toner, CapturedDetail::Device)
            .is_err()
    );
    assert!(Notes::new(&ben).section_by_id(litres)?.is_some());
    assert!(!Notes::new(&ben).may_edit_section(litres)?);
    assert!(Notes::new(&ben).edit_section(litres, "Ten litres").is_err());
    assert_eq!(ben.current_seq()?, mark);

    // What Ben wrote, allowed and not, and Ann filing a Note in; then a
    // paired session: only the Area goes, the filed Note whole.
    insert_lines(&ben, &dir.join("member.jsonl"))?;
    insert_lines(&ann, &dir.join("owner.jsonl"))?;
    *clock.lock() = at("syncAt")?;
    let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann_id, "")?;
    assert_eq!(request, read_json(&dir.join("request2.json"))?);
    let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    assert_eq!(answer, read_json(&dir.join("answer2.json"))?);
    apply_answer_as(&ben, &answer, true, None)?;
    assert!(
        ben.all_entries()?
            .iter()
            .all(|e| !e.entity.starts_with(oldbrainfix_core::overrides::PREFIX)),
        "Ann's Override reached Ben"
    );
    let ben_device = ben.device_id()?;
    let choices = |store: &Store| -> Result<Vec<String>, Box<dyn std::error::Error>> {
        Ok(store
            .all_entries()?
            .into_iter()
            .filter(|e| {
                e.entity
                    .starts_with(oldbrainfix_core::checklists::keys::AGENDA_PREFIX)
            })
            .map(|e| e.device)
            .collect())
    };
    assert!(
        choices(&ben)?.iter().all(|d| *d == ben_device),
        "Ann's Agenda choice reached Ben"
    );
    assert!(
        choices(&ann)?.iter().all(|d| *d != ben_device),
        "Ben's Agenda choice reached Ann"
    );
    let after = &expected["after"];
    let ids: Vec<String> = after["hostRoles"]["mayChange"]
        .as_object()
        .ok_or("mayChange")?
        .keys()
        .cloned()
        .collect();
    assert_eq!(without_device(read(&ann)?), after["host"]);
    assert_eq!(without_device(read(&ben)?), after["joiner"]);
    assert_eq!(roles_json(&ann, &area, &ids)?, after["hostRoles"]);
    assert_eq!(roles_json(&ben, &area, &ids)?, after["joinerRoles"]);
    for (store, key) in [(&ann, "hostAgenda"), (&ben, "joinerAgenda")] {
        let shown: Vec<String> = Checklists::new(store)
            .agenda_rows()?
            .into_iter()
            .map(|r| r.list.note_id)
            .collect();
        assert_eq!(json!(shown), after[key], "{key}");
    }
    let utc = |at: DateTime<Utc>| at.naive_utc();
    for (store, key) in [(&ann, "hostShopping"), (&ben, "joinerShopping")] {
        let rows = ShoppingLists::new(store).agenda_rows(&utc)?;
        assert_eq!(shopping_rows_json(&rows), after[key], "{key}");
    }

    // Ann makes Ben a Manager, then removes him: the same entries, and
    // nothing more goes to him.
    let person = expected["person"].as_str().ok_or("person")?;
    *clock.lock() = at("roleAt")?;
    let mark = ann.current_seq()?;
    ann.set_role(&area, person, AreaRole::Manager)?;
    assert_eq!(lines_after(&ann, mark)?, lines_of(&dir.join("role.jsonl"))?);
    // Ben learns of it and writes as a Manager: that counts now, what he
    // wrote as a Member still not.
    let session = |at: DateTime<Utc>| -> TestResult {
        *clock.lock() = at;
        let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann_id, "")?;
        let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
        apply_answer_as(&ben, &answer, true, None)?;
        Ok(())
    };
    session(at("promoteSyncAt")?)?;
    insert_lines(&ben, &dir.join("manager.jsonl"))?;
    session(at("managerSyncAt")?)?;
    assert_eq!(roles_json(&ann, &area, &ids)?, expected["promoted"]["host"]);
    assert_eq!(
        roles_json(&ben, &area, &ids)?,
        expected["promoted"]["joiner"]
    );
    *clock.lock() = at("removeAt")?;
    let mark = ann.current_seq()?;
    ann.remove_person(&area, person)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("remove.jsonl"))?
    );
    *clock.lock() = at("lastAt")?;
    let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann_id, "")?;
    let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    assert_eq!(answer, read_json(&dir.join("answer3.json"))?);
    assert_eq!(roles_json(&ann, &area, &ids)?, expected["removed"]);
    Ok(())
}

// --------------------------------------------------------------- Blocks

/// What blocking left on `store`, in the shape of the generator's
/// `_blockState`: the entries it holds, the vector it tells, its refusal
/// marks, its Profiles of other people as kept, the people blocked and
/// shown, the photos of `photos` it holds and what it reads.
fn block_state(store: &Store, photos: &[&str]) -> Result<Value, Box<dyn std::error::Error>> {
    let pairs = |prefix: &str| -> Result<Vec<Value>, Box<dyn std::error::Error>> {
        Ok(store
            .local_settings_with_prefix(prefix)?
            .into_iter()
            .map(|(key, value)| json!([key, value]))
            .collect())
    };
    let vector: std::collections::BTreeMap<String, i64> =
        store.version_vector()?.into_iter().collect();
    let blocked: Vec<Value> = store
        .blocked_people()?
        .iter()
        .map(|p| json!({"id": p.id, "name": p.name, "picture": p.picture.is_some()}))
        .collect();
    let shown: Vec<String> = store.people_shown()?.into_iter().map(|p| p.id).collect();
    let held: Vec<&str> = photos
        .iter()
        .filter(|hash| store.photo(hash).is_some())
        .copied()
        .collect();
    Ok(json!({
        "entries": store.all_entries()?.iter().map(|e| e.id()).collect::<Vec<_>>(),
        "vector": vector,
        "refused": pairs("refused:")?,
        "people": pairs("person:")?,
        "blocked": blocked,
        "shown": shown,
        "photos": held,
        "read": without_device(read(store)?),
    }))
}

/// The entries of the log file `path`, as they came.
fn entries_in(path: &Path) -> Result<Vec<WireEntry>, Box<dyn std::error::Error>> {
    let mut out = Vec::new();
    for line in lines_of(path)? {
        out.push(serde_json::from_str(&line)?);
    }
    Ok(out)
}

#[test]
fn blocking_a_person_goes_as_the_dart_core_runs_it() -> TestResult {
    use oldbrainfix_core::{Error, ImportReport};
    let dir = fixtures().join("block");
    let expected = read_json(&dir.join("expected.json"))?;
    let at = |key: &str| -> Result<DateTime<Utc>, Box<dyn std::error::Error>> {
        Ok(parse_time(expected[key].as_str().ok_or("a time")?)?)
    };
    let text = |key: &str| -> Result<&str, Box<dyn std::error::Error>> {
        Ok(expected[key].as_str().ok_or("a text")?)
    };
    let clock = held_clock(text("blockAt")?)?;
    let held = clock.clone();
    let ann = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    insert_lines(&ann, &dir.join("before.jsonl"))?;
    for pair in read_json(&dir.join("settings.json"))?
        .as_array()
        .ok_or("settings")?
    {
        ann.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    let photo = text("photo")?;
    ann.put_blob(
        "photo",
        photo,
        &std::fs::read(dir.join("before/photos").join(photo))?,
    )?;
    let carol = text("carol")?;

    // Carol manages the School: blocking her leaves it, and only so.
    assert_eq!(
        json!(ann.areas_to_leave_for_blocking(carol)?),
        expected["leave"]
    );
    assert!(matches!(
        ann.block_person(carol, false),
        Err(Error::MustLeaveAreas(_))
    ));
    let mark = ann.current_seq()?;
    ann.block_person(carol, true)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("block.jsonl"))?
    );
    assert_eq!(block_state(&ann, &[photo])?, expected["blocked"]);

    // What Carol writes later: her check-off is kept, nothing else.
    *clock.lock() = at("incomingAt")?;
    ann.apply_entries(
        &entries_in(&dir.join("incoming.jsonl"))?,
        &[],
        None,
        &mut ImportReport::default(),
    )?;
    assert_eq!(block_state(&ann, &[photo])?, expected["incoming"]);

    // Unblocked, what was refused is wanted again, and taken in again.
    *clock.lock() = at("unblockAt")?;
    let mark = ann.current_seq()?;
    ann.unblock_person(carol)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("unblock.jsonl"))?
    );
    assert_eq!(block_state(&ann, &[photo])?, expected["unblocked"]);
    // Carol's Device syncs: what they still share comes back, and
    // nothing of hers is waited for any more.
    let refetch = read_json(&dir.join("refetch.json"))?;
    oldbrainfix_core::lan::answer_sync(&ann, &refetch, "Desk")?.ok_or("an answer")?;
    assert_eq!(block_state(&ann, &[photo])?, expected["refetched"]);
    Ok(())
}

// ----------------------------------------------------------- Sent Items

/// Random bytes as the generator's `_counted` hands them out.
fn counted_after(start: u64) -> impl FnMut(usize) -> oldbrainfix_core::Result<Vec<u8>> {
    let mut n: u64 = start;
    move |length| {
        n += 1;
        Ok((0..length as u64)
            .map(|i| ((n * 37 + i) & 0xff) as u8)
            .collect())
    }
}

/// Counted ids from `after` on.
fn counted_ids(store: &mut Store, after: u64) {
    let ids = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(after));
    store.set_id_maker(Box::new(move || {
        let n = ids.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
        Ok(format!("{n:032x}"))
    }));
}

#[test]
fn a_sent_item_goes_as_the_dart_core_sends_and_takes_it() -> TestResult {
    use oldbrainfix_core::sent::{self, OpenError};
    let dir = fixtures().join("sent");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-03T12:00:00.000Z")?;
    let at = |time: &str| -> TestResult {
        *clock.lock() = parse_time(time)?;
        Ok(())
    };
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    for line in lines_of(&dir.join("sender.jsonl"))? {
        ada.insert(&serde_json::from_str(&line)?)?;
    }
    // Her Profile, which every file she sends carries.
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    counted_ids(&mut ada, 0x300);
    let note = ada
        .entities_of_type("note")?
        .into_iter()
        .next()
        .ok_or("note")?;
    let sent_note = note.clone();

    // Sending writes the same entry and the same files, byte for byte.
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(lines_after(&ada, mark)?, lines_of(&dir.join("sent.jsonl"))?);
    let signed = std::fs::read(dir.join("signed.oldbrain"))?;
    let sealed = std::fs::read(dir.join("sealed.oldbrain"))?;
    let key = writer_key();
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == signed);
    let mut to = [0u8; 32];
    to.copy_from_slice(&BASE64.decode(expected["box"].as_str().ok_or("box")?)?);
    assert_eq!(
        joiner_key_record_box()?,
        to,
        "Ben's X25519 key, as the Dart core derives it"
    );
    assert!(sent::encode(&item, &key, &[to], &mut counted_after(4000))? == sealed);

    // Ben reads both the same, and accepting writes the same entries.
    at("2026-01-04T18:00:00.000Z")?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    let plain = ben.open_sent_item(&signed)?.map_err(|_| "signed")?;
    let opened = ben.open_sent_item(&sealed)?.map_err(|_| "sealed")?;
    assert!(!plain.encrypted);
    assert!(opened.encrypted);
    assert_eq!(opened.item, plain.item);
    assert_eq!(
        plain.trust.name(),
        expected["trust"].as_str().ok_or("trust")?
    );
    let got = &plain.item;
    let want = &expected["item"];
    assert_eq!(got.id, want["id"].as_str().ok_or("id")?);
    assert_eq!(got.version, want["version"].as_i64().ok_or("version")?);
    assert_eq!(got.from.device, want["device"].as_str().ok_or("device")?);
    let sender = &expected["sender"];
    assert_eq!(plain.sender.id, sender["id"].as_str().ok_or("id")?);
    assert_eq!(plain.sender.name, sender["name"].as_str().ok_or("name")?);
    assert_eq!(plain.code, sender["code"].as_str().ok_or("code")?);
    assert_eq!(got.text, want["text"].as_str().ok_or("text")?);
    let sections: Vec<Value> = got
        .sections
        .iter()
        .map(|s| json!({"text": s.text, "captured": dart_iso(s.captured)}))
        .collect();
    assert_eq!(json!(sections), want["sections"]);
    let routines: Vec<Value> = got
        .routines
        .iter()
        .map(|r| {
            json!({
                "id": r.id,
                "start": r.schedule.start.to_string(),
                "times": r.schedule.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
                "rule": r.schedule.rule.as_ref().map(Recurrence::format),
            })
        })
        .collect();
    assert_eq!(json!(routines), want["routines"]);
    assert_eq!(got.encode()?, item.encode()?);

    // Ben does not know Ada yet: her item is held unseen until "Show",
    // once for both files, the same pending file byte for byte, and
    // accepted from there (#91).
    let want = &expected["held"];
    counted_ids(&mut ben, 0x3f0);
    at("2026-01-04T17:00:00.000Z")?;
    let Ok(sent::Received::Held(held)) = ben.receive_sent_item(&sealed)? else {
        return Err("Ben did not hold it".into());
    };
    let Ok(sent::Received::Held(again)) = ben.receive_sent_item(&signed)? else {
        return Err("Ben did not hold it again".into());
    };
    assert_eq!(again.id, held.id);
    assert_eq!(held.id, want["id"].as_str().ok_or("id")?);
    assert_eq!(held.sender.name, want["sender"].as_str().ok_or("sender")?);
    assert_eq!(held.sender.picture, None);
    assert_eq!(dart_iso(held.held), want["at"].as_str().ok_or("at")?);
    assert_eq!(
        ben.pending_set(&held.id)?.ok_or("the held set")?.encode()?,
        std::fs::read_to_string(dir.join("held.json"))?
    );
    let shown = ben
        .show_held_sent_item(&held.id)?
        .ok_or("held")?
        .map_err(|_| "shown")?;
    assert_eq!(shown.item.encode()?, plain.item.encode()?);

    at("2026-01-04T18:00:00.000Z")?;
    counted_ids(&mut ben, 0x400);
    let mark = ben.current_seq()?;
    assert_eq!(plain.state.name(), expected["state"]);
    let accepted = ben
        .accept_held_sent_item(&held.id, false)?
        .ok_or("accepted")?;
    assert!(ben.pending_sets()?.is_empty());
    assert_eq!(accepted, expected["accepted"].as_str().ok_or("accepted")?);
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    // Her Profile is kept as the Dart core keeps it, and the Note shows her.
    assert_eq!(person_settings(&ben)?, expected["people"]);
    assert_eq!(
        ben.author_of(&accepted)?.map(|p| p.id).as_deref(),
        expected["author"].as_str()
    );
    // The person filter counts it as hers, not Ben's own (#53).
    let author = expected["author"].as_str().ok_or("author")?;
    assert!(ben.wrote_by(&accepted, &PersonFilter::person(author))?);
    let me = PersonFilter {
        me: true,
        ..PersonFilter::default()
    };
    assert!(!ben.wrote_by(&accepted, &me)?);
    let note = Notes::new(&ben).by_id(&accepted)?.ok_or("the Note")?;
    assert_eq!(note_json(&note), expected["note"]);
    let mut routines = Routines::new(&ben).of_note(&accepted)?;
    routines.sort_by(|a, b| a.id.cmp(&b.id));
    let routines: Vec<Value> = routines.iter().map(routine_json).collect();
    assert_eq!(json!(routines), expected["routines"]);
    let again = ben.open_sent_item(&signed)?.map_err(|_| "again")?;
    assert_eq!(
        again.accepted.as_deref(),
        expected["acceptedAgain"].as_str()
    );
    assert_eq!(again.state.name(), expected["stateAgain"]);

    // Ben makes it his own; Ada changes it and sends the update, the
    // same entry and file byte for byte.
    insert_lines(&ben, &dir.join("receiver.jsonl"))?;
    insert_lines(&ada, &dir.join("changed.jsonl"))?;
    oldbrainfix_core::OwnProfile::new(&ada).rename("Ada Lovelace")?;
    at("2026-01-06T11:00:00.000Z")?;
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&sent_note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("update.jsonl"))?
    );
    let update = std::fs::read(dir.join("update.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == update);

    // Ben sees what changes and applies it as the Dart core does.
    let want = &expected["update"];
    counted_ids(&mut ben, 0x700);
    at("2026-01-07T08:00:00.000Z")?;
    let opened = ben.open_sent_item(&update)?.map_err(|_| "update")?;
    assert_eq!(
        opened.item.version,
        want["version"].as_i64().ok_or("version")?
    );
    assert_eq!(opened.state.name(), want["state"]);
    assert_eq!(opened.trust.name(), want["trust"]);
    assert_eq!(opened.sender.name, want["sender"].as_str().ok_or("sender")?);
    let changes = opened.changes.as_ref().ok_or("changes")?;
    assert_eq!(changes_json(changes), want["changes"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, true)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("updated.jsonl"))?
    );
    assert_eq!(person_settings(&ben)?, want["people"]);
    assert_held(&ben, &accepted, want)?;
    let stale = ben.open_sent_item(&signed)?.map_err(|_| "stale")?;
    assert_eq!(stale.state.name(), want["stale"]);

    // Ada cancels it; Ben accepts that.
    let want = &expected["cancel"];
    at("2026-01-08T07:00:00.000Z")?;
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&sent_note, true)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("cancel.jsonl"))?
    );
    let cancel = std::fs::read(dir.join("cancel.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == cancel);
    counted_ids(&mut ben, 0x800);
    at("2026-01-08T12:00:00.000Z")?;
    let opened = ben.open_sent_item(&cancel)?.map_err(|_| "cancel")?;
    assert!(opened.item.cancel);
    assert_eq!(
        opened.item.version,
        want["version"].as_i64().ok_or("version")?
    );
    assert_eq!(opened.state.name(), want["state"]);
    assert_eq!(opened.trust.name(), want["trust"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("cancelled.jsonl"))?
    );
    assert_held(&ben, &accepted, want)?;

    // Somebody else holds no key to it, nor anything to cancel; and
    // a cancellation signed by another key is refused.
    let held = clock.clone();
    let eve = Store::in_memory(Box::new(move || *held.lock()), || {
        Ok(SigningKey::from_seed([9; 32]))
    })?;
    assert_eq!(
        eve.open_sent_item(&sealed)?.err(),
        Some(OpenError::NotForUs)
    );
    let elsewhere = eve.open_sent_item(&cancel)?.map_err(|_| "elsewhere")?;
    assert_eq!(elsewhere.state.name(), want["elsewhere"]);
    let forged = std::fs::read(dir.join("forged.oldbrain"))?;
    assert_eq!(
        ben.open_sent_item(&forged)?.err(),
        Some(OpenError::NotFromSender)
    );
    let impostor = std::fs::read(dir.join("impostor.oldbrain"))?;
    assert_eq!(
        ben.open_sent_item(&impostor)?.err(),
        Some(OpenError::NotASentItem)
    );
    Ok(())
}

/// The `person:` settings of `store`, as the generator lists them.
fn person_settings(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    Ok(json!(
        store
            .local_settings_with_prefix("person:")?
            .into_iter()
            .map(|(key, value)| json!([key, value]))
            .collect::<Vec<_>>()
    ))
}

/// What an update changes, as the Dart core writes it.
fn changes_json(c: &oldbrainfix_core::sent::SentItemChanges) -> Value {
    let schedule = |s: &Schedule| {
        json!({
            "start": s.start.to_string(),
            "times": s.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
            "rule": s.rule.as_ref().map(Recurrence::format),
        })
    };
    json!({
        "textBefore": c.text_before,
        "textEdited": c.text_edited,
        "sectionsAdded": c.sections_added.iter().map(|s| s.text.clone()).collect::<Vec<_>>(),
        "rescheduled": c.rescheduled.iter().map(|r| json!({
            "routine": r.routine,
            "before": schedule(&r.before),
            "after": schedule(&r.after),
        })).collect::<Vec<_>>(),
        "routinesAdded": c.routines_added.iter().map(|r| r.id.clone()).collect::<Vec<_>>(),
        "routinesRemoved": c.routines_removed.iter().map(|r| r.id.clone()).collect::<Vec<_>>(),
        "restores": c.restores,
    })
}

/// That `store` holds the accepted Note `id` as `want` says: the Note,
/// its Sections and every Routine and Reminder of it, trashed too.
fn assert_held(store: &Store, id: &str, want: &Value) -> TestResult {
    let note = Notes::new(store).by_id(id)?.ok_or("the Note")?;
    assert_eq!(note_json(&note), want["note"]);
    let sections: Vec<Value> = Notes::new(store)
        .sections(id)?
        .iter()
        .map(section_json)
        .collect();
    assert_eq!(json!(sections), want["sections"]);
    let mut ids = store.entities_of_type("routine")?;
    ids.sort();
    let mut routines = Vec::new();
    for r in ids {
        if let Some(routine) = Routines::new(store).by_id(&r)?
            && routine.note_id == id
        {
            routines.push(routine_json(&routine));
        }
    }
    assert_eq!(json!(routines), want["routines"]);
    Ok(())
}

/// Ben's X25519 key, from his key record.
fn joiner_key_record_box() -> Result<[u8; 32], Box<dyn std::error::Error>> {
    Ok(oldbrainfix_core::KeyRecord::make(&joiner_key())
        .verified_box_key()
        .ok_or("a box key")?)
}

// ------------------------------------------------------------- Backups

/// The restored Device's key in the backup fixture: seed bytes 65 to 96.
fn restored_key() -> SigningKey {
    SigningKey::from_seed(std::array::from_fn(|i| i as u8 + 65))
}

fn wire_lines(store: &Store) -> Result<Vec<String>, Box<dyn std::error::Error>> {
    let mut lines = Vec::new();
    for e in store.all_entries()? {
        lines.push(serde_json::to_string(&e.wire())?);
    }
    Ok(lines)
}

#[test]
fn the_backup_the_dart_core_wrote_is_restored_here_and_written_the_same() -> TestResult {
    use oldbrainfix_core::backup::{read_header, restore, unlock, write_backup};
    let dir = fixtures().join("backup");
    let expected = read_json(&dir.join("expected.json"))?;
    let file = dir.join("backup.obfbackup");
    let header = read_header(&file)?.ok_or("a header")?;
    assert_eq!(
        Some(dart_iso(header.created).as_str()),
        expected["created"].as_str()
    );

    // Opened with the passphrase and with the recovery key alike.
    let passphrase = expected["passphrase"].as_str().ok_or("passphrase")?;
    let code = expected["recoveryCode"].as_str().ok_or("code")?;
    let key = unlock(&header, Some(passphrase), None)?.ok_or("the passphrase opens it")?;
    assert_eq!(unlock(&header, None, Some(code))?, Some(key));
    assert_eq!(
        Some(hex::encode(key).as_str()),
        expected["backupKey"].as_str()
    );

    // A new Device restores it as the Dart core did, entry for entry.
    let at = parse_time(expected["restoredAt"].as_str().ok_or("restoredAt")?)?;
    let restored = Store::in_memory(Box::new(move || at), || Ok(restored_key()))?;
    let got = restore(&restored, &file, &key)?;
    assert_eq!(got.roles as u64, expected["roles"].as_u64().ok_or("roles")?);
    assert_eq!(
        wire_lines(&restored)?,
        lines_of(&dir.join("restored.jsonl"))?
    );
    let moments: Vec<Value> = restored
        .moment_rows()?
        .iter()
        .map(|m| json!({"seq": m.seq, "cause": m.cause, "label": m.label, "at": m.at}))
        .collect();
    assert_eq!(Value::Array(moments), expected["moments"]);
    // The settings record each app takes as the Dart core's list says,
    // and the desktop the settings the phone kept, but those the phone
    // took of the record for those it takes (obf-1098).
    use oldbrainfix_core::backup_settings::{SettingsApp, taken_settings};
    let taken = |app| -> Value {
        Value::Array(
            taken_settings(&expected["carried"], app)
                .into_iter()
                .map(|(k, v)| json!([k, v]))
                .collect(),
        )
    };
    assert_eq!(taken(SettingsApp::Phone), expected["taken"]["phone"]);
    assert_eq!(taken(SettingsApp::Desktop), expected["taken"]["desktop"]);
    let phone_took = expected["taken"]["phone"].as_array().ok_or("taken")?;
    let mut want: Vec<Value> = expected["settings"]
        .as_array()
        .ok_or("settings")?
        .iter()
        .filter(|pair| !phone_took.contains(pair))
        .cloned()
        .chain(
            taken(SettingsApp::Desktop)
                .as_array()
                .into_iter()
                .flatten()
                .cloned(),
        )
        .collect();
    want.sort_by(|a, b| a[0].as_str().cmp(&b[0].as_str()));
    let settings: Vec<Value> = restored
        .local_settings_with_prefix("")?
        .into_iter()
        .filter(|(k, _)| k != "device" && k != "signseed")
        .map(|(k, v)| json!([k, v]))
        .collect();
    assert_eq!(settings, want);
    let mut actual = read(&restored)?;
    let mut read_back = expected["read"].clone();
    for value in [&mut actual, &mut read_back] {
        if let Some(map) = value.as_object_mut() {
            map.remove("device");
        }
    }
    assert_eq!(actual, read_back);

    // The same Device writes the very same file here, byte for byte.
    let created = dart_iso(header.created);
    let source = fixture_device("backup", "device", writer_key, &created)?;
    for m in read_json(&dir.join("moments.json"))?
        .as_array()
        .ok_or("moments")?
    {
        source.add_moment_at(
            m["seq"].as_i64().ok_or("seq")?,
            m["cause"].as_str().ok_or("cause")?,
            m["label"].as_str(),
            m["at"].as_str().ok_or("at")?,
        )?;
    }
    let ours = tempfile::tempdir()?;
    let path = ours.path().join("backup.obfbackup");
    let counts = write_backup(&source, &path, &mut counted_after(5000))?;
    assert_eq!(
        counts.entries as u64,
        expected["counts"]["entries"].as_u64().ok_or("entries")?
    );
    assert_eq!(
        counts.blobs as u64,
        expected["counts"]["blobs"].as_u64().ok_or("blobs")?
    );
    assert!(
        std::fs::read(&path)? == std::fs::read(&file)?,
        "the Backup differs"
    );
    Ok(())
}

#[test]
fn the_legacy_copy_the_dart_core_sealed_is_sealed_and_opened_the_same() -> TestResult {
    use oldbrainfix_core::backup::Problem;
    use oldbrainfix_core::box_keys::{box_public_of, box_secret_of};
    use oldbrainfix_core::entry::parse_time;
    use oldbrainfix_core::legacy::{self, Recipient};
    use oldbrainfix_core::signing::device_id_from_key;
    use oldbrainfix_core::{Error, recovery};
    let dir = fixtures().join("legacy");
    let expected = read_json(&dir.join("expected.json"))?;
    let file = dir.join("legacy.obflegacy");
    let inner: Vec<u8> = (0..2500u32).map(|i| ((i * 7 + 3) & 0xff) as u8).collect();
    assert_eq!(expected["innerLength"].as_u64(), Some(inner.len() as u64));
    let content_key: [u8; 32] = std::array::from_fn(|i| i as u8 + 100);
    assert_eq!(
        expected["contentKey"].as_str(),
        Some(hex::encode(content_key).as_str())
    );
    let mut contacts: Vec<([u8; 32], [u8; 32])> = Vec::new();
    for c in expected["contacts"].as_array().ok_or("contacts")? {
        let seed: [u8; 32] = hex::decode(c["seed"].as_str().ok_or("seed")?)?
            .try_into()
            .map_err(|_| "a seed")?;
        let key: [u8; 32] = hex::decode(c["legacyKey"].as_str().ok_or("key")?)?
            .try_into()
            .map_err(|_| "a key")?;
        let code = c["sheetCode"].as_str().ok_or("code")?;
        assert_eq!(recovery::encode_code(&key), code);
        assert_eq!(recovery::decode_code(code), Some(key));
        contacts.push((seed, key));
    }

    // The same bytes, sealed here, give the very same copy.
    let work = tempfile::tempdir()?;
    let source = work.path().join("inner.obfbackup");
    std::fs::write(&source, &inner)?;
    let ours = work.path().join("legacy.obflegacy");
    let created = parse_time(expected["created"].as_str().ok_or("created")?)?;
    let recipients: Vec<Recipient> = contacts
        .iter()
        .map(|(seed, key)| Recipient {
            key: *key,
            box_key: box_public_of(&box_secret_of(seed)),
        })
        .collect();
    let chunk = expected["chunk"].as_u64().ok_or("chunk")? as usize;
    let hash = legacy::seal_copy(
        &source,
        &content_key,
        &recipients,
        created,
        &ours,
        chunk,
        &mut counted_after(9000),
    )?;
    assert_eq!(Some(hash.as_str()), expected["hash"].as_str());
    assert!(
        std::fs::read(&ours)? == std::fs::read(&file)?,
        "the Legacy copy differs"
    );

    // Each contact opens the Dart core's copy with their Sheet on their
    // own Device, never on the other's.
    for (i, (seed, key)) in contacts.iter().enumerate() {
        let out = work.path().join(format!("opened-{i}"));
        let opened = legacy::open_copy(&file, key, &box_secret_of(seed), &out)?;
        assert_eq!(opened, content_key);
        assert_eq!(std::fs::read(&out)?, inner);
        for (other, _) in contacts.iter().filter(|(s, _)| s != seed) {
            let refused = legacy::open_copy(&file, key, &box_secret_of(other), &out);
            assert!(matches!(refused, Err(Error::Backup(Problem::WrongSecret))));
        }
    }

    // The notices Ada's Device signs, for the copy and for a removal.
    let ada = writer_key();
    let device = device_id_from_key(&ada.public_key());
    let to = device_id_from_key(&joiner_key().public_key());
    for notice in expected["notices"].as_array().ok_or("notices")? {
        let fields: Vec<&str> = notice["fields"]
            .as_array()
            .ok_or("fields")?
            .iter()
            .filter_map(Value::as_str)
            .collect();
        assert_eq!(fields.get(1), Some(&device.as_str()));
        assert_eq!(fields.get(2), Some(&to.as_str()));
        let bytes = legacy::notice_bytes(&fields);
        assert_eq!(
            notice["bytes"].as_str(),
            Some(String::from_utf8(bytes.clone())?.as_str())
        );
        assert_eq!(notice["sig"].as_str(), Some(ada.sign(&bytes).as_str()));
    }
    Ok(())
}

#[test]
fn profiles_come_out_as_the_dart_core_has_them() -> TestResult {
    use oldbrainfix_core::profile::{self, OwnProfile, Profile};
    let dir = fixtures().join("profiles");
    let fixture = read_json(&dir.join("profiles.json"))?;
    for case in fixture["names"].as_array().ok_or("names")? {
        let raw = case["raw"].as_str().ok_or("raw")?;
        assert_eq!(profile::sanitize_name(raw), case["kept"], "{raw:?}");
    }
    for case in fixture["initials"].as_array().ok_or("initials")? {
        let name = case["name"].as_str().ok_or("name")?;
        assert_eq!(profile::initials(name), case["initials"], "{name}");
    }
    for case in fixture["colours"].as_array().ok_or("colours")? {
        let id = case["id"].as_str().ok_or("id")?;
        assert_eq!(json!(profile::color(id)), case["colour"], "{id}");
    }
    for case in fixture["codes"].as_array().ok_or("codes")? {
        let key = BASE64.decode(case["key"].as_str().ok_or("key")?)?;
        let id = case["id"].as_str().ok_or("id")?;
        assert_eq!(profile::short_code(id, &key), case["code"], "{id}");
    }
    for case in fixture["records"].as_array().ok_or("records")? {
        let payload = case["payload"].as_str().ok_or("payload")?;
        let parsed = Profile::parse(payload).ok_or("a record")?;
        assert_eq!(parsed.encode(), payload);
    }
    for bad in fixture["refused"].as_array().ok_or("refused")? {
        assert_eq!(
            Profile::parse(bad.as_str().ok_or("refused")?),
            None,
            "{bad}"
        );
    }

    // The picture the Dart core made is taken in here as one received.
    let picture = std::fs::read(dir.join("picture.jpg"))?;
    assert_eq!(profile::picture_size(&picture), Some((256, 256)));
    assert!(profile::received_picture(&picture).is_some());

    // The own Profile goes through the same steps to the same settings.
    let store = writer_store()?;
    let own = OwnProfile::new(&store);
    let steps = fixture["own"].as_array().ok_or("own")?;
    for (i, step) in steps.iter().enumerate() {
        match i {
            0 => own.apply_defaults(" Ada\u{2019}s desk ", None)?,
            1 => own.apply_defaults("desk", Some(picture.clone()))?,
            2 => own.rename("\u{202E}Ada\u{200B}")?,
            3 => own.apply_defaults("other", None)?,
            4 => own.set_picture(None)?,
            _ => return Err(format!("a step more than here: {step}").into()),
        };
        let settings: serde_json::Map<String, Value> = store
            .local_settings_with_prefix("profile")?
            .into_iter()
            .map(|(k, v)| (k, json!(v)))
            .collect();
        assert_eq!(
            Value::Object(settings),
            step["settings"],
            "{}",
            step["step"]
        );
        assert_eq!(json!(own.code()?), step["code"], "{}", step["step"]);
    }
    assert_eq!(steps.len(), 5);

    // Profiles another of the own Devices sends, each taken as there.
    let takes = &fixture["takes"];
    let from = BASE64.decode(takes["from"].as_str().ok_or("from")?)?;
    for case in takes["cases"].as_array().ok_or("cases")? {
        let store = writer_store()?;
        for (key, value) in takes["before"].as_object().ok_or("before")? {
            store.set_local_setting(key, value.as_str().ok_or("a value")?)?;
        }
        let taken = OwnProfile::new(&store).take(Some(&case["profile"]), &from)?;
        assert_eq!(taken.name(), case["taken"], "{}", case["case"]);
        assert_eq!(
            profile_settings(&store)?,
            case["settings"],
            "{}",
            case["case"]
        );
    }

    // Profiles of another person, each taken by a Device that keeps
    // Ben's: an update signed by a key not bound to it is refused.
    let people = &fixture["people"];
    let at = Utc
        .with_ymd_and_hms(2026, 3, 1, 0, 0, 0)
        .single()
        .ok_or("a time")?;
    for case in people["cases"].as_array().ok_or("cases")? {
        let store = Store::in_memory(Box::new(move || at), || Ok(writer_key()))?;
        store.set_local_setting(
            "profile",
            &Profile {
                id: "own".into(),
                name: "Ada".into(),
                picture: None,
                version: 1,
            }
            .encode(),
        )?;
        store.set_local_setting("profile:first", &BASE64.encode(writer_key().public_key()))?;
        for held in people["held"].as_array().ok_or("held")? {
            store.take_person(held, None)?;
        }
        let taken = store.take_person(&case["profile"], None)?;
        assert_eq!(taken.name(), case["taken"], "{}", case["case"]);
        assert_eq!(people_json(&store)?, case["people"], "{}", case["case"]);
        for (id, resolved) in case["resolved"].as_object().ok_or("resolved")? {
            assert_eq!(
                json!(store.resolve_person(id)?),
                *resolved,
                "{}",
                case["case"]
            );
        }
    }
    Ok(())
}

/// The `person:` settings of `store` as the cards fixture lists them: a
/// picture made again only noted, since the cores' JPEG encoders differ.
fn card_people(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let mut out = serde_json::Map::new();
    for (key, value) in store.local_settings_with_prefix("person:")? {
        let mut held: Value = serde_json::from_str(&value)?;
        if let Some(shown) = held.get_mut("shown") {
            *shown = Value::Bool(true);
        }
        out.insert(key, held);
    }
    Ok(Value::Object(out))
}

#[test]
fn profile_cards_go_as_the_dart_core_makes_and_opens_them() -> TestResult {
    let fixture = read_json(&fixtures().join("cards").join("cards.json"))?;
    let at = Utc
        .with_ymd_and_hms(2026, 3, 1, 9, 0, 0)
        .single()
        .ok_or("a time")?;
    let ada = Store::in_memory(Box::new(move || at), || Ok(writer_key()))?;
    let ben = Store::in_memory(Box::new(move || at), || Ok(joiner_key()))?;
    for (store, which) in [(&ada, "maker"), (&ben, "receiver")] {
        for (key, value) in fixture[which].as_object().ok_or(which)? {
            store.set_local_setting(key, value.as_str().ok_or("a value")?)?;
        }
    }
    // The same Profile signs to the same cards, byte for byte.
    assert_eq!(json!(ada.profile_card(false)?), fixture["card"]);
    assert_eq!(json!(ada.profile_card(true)?), fixture["back"]);
    assert_eq!(json!(ben.profile_card(true)?), fixture["answer"]);
    let steps = fixture["steps"].as_array().ok_or("steps")?;
    for step in steps {
        let case = step["case"].as_str().ok_or("a case")?;
        let store = if step["store"] == "maker" { &ada } else { &ben };
        let out = if let Some(text) = step["open"].as_str() {
            let opened = store.open_profile_card(text, step["inPerson"] == true)?;
            json!({
                "taken": opened.taken.name(),
                "id": opened.id,
                "offerBack": opened.offer_back,
            })
        } else if let Some(id) = step["block"].as_str() {
            store.block_person(id, false)?;
            Value::Null
        } else {
            json!(store.take_person(&step["take"], None)?.name())
        };
        assert_eq!(out, step["out"], "{case}");
        assert_eq!(card_people(store)?, step["people"], "{case}");
        let keys: serde_json::Map<String, Value> = store
            .local_settings_with_prefix("key:")?
            .into_iter()
            .map(|(k, v)| (k, json!(v)))
            .collect();
        assert_eq!(Value::Object(keys), step["keys"], "{case}");
    }
    assert_eq!(steps.len(), 12);
    Ok(())
}

#[test]
fn profile_card_files_go_as_the_dart_core_makes_and_opens_them() -> TestResult {
    let fixture = read_json(&fixtures().join("cards").join("card-files.json"))?;
    let at = Utc
        .with_ymd_and_hms(2026, 3, 1, 9, 0, 0)
        .single()
        .ok_or("a time")?;
    let ada = Store::in_memory(Box::new(move || at), || Ok(writer_key()))?;
    let ben = Store::in_memory(Box::new(move || at), || Ok(joiner_key()))?;
    for (store, which) in [(&ada, "maker"), (&ben, "receiver")] {
        for (key, value) in fixture[which].as_object().ok_or(which)? {
            store.set_local_setting(key, value.as_str().ok_or("a value")?)?;
        }
    }
    // The same Profile signs to the same files, byte for byte.
    let text = |bytes: Option<Vec<u8>>| bytes.map(String::from_utf8).transpose();
    assert_eq!(json!(text(ada.profile_card_file(false)?)?), fixture["file"]);
    assert_eq!(json!(text(ada.profile_card_file(true)?)?), fixture["back"]);
    assert_eq!(
        json!(text(ben.profile_card_file(true)?)?),
        fixture["answer"]
    );
    let names = fixture["names"].as_array().ok_or("names")?;
    for pair in names {
        let name = pair[0].as_str().ok_or("a name")?;
        assert_eq!(
            json!(oldbrainfix_core::cards::file_name(name)),
            pair[1],
            "{name:?}"
        );
    }
    assert_eq!(names.len(), 12);
    let steps = fixture["steps"].as_array().ok_or("steps")?;
    for step in steps {
        let case = step["case"].as_str().ok_or("a case")?;
        let store = if step["store"] == "maker" { &ada } else { &ben };
        let opened = if let Some(file) = step["openFile"].as_str() {
            Some(store.open_profile_card_file(&BASE64.decode(file)?)?)
        } else if let Some(text) = step["open"].as_str() {
            Some(store.open_profile_card(text, false)?)
        } else {
            store.block_person(step["block"].as_str().ok_or("an id")?, false)?;
            None
        };
        let out = opened.map_or(Value::Null, |opened| {
            json!({
                "taken": opened.taken.name(),
                "id": opened.id,
                "offerBack": opened.offer_back,
            })
        });
        assert_eq!(out, step["out"], "{case}");
        assert_eq!(card_people(store)?, step["people"], "{case}");
        let keys: serde_json::Map<String, Value> = store
            .local_settings_with_prefix("key:")?
            .into_iter()
            .map(|(k, v)| (k, json!(v)))
            .collect();
        assert_eq!(Value::Object(keys), step["keys"], "{case}");
    }
    assert_eq!(steps.len(), 15);
    Ok(())
}

#[test]
fn axt_profile_files_go_as_the_dart_core_writes_and_reads_them() -> TestResult {
    use oldbrainfix_core::axt::profile;
    let fixture = read_json(&fixtures().join("cards").join("axt-profile.json"))?;
    let at = Utc
        .with_ymd_and_hms(2026, 3, 1, 9, 0, 0)
        .single()
        .ok_or("a time")?;
    let ada = Store::in_memory(Box::new(move || at), || Ok(writer_key()))?;
    let ben = Store::in_memory(Box::new(move || at), || Ok(joiner_key()))?;
    for (store, which) in [(&ada, "maker"), (&ben, "receiver")] {
        for (key, value) in fixture[which].as_object().ok_or(which)? {
            store.set_local_setting(key, value.as_str().ok_or("a value")?)?;
        }
    }
    // The same type, the same card and the same record, byte for byte.
    assert_eq!(
        json!(oldbrainfix_core::axt::types::PROFILE_CARD),
        fixture["type"]
    );
    assert_eq!(json!(profile::fingerprint()?), fixture["fingerprint"]);
    assert_eq!(json!(ada.profile_card_text_with(false)?), fixture["card"]);
    assert_eq!(json!(ada.profile_card_text_with(true)?), fixture["back"]);
    let card = fixture["card"].as_str().ok_or("a card")?;
    assert_eq!(
        json!(hex::encode(profile::record_bytes(card)?)),
        fixture["record"]
    );
    let names = fixture["names"].as_array().ok_or("names")?;
    for pair in names {
        let name = pair[0].as_str().ok_or("a name")?;
        assert_eq!(
            json!(oldbrainfix_core::cards::axt_file_name(name)),
            pair[1],
            "{name:?}"
        );
    }
    assert_eq!(names.len(), 12);
    // Ben reads her file as the Dart core reads it, and opens its card.
    let bytes =
        std::fs::read(PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/axt/profile.axt"))?;
    let utc = |at: DateTime<Utc>| at.naive_utc();
    let file = ben.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
    assert_eq!(
        json!({
            "sender": file.sender,
            "records": file.records.len(),
            "asks": file.asks,
            "profileCards": file.profile_cards,
        }),
        fixture["read"]
    );
    let opened: Vec<Value> = ben
        .axt_open_profiles(&file)?
        .into_iter()
        .map(|o| json!({"taken": o.taken.name(), "id": o.id, "offerBack": o.offer_back}))
        .collect();
    assert_eq!(json!(opened), fixture["opened"]);
    assert_eq!(card_people(&ben)?, fixture["people"]);
    let keys: serde_json::Map<String, Value> = ben
        .local_settings_with_prefix("key:")?
        .into_iter()
        .map(|(k, v)| (k, json!(v)))
        .collect();
    assert_eq!(Value::Object(keys), fixture["keys"]);
    Ok(())
}

// ---------------------------------------------------------------- Packs

/// A Pack's tree item in the shape of the generator's `item`.
fn pack_item_json(item: &oldbrainfix_core::PackItem) -> Value {
    json!({
        "key": item.key,
        "kind": item.kind.name(),
        "note": item.note,
        "index": item.index,
        "size": item.size,
        "children": item.children.iter().map(pack_item_json).collect::<Vec<_>>(),
    })
}

/// The tree of `pack`, the keys ticked at the start, all and after
/// unticking the pool of its Session, with their sizes, as the
/// generator's `treeOf`.
fn pack_tree_json(pack: &oldbrainfix_core::Pack) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::packs::item_keys;
    let start = pack.export_ticks();
    let mut off = pack.all_keys();
    let session = pack
        .notes
        .iter()
        .find_map(|n| n.session.as_ref())
        .ok_or("a Session")?;
    for t in &session.pool {
        off = pack.tick(&off, &item_keys::note(*t), false);
    }
    let all = pack.all_keys();
    Ok(json!({
        "items": pack.tree().iter().map(pack_item_json).collect::<Vec<_>>(),
        "start": start,
        "startSize": pack.size(&start),
        "all": all,
        "allSize": pack.size(&all),
        "untickedPool": off,
        "untickedPoolSize": pack.size(&off),
    }))
}

#[test]
fn packs_go_as_the_dart_core_makes_and_opens_them() -> TestResult {
    use oldbrainfix_core::packs::{EXTENSION, item_keys};
    let dir = fixtures().join("pack");
    let expected = read_json(&dir.join("expected.json"))?;
    let times = &expected["times"];
    let clock = held_clock(times["made"].as_str().ok_or("made")?)?;

    // Ada's Health, with its photo and recording, and her Profile.
    let held = clock.clone();
    let ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    for (kind, sub) in [("photo", "photos"), ("audio", "audio")] {
        for (hash, bytes) in files(&dir.join(sub))? {
            assert!(ada.put_blob(kind, &hash, &bytes)?, "{hash}");
        }
    }
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    // Ben, who has a Health of his own.
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    insert_lines(&ben, &dir.join("receiver.jsonl"))?;

    // The tree of her Health and the files of it, byte for byte.
    let health = Places::new(&ada)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Health")
        .ok_or("Health")?;
    let pack = ada.pack_of(&health.id, &std::collections::HashSet::new())?;
    assert_eq!(pack_tree_json(&pack)?, expected["tree"]);
    // The Pack of everything Feedback offers (#214), and without Garden.
    let texts =
        |p: &oldbrainfix_core::Pack| p.notes.iter().map(|n| n.text.clone()).collect::<Vec<_>>();
    let everything = ada.pack_of_all(&std::collections::HashSet::new())?;
    assert_eq!(pack_tree_json(&everything)?, expected["everything"]);
    assert_eq!(json!(texts(&everything)), expected["everythingTexts"]);
    let names: Vec<_> = everything.areas.iter().map(|a| a.name.clone()).collect();
    assert_eq!(json!(names), expected["everythingAreas"]);
    let garden = Places::new(&ada)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Garden")
        .ok_or("Garden")?;
    let without = ada.pack_of_all(&std::collections::HashSet::from([garden.id]))?;
    assert_eq!(pack_tree_json(&without)?, expected["withoutGarden"]);
    assert_eq!(json!(texts(&without)), expected["withoutGardenTexts"]);
    let route = pack
        .notes
        .iter()
        .position(|n| n.text == "Route")
        .ok_or("Route")?;
    let mut first = pack.export_ticks();
    first.insert(item_keys::photo(route, 0));
    first.insert(item_keys::recording(route, 0));
    let plain = ada.write_pack(&pack, &first, false)?;
    let signed = ada.write_pack(&pack, &pack.all_keys(), true)?;
    assert!(plain == std::fs::read(dir.join(format!("pack.{EXTENSION}")))?);
    assert!(signed == std::fs::read(dir.join(format!("signed.{EXTENSION}")))?);

    // Ben opens each and adds it, claimed and not, the same entries.
    *clock.lock() = parse_time(times["added"].as_str().ok_or("added")?)?;
    counted_ids(&mut ben, 0x1100);
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let opened_plain = ben.open_pack(&plain)?.map_err(|e| e.name())?;
    let mark = ben.current_seq()?;
    let all = opened_plain.pack.all_keys();
    let added_plain = ben.add_pack(&opened_plain, &all, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("added.jsonl"))?
    );
    counted_ids(&mut ben, 0x1200);
    let opened_signed = ben.open_pack(&signed)?.map_err(|e| e.name())?;
    let mark = ben.current_seq()?;
    let all = opened_signed.pack.all_keys();
    let added_signed = ben.add_pack(&opened_signed, &all, false, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("badged.jsonl"))?
    );
    let badges_of = |ben: &Store| -> Result<Value, Box<dyn std::error::Error>> {
        let mut badges = serde_json::Map::new();
        for n in Notes::new(ben).all()? {
            if let Some(from) = ben.pack_from(&n.id)? {
                badges.insert(n.id, json!({"id": from.id, "name": from.name}));
            }
        }
        Ok(Value::Object(badges))
    };
    let badges = badges_of(&ben)?;
    // Another person's Device writes `packFrom` on a badged Note and on
    // one without a badge, later (Q554 (a)): neither counts.
    insert_lines(&ben, &dir.join("foreign.jsonl"))?;
    let foreign_badges = badges_of(&ben)?;
    assert_eq!(pack_tree_json(&opened_plain.pack)?, expected["openedTree"]);
    assert_eq!(
        pack_tree_json(&opened_signed.pack)?,
        expected["openedSignedTree"]
    );
    let from = opened_signed.from.as_ref();
    assert_eq!(
        json!({
            "id": from.map(|f| f.id.clone()),
            "name": from.map(|f| f.name.clone()),
            "kept": opened_signed.from_kept,
        }),
        expected["from"]
    );
    let added = |a: &oldbrainfix_core::PackAdded| json!({"areas": a.areas, "notes": a.notes});
    assert_eq!(added(&added_plain), expected["addedPlain"]);
    assert_eq!(added(&added_signed), expected["addedSigned"]);
    assert_eq!(badges, expected["badges"]);
    assert_eq!(foreign_badges, expected["foreignBadges"]);

    // Refused: the signed one changed, a format to come, and hers once
    // he blocked her.
    let changed = String::from_utf8(signed.clone())?.replacen("Shoes", "Boots", 1);
    assert_eq!(
        changed.as_bytes(),
        std::fs::read(dir.join(format!("changed.{EXTENSION}")))?
    );
    let later = std::fs::read(dir.join(format!("later.{EXTENSION}")))?;
    let mut json: serde_json::Map<String, Value> = serde_json::from_slice(&plain)?;
    let mut ordered = serde_json::Map::new();
    ordered.insert("format".into(), json!(2));
    ordered.append(&mut json);
    assert!(Value::Object(ordered).to_string().into_bytes() == later);
    let refusal = |bytes: &[u8]| -> Result<String, Box<dyn std::error::Error>> {
        Ok(match ben.open_pack(bytes)? {
            Ok(_) => "opened".to_string(),
            Err(e) => e.name().to_string(),
        })
    };
    let refused_changed = refusal(changed.as_bytes())?;
    let refused_later = refusal(&later)?;
    ben.open_profile_card(&ada.profile_card(false)?.ok_or("her card")?, false)?;
    let ada_id = oldbrainfix_core::OwnProfile::new(&ada)
        .get()?
        .ok_or("her Profile")?
        .id;
    ben.block_person(&ada_id, false)?;
    let refused_blocked = refusal(&signed)?;
    assert_eq!(
        json!({
            "changed": refused_changed,
            "later": refused_later,
            "blocked": refused_blocked,
        }),
        expected["refused"]
    );
    let names: serde_json::Map<String, Value> = Places::new(&ben)
        .areas()?
        .into_iter()
        .map(|a| (a.id, json!(a.name)))
        .collect();
    assert_eq!(Value::Object(names), expected["areaNames"]);
    Ok(())
}

/// What the generator's `backup-notes` fixture reads of the Account `id`
/// of `store` taken back (`_takenAccountOf`, obf-1383, obf-1391).
fn taken_account_of(store: &Store, id: &str) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_notes::{AccountNotes, transaction_keys};
    use oldbrainfix_core::account_statements::AccountStatements;
    let accounts = AccountNotes::new(store);
    let account = accounts.by_note(id)?;
    let card = account.as_ref().and_then(|a| a.card.as_ref());
    let card = card.map(|c| {
        json!({
            "number": c.number,
            "expiry": c.expiry,
            "nameOnCard": c.name_on_card,
            "code": c.code,
        })
    });
    let transactions: Vec<Value> = accounts
        .transactions(id)?
        .iter()
        .map(|t| {
            json!({
                "date": t.date.to_string(),
                "amount": t.amount,
                "payee": t.payee,
                "category": t.category,
                "text": t.text,
            })
        })
        .collect();
    let mut removed = Vec::new();
    for t in accounts.removed_transactions(id)? {
        removed.push(json!({
            "date": t.date.to_string(),
            "amount": t.amount,
            "written": dart_iso(t.written),
            "trashed": store.current(&t.id, transaction_keys::TRASHED)?,
        }));
    }
    let columns = AccountStatements::new(store).import_columns(id)?;
    Ok(json!({
        "mine": account.map(|a| a.is_mine),
        "card": card,
        "balance": accounts.balance(id)?,
        "transactions": transactions,
        "removed": removed,
        "columns": columns.map(|c| c.encode()),
    }))
}

#[test]
fn notes_are_taken_back_from_a_backup_as_the_dart_core_takes_them() -> TestResult {
    use oldbrainfix_core::backup::{Problem, add_notes, open_notes, read_header, unlock};
    use oldbrainfix_core::packs::item_keys;
    use std::collections::HashSet;
    let dir = fixtures().join("backup-notes");
    let expected = read_json(&dir.join("expected.json"))?;
    let at = expected["opened"].as_str().ok_or("opened")?;
    let mut ada = fixture_device("backup-notes", "device", writer_key, at)?;
    let file = dir.join("backup.obfbackup");
    let header = read_header(&file)?.ok_or("a header")?;
    assert_eq!(
        Some(dart_iso(header.created).as_str()),
        expected["created"].as_str()
    );
    let passphrase = expected["passphrase"].as_str().ok_or("passphrase")?;
    let code = expected["recoveryCode"].as_str().ok_or("code")?;
    let key = unlock(&header, Some(passphrase), None)?.ok_or("the passphrase opens it")?;
    assert_eq!(unlock(&header, None, Some(code))?, Some(key));
    assert_eq!(
        Some(hex::encode(key).as_str()),
        expected["backupKey"].as_str()
    );

    // Her Notes as the Device that made it read them, nothing kept here.
    let mark = ada.current_seq()?;
    let opened = open_notes(&ada, &file, &key, &HashSet::new(), |a| a.name.clone())?;
    assert_eq!(ada.current_seq()?, mark);
    let tree: Vec<Value> = opened.pack.tree().iter().map(pack_item_json).collect();
    assert_eq!(Value::Array(tree), expected["tree"]);
    assert_eq!(json!(opened.trashed), expected["trashed"]);
    let names: Vec<_> = opened.pack.areas.iter().map(|a| a.name.clone()).collect();
    assert_eq!(json!(names), expected["areas"]);
    let texts: Vec<_> = opened.pack.notes.iter().map(|n| n.text.clone()).collect();
    assert_eq!(json!(texts), expected["texts"]);
    assert_eq!(json!(dart_iso(opened.created)), expected["created"]);
    assert_eq!(json!(opened.pack.backup_ticks()), expected["start"]);

    // Her Health a locked Area closed on this Device: none of it shows.
    let closed = &expected["closed"];
    let areas: HashSet<String> = closed["areas"]
        .as_array()
        .ok_or("closed areas")?
        .iter()
        .filter_map(|a| a.as_str().map(str::to_string))
        .collect();
    let shut = open_notes(&ada, &file, &key, &areas, |a| a.name.clone())?;
    let tree: Vec<Value> = shut.pack.tree().iter().map(pack_item_json).collect();
    assert_eq!(Value::Array(tree), closed["tree"]);
    assert_eq!(json!(shut.trashed), closed["trashed"]);
    assert_eq!(json!(shut.left_out), closed["leftOut"]);
    let texts: Vec<_> = shut.pack.notes.iter().map(|n| n.text.clone()).collect();
    assert_eq!(json!(texts), closed["texts"]);

    // Some of them added back, their photo and recording from the Backup.
    let mut ticks = opened.pack.backup_ticks();
    for i in expected["picked"].as_array().ok_or("picked")? {
        let i = usize::try_from(i.as_u64().ok_or("an index")?)?;
        ticks = opened.pack.tick(&ticks, &item_keys::note(i), true);
    }
    assert_eq!(json!(ticks), expected["ticks"]);
    assert_eq!(json!(opened.pack.size(&ticks)), expected["size"]);
    counted_ids(&mut ada, 0x1300);
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let added = add_notes(&ada, &opened, &ticks, &wall, "Backup", "From a Backup")?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("added.jsonl"))?
    );
    assert_eq!(
        json!({"areas": added.areas, "notes": added.notes}),
        expected["added"]
    );
    // Her Accounts as they were: Mine as before, card and Transactions.
    let mut taken = serde_json::Map::new();
    for text in ["Visa", "Giro"] {
        let id = newest_note(&ada, text)?.ok_or("the Account taken back")?;
        taken.insert(text.to_string(), taken_account_of(&ada, &id)?);
    }
    assert_eq!(Value::Object(taken), expected["accounts"]);
    // Anna as she was: a Person with her fields, holding the Giro.
    let back = newest_note(&ada, "Anna Weber")?.ok_or("Anna taken back")?;
    let held = newest_note(&ada, "Giro")?.ok_or("the Giro taken back")?;
    let mut fields = Vec::new();
    for key in oldbrainfix_core::person_notes::keys::ALL {
        if let Some(value) = ada.current(&back, key)? {
            fields.push(json!([key, value]));
        }
    }
    let holders: Vec<String> = oldbrainfix_core::account_notes::AccountNotes::new(&ada)
        .holders_of(&held, &HashSet::new())?
        .into_iter()
        .map(|h| h.name)
        .collect();
    let kind = oldbrainfix_core::note_kinds::NoteKind::of(&ada, &back)?;
    // Her birthday Routine marked, on her birthday (obf-1390).
    let mut birthday_routines = Vec::new();
    for r in oldbrainfix_core::routines::Routines::new(&ada).of_note(&back)? {
        let mark = ada.current(&r.id, oldbrainfix_core::routines::keys::BIRTHDAY)?;
        if let Some(mark) = mark {
            let times: Vec<String> = r.schedule.times.iter().map(|t| t.to_string()).collect();
            birthday_routines.push(json!([
                mark,
                r.schedule.start.to_string(),
                times.join(","),
                r.schedule.rule.as_ref().map(|rule| rule.format()),
            ]));
        }
    }
    // Bert's fields unseen on his Plain Note (obf-1390).
    let once = match newest_note(&ada, "Bert")? {
        Some(once) => {
            let mut fields = Vec::new();
            for key in oldbrainfix_core::person_notes::keys::ALL {
                if let Some(value) = ada.current(&once, key)? {
                    fields.push(json!([key, value]));
                }
            }
            let kind = oldbrainfix_core::note_kinds::NoteKind::of(&ada, &once)?;
            json!({"kind": kind_name(kind), "fields": fields})
        }
        None => Value::Null,
    };
    // The Relations the copies hold, each to a copy (obf-1390).
    let mut relations = serde_json::Map::new();
    for text in ["Anna Weber", "Bert", "Call the vet"] {
        let id = newest_note(&ada, text)?.unwrap_or_default();
        let held: Vec<Value> = oldbrainfix_core::relations::Relations::new(&ada)
            .held_by(&id)?
            .into_iter()
            .map(|r| json!([r.kind, r.note, r.target]))
            .collect();
        relations.insert(text.to_string(), Value::Array(held));
    }
    assert_eq!(
        json!({
            "kind": kind_name(kind),
            "fields": fields,
            "holders": holders,
            "birthdayRoutines": birthday_routines,
            "once": once,
            "relations": relations,
        }),
        expected["person"]
    );
    // The Training's parts in their order by the copies, the bike left
    // out, and Bert's Amend linking to the vet's copy and to the bike as
    // before (obf-1391).
    let ties = oldbrainfix_core::relations::Relations::new(&ada);
    let training = newest_note(&ada, "Training")?.ok_or("the Training taken back")?;
    let bert = newest_note(&ada, "Bert")?.ok_or("Bert taken back")?;
    let parts: Vec<String> = ties
        .parts_of(&training, &HashSet::new())?
        .into_iter()
        .map(|p| p.other.id)
        .collect();
    let sections: Vec<String> = Notes::new(&ada)
        .sections(&bert)?
        .into_iter()
        .map(|s| s.text)
        .collect();
    assert_eq!(
        json!({
            "partsOrder": ties.parts_order_of(&training)?,
            "parts": parts,
            "sections": sections,
        }),
        expected["whole"]
    );
    let names: serde_json::Map<String, Value> = Places::new(&ada)
        .areas()?
        .into_iter()
        .map(|a| (a.id, json!(a.name)))
        .collect();
    assert_eq!(Value::Object(names), expected["areaNames"]);
    assert_eq!(
        json!(oldbrainfix_core::backup::held_blobs(&ada)?),
        expected["blobs"]
    );

    // Refused as restoring refuses, each file made from the Backup.
    let name = |p: Problem| match p {
        Problem::NotABackup => "notABackup",
        Problem::NeedsUpdate => "needsUpdate",
        Problem::WrongSecret => "wrongSecret",
        Problem::Damaged => "damaged",
        Problem::NotEmpty => "notEmpty",
    };
    let refusal =
        |path: &std::path::Path, key: &[u8; 32]| -> Result<String, Box<dyn std::error::Error>> {
            Ok(
                match open_notes(&ada, path, key, &HashSet::new(), |a| a.name.clone()) {
                    Ok(_) => "opened".to_string(),
                    Err(oldbrainfix_core::Error::Backup(p)) => name(p).to_string(),
                    Err(e) => return Err(e.into()),
                },
            )
        };
    let bytes = std::fs::read(&file)?;
    let line = String::from_utf8(header.line.clone())?;
    let mut later = format!("{{\"format\":2,{}", &line[1..]).into_bytes();
    later.extend_from_slice(&bytes[header.line.len()..]);
    let mut flipped = bytes.clone();
    if let Some(last) = flipped.last_mut() {
        *last ^= 1;
    }
    let work = tempfile::tempdir()?;
    let mut refused = serde_json::Map::new();
    refused.insert("wrongKey".into(), json!(refusal(&file, &[0; 32])?));
    for (what, changed) in [
        ("later", later),
        ("flipped", flipped),
        ("cut", bytes[..bytes.len() - 3].to_vec()),
        ("none", b"no Backup\n".to_vec()),
    ] {
        let path = work.path().join(format!("{what}.obfbackup"));
        std::fs::write(&path, changed)?;
        refused.insert(what.into(), json!(refusal(&path, &key)?));
    }
    assert_eq!(Value::Object(refused), expected["refused"]);
    Ok(())
}

#[test]
fn entries_of_a_later_version_are_kept_and_passed_on_byte_for_byte() -> TestResult {
    use oldbrainfix_core::signing::{ImportReport, KeyRecord};
    let dir = fixtures().join("versions");
    let expected = read_json(&dir.join("expected.json"))?;
    let record = KeyRecord::from_json(&read_json(&dir.join("key.json"))?).ok_or("a key record")?;
    let parse = |name: &str| -> Result<Vec<WireEntry>, Box<dyn std::error::Error>> {
        lines_of(&dir.join(name))?
            .iter()
            .map(|l| WireEntry::parse(l).ok_or_else(|| format!("an entry: {l}").into()))
            .collect()
    };
    let now = parse_time("2026-01-02T10:00:00.000Z")?;
    let mut seed = [0u8; 32];
    for (i, b) in seed.iter_mut().enumerate() {
        *b = i as u8 + 33;
    }
    let reader = Store::in_memory(Box::new(move || now), move || {
        Ok(SigningKey::from_seed(seed))
    })?;

    // A key changed, the version raised or a key added on the way: refused.
    let mut report = ImportReport::default();
    let refused = reader.apply_entries(
        &parse("tampered.jsonl")?,
        std::slice::from_ref(&record),
        None,
        &mut report,
    )?;
    assert!(refused.is_empty());
    assert_eq!(json!(report.refused_count()), expected["refused"]);

    let incoming = parse("incoming.jsonl")?;
    let applied = reader.apply_entries(&incoming, &[record], None, &mut ImportReport::default())?;
    let ids: Vec<String> = applied
        .iter()
        .map(|e| format!("{}:{}", e.device, e.dseq))
        .collect();
    assert_eq!(json!(ids), expected["applied"]);
    assert_eq!(json!(reader.version_vector()?), expected["vector"]);
    let note = incoming
        .last()
        .map(|e| e.entity.clone())
        .ok_or("an entry")?;
    assert_eq!(
        Notes::new(&reader).by_id(&note)?.map(|n| json!(n.text)),
        Some(expected["text"].clone())
    );

    // Passed on as they came, the one of version 2 among them.
    let forwarded: Vec<String> = reader
        .entries_since(&std::collections::HashMap::new())?
        .iter()
        .map(|e| e.wire().line())
        .collect::<Result<_, _>>()?;
    assert_eq!(forwarded, lines_of(&dir.join("forwarded.jsonl"))?);
    assert_eq!(forwarded, lines_of(&dir.join("incoming.jsonl"))?);
    // Over the LAN an entry travels as a JSON object and arrives in the
    // same canonical form.
    for line in &forwarded {
        let value: Value = serde_json::from_str(line)?;
        let entry = WireEntry::from_value(&value).ok_or("an entry")?;
        assert_eq!(&entry.line()?, line);
    }
    Ok(())
}

/// The name a place with `slug` and `name` shows under, as the
/// generator's `_shownName`: the translation in `starters` while it keeps
/// its Starter Set name, else the name as stored.
fn shown_name(starters: &Value, slug: Option<&str>, name: &str) -> String {
    match slug {
        Some(slug) if oldbrainfix_core::places::starter_name(slug) == Some(name) => {
            starters[slug].as_str().unwrap_or(name).to_string()
        }
        _ => name.to_string(),
    }
}

#[test]
fn transcript_prompts_come_out_as_the_dart_core_writes_them() -> TestResult {
    use oldbrainfix_core::transcript_prompts::{
        GERMAN_LEAD_IN, MAX_LENGTH, MAX_NAMES, TranscriptPrompts,
    };
    let fixture = read_json(&fixtures().join("transcript_prompts.json"))?;
    assert_eq!(fixture["germanLeadIn"], GERMAN_LEAD_IN);
    assert_eq!(fixture["maxLength"], MAX_LENGTH);
    assert_eq!(fixture["maxNames"], MAX_NAMES);
    let texts = |list: &Value| -> Vec<String> {
        list.as_array()
            .into_iter()
            .flatten()
            .filter_map(|v| v.as_str().map(str::to_string))
            .collect()
    };
    for case in fixture["lists"].as_array().ok_or("lists")? {
        let prompts = TranscriptPrompts::of(texts(&case["names"]), texts(&case["terms"]));
        assert_eq!(prompts.english, case["english"], "{case}");
        assert_eq!(prompts.german, case["german"], "{case}");
    }
    let mut seen = 0;
    for view in fixture["views"].as_array().ok_or("views")? {
        let name = view["store"].as_str().ok_or("store")?;
        let ui = &fixture["ui"][view["locale"].as_str().ok_or("locale")?];
        let store = Store::in_memory(Box::new(Utc::now), || Ok(writer_key()))?;
        for entry in fixture["stores"][name].as_array().ok_or("entries")? {
            store.insert(&WireEntry::from_value(entry).ok_or("an entry")?)?;
        }
        let starters = &ui["starters"];
        let prompts = TranscriptPrompts::for_places(
            &Places::new(&store),
            texts(&ui["terms"]),
            &|a| shown_name(starters, a.starter.as_deref(), &a.name),
            &|t| shown_name(starters, t.starter.as_deref(), &t.name),
        )?;
        assert_eq!(prompts.english, view["english"], "{name}");
        assert_eq!(prompts.german, view["german"], "{name}");
        seen += 1;
    }
    assert_eq!(seen, 6);
    Ok(())
}

#[test]
fn transcripts_are_guarded_as_the_dart_core_guards_them() -> TestResult {
    use oldbrainfix_core::transcript_prompts::TranscriptPrompts;
    let fixture = read_json(&fixtures().join("transcript_prompts.json"))?;
    let texts = |list: &Value| -> Vec<String> {
        list.as_array()
            .into_iter()
            .flatten()
            .filter_map(|v| v.as_str().map(str::to_string))
            .collect()
    };
    let guards = fixture["guards"].as_array().ok_or("guards")?;
    assert!(guards.len() >= 4);
    for case in guards {
        let prompts = TranscriptPrompts::of(texts(&case["names"]), texts(&case["terms"]));
        let transcript = case["transcript"].as_str().ok_or("transcript")?;
        assert_eq!(prompts.guard(transcript), case["guarded"], "{case}");
    }
    Ok(())
}

// ---------------------------------------------------------- Kind filter

/// The generator's `kind_filters.json` (obf-1299, obf-1360): the words
/// of each language, the names the queries may name, and queries read
/// into their filters and words as the Dart core reads them.
#[test]
fn kind_filters_are_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::findings::fold;
    use oldbrainfix_core::kind_filter::{Field, FilterNames, LANGUAGES, parse, typed};
    use oldbrainfix_core::note_kinds::NoteKind;
    use std::collections::{HashMap, HashSet};
    fn name(kind: NoteKind) -> &'static str {
        match kind {
            NoteKind::Plain => "plain",
            NoteKind::Checklist => "checklist",
            NoteKind::ShoppingList => "shoppingList",
            NoteKind::Tally => "tally",
            NoteKind::Session => "session",
            NoteKind::Login => "login",
            NoteKind::Person => "person",
            NoteKind::Account => "account",
        }
    }
    fn field_name(field: Field) -> &'static str {
        match field {
            Field::Kind => "kind",
            Field::Area => "area",
            Field::Topic => "topic",
            Field::Tag => "tag",
        }
    }
    let fixture = read_json(&fixtures().join("kind_filters.json"))?;
    let languages = fixture["languages"].as_object().ok_or("languages")?;
    assert_eq!(languages.len(), LANGUAGES.len());
    for language in &LANGUAGES {
        let theirs = &languages[language.code];
        let fields: serde_json::Map<String, Value> = language
            .fields
            .iter()
            .map(|(field, word)| (field_name(*field).to_string(), json!(word)))
            .collect();
        assert_eq!(theirs["fields"], Value::Object(fields), "{}", language.code);
        let words: serde_json::Map<String, Value> = language
            .kinds
            .iter()
            .map(|(kind, word)| (name(*kind).to_string(), json!(word)))
            .collect();
        assert_eq!(theirs["words"], Value::Object(words), "{}", language.code);
        let typed_words: serde_json::Map<String, Value> = language
            .kinds
            .iter()
            .map(|(kind, _)| (name(*kind).to_string(), json!(typed(*kind, language.code))))
            .collect();
        assert_eq!(
            theirs["typed"],
            Value::Object(typed_words),
            "{}",
            language.code
        );
    }
    let listed = |key: &str| -> Result<Vec<String>, Box<dyn std::error::Error>> {
        Ok(fixture["names"][key]
            .as_array()
            .ok_or("names")?
            .iter()
            .filter_map(|n| n.as_str().map(str::to_string))
            .collect())
    };
    let by_name = |names: Vec<String>| -> HashMap<String, HashSet<String>> {
        names
            .into_iter()
            .map(|n| {
                let folded = fold(&n);
                (n, HashSet::from([folded]))
            })
            .collect()
    };
    let names = FilterNames {
        areas: by_name(listed("areas")?),
        topics: by_name(listed("topics")?),
        area_of_topic: HashMap::new(),
        tags: listed("tags")?.iter().map(|t| fold(t)).collect(),
    };
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 50);
    for case in cases {
        let query = case["query"].as_str().ok_or("query")?;
        let read = parse(query, &names);
        let filters: Vec<Value> = read
            .filters
            .iter()
            .map(|f| {
                json!({
                    "field": field_name(f.field),
                    "include": f.include,
                    "kinds": f.kinds.iter().map(|k| name(*k)).collect::<Vec<_>>(),
                    "values": f.values,
                })
            })
            .collect();
        let ours = json!({
            "filters": filters,
            "query": query,
            "words": read.words,
        });
        assert_eq!(&ours, case, "{query:?}");
    }
    Ok(())
}

// ----------------------------------------------------------------- Tags

#[test]
fn tags_are_found_as_the_dart_core_finds_them() -> TestResult {
    use oldbrainfix_core::text_tags::find;
    let fixture = read_json(&fixtures().join("text_tags.json"))?;
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 10);
    for case in cases {
        let text = case["text"].as_str().ok_or("text")?;
        // Offsets as the generator counts them: in code points.
        let points = |at: usize| text.get(..at).map(|t| t.chars().count());
        let tags: Vec<Value> = find(text)
            .iter()
            .map(|t| {
                json!({
                    "end": points(t.end),
                    "start": points(t.start),
                    "tag": t.tag,
                    "written": text.get(t.start..t.end),
                })
            })
            .collect();
        let ours = json!({ "tags": tags, "text": text });
        assert_eq!(&ours, case, "{text:?}");
    }
    Ok(())
}

/// The generator's `text_pages.json` (obf-1240, ADR 0074): texts split
/// into pages as the Dart core splits them, each page by its lines and
/// its text.
#[test]
fn texts_are_paged_as_the_dart_core_pages_them() -> TestResult {
    use oldbrainfix_core::text_pages;
    let fixture = read_json(&fixtures().join("text_pages.json"))?;
    assert_eq!(fixture["lines"].as_u64(), Some(text_pages::LINES as u64));
    assert_eq!(fixture["width"].as_u64(), Some(text_pages::WIDTH as u64));
    assert_eq!(fixture["slack"].as_u64(), Some(text_pages::SLACK as u64));
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 10);
    for case in cases {
        let text = case["text"].as_str().ok_or("text")?;
        let formatted = case["formatted"].as_bool().ok_or("formatted")?;
        let pages: Vec<Value> = text_pages::of(text, formatted)
            .into_iter()
            .map(|page| {
                let (start, end) = text_pages::span(text, page);
                json!({
                    "first": page.first,
                    "last": page.last,
                    "text": text.get(start..end),
                })
            })
            .collect();
        let ours = json!({ "formatted": formatted, "pages": pages, "text": text });
        assert_eq!(&ours, case, "{text:?}");
    }
    Ok(())
}

/// The generator's `date_styles.json` (obf-1328, obf-1377, ADR 0094):
/// each date style's value in the log in the order offered, what values
/// read as, and the fixed form of every two letters as a region, as the
/// Dart core has them, so both region tables are compared whole.
#[test]
fn dates_are_written_in_the_forms_the_dart_core_writes_them() -> TestResult {
    use oldbrainfix_core::{DateStyle, date_style_of_region};
    let fixture = read_json(&fixtures().join("date_styles.json"))?;
    let styles: Vec<&str> = DateStyle::ALL.iter().map(|style| style.wire()).collect();
    assert_eq!(fixture["styles"], json!(styles));
    let reads = fixture["reads"].as_array().ok_or("reads")?;
    assert!(reads.len() >= 10);
    for read in reads {
        let value = read["value"].as_str();
        assert_eq!(
            json!(DateStyle::of(value).wire()),
            read["style"],
            "{value:?}"
        );
    }
    let regions = fixture["regions"].as_object().ok_or("regions")?;
    assert_eq!(regions.len(), 26 * 26);
    for (region, style) in regions {
        assert_eq!(
            &json!(date_style_of_region(Some(region.as_str())).map(DateStyle::wire)),
            style,
            "{region}"
        );
    }
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(!cases.is_empty());
    for case in cases {
        let region = case["region"].as_str().ok_or("region")?;
        assert_eq!(
            json!(date_style_of_region(Some(region)).map(DateStyle::wire)),
            case["style"],
            "{region:?}"
        );
    }
    Ok(())
}

/// The generator's `logins.json` (obf-1195, ADR 0064): texts read as
/// Logins and written back, Logins given field by field written back,
/// and the characters a password is made of, as the Dart core has them.
#[test]
fn logins_are_read_from_texts_and_written_back_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::logins::{
        Login, LoginOfText, PasswordRules, login_of_text, login_plain_text,
    };
    use oldbrainfix_core::text_format::{MARKDOWN, PLAIN};
    let fixture = read_json(&fixtures().join("logins.json"))?;
    let fields = |m: &LoginOfText| {
        json!({
            "name": m.name,
            "description": m.description,
            "username": m.username,
            "password": m.password,
            "addresses": m.addresses,
            "oneTimeCode": m.one_time_code,
        })
    };
    let login_of = |m: &LoginOfText| Login {
        note_id: "note:x".into(),
        username: m.username.clone(),
        password: m.password.clone(),
        addresses: m.addresses.clone(),
        one_time_code: m.one_time_code.clone(),
        passkeys: Vec::new(),
    };
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 10);
    for case in cases {
        let text = case["text"].as_str().ok_or("text")?;
        let markdown = case["markdown"].as_bool().ok_or("markdown")?;
        let made = login_of_text(text, markdown);
        let format = if markdown { MARKDOWN } else { PLAIN };
        let back = login_plain_text(&made.text(), &login_of(&made), format);
        let again = login_of_text(&back, markdown);
        let ours = json!({
            "text": text,
            "markdown": markdown,
            "made": fields(&made),
            "back": back,
            "again": fields(&again),
        });
        assert_eq!(&ours, case, "{text:?}");
    }
    let text_of = |v: &Value| v.as_str().map(str::to_string);
    for given in fixture["given"].as_array().ok_or("given")? {
        let login = &given["login"];
        let addresses = login["addresses"]
            .as_array()
            .ok_or("addresses")?
            .iter()
            .filter_map(text_of)
            .collect();
        let login = Login {
            note_id: "note:x".into(),
            username: text_of(&login["username"]),
            password: text_of(&login["password"]),
            addresses,
            one_time_code: text_of(&login["oneTimeCode"]),
            passkeys: Vec::new(),
        };
        let text = given["text"].as_str().ok_or("text")?;
        let format = given["format"].as_str().ok_or("format")?;
        assert_eq!(
            json!(login_plain_text(text, &login, format)),
            given["back"],
            "{format}"
        );
    }
    let passwords = &fixture["passwords"];
    assert_eq!(passwords["letters"], PasswordRules::LETTER_CHARS);
    assert_eq!(passwords["digits"], PasswordRules::DIGIT_CHARS);
    assert_eq!(passwords["signs"], PasswordRules::SIGN_CHARS);
    assert_eq!(passwords["defaultLength"], PasswordRules::DEFAULT_LENGTH);
    assert_eq!(passwords["minLength"], PasswordRules::MIN_LENGTH);
    assert_eq!(passwords["maxLength"], PasswordRules::MAX_LENGTH);
    Ok(())
}

/// The generator's `one_time_codes.json` (obf-1196, ADR 0064): links
/// and secrets alone read or refused for the same reason, with the same
/// codes and seconds left at held times, and the same links kept for
/// what is typed, as the Dart core has them.
#[test]
fn one_time_codes_are_read_and_computed_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::one_time_codes::OneTimeCode;
    let fixture = read_json(&fixtures().join("one_time_codes.json"))?;
    let read = fixture["read"].as_array().ok_or("read")?;
    assert!(read.len() >= 30);
    for case in read {
        let value = case["value"].as_str().ok_or("value")?;
        let ours = match OneTimeCode::parse(value) {
            Ok(code) => {
                let mut codes = Vec::new();
                for at in case["codes"].as_array().ok_or("codes")? {
                    let seconds = at["at"].as_i64().ok_or("at")?;
                    let time = DateTime::from_timestamp(seconds, 0).ok_or("a time")?;
                    codes.push(json!({
                        "at": seconds,
                        "code": code.code(time),
                        "secondsLeft": code.seconds_left(time),
                    }));
                }
                json!({
                    "value": value,
                    "issuer": code.issuer,
                    "account": code.account,
                    "algorithm": code.algorithm.link_name(),
                    "digits": code.digits,
                    "period": code.period,
                    "codes": codes,
                })
            }
            Err(problem) => json!({"value": value, "problem": problem.name()}),
        };
        assert_eq!(&ours, case, "{value:?}");
    }
    for case in fixture["links"].as_array().ok_or("links")? {
        let typed = case["typed"].as_str().ok_or("typed")?;
        let label = case["label"].as_str().ok_or("label")?;
        let ours = match OneTimeCode::link_of(typed, label) {
            Ok(link) => json!({"typed": typed, "label": label, "link": link}),
            Err(problem) => json!({"typed": typed, "label": label, "problem": problem.name()}),
        };
        assert_eq!(&ours, case, "{typed:?}");
    }
    Ok(())
}

#[test]
fn the_tag_tree_is_read_as_the_dart_core_reads_it() -> TestResult {
    use oldbrainfix_core::{TagNode, TagTree};
    let fixture = read_json(&fixtures().join("tag_tree.json"))?;
    let captured = fixture["notes"].as_array().ok_or("notes")?;
    let at = std::sync::Arc::new(std::sync::Mutex::new(parse_time(
        "2026-11-12T08:00:00.000Z",
    )?));
    let clock = at.clone();
    let store = Store::in_memory(
        Box::new(move || clock.lock().map(|t| *t).unwrap_or_default()),
        || Ok(SigningKey::from_seed([9; 32])),
    )?;
    let tick = || {
        if let Ok(mut t) = at.lock() {
            *t += chrono::Duration::minutes(1);
        }
    };
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let mut area_ids = Vec::new();
    for name in fixture["areas"].as_array().ok_or("areas")? {
        area_ids.push(places.add_area(name.as_str().ok_or("area")?)?.id);
    }
    let mut ids = Vec::new();
    for note in captured {
        tick();
        let text = note["text"].as_str().ok_or("text")?;
        let format = note["format"].as_str().unwrap_or("plain");
        let place = match note["area"].as_u64() {
            Some(i) => Some(area_ids.get(usize::try_from(i)?).ok_or("area")?.as_str()),
            None => None,
        };
        let id = notes.capture_as(text, format, place, None)?.id;
        for amend in note["amends"].as_array().into_iter().flatten() {
            tick();
            notes.amend(&id, amend.as_str().ok_or("amend")?)?;
        }
        ids.push(id);
    }
    for (i, note) in captured.iter().enumerate() {
        if let Some(into) = note["into"].as_u64() {
            let into = usize::try_from(into)?;
            notes.merge(&ids[i], &ids[into])?;
        }
        if note["trashed"].as_bool() == Some(true) {
            notes.trash(&ids[i])?;
        }
    }
    fn node(n: &TagNode) -> Value {
        json!({
            "children": n.children.iter().map(node).collect::<Vec<_>>(),
            "name": n.name,
            "notes": n.notes,
            "tag": n.tag,
        })
    }
    let tree = TagTree::new(&store);
    let mut closed = std::collections::HashSet::new();
    let areas = fixture["areas"].as_array().ok_or("areas")?;
    for shut in fixture["closed"]["areas"].as_array().ok_or("closed")? {
        let i = areas.iter().position(|a| a == shut).ok_or("closed area")?;
        closed.insert(area_ids.get(i).ok_or("area")?.clone());
    }
    assert!(!closed.is_empty());
    for (shut, wanted) in [
        (std::collections::HashSet::new(), &fixture),
        (closed, &fixture["closed"]),
    ] {
        let mut suggestions = serde_json::Map::new();
        for typed in wanted["suggestions"]
            .as_object()
            .ok_or("suggestions")?
            .keys()
        {
            let tags: Vec<String> = tree
                .suggestions(typed, &shut)?
                .into_iter()
                .map(|n| n.tag)
                .collect();
            suggestions.insert(typed.clone(), json!(tags));
        }
        assert_eq!(json!(suggestions), wanted["suggestions"]);
        let ours: Vec<Value> = tree.tree(&shut)?.iter().map(node).collect();
        assert_eq!(json!(ours), wanted["tree"]);
        assert!(ours.len() >= 4);
    }
    assert_ne!(fixture["tree"], fixture["closed"]["tree"]);
    Ok(())
}

/// The generator's `written`: `{n}` the app link to the `n`th Note,
/// `{^n}` with its scheme in capitals, `{%n}` with its id's `:` encoded.
fn backlink_text(text: &str, ids: &[String]) -> Result<String, Box<dyn std::error::Error>> {
    use oldbrainfix_core::app_link::{AppLink, SCHEME};
    let mut out = String::new();
    let mut rest = text;
    while let Some(open) = rest.find('{') {
        out.push_str(&rest[..open]);
        let close = rest[open..].find('}').ok_or("unclosed")? + open;
        let inner = &rest[open + 1..close];
        let (mark, n) = match inner.chars().next() {
            Some(c @ ('^' | '%')) => (Some(c), &inner[1..]),
            _ => (None, inner),
        };
        let id = ids.get(n.parse::<usize>()?).ok_or("no such Note")?;
        let url = AppLink::Note(id.clone()).url();
        out.push_str(&match mark {
            Some('^') => url.replacen(SCHEME, "OLDBRAINFIX://", 1),
            Some(_) => format!("{SCHEME}note/{}", id.replace(':', "%3A")),
            None => url,
        });
        rest = &rest[close + 1..];
    }
    out.push_str(rest);
    Ok(out)
}

#[test]
fn backlinks_are_read_as_the_dart_core_reads_them() -> TestResult {
    use oldbrainfix_core::Backlinks;
    let fixture = read_json(&fixtures().join("backlinks.json"))?;
    let captured = fixture["notes"].as_array().ok_or("notes")?;
    let at = std::sync::Arc::new(std::sync::Mutex::new(parse_time(
        "2026-11-12T08:00:00.000Z",
    )?));
    let clock = at.clone();
    let store = Store::in_memory(
        Box::new(move || clock.lock().map(|t| *t).unwrap_or_default()),
        || Ok(SigningKey::from_seed([9; 32])),
    )?;
    let tick = || {
        if let Ok(mut t) = at.lock() {
            *t += chrono::Duration::minutes(1);
        }
    };
    let notes = Notes::new(&store);
    let places = Places::new(&store);
    let mut area_ids = Vec::new();
    for name in fixture["areas"].as_array().ok_or("areas")? {
        area_ids.push(places.add_area(name.as_str().ok_or("area")?)?.id);
    }
    let mut ids: Vec<String> = Vec::new();
    for note in captured {
        tick();
        let text = backlink_text(note["text"].as_str().ok_or("text")?, &ids)?;
        let format = note["format"].as_str().unwrap_or("plain");
        let place = match note["area"].as_u64() {
            Some(i) => Some(area_ids.get(usize::try_from(i)?).ok_or("area")?.as_str()),
            None => None,
        };
        ids.push(notes.capture_as(&text, format, place, None)?.id);
    }
    for (i, note) in captured.iter().enumerate() {
        for amend in note["amends"].as_array().into_iter().flatten() {
            tick();
            let text = backlink_text(amend["text"].as_str().ok_or("amend")?, &ids)?;
            let format = amend["format"].as_str().unwrap_or("plain");
            notes.amend_as(&ids[i], &text, format)?;
        }
    }
    for (i, note) in captured.iter().enumerate() {
        if let Some(into) = note["into"].as_u64() {
            notes.merge(&ids[i], &ids[usize::try_from(into)?])?;
        }
        if note["trashed"].as_bool() == Some(true) {
            notes.trash(&ids[i])?;
        }
    }
    let mut closed = std::collections::HashSet::new();
    let areas = fixture["areas"].as_array().ok_or("areas")?;
    for shut in fixture["closed"]["areas"].as_array().ok_or("closed")? {
        let i = areas.iter().position(|a| a == shut).ok_or("closed area")?;
        closed.insert(area_ids.get(i).ok_or("area")?.clone());
    }
    assert!(!closed.is_empty());
    let backlinks = Backlinks::new(&store);
    for (shut, wanted) in [
        (std::collections::HashSet::new(), &fixture["linking"]),
        (closed, &fixture["closed"]["linking"]),
    ] {
        let mut ours = Vec::new();
        for id in &ids {
            let linking: Vec<usize> = backlinks
                .to(id, &shut)?
                .iter()
                .filter_map(|n| ids.iter().position(|i| *i == n.id))
                .collect();
            ours.push(json!(linking));
        }
        assert_eq!(&json!(ours), wanted);
    }
    assert_ne!(fixture["linking"], fixture["closed"]["linking"]);
    Ok(())
}

// --------------------------------------------------- Schedule sentences

/// `repeat` as the generator writes it.
fn sentence_repeat_json(repeat: &oldbrainfix_core::SimpleRepeat) -> Value {
    use oldbrainfix_core::RepeatUnit;
    json!({
        "count": repeat.count,
        "every": repeat.every,
        "kind": match repeat.kind {
            RepeatKind::Once => "once",
            RepeatKind::Every => "every",
            RepeatKind::Weekdays => "weekdays",
            RepeatKind::MonthDay => "monthDay",
            RepeatKind::MonthWeekday => "monthWeekday",
        },
        "monthDay": repeat.month_day,
        "nth": repeat.nth.map(|n| n.to_string()),
        "unit": match repeat.unit {
            RepeatUnit::Days => "days",
            RepeatUnit::Weeks => "weeks",
            RepeatUnit::Months => "months",
            RepeatUnit::Years => "years",
        },
        "until": repeat.until.map(|d| d.to_string()),
        "weekdays": repeat.weekdays,
    })
}

fn sentence_schedule_json(
    schedule: Option<&oldbrainfix_core::schedule_sentence::SimpleSchedule>,
) -> Value {
    schedule.map_or(Value::Null, |s| {
        json!({
            "repeat": sentence_repeat_json(&s.repeat),
            "start": s.start.to_string(),
            "times": s.times.iter().map(ToString::to_string).collect::<Vec<_>>(),
        })
    })
}

/// The JSON of a repeat back as the core's.
fn sentence_repeat(value: &Value) -> Option<oldbrainfix_core::SimpleRepeat> {
    use oldbrainfix_core::RepeatUnit;
    use oldbrainfix_core::schedule::WeekdayRule;
    let every = value["every"].as_i64()?;
    let unit = match value["unit"].as_str()? {
        "days" => RepeatUnit::Days,
        "weeks" => RepeatUnit::Weeks,
        "months" => RepeatUnit::Months,
        _ => RepeatUnit::Years,
    };
    let repeat = match value["kind"].as_str()? {
        "once" => return Some(SimpleRepeat::once()),
        "every" => SimpleRepeat::every(every, unit),
        "weekdays" => SimpleRepeat::weekdays(
            value["weekdays"]
                .as_array()?
                .iter()
                .filter_map(|d| d.as_u64().and_then(|d| u32::try_from(d).ok()))
                .collect(),
        ),
        "monthDay" => SimpleRepeat::month_day(value["monthDay"].as_i64()?, every),
        _ => {
            let nth = value["nth"].as_str()?;
            let code = nth.get(nth.len() - 2..)?;
            let weekday = ["MO", "TU", "WE", "TH", "FR", "SA", "SU"]
                .iter()
                .position(|c| *c == code)?;
            let ordinal = nth.get(..nth.len() - 2)?.parse().ok();
            SimpleRepeat::month_weekday(
                WeekdayRule {
                    weekday: u32::try_from(weekday).ok()? + 1,
                    ordinal,
                },
                every,
            )
        }
    };
    let until = value["until"].as_str().and_then(Day::parse);
    Some(repeat.ending(value["count"].as_i64(), until))
}

#[test]
fn heads_up_choices_and_lengths_are_the_dart_cores() -> TestResult {
    use oldbrainfix_core::HeadsUpUnit;
    let fixture = read_json(&fixtures().join("heads_ups.json"))?;
    let names = |units: &[HeadsUpUnit]| -> Value {
        units.iter().map(|u| u.name()).collect::<Vec<_>>().into()
    };
    assert_eq!(fixture["maxMinutes"], json!(heads_up_keys::MAX_MINUTES));
    assert_eq!(
        fixture["choices"],
        json!({"allDay": heads_up_keys::choices(true), "timed": heads_up_keys::choices(false)})
    );
    assert_eq!(
        fixture["units"],
        json!({
            "allDay": names(heads_up_keys::units(true)),
            "timed": names(heads_up_keys::units(false)),
        })
    );
    let most: serde_json::Map<String, Value> = HeadsUpUnit::ALL
        .iter()
        .map(|u| (u.name().to_string(), json!(u.most())))
        .collect();
    assert_eq!(fixture["most"], Value::Object(most));
    let cases = fixture["minutesOf"].as_array().ok_or("minutesOf")?;
    assert_eq!(cases.len(), 2 * HeadsUpUnit::ALL.len() * 16);
    for case in cases {
        let unit = HeadsUpUnit::ALL
            .into_iter()
            .find(|u| case["unit"] == u.name())
            .ok_or("unit")?;
        let minutes = heads_up_keys::minutes_of(
            case["count"].as_i64().ok_or("count")?,
            unit,
            case["allDay"].as_bool().ok_or("allDay")?,
        );
        assert_eq!(case["minutes"], json!(minutes), "{case}");
    }
    let read = fixture["read"].as_array().ok_or("read")?;
    assert_eq!(read.len(), 6);
    for case in read {
        let minutes = heads_up_keys::read(case["value"].as_str());
        assert_eq!(case["minutes"], json!(minutes), "{case}");
    }
    let written = fixture["write"].as_array().ok_or("write")?;
    assert_eq!(written.len(), 3);
    for case in written {
        let minutes: Vec<i64> = case["minutes"]
            .as_array()
            .ok_or("minutes")?
            .iter()
            .filter_map(Value::as_i64)
            .collect();
        assert_eq!(
            case["value"],
            json!(heads_up_keys::write(&minutes)),
            "{case}"
        );
    }
    Ok(())
}

/// The generator's `covered.json` (obf-1190, ADR 0062): formatted Notes
/// holding covered text, each with a Reminder and a Heads-up, shown with
/// it as dots in their name, calendar entry, alarm and Heads-up, as the
/// Dart core shows them where no tap uncovers it; and Notes that start
/// with a block read out of a file, named from the first line with words
/// after its header (obf-1234).
#[test]
fn covered_text_shows_as_dots_where_no_tap_uncovers_it() -> TestResult {
    let fixture = read_json(&fixtures().join("covered.json"))?;
    let at = std::sync::Arc::new(std::sync::Mutex::new(parse_time(
        "2026-12-03T08:00:00.000Z",
    )?));
    let clock = at.clone();
    let store = Store::in_memory(
        Box::new(move || clock.lock().map(|t| *t).unwrap_or_default()),
        || Ok(SigningKey::from_seed([9; 32])),
    )?;
    let notes = Notes::new(&store);
    let routines = Routines::new(&store);
    let alarms = Alarms::new(&store);
    let wall = |utc: DateTime<Utc>| utc.naive_utc();
    let ten: Vec<ClockTime> = ClockTime::new(10, 0).into_iter().collect();
    let schedule = Schedule::new(Day::new(2026, 12, 4), &ten, None).ok_or("a schedule")?;
    let cases = fixture["notes"].as_array().ok_or("notes")?;
    assert!(cases.len() >= 4);
    for case in cases {
        if let Ok(mut t) = at.lock() {
            *t += Duration::minutes(1);
        }
        let text = case["text"].as_str().ok_or("text")?;
        let note = notes.capture_as(text, oldbrainfix_core::text_format::MARKDOWN, None, None)?;
        let routine = routines.spawn(&note.id, &schedule)?;
        routines.set_heads_ups(&routine.id, &[20])?;
        let alarm = alarms
            .plan(&wall)?
            .into_iter()
            .find(|a| a.routine_id == routine.id)
            .ok_or("an alarm")?;
        let heads_up = alarms
            .heads_ups(&wall)?
            .into_iter()
            .find(|h| h.routine_id == routine.id)
            .ok_or("a Heads-up")?;
        let ours = json!({
            "alarm": alarm.text,
            "calendarText": note.calendar_text(),
            "headsUp": heads_up.text,
            "screen": note.screen_text(),
            "shownName": note.shown_name(),
            "text": text,
            "visible": note.visible_text(),
        });
        assert_eq!(&ours, case, "{text:?}");
    }
    Ok(())
}

#[test]
fn schedule_sentences_read_and_write_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::schedule_sentence::{
        QuickChip, SentenceNow, SimpleSchedule, quick_reminders, read, read_at, sentence, suggest,
    };
    let fixture = read_json(&fixtures().join("schedule_sentences.json"))?;
    let today = Day::parse(fixture["today"].as_str().ok_or("today")?).ok_or("day")?;
    // Byte offsets in `text` as the generator counts them: in code points.
    let points = |text: &str, at: usize| text.get(..at).map(|t| t.chars().count());
    let read_json = |locale: &str, text: &str, now: Option<&SentenceNow>| {
        let read = match now {
            Some(now) => read_at(text, locale, now),
            None => read(text, locale, today),
        };
        json!({
            "locale": locale,
            "schedule": sentence_schedule_json(read.schedule.as_ref()),
            "text": text,
            "unknown": read
                .unknown
                .iter()
                .map(|r| json!({"end": points(text, r.end), "start": points(text, r.start)}))
                .collect::<Vec<_>>(),
        })
    };
    let written = fixture["written"].as_array().ok_or("written")?;
    assert!(written.len() >= 40);
    for case in written {
        let locale = case["locale"].as_str().ok_or("locale")?;
        let value = &case["schedule"];
        let times: Vec<ClockTime> = value["times"]
            .as_array()
            .ok_or("times")?
            .iter()
            .filter_map(|t| t.as_str().and_then(ClockTime::parse))
            .collect();
        let schedule = SimpleSchedule::new(
            sentence_repeat(&value["repeat"]).ok_or("repeat")?,
            Day::parse(value["start"].as_str().ok_or("start")?).ok_or("start")?,
            &times,
        );
        assert_eq!(&sentence_schedule_json(Some(&schedule)), value, "{case}");
        let text = sentence(&schedule, locale, today);
        assert_eq!(text, case["sentence"], "{case}");
        assert_eq!(read_json(locale, &text, None), case["read"], "{case}");
        // The round trip.
        assert_eq!(
            read(&text, locale, today).schedule,
            Some(schedule),
            "{text}"
        );
    }
    let typed = fixture["read"].as_array().ok_or("read")?;
    assert!(typed.len() >= 40);
    for case in typed {
        let locale = case["locale"].as_str().ok_or("locale")?;
        let text = case["text"].as_str().ok_or("text")?;
        assert_eq!(&read_json(locale, text, None), case, "{text:?}");
    }
    let suggested = fixture["suggested"].as_array().ok_or("suggested")?;
    assert!(suggested.len() >= 30);
    for case in suggested {
        let locale = case["locale"].as_str().ok_or("locale")?;
        let text = case["text"].as_str().ok_or("text")?;
        let points_cursor = case["cursor"].as_u64().ok_or("cursor")?;
        let cursor = text
            .char_indices()
            .nth(usize::try_from(points_cursor)?)
            .map_or(text.len(), |(i, _)| i);
        let ours: Vec<Value> = suggest(text, cursor, locale)
            .into_iter()
            .map(|s| {
                json!({
                    "end": points(text, s.range.end),
                    "start": points(text, s.range.start),
                    "text": s.text,
                })
            })
            .collect();
        assert_eq!(&Value::Array(ours), &case["suggestions"], "{text:?}");
    }
    // The relative words and the quick Reminder chips at held moments
    // (#271).
    let moments = fixture["relative"].as_array().ok_or("relative")?;
    assert!(moments.len() >= 4);
    let time = |v: &Value| v.as_str().and_then(ClockTime::parse).ok_or("time");
    for moment in moments {
        let held = &moment["now"];
        let now = SentenceNow {
            today: Day::parse(held["today"].as_str().ok_or("today")?).ok_or("day")?,
            time: time(&held["time"])?,
            day_start: time(&held["dayStart"])?,
        };
        let quick: Vec<Value> = quick_reminders(&now)
            .into_iter()
            .map(|q| {
                json!({
                    "chip": match q.chip {
                        QuickChip::InAnHour => "inAnHour",
                        QuickChip::Tonight => "tonight",
                        QuickChip::Tomorrow => "tomorrow",
                        QuickChip::InAWeek => "inAWeek",
                    },
                    "day": q.day.to_string(),
                    "time": q.time.to_string(),
                })
            })
            .collect();
        assert_eq!(&Value::Array(quick), &moment["quick"], "{held}");
        let reads = moment["read"].as_array().ok_or("read")?;
        assert!(reads.len() >= 50);
        for case in reads {
            let locale = case["locale"].as_str().ok_or("locale")?;
            let text = case["text"].as_str().ok_or("text")?;
            assert_eq!(
                &read_json(locale, text, Some(&now)),
                case,
                "{held} {text:?}"
            );
        }
    }
    Ok(())
}

// ------------------------------------------------------- Formatted text

/// `spans` as the generator writes them, offsets in code points.
fn markdown_spans(text: &str, spans: &[oldbrainfix_core::markdown::Span]) -> Value {
    let points = |at: usize| text.get(..at).map(|t| t.chars().count());
    Value::Array(
        spans
            .iter()
            .map(|s| {
                let mut span = json!({
                    "children": markdown_spans(text, &s.children),
                    "contentEnd": points(s.content_end),
                    "contentStart": points(s.content_start),
                    "end": points(s.end),
                    "kind": s.kind.name(),
                    "start": points(s.start),
                    "text": s.text,
                    "url": s.url,
                });
                // A bracketed span's colour and size (obf-1181), when it
                // has them.
                if let Some(colour) = s.colour {
                    span["colour"] = json!(colour.name());
                }
                if let Some(size) = s.size {
                    span["size"] = json!(size.name());
                }
                // A highlight's colour (obf-1182).
                if let Some(highlight) = s.highlight {
                    span["highlight"] = json!(highlight.name());
                }
                span
            })
            .collect(),
    )
}

/// `table` as the generator writes it, offsets in code points.
fn markdown_table(text: &str, table: &oldbrainfix_core::markdown::table::Table) -> Value {
    use oldbrainfix_core::markdown::table::cell;
    let points = |at: usize| text.get(..at).map(|t| t.chars().count());
    let rows: Vec<Value> = table
        .rows
        .iter()
        .enumerate()
        .map(|(r, row)| {
            let cells: Vec<Value> = row
                .cells
                .iter()
                .enumerate()
                .map(|(c, one)| {
                    json!({
                        "end": points(one.end),
                        "source": cell(text, table.start, r, c),
                        "spans": markdown_spans(text, &one.spans),
                        "start": points(one.start),
                        "visible": one.visible(),
                    })
                })
                .collect();
            json!({
                "cells": cells,
                "end": points(row.end),
                "line": row.line,
                "start": points(row.start),
                "visible": row.visible(),
            })
        })
        .collect();
    let aligns: Vec<&str> = table.aligns.iter().map(|a| a.name()).collect();
    json!({
        "aligns": aligns,
        "delimiterLine": table.delimiter_line,
        "end": points(table.end),
        "firstLine": table.first_line,
        "headingColumn": table.heading_column,
        "lastLine": table.last_line,
        "rows": rows,
        "start": points(table.start),
    })
}

#[test]
fn formatted_text_is_read_and_edited_as_the_dart_core_does() -> TestResult {
    use oldbrainfix_core::markdown::{
        self, BlockKind, Change, Colour, Embed, Highlight, Size, SpanKind, code_block, doodle,
        image, indent, may_open, table, toggle, toggle_line,
    };
    use table::Align;
    let fixture = read_json(&fixtures().join("markdown.json"))?;
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 15);
    // The byte offset of the code point `point` of `text`.
    let byte = |text: &str, point: usize| {
        text.char_indices()
            .map(|(i, _)| i)
            .chain([text.len()])
            .nth(point)
            .unwrap_or(text.len())
    };
    let every = |text: &str| -> Vec<usize> {
        text.char_indices()
            .map(|(i, _)| i)
            .chain([text.len()])
            .collect()
    };
    for case in cases {
        let text = case["text"].as_str().ok_or("text")?;
        let points = |at: usize| text.get(..at).map(|t| t.chars().count());
        let blocks: Vec<Value> = markdown::parse(text)
            .iter()
            .map(|b| {
                let mut block = json!({
                    "contentStart": points(b.content_start),
                    "end": points(b.end),
                    "kind": b.kind.name(),
                    "level": b.level,
                    "line": b.line,
                    "number": b.number,
                    "spans": markdown_spans(text, &b.spans),
                    "start": points(b.start),
                });
                if b.table.is_some() {
                    block["row"] = json!(b.row);
                }
                block
            })
            .collect();
        let code_blocks: Vec<Value> = markdown::parse(text)
            .iter()
            .filter_map(|b| b.code.as_ref().filter(|c| c.first_line == b.line))
            .map(|c| {
                json!({
                    "closed": c.closed,
                    "end": points(c.end),
                    "fence": c.fence,
                    "firstLine": c.first_line,
                    "info": c.info,
                    "language": c.language(),
                    "lastLine": c.last_line,
                    "start": points(c.start),
                })
            })
            .collect();
        let tables: Vec<Value> = table::all(text)
            .iter()
            .map(|t| markdown_table(text, t))
            .collect();
        // The tables and images, the blocks that stand in place of their
        // lines (ADR 0060), and the images with the photos they place.
        let embeds: Vec<Value> = markdown::embeds(text)
            .iter()
            .map(|e| {
                let kind = match e {
                    Embed::Table(_) => "table",
                    Embed::Image(_) => "image",
                };
                json!({
                    "end": points(e.end()),
                    "firstLine": e.first_line(),
                    "kind": kind,
                    "lastLine": e.last_line(),
                    "start": points(e.start()),
                })
            })
            .collect();
        let images: Vec<Value> = image::all(text)
            .iter()
            .map(|i| {
                json!({
                    "alt": i.alt,
                    "altEnd": points(i.alt_end),
                    "altStart": points(i.alt_start),
                    "end": points(i.end),
                    "line": i.line,
                    "photo": i.photo,
                    "start": points(i.start),
                })
            })
            .collect();
        let tags: Vec<Value> = markdown::tags(text)
            .iter()
            .map(|t| json!({"end": points(t.end), "start": points(t.start), "tag": t.tag}))
            .collect();
        // Doodles (obf-1184, ADR 0061) and where they hang.
        let anchor = |a: &doodle::Anchor| {
            json!({
                "contentEnd": points(a.content_end),
                "contentStart": points(a.content_start),
                "end": points(a.end),
                "line": a.line,
                "start": points(a.start),
            })
        };
        let doodles: Vec<Value> = doodle::all(text)
            .iter()
            .map(|d| match d {
                doodle::Doodle::Arrow { number, from, to } => json!({
                    "from": anchor(from),
                    "kind": "arrow",
                    "number": number,
                    "to": anchor(to),
                }),
                doodle::Doodle::Ring { at } => json!({"at": anchor(at), "kind": "ring"}),
            })
            .collect();
        let lines: Vec<usize> = every(text)
            .into_iter()
            .map(|at| markdown::line_at(text, at))
            .collect();
        let shortcuts: Vec<usize> = every(text)
            .into_iter()
            .enumerate()
            .filter(|&(_, at)| markdown::shortcut_at(text, at))
            .map(|(p, _)| p)
            .collect();
        let words: Vec<Value> = every(text)
            .into_iter()
            .map(|at| {
                let (s, e) = markdown::word_at(text, at);
                json!([points(s), points(e)])
            })
            .collect();
        // Web addresses (#222), formatted and as a plain text, and the
        // tags of a plain text outside them.
        let ranges = |found: Vec<(usize, usize)>| -> Vec<Value> {
            found
                .into_iter()
                .map(|(s, e)| json!([points(s), points(e)]))
                .collect()
        };
        let plain_tags: Vec<Value> = markdown::plain_tags(text)
            .iter()
            .map(|t| json!({"end": points(t.end), "start": points(t.start), "tag": t.tag}))
            .collect();
        let ours = json!({
            "autolinks": ranges(markdown::autolinks(text)),
            "plainAutolinks": ranges(markdown::plain_autolinks(text)),
            "plainTags": plain_tags,
            "blocks": blocks,
            "codeBlocks": code_blocks,
            "doodles": doodles,
            "embeds": embeds,
            "escaped": markdown::escape(text),
            "html": markdown::html(text),
            "images": images,
            "lines": lines,
            "photos": image::photos(text),
            "plain": markdown::plain(text),
            // As it shows where no tap uncovers it (obf-1190).
            "screen": markdown::screen_text(text),
            "shortcuts": shortcuts,
            "tables": tables,
            "tags": tags,
            "taskBoxes": markdown::task_boxes(text, 0, text.len()).text,
            "taskLists": markdown::task_lists(text),
            "text": text,
            "uses": markdown::uses(text),
            "words": words,
        });
        assert_eq!(&ours, case, "{text:?}");
    }
    let span_kind = |name: &str| match name {
        "bold" => Ok(SpanKind::Bold),
        "italic" => Ok(SpanKind::Italic),
        "strike" => Ok(SpanKind::Strike),
        "code" => Ok(SpanKind::Code),
        "underline" => Ok(SpanKind::Underline),
        "covered" => Ok(SpanKind::Covered),
        _ => Err(format!("a span kind: {name}")),
    };
    let block_kind = |name: &str| match name {
        "paragraph" => Ok(BlockKind::Paragraph),
        "heading1" => Ok(BlockKind::Heading1),
        "heading2" => Ok(BlockKind::Heading2),
        "bullet" => Ok(BlockKind::Bullet),
        "numbered" => Ok(BlockKind::Numbered),
        "quote" => Ok(BlockKind::Quote),
        "table" => Ok(BlockKind::Table),
        "code" => Ok(BlockKind::Code),
        "image" => Ok(BlockKind::Image),
        _ => Err(format!("a block kind: {name}")),
    };
    let edits = fixture["edits"].as_array().ok_or("edits")?;
    assert!(edits.len() >= 50);
    for edit in edits {
        let text = edit["text"].as_str().ok_or("text")?;
        let at = |key: &str| -> Result<usize, Box<dyn std::error::Error>> {
            Ok(byte(text, edit[key].as_u64().ok_or("an offset")? as usize))
        };
        let (start, end) = (at("start")?, at("end")?);
        let kind = edit["kind"].as_str().unwrap_or_default();
        let number = |key: &str| -> Result<usize, Box<dyn std::error::Error>> {
            Ok(edit[key].as_u64().ok_or("a number")? as usize)
        };
        let got: Change = match edit["op"].as_str().ok_or("op")? {
            "toggle" => toggle(text, start, end, span_kind(kind)?)?,
            "link" => markdown::link_labelled(
                text,
                start,
                end,
                edit["url"].as_str().ok_or("url")?,
                edit["label"].as_str(),
            ),
            "line" => toggle_line(text, start, end, block_kind(kind)?),
            "indent" => indent(text, start, end, false),
            "codeBlock" => code_block(text, start, end),
            "outdent" => indent(text, start, end, true),
            "setCell" => table::set_cell(
                text,
                start,
                number("row")?,
                number("column")?,
                edit["cell"].as_str().ok_or("cell")?,
            ),
            "insertRow" => table::insert_row(text, start, number("index")?),
            "insertColumn" => table::insert_column(text, start, number("index")?),
            "deleteRow" => table::delete_row(text, start, number("index")?),
            "deleteColumn" => table::delete_column(text, start, number("index")?),
            "moveRow" => table::move_row(text, start, number("from")?, number("to")?),
            "moveColumn" => table::move_column(text, start, number("from")?, number("to")?),
            "setAlign" => {
                let name = edit["align"].as_str().ok_or("align")?;
                let align = [Align::None, Align::Left, Align::Center, Align::Right]
                    .into_iter()
                    .find(|a| a.name() == name)
                    .ok_or("an align")?;
                table::set_align(text, start, number("column")?, align)
            }
            "headingColumn" => table::toggle_heading_column(text, start),
            "sortRows" => table::sort_rows(
                text,
                start,
                number("column")?,
                edit["descending"].as_bool().ok_or("descending")?,
            ),
            "insertTable" => table::insert(text, start),
            // Images (obf-1183).
            "insertImage" => image::insert(text, start, edit["photo"].as_str().ok_or("photo")?),
            "removeImage" => image::remove(text, start),
            "moveImageUp" => image::move_up(text, start),
            "moveImageDown" => image::move_down(text, start),
            // Doodles (obf-1184): a ring, an arrow from `fromStart..fromEnd`,
            // one taken off by its place among the text's.
            "ring" => doodle::ring(text, start, end),
            "arrow" => doodle::arrow(text, (at("fromStart")?, at("fromEnd")?), (start, end)),
            "removeDoodle" => {
                let doodles = doodle::all(text);
                let one = doodles.get(number("index")?).ok_or("a doodle")?;
                doodle::remove(text, one)
            }
            "taskBoxes" => markdown::task_boxes(text, start, end),
            // Colours and sizes (obf-1181); no value takes them off.
            "colour" => {
                let value = match edit["value"].as_str() {
                    Some(name) => Some(
                        Colour::ALL
                            .into_iter()
                            .find(|c| c.name() == name)
                            .ok_or("a colour")?,
                    ),
                    None => None,
                };
                markdown::colour(text, start, end, value)
            }
            "size" => {
                let value = match edit["value"].as_str() {
                    Some(name) => Some(
                        Size::ALL
                            .into_iter()
                            .find(|z| z.name() == name)
                            .ok_or("a size")?,
                    ),
                    None => None,
                };
                markdown::size(text, start, end, value)
            }
            // Highlights (obf-1182); no value takes one off.
            "highlight" => {
                let value = match edit["value"].as_str() {
                    Some(name) => Some(
                        Highlight::ALL
                            .into_iter()
                            .find(|h| h.name() == name)
                            .ok_or("a highlight")?,
                    ),
                    None => None,
                };
                markdown::highlight(text, start, end, value)
            }
            op => return Err(format!("an op: {op}").into()),
        };
        let points = |at: usize| got.text.get(..at).map(|t| t.chars().count());
        let ours = json!({
            "end": points(got.end),
            "start": points(got.start),
            "text": got.text,
        });
        assert_eq!(&ours, &edit["result"], "{edit}");
    }
    // A table's rows sorted by each column (obf-1052).
    let sorts = fixture["sorts"].as_array().ok_or("sorts")?;
    assert!(sorts.len() >= 40);
    for sort in sorts {
        let text = sort["text"].as_str().ok_or("text")?;
        let tables = table::all(text);
        let of = tables.first().ok_or("a table")?;
        let columns: Vec<Value> = (0..=of.columns())
            .map(|c| {
                json!({
                    "ascending": table::sorted_rows(of, c, false),
                    "column": c,
                    "descending": table::sorted_rows(of, c, true),
                    "kind": table::sort_kind(of, c).name(),
                })
            })
            .collect();
        let ours = json!({"columns": columns, "text": text});
        assert_eq!(&ours, sort, "{text:?}");
    }
    // The photos shown beside a text (obf-1183).
    let beside = fixture["imagesBeside"].as_array().ok_or("imagesBeside")?;
    assert!(beside.len() >= 3);
    for one in beside {
        let format = one["format"].as_str().ok_or("format")?;
        let text = one["text"].as_str().ok_or("text")?;
        let photos: Vec<String> = one["photos"]
            .as_array()
            .ok_or("photos")?
            .iter()
            .filter_map(|p| p.as_str().map(str::to_string))
            .collect();
        let ours = json!({
            "beside": image::beside(format, text, &photos),
            "format": format,
            "photos": photos,
            "text": text,
        });
        assert_eq!(&ours, one, "{text:?}");
    }
    // The colours and sizes (obf-1181, ADR 0059), and those a selection
    // shows.
    let colours: Vec<Value> = Colour::ALL
        .into_iter()
        .map(|c| json!({"css": c.css(), "dark": c.dark(), "light": c.light(), "name": c.name()}))
        .collect();
    assert_eq!(&json!(colours), &fixture["colours"]);
    let sizes: Vec<Value> = Size::ALL
        .into_iter()
        .map(|z| json!({"css": z.css(), "mark": z.mark(), "name": z.name(), "scale": z.scale()}))
        .collect();
    assert_eq!(&json!(sizes), &fixture["sizes"]);
    let styles = fixture["styleAt"].as_array().ok_or("styleAt")?;
    assert!(styles.len() >= 5);
    for style in styles {
        let text = style["text"].as_str().ok_or("text")?;
        let at = |key: &str| -> Result<usize, Box<dyn std::error::Error>> {
            Ok(byte(text, style[key].as_u64().ok_or("an offset")? as usize))
        };
        let (colour, size) = markdown::style_at(text, at("start")?, at("end")?);
        let mut ours = json!({"end": style["end"], "start": style["start"], "text": text});
        if let Some(colour) = colour {
            ours["colour"] = json!(colour.name());
        }
        if let Some(size) = size {
            ours["size"] = json!(size.name());
        }
        assert_eq!(&ours, style, "{text:?}");
    }
    // The highlights' colours (obf-1182), and the one a selection shows.
    let highlights: Vec<Value> = Highlight::ALL
        .into_iter()
        .map(|h| json!({"css": h.css(), "dark": h.dark(), "light": h.light(), "name": h.name()}))
        .collect();
    assert_eq!(&json!(highlights), &fixture["highlights"]);
    let shown = fixture["highlightAt"].as_array().ok_or("highlightAt")?;
    assert!(shown.len() >= 5);
    for one in shown {
        let text = one["text"].as_str().ok_or("text")?;
        let at = |key: &str| -> Result<usize, Box<dyn std::error::Error>> {
            Ok(byte(text, one[key].as_u64().ok_or("an offset")? as usize))
        };
        let mut ours = json!({"end": one["end"], "start": one["start"], "text": text});
        if let Some(highlight) = markdown::highlight_at(text, at("start")?, at("end")?) {
            ours["highlight"] = json!(highlight.name());
        }
        assert_eq!(&ours, one, "{text:?}");
    }
    // Enter in a list item (obf-1186), no result where Enter puts in a
    // line break alone.
    let enters = fixture["enters"].as_array().ok_or("enters")?;
    assert!(enters.len() >= 30);
    for one in enters {
        let text = one["text"].as_str().ok_or("text")?;
        let at = |key: &str| -> Result<usize, Box<dyn std::error::Error>> {
            Ok(byte(text, one[key].as_u64().ok_or("an offset")? as usize))
        };
        let mut ours = json!({"end": one["end"], "start": one["start"], "text": text});
        if let Some(got) = markdown::enter(text, at("start")?, at("end")?) {
            let points = |at: usize| got.text.get(..at).map(|t| t.chars().count());
            ours["result"] = json!({
                "end": points(got.end),
                "start": points(got.start),
                "text": got.text,
            });
        }
        assert_eq!(&ours, one, "{text:?}");
    }
    // Backspace where an item's words start (obf-1187), no result where
    // it deletes as it does.
    let unlists = fixture["unlists"].as_array().ok_or("unlists")?;
    assert!(unlists.len() >= 20);
    for one in unlists {
        let text = one["text"].as_str().ok_or("text")?;
        let at = byte(text, one["at"].as_u64().ok_or("an offset")? as usize);
        let mut ours = json!({"at": one["at"], "text": text});
        if let Some(got) = markdown::unlist(text, at) {
            let points = |at: usize| got.text.get(..at).map(|t| t.chars().count());
            ours["result"] = json!({
                "end": points(got.end),
                "start": points(got.start),
                "text": got.text,
            });
        }
        assert_eq!(&ours, one, "{text:?}");
    }
    for (url, opens) in fixture["mayOpen"].as_object().ok_or("mayOpen")? {
        assert_eq!(Some(may_open(url)), opens.as_bool(), "{url:?}");
    }
    // App links (#261, ADR 0046), read and written back as the Dart core
    // does.
    let links = fixture["appLinks"].as_object().ok_or("appLinks")?;
    assert!(links.len() > 20);
    for (url, expected) in links {
        use oldbrainfix_core::app_link::{self, AppLink};
        let ours = app_link::parse(url).map(|link| {
            let (kind, target, anchor) = match &link {
                AppLink::Note(id) => ("note", Some(id.clone()), None),
                AppLink::Place(id) => ("place", Some(id.clone()), None),
                AppLink::Agenda => ("agenda", None, None),
                AppLink::Unsorted => ("unsorted", None, None),
                AppLink::Settings(section) => ("settings", section.clone(), None),
                AppLink::Routines => ("routines", None, None),
                AppLink::Backups => ("backups", None, None),
                AppLink::Sync => ("sync", None, None),
                AppLink::Profile => ("profile", None, None),
                AppLink::Frogs => ("frogs", None, None),
                AppLink::NewSession => ("newSession", None, None),
                AppLink::Guide(page, anchor) => ("guide", page.clone(), anchor.clone()),
                AppLink::File(path) => ("file", Some(path.clone()), None),
            };
            json!({
                "anchor": anchor,
                "guide": link.guide_address("de"),
                "kind": kind,
                "target": target,
                "url": link.url(),
            })
        });
        assert_eq!(&ours.unwrap_or(Value::Null), expected, "{url:?}");
    }
    let code = fixture["looksLikeCode"]
        .as_object()
        .ok_or("looksLikeCode")?;
    assert!(code.len() > 10);
    for (text, looks) in code {
        assert_eq!(
            Some(oldbrainfix_core::text_format::looks_like_code(text)),
            looks.as_bool(),
            "{text:?}"
        );
    }
    Ok(())
}

// ------------------------------------------------------------ Findings

#[test]
fn texts_fold_and_places_are_found_as_the_dart_core_finds_them() -> TestResult {
    use oldbrainfix_core::findings::{fold, in_text};
    let fixture = read_json(&fixtures().join("findings.json"))?;
    // Every character: those listed fold as listed, the others to
    // themselves.
    let folding = fixture["folding"].as_object().ok_or("folding")?;
    assert!(folding.len() > 1000);
    for c in (0..=0x10FFFF).filter_map(char::from_u32) {
        let own = c.to_string();
        let expected = match folding.get(&format!("{:04X}", u32::from(c))) {
            Some(listed) => listed.as_str().ok_or("folded")?,
            None => &own,
        };
        assert_eq!(fold(&own), expected, "U+{:04X}", u32::from(c));
    }
    for word in fixture["words"].as_array().ok_or("words")? {
        let text = word["text"].as_str().ok_or("text")?;
        assert_eq!(
            Some(fold(text).as_str()),
            word["folded"].as_str(),
            "{text:?}"
        );
    }
    let cases = fixture["cases"].as_array().ok_or("cases")?;
    assert!(cases.len() >= 20);
    for case in cases {
        let text = case["text"].as_str().ok_or("text")?;
        let format = case["format"].as_str().ok_or("format")?;
        let query = case["query"].as_str().ok_or("query")?;
        // Offsets as the generator counts them: in code points.
        let points = |of: &str, at: usize| of.get(..at).map(|t| t.chars().count());
        let findings: Vec<Value> = in_text(text, format, query)
            .iter()
            .map(|f| {
                json!({
                    "cell": f.cell.map(|cell| json!({
                        "column": cell.column,
                        "row": cell.row,
                        "table": cell.table,
                        "tableStart": points(text, cell.table_start),
                    })),
                    "context": f.context,
                    "contextEnd": points(&f.context, f.context_end),
                    "contextStart": points(&f.context, f.context_start),
                    "end": points(text, f.end),
                    "line": f.line,
                    "start": points(text, f.start),
                })
            })
            .collect();
        let ours = json!({
            "findings": findings,
            "format": format,
            "query": query,
            "text": text,
        });
        assert_eq!(&ours, case, "{text:?} {query:?}");
    }
    Ok(())
}

// ------------------------------------------------------ Pending Changes

#[test]
fn pending_changes_go_as_the_dart_core_takes_them() -> TestResult {
    use oldbrainfix_core::routines::keys as routine_keys;
    use oldbrainfix_core::{AcceptedChanges, ImportReport, KeyRecord, StoredText};
    let dir = fixtures().join("pending");
    let expected = read_json(&dir.join("expected.json"))?;
    let text = |key: &str| -> Result<&str, Box<dyn std::error::Error>> {
        Ok(expected[key].as_str().ok_or("a text")?)
    };
    let times: Vec<DateTime<Utc>> = expected["times"]
        .as_array()
        .ok_or("times")?
        .iter()
        .map(|t| Ok(parse_time(t.as_str().ok_or("a time")?)?))
        .collect::<Result<_, Box<dyn std::error::Error>>>()?;
    let clock = held_clock(expected["times"][0].as_str().ok_or("a time")?)?;
    let held = clock.clone();
    let mut ann = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ann.set_local_setting("author", "Ada")?;
    insert_lines(&ann, &dir.join("before.jsonl"))?;
    counted_ids(&mut ann, 0x800);
    let received = entries_in(&dir.join("received.jsonl"))?;
    let bob = KeyRecord::from_json(&read_json(&dir.join("key.json"))?).ok_or("a key record")?;
    let (milk, bread, routine) = (text("milk")?, text("bread")?, text("routine")?);
    let plain = |s: &str| StoredText::plain(s).encode();
    let mut step = 0;
    let mut tick = || {
        *clock.lock() = times[step];
        step += 1;
    };
    let before = ann.current_seq()?;

    // The AI Task's changes, and the user's own edits among them.
    tick();
    let ai = ann.open_pending("ai-task", true, None)?;
    assert_eq!(ai, text("ai")?);
    tick();
    ann.draft_pending(&ai, milk, note_keys::TEXT, Some(&plain("Oat milk")), None)?;
    tick();
    ann.draft_pending(&ai, milk, note_keys::PLACE, Some(text("household")?), None)?;
    tick();
    let eggs = format!("note:{}", ann.new_id()?);
    assert_eq!(eggs, text("eggs")?);
    let captured = dart_iso(ann.now());
    ann.draft_pending(
        &ai,
        &eggs,
        note_keys::TYPE,
        Some(note_keys::TYPE_NOTE),
        None,
    )?;
    ann.draft_pending(&ai, &eggs, note_keys::CAPTURED, Some(&captured), None)?;
    ann.draft_pending(&ai, &eggs, note_keys::TEXT, Some(&plain("Eggs")), None)?;
    tick();
    ann.draft_pending(&ai, routine, routine_keys::RULE, Some("FREQ=WEEKLY"), None)?;
    tick();
    Notes::new(&ann).edit(milk, "Milk, two litres")?;
    tick();
    ann.append(routine, routine_keys::START, Some("2026-01-03"), None)?;

    // A bundle with Bob's entries, and an edit of the Note he edited.
    tick();
    let bundle = ann.open_pending("bundle", true, None)?;
    assert_eq!(bundle, text("bundle")?);
    ann.receive_pending(&bundle, &received, &[bob], &mut ImportReport::default())?;
    tick();
    Notes::new(&ann).edit(bread, "Brown bread")?;
    assert_eq!(
        lines_after(&ann, before)?,
        lines_of(&dir.join("edits.jsonl"))?
    );
    let ai_file = std::fs::read_to_string(dir.join("ai.json"))?;
    let bundle_file = std::fs::read_to_string(dir.join("bundle.json"))?;
    assert_eq!(ann.pending_set(&ai)?.ok_or("a set")?.encode()?, ai_file);
    assert_eq!(
        ann.pending_set(&bundle)?.ok_or("a set")?.encode()?,
        bundle_file
    );
    let fields = |store: &Store| -> Result<Value, Box<dyn std::error::Error>> {
        Ok(Value::Object(
            store
                .current_fields(routine)?
                .iter()
                .map(|(k, v)| (k.to_string(), json!(v)))
                .collect(),
        ))
    };
    tick();
    assert_eq!(read(&ann)?, expected["shown"]);
    assert_eq!(fields(&ann)?, expected["routineShown"]);

    // Restarted from the files the Dart core wrote, it reads the same.
    {
        let tmp = tempfile::tempdir()?;
        let pending = tmp.path().join("pending");
        std::fs::create_dir_all(&pending)?;
        std::fs::write(pending.join(format!("{ai}.json")), &ai_file)?;
        std::fs::write(pending.join(format!("{bundle}.json")), &bundle_file)?;
        let held = clock.clone();
        let again = Store::open(
            &tmp.path().join("oldbrainfix.db"),
            Box::new(move || *held.lock()),
            || Ok(writer_key()),
        )?;
        again.set_local_setting("author", "Ada")?;
        insert_lines(&again, &dir.join("before.jsonl"))?;
        insert_lines(&again, &dir.join("edits.jsonl"))?;
        assert_eq!(again.pending_sets()?.len(), 2);
        assert_eq!(read(&again)?, expected["shown"]);
        assert_eq!(fields(&again)?, expected["routineShown"]);
    }

    // A third set, declined: the log stays as it was.
    tick();
    let other = ann.open_pending("ai-task", true, None)?;
    assert_eq!(other, text("other")?);
    ann.draft_pending(&other, bread, note_keys::TEXT, Some(&plain("Never")), None)?;
    assert!(ann.decline_pending(&other)?);
    assert_eq!(read(&ann)?, expected["declined"]);
    assert_eq!(fields(&ann)?, expected["routineDeclined"]);

    let kept = |accepted: &AcceptedChanges| -> Value {
        json!(
            accepted
                .kept
                .iter()
                .map(|k| json!([k.entity, k.field, k.pending, k.kept]))
                .collect::<Vec<_>>()
        )
    };
    tick();
    let mark = ann.current_seq()?;
    let accepted = ann.accept_pending(&ai)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("accept-ai.jsonl"))?
    );
    assert_eq!(kept(&accepted), expected["aiKept"]);
    tick();
    let mark = ann.current_seq()?;
    let accepted = ann.accept_pending(&bundle)?;
    assert_eq!(
        lines_after(&ann, mark)?,
        lines_of(&dir.join("accept-bundle.jsonl"))?
    );
    assert_eq!(kept(&accepted), expected["bundleKept"]);
    let taken: Vec<String> = accepted
        .taken
        .iter()
        .map(|e| format!("{}:{}", e.device, e.dseq))
        .collect();
    assert_eq!(json!(taken), expected["taken"]);
    tick();
    assert_eq!(read(&ann)?, expected["accepted"]);
    assert_eq!(fields(&ann)?, expected["routineAccepted"]);
    assert!(ann.pending_sets()?.is_empty());
    Ok(())
}

// ------------------------------------------------- an Area from afar

/// One Device of the `offer` fixture: its log with its blobs and the
/// settings an offer reads, on the held `clock`.
fn offer_device(
    name: &str,
    key: fn() -> SigningKey,
    clock: &std::sync::Arc<parking_lot::Mutex<DateTime<Utc>>>,
) -> Result<Store, Box<dyn std::error::Error>> {
    let dir = fixtures().join("offer");
    let held = clock.clone();
    let store = Store::in_memory(Box::new(move || *held.lock()), move || Ok(key()))?;
    store.set_local_setting("author", "Ada")?;
    insert_lines(&store, &dir.join(format!("{name}.jsonl")))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings[name].as_array().ok_or("settings")? {
        store.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    for (hash, bytes) in files(&dir.join(name).join("photos"))? {
        assert!(store.put_blob("photo", &hash, &bytes)?, "{name} {hash}");
    }
    Ok(store)
}

/// The settings an offer reads and writes, as the generator's
/// `_offerSettings`.
fn offer_settings(store: &Store) -> Result<Value, Box<dyn std::error::Error>> {
    let mut out = Vec::new();
    for prefix in [
        "areakey:",
        "changesSent:",
        "key:",
        "person:",
        "profile",
        "transport:",
    ] {
        for (key, value) in store.local_settings_with_prefix(prefix)? {
            out.push(json!([key, value]));
        }
    }
    Ok(Value::Array(out))
}

fn same_zip(mine: &Path, theirs: &Path) -> TestResult {
    let mine = zip_files(mine)?;
    let theirs = zip_files(theirs)?;
    assert_eq!(
        mine.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>(),
        theirs.iter().map(|(n, _)| n.clone()).collect::<Vec<_>>()
    );
    for ((name, a), (_, b)) in mine.iter().zip(&theirs) {
        assert!(a == b, "{name} differs");
    }
    Ok(())
}

#[test]
fn an_area_offered_from_afar_goes_as_the_dart_core_offers_and_takes_it() -> TestResult {
    use oldbrainfix_core::OwnProfile;
    use oldbrainfix_core::bundle::{import_bundle, write_area_offer, write_person_bundle};
    let dir = fixtures().join("offer");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-02-01T09:00:00.000Z")?;
    let ann = offer_device("ann", writer_key, &clock)?;
    let mut ben = offer_device("ben", joiner_key, &clock)?;
    let area = expected["offer"]["area"].as_str().ok_or("the Area")?;
    let ann_id = OwnProfile::new(&ann).get()?.ok_or("her Profile")?.id;
    let ben_id = OwnProfile::new(&ben).get()?.ok_or("his Profile")?.id;

    // Ann writes the very same offer, nonce for nonce.
    let ours = tempfile::tempdir()?;
    let path = ours.path().join("offer.obfsync");
    let (entries, blobs) = write_area_offer(
        &ann,
        &path,
        area,
        &ben_id,
        &mut counted_nonces_after(3000),
        &mut counted_after(4000),
    )?;
    assert_eq!(json!(entries), expected["offer"]["entries"]);
    assert_eq!(json!(blobs), expected["offer"]["blobs"]);
    same_zip(&path, &dir.join("offer.obfsync"))?;

    // Ben holds the Dart core's offer as it holds it.
    counted_ids(&mut ben, 0x900);
    let offer = dir.join("offer.obfsync");
    let held = import_bundle(&ben, &offer)?.offer.ok_or("an offer")?;
    assert_eq!(
        json!({
            "id": held.id,
            "area": held.area,
            "areaName": held.area_name,
            "areaStarter": held.area_starter,
            "role": held.role.name(),
            "sender": held.sender.id,
            "senderName": held.sender.name,
            "code": held.code,
            "trust": held.trust.name(),
            "transport": held.transport.name(),
            "held": dart_iso(held.held),
        }),
        expected["held"]
    );
    let set = ben.pending_set(&held.id)?.ok_or("the set")?;
    assert_eq!(json!(set.encode()?), expected["set"]);

    // Accepting takes in what the Dart core took in.
    let mark = ben.current_seq()?;
    ben.accept_area_offer(&held.id, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    assert_eq!(offer_settings(&ben)?, expected["settings"]);
    let mut actual = read(&ben)?;
    if let Some(map) = actual.as_object_mut() {
        map.remove("device");
    }
    assert_eq!(actual, expected["read"]);

    // The bundle Ben sends back, byte for byte, and Ann taking his in.
    insert_lines(&ben, &dir.join("written.jsonl"))?;
    let back = ours.path().join("back.obfsync");
    let (entries, blobs) =
        write_person_bundle(&ben, &back, &ann_id, &mut counted_nonces_after(5000))?
            .ok_or("a bundle")?;
    assert_eq!(json!(entries), expected["back"]["entries"]);
    assert_eq!(json!(blobs), expected["back"]["blobs"]);
    same_zip(&back, &dir.join("back.obfsync"))?;
    let took = import_bundle(&ann, &dir.join("back.obfsync"))?;
    assert_eq!(json!(took.applied.len()), expected["back"]["applied"]);
    assert_eq!(took.unreadable, 0);

    // Declined on a Device that never accepted it, nothing stays.
    let other = offer_device("ben", joiner_key, &clock)?;
    let settings = other.local_settings_with_prefix("")?;
    let count = other.all_entries()?.len();
    let held = import_bundle(&other, &offer)?.offer.ok_or("an offer")?;
    assert!(other.decline_area_offer(&held.id)?);
    assert_eq!(other.local_settings_with_prefix("")?, settings);
    assert_eq!(other.all_entries()?.len(), count);
    for (hash, _) in files(&dir.join("ann").join("photos"))? {
        assert!(other.photo(&hash).is_none());
    }
    Ok(())
}

/// What the generator's `sent-checklist` fixture reads of the Note `id`.
fn read_of(store: &Store, id: &str) -> Result<Value, Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(id)?.ok_or("the Note")?;
    Ok(json!({
        "text": note.text,
        "unsorted": note.is_unsorted(),
        "list": Checklists::new(store).by_note(id)?.as_ref().map(checklist_json),
    }))
}

/// The parts of a Checklist in `c`, as the generator lists them.
fn list_changes_json(c: &oldbrainfix_core::sent::SentItemChanges) -> Value {
    json!({
        "makesChecklist": c.makes_checklist,
        "makesPlain": c.makes_plain,
        "linesAdded": c.lines_added.iter().map(|l| json!({
            "id": l.id,
            "text": l.text,
            "indent": l.indent,
            "checked": l.checked,
        })).collect::<Vec<_>>(),
        "linesRenamed": c.lines_renamed.iter().map(|r| json!([r.line, r.before, r.after])).collect::<Vec<_>>(),
        "linesRemoved": c.lines_removed.iter().map(|l| l.id.clone()).collect::<Vec<_>>(),
        "textBefore": c.text_before,
    })
}

#[test]
fn a_sent_checklist_goes_as_the_dart_core_sends_and_takes_it() -> TestResult {
    use oldbrainfix_core::sent;
    let dir = fixtures().join("sent-checklist");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-03T12:00:00.000Z")?;
    let at = |time: &str| -> TestResult {
        *clock.lock() = parse_time(time)?;
        Ok(())
    };
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    let key = writer_key();
    let note = ada
        .entities_of_type("note")?
        .into_iter()
        .next()
        .ok_or("note")?;

    // Sending writes the same entry and the same file, in format 2.
    counted_ids(&mut ada, 0xa00);
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(lines_after(&ada, mark)?, lines_of(&dir.join("sent.jsonl"))?);
    let file = std::fs::read(dir.join("checklist.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == file);

    // Ben takes it as the Dart core does.
    at("2026-01-04T18:00:00.000Z")?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    counted_ids(&mut ben, 0xb00);
    let mark = ben.current_seq()?;
    let opened = ben.open_sent_item(&file)?.map_err(|_| "opened")?;
    let lines: Vec<Value> = opened
        .item
        .lines
        .iter()
        .flatten()
        .map(|l| json!({"id": l.id, "text": l.text, "indent": l.indent, "checked": l.checked}))
        .collect();
    assert_eq!(json!(lines), expected["lines"]);
    let got = ben
        .accept_sent_item(&opened.item, false)?
        .ok_or("accepted")?;
    assert_eq!(got, expected["accepted"].as_str().ok_or("accepted")?);
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    assert_eq!(read_of(&ben, &got)?, expected["first"]);
    let line =
        |store: &Store, note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
            let list = Checklists::new(store).by_note(note)?.ok_or("a Checklist")?;
            Ok(list
                .lines
                .iter()
                .find(|l| l.text == text)
                .ok_or("a Line")?
                .id
                .clone())
        };

    // Ben checks a Line and adds one; Ada renames, deletes and adds.
    at("2026-01-05T09:00:00.000Z")?;
    counted_ids(&mut ben, 0xc00);
    let mark = ben.current_seq()?;
    Checklists::new(&ben).check(&line(&ben, &got, "Socks")?)?;
    Checklists::new(&ben).add(&got, "Torch", None, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("receiver.jsonl"))?
    );
    at("2026-01-06T10:00:00.000Z")?;
    counted_ids(&mut ada, 0xd00);
    let mark = ada.current_seq()?;
    let lists = Checklists::new(&ada);
    lists.rename(&line(&ada, &note, "Blue")?, "Blue socks")?;
    lists.delete(&line(&ada, &note, "Tent")?)?;
    lists.add(&note, "Pegs", None, true)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("changed.jsonl"))?
    );
    at("2026-01-06T11:00:00.000Z")?;
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("update.jsonl"))?
    );
    let update = std::fs::read(dir.join("update.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == update);

    // Ben applies it as the Dart core does.
    at("2026-01-07T08:00:00.000Z")?;
    counted_ids(&mut ben, 0xe00);
    let opened = ben.open_sent_item(&update)?.map_err(|_| "update")?;
    let changes = opened.changes.as_ref().ok_or("changes")?;
    assert_eq!(list_changes_json(changes), expected["update"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("updated.jsonl"))?
    );
    assert_eq!(read_of(&ben, &got)?, expected["second"]);

    // Ada turns it back into a plain Note and sends that; Ben applies it.
    at("2026-01-08T07:00:00.000Z")?;
    counted_ids(&mut ada, 0xf00);
    let mark = ada.current_seq()?;
    Checklists::new(&ada).to_plain(&note)?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("plain.jsonl"))?
    );
    let plain = std::fs::read(dir.join("plain.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == plain);
    at("2026-01-08T12:00:00.000Z")?;
    counted_ids(&mut ben, 0x1000);
    let opened = ben.open_sent_item(&plain)?.map_err(|_| "plain")?;
    let changes = opened.changes.as_ref().ok_or("changes")?;
    assert_eq!(list_changes_json(changes), expected["plain"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("plained.jsonl"))?
    );
    assert_eq!(read_of(&ben, &got)?, expected["third"]);
    Ok(())
}

// ------------------------------------------------------ Rings that travel

/// A Routine's Ring as the generator's `_ringRead` reads it (obf-1259).
fn ring_read(store: &Store, r: &oldbrainfix_core::Routine) -> Value {
    json!({
        "id": r.id,
        "start": r.schedule.start.to_string(),
        "sound": r.sound,
        "renag": r.renag.map(|d| d.num_minutes()),
        "escalation": r.escalation,
        "ringNewer": r.ring_newer,
        "own": r.own_sound.as_ref().map(|own| json!({
            "hash": own.hash,
            "name": own.name,
            "ms": own.ms,
            "here": store.sound(&own.hash).is_some(),
        })),
    })
}

/// The Rings of the Routines of the Note `note` on `store`, by id, as the
/// generator's `_ringsOf`.
fn rings_of(store: &Store, note: &str) -> Result<Value, Box<dyn std::error::Error>> {
    let mut routines = Routines::new(store).of_note(note)?;
    routines.sort_by(|a, b| a.id.cmp(&b.id));
    Ok(json!(
        routines
            .iter()
            .map(|r| ring_read(store, r))
            .collect::<Vec<_>>()
    ))
}

/// A Ring as the file holds it without its bytes.
fn ring_json(
    ring: Option<&oldbrainfix_core::routines::RingCopy>,
) -> Result<Value, Box<dyn std::error::Error>> {
    Ok(match ring {
        Some(ring) => ring.to_json(false, &|_| None)?,
        None => Value::Null,
    })
}

#[test]
fn rings_go_in_sent_items_as_the_dart_core_sends_and_takes_them() -> TestResult {
    use oldbrainfix_core::sent;
    use oldbrainfix_core::sent::OpenError;
    let dir = fixtures().join("sent-ring");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-03T12:00:00.000Z")?;
    let set = |time: &str| -> TestResult {
        *clock.lock() = parse_time(time)?;
        Ok(())
    };
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    ada.put_sound(&own_sound("pills"))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    let key = writer_key();
    let note = ada
        .entities_of_type("note")?
        .into_iter()
        .next()
        .ok_or("note")?;
    let find = |store: &Store,
                note: &str,
                start: Day,
                hour: u32|
     -> Result<String, Box<dyn std::error::Error>> {
        Ok(Routines::new(store)
            .of_note(note)?
            .into_iter()
            .find(|r| {
                r.schedule.start == start && r.schedule.times.first().map(|t| t.hour) == Some(hour)
            })
            .ok_or("a Routine")?
            .id)
    };

    // Sending writes the same entry and the same file, the Rings in it.
    counted_ids(&mut ada, 0xa00);
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(lines_after(&ada, mark)?, lines_of(&dir.join("sent.jsonl"))?);
    let file = std::fs::read(dir.join("ring.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == file);

    // Ben takes it as the Dart core does, the sound's bytes with it.
    set("2026-01-04T18:00:00.000Z")?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    counted_ids(&mut ben, 0xb00);
    let mark = ben.current_seq()?;
    let opened = ben.open_sent_item(&file)?.map_err(|_| "opened")?;
    let routines: Vec<Value> = opened
        .item
        .routines
        .iter()
        .map(|r| -> Result<Value, Box<dyn std::error::Error>> {
            Ok(json!({
                "id": r.id,
                "ring": ring_json(r.ring.as_ref())?,
                "size": r.ring.as_ref().map(|ring| ring.size),
            }))
        })
        .collect::<Result<_, _>>()?;
    assert_eq!(json!(routines), expected["routines"]);
    let got = ben
        .accept_sent_item(&opened.item, false)?
        .ok_or("accepted")?;
    assert_eq!(got, expected["accepted"].as_str().ok_or("accepted")?);
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    assert_eq!(rings_of(&ben, &got)?, expected["first"]);

    // Ben's marimba and Re-nag, Ada's changes and her update.
    set("2026-01-05T09:00:00.000Z")?;
    counted_ids(&mut ben, 0xc00);
    let mark = ben.current_seq()?;
    let first_day = Day::new(2026, 1, 1);
    Routines::new(&ben).set_sound(&find(&ben, &got, first_day, 8)?, Some("marimba"))?;
    Routines::new(&ben).set_renag(
        &find(&ben, &got, first_day, 20)?,
        Some(Duration::minutes(5)),
    )?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("receiver.jsonl"))?
    );
    set("2026-01-06T10:00:00.000Z")?;
    counted_ids(&mut ada, 0xd00);
    let mark = ada.current_seq()?;
    let routines = Routines::new(&ada);
    let morning = find(&ada, &note, first_day, 8)?;
    let evening = find(&ada, &note, first_day, 20)?;
    let refill = find(&ada, &note, Day::new(2026, 1, 20), 9)?;
    routines.set_sound(&morning, Some("urgent"))?;
    routines.set_renag(&morning, Some(Duration::minutes(15)))?;
    routines.set_own_sound(&evening, &own_sound("pills, louder"), None, 3000)?;
    routines.set_escalation(&evening, None)?;
    routines.set_sound(&refill, Some("chime"))?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("changed.jsonl"))?
    );
    set("2026-01-06T11:00:00.000Z")?;
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("update.jsonl"))?
    );
    let update = std::fs::read(dir.join("update.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == update);

    // Ben applies it: only the parts he left as sent change.
    set("2026-01-07T08:00:00.000Z")?;
    counted_ids(&mut ben, 0xe00);
    let opened_update = ben.open_sent_item(&update)?.map_err(|_| "update")?;
    let changes = opened_update.changes.as_ref().ok_or("changes")?;
    let rerung: Vec<Value> = changes
        .rerung
        .iter()
        .map(|r| {
            json!({
                "routine": r.routine,
                "from": r.from,
                "parts": r.parts.iter().map(|(f, v)| json!([f, v])).collect::<Vec<_>>(),
            })
        })
        .collect();
    assert_eq!(json!(rerung), expected["rerung"]);
    assert_eq!(json!(changes.is_empty()), expected["empty"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened_update.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("updated.jsonl"))?
    );
    assert_eq!(rings_of(&ben, &got)?, expected["second"]);
    let old = opened.item.routines[1]
        .ring
        .as_ref()
        .and_then(|ring| ring.own.as_ref())
        .ok_or("the old sound")?;
    assert_eq!(
        json!(ben.sound(&old.hash).is_some()),
        expected["oldSoundHere"]
    );

    // Changed by hand: what opens and what is no Sent Item.
    let refused = &expected["refused"];
    for name in ["later", "gong", "long", "zero", "mismatch"] {
        let bytes = std::fs::read(dir.join(format!("{name}.oldbrain")))?;
        let got = match ben.open_sent_item(&bytes)? {
            Ok(_) => "opened",
            Err(OpenError::NotASentItem) => "notASentItem",
            Err(_) => "other",
        };
        assert_eq!(json!(got), refused[name], "{name}");
    }
    set("2026-01-08T07:00:00.000Z")?;
    counted_ids(&mut ben, 0xf00);
    let mark = ben.current_seq()?;
    let later = std::fs::read(dir.join("later.oldbrain"))?;
    let opened_later = ben.open_sent_item(&later)?.map_err(|_| "later")?;
    let later_note = ben
        .accept_sent_item(&opened_later.item, false)?
        .ok_or("the later one")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("later.jsonl"))?
    );
    assert_eq!(rings_of(&ben, &later_note)?, expected["later"]);
    Ok(())
}

#[test]
fn rings_go_in_packs_as_the_dart_core_makes_and_opens_them() -> TestResult {
    use oldbrainfix_core::PackError;
    use oldbrainfix_core::packs::EXTENSION;
    let dir = fixtures().join("pack-ring");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-10T12:00:00.000Z")?;
    let held = clock.clone();
    let ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    ada.put_sound(&own_sound("pills"))?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;

    let health = Places::new(&ada)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Health")
        .ok_or("Health")?;
    let pack = ada.pack_of(&health.id, &std::collections::HashSet::new())?;
    let items: Vec<Value> = pack.tree().iter().map(pack_item_json).collect();
    assert_eq!(json!(items), expected["items"]);
    assert_eq!(json!(pack.size(&pack.all_keys())), expected["allSize"]);
    assert_eq!(
        json!(pack.size(&pack.export_ticks())),
        expected["startSize"]
    );
    let file = ada.write_pack(&pack, &pack.all_keys(), false)?;
    assert!(file == std::fs::read(dir.join(format!("pack.{EXTENSION}")))?);

    // Ben adds it as the Dart core does, the sound's bytes with it.
    *clock.lock() = parse_time("2026-01-11T18:00:00.000Z")?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    let added = |ben: &Store| -> Result<String, Box<dyn std::error::Error>> {
        Ok(Notes::new(ben)
            .all()?
            .into_iter()
            .filter(|n| n.text == "Pills")
            .map(|n| n.id)
            .max()
            .ok_or("Pills")?)
    };
    counted_ids(&mut ben, 0x1100);
    let opened = ben.open_pack(&file)?.map_err(|e| e.name())?;
    let rings: Vec<Value> = opened.pack.notes[0]
        .routines
        .iter()
        .map(|r| ring_json(r.ring.as_ref()))
        .collect::<Result<_, _>>()?;
    assert_eq!(json!(rings), expected["rings"]);
    let mark = ben.current_seq()?;
    let all = opened.pack.all_keys();
    ben.add_pack(&opened, &all, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("added.jsonl"))?
    );
    assert_eq!(rings_of(&ben, &added(&ben)?)?, expected["read"]);

    // A Ring of a later version is not taken; a Re-nag below 1 is no Pack.
    counted_ids(&mut ben, 0x1200);
    let later = std::fs::read(dir.join(format!("later.{EXTENSION}")))?;
    let mark = ben.current_seq()?;
    let opened = ben.open_pack(&later)?.map_err(|e| e.name())?;
    let all = opened.pack.all_keys();
    ben.add_pack(&opened, &all, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("later.jsonl"))?
    );
    assert_eq!(rings_of(&ben, &added(&ben)?)?, expected["later"]);
    let damaged = std::fs::read(dir.join(format!("damaged.{EXTENSION}")))?;
    let refused = match ben.open_pack(&damaged)? {
        Ok(_) => "opened",
        Err(PackError::NotAPack) => "notAPack",
        Err(e) => e.name(),
    };
    assert_eq!(json!(refused), expected["damaged"]);
    Ok(())
}

/// The newest Note of `store` whose text is `text`, by id, as the
/// generator's `_newestNote`.
fn newest_note(store: &Store, text: &str) -> Result<Option<String>, Box<dyn std::error::Error>> {
    Ok(Notes::new(store)
        .all()?
        .into_iter()
        .filter(|n| n.text == text)
        .map(|n| n.id)
        .max())
}

/// What the generator's `pack-accounts` fixture reads of the Note `id`
/// of `store` (`_packAccountOf`).
fn pack_account_of(store: &Store, id: &str) -> Result<Value, Box<dyn std::error::Error>> {
    use oldbrainfix_core::account_notes::AccountNotes;
    use oldbrainfix_core::relations::Relations;
    let accounts = AccountNotes::new(store);
    let relations = Relations::new(store);
    let account = accounts.by_note(id)?.map(|a| {
        json!({
            "iban": a.iban,
            "ibanValid": a.iban_valid(),
            "bic": a.bic,
            "holder": a.holder,
            "currency": a.currency,
            "mine": a.is_mine,
            "card": a.card.is_some(),
        })
    });
    let holds: Vec<Value> = relations
        .held_by(id)?
        .into_iter()
        .map(|r| json!([r.kind, r.target]))
        .collect();
    let held_by: Vec<Value> = relations
        .pointing_at(id)?
        .into_iter()
        .map(|r| json!([r.kind, r.holder]))
        .collect();
    Ok(json!({
        "id": id,
        "account": account,
        "transactions": accounts.transactions(id)?.len(),
        "holds": holds,
        "heldBy": held_by,
    }))
}

#[test]
fn accounts_go_in_packs_as_the_dart_core_makes_and_opens_them() -> TestResult {
    use oldbrainfix_core::account_notes::AccountNotes;
    use oldbrainfix_core::packs::{EXTENSION, item_keys};
    let dir = fixtures().join("pack-accounts");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-10T12:00:00.000Z")?;
    let held = clock.clone();
    let ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;

    let people = Places::new(&ada)
        .areas()?
        .into_iter()
        .find(|a| a.name == "People")
        .ok_or("People")?;
    let pack = ada.pack_of(&people.id, &HashSet::new())?;
    let items: Vec<Value> = pack.tree().iter().map(pack_item_json).collect();
    assert_eq!(json!(items), expected["items"]);
    assert_eq!(json!(pack.size(&pack.all_keys())), expected["allSize"]);
    assert_eq!(
        json!(pack.size(&pack.export_ticks())),
        expected["startSize"]
    );
    let file = ada.write_pack(&pack, &pack.all_keys(), false)?;
    assert!(file == std::fs::read(dir.join(format!("pack.{EXTENSION}")))?);
    let text = String::from_utf8(file.clone())?;
    for (leak, found) in expected["leaks"].as_object().ok_or("leaks")? {
        assert_eq!(json!(text.contains(leak.as_str())), *found, "{leak}");
    }

    // Ben adds it as the Dart core does: the Accounts not Mine, the
    // Relation between his copies.
    *clock.lock() = parse_time("2026-01-11T18:00:00.000Z")?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    counted_ids(&mut ben, 0x1100);
    let opened = ben.open_pack(&file)?.map_err(|e| e.name())?;
    let accounts: Vec<Value> = opened
        .pack
        .notes
        .iter()
        .map(|n| n.account.as_ref().map_or(Value::Null, |a| a.to_json()))
        .collect();
    assert_eq!(json!(accounts), expected["accounts"]);
    let relations: Vec<Value> = opened
        .pack
        .relations
        .iter()
        .map(|r| json!([r.from, r.to]))
        .collect();
    assert_eq!(json!(relations), expected["relations"]);
    let mark = ben.current_seq()?;
    let all = opened.pack.all_keys();
    ben.add_pack(&opened, &all, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("added.jsonl"))?
    );
    let texts = [
        "Anna Weber",
        "Sparkasse",
        "DE88 3704 0044 0532 0130 00",
        "Visa",
    ];
    let read = |ben: &Store| -> Result<Value, Box<dyn std::error::Error>> {
        let mut out = serde_json::Map::new();
        for text in texts {
            if let Some(id) = newest_note(ben, text)? {
                out.insert(text.to_string(), pack_account_of(ben, &id)?);
            }
        }
        Ok(Value::Object(out))
    };
    assert_eq!(read(&ben)?, expected["added"]);
    let held = newest_note(&ben, "Sparkasse")?.unwrap_or_default();
    let holders: Vec<String> = AccountNotes::new(&ben)
        .holders_of(&held, &HashSet::new())?
        .into_iter()
        .map(|h| h.name)
        .collect();
    assert_eq!(json!(holders), expected["holders"]);
    for (query, found) in expected["search"].as_object().ok_or("search")? {
        let got: Vec<String> = Search::new(&ben)
            .notes(query, None)?
            .into_iter()
            .map(|n| n.id)
            .collect();
        assert_eq!(json!(got), *found, "{query}");
    }

    // Again without the Person: the Relation stays out.
    counted_ids(&mut ben, 0x1200);
    let mark = ben.current_seq()?;
    let person = opened
        .pack
        .notes
        .iter()
        .position(|n| n.text == "Anna Weber")
        .ok_or("Anna Weber")?;
    let ticks = opened
        .pack
        .tick(&opened.pack.all_keys(), &item_keys::note(person), false);
    ben.add_pack(&opened, &ticks, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("unticked.jsonl"))?
    );
    assert_eq!(read(&ben)?, expected["unticked"]);
    Ok(())
}

/// What the generator's `sent-shopping` fixture reads of the Note `id`.
fn read_shopping_of(store: &Store, id: &str) -> Result<Value, Box<dyn std::error::Error>> {
    let note = Notes::new(store).by_id(id)?.ok_or("the Note")?;
    let utc = |at: DateTime<Utc>| at.naive_utc();
    Ok(json!({
        "text": note.text,
        "unsorted": note.is_unsorted(),
        "list": ShoppingLists::new(store).by_note(id, &utc)?.as_ref().map(shopping_list_json),
    }))
}

/// The parts of a Shopping List in `c`, as the generator lists them.
fn shopping_changes_json(c: &oldbrainfix_core::sent::SentItemChanges) -> Value {
    json!({
        "makesShoppingList": c.makes_shopping_list,
        "makesChecklist": c.makes_checklist,
        "makesPlain": c.makes_plain,
        "linesAdded": c.lines_added.iter().map(|l| json!({
            "id": l.id,
            "text": l.text,
            "reappear": l.reappear.map(Reappear::code),
        })).collect::<Vec<_>>(),
        "linesRenamed": c.lines_renamed.iter().map(|r| json!([r.line, r.before, r.after])).collect::<Vec<_>>(),
        "linesRemoved": c.lines_removed.iter().map(|l| l.id.clone()).collect::<Vec<_>>(),
    })
}

#[test]
fn a_sent_shopping_list_goes_as_the_dart_core_sends_and_takes_it() -> TestResult {
    use oldbrainfix_core::sent;
    let dir = fixtures().join("sent-shopping");
    let expected = read_json(&dir.join("expected.json"))?;
    let clock = held_clock("2026-01-03T12:00:00.000Z")?;
    let at = |time: &str| -> TestResult {
        *clock.lock() = parse_time(time)?;
        Ok(())
    };
    let utc = |at: DateTime<Utc>| at.naive_utc();
    let line =
        |store: &Store, note: &str, text: &str| -> Result<String, Box<dyn std::error::Error>> {
            let list = ShoppingLists::new(store)
                .by_note(note, &utc)?
                .ok_or("a Shopping List")?;
            Ok(list
                .lines
                .iter()
                .find(|l| l.text == text)
                .ok_or("a Line")?
                .id
                .clone())
        };
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    let key = writer_key();
    let note = ada
        .entities_of_type("note")?
        .into_iter()
        .next()
        .ok_or("note")?;

    // Sending writes the same entry and the same file, in format 2.
    counted_ids(&mut ada, 0xa00);
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(lines_after(&ada, mark)?, lines_of(&dir.join("sent.jsonl"))?);
    let file = std::fs::read(dir.join("shopping.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == file);

    // Ben takes it as the Dart core does: every Line open.
    at("2026-01-04T18:00:00.000Z")?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    counted_ids(&mut ben, 0xb00);
    let mark = ben.current_seq()?;
    let opened = ben.open_sent_item(&file)?.map_err(|_| "opened")?;
    assert_eq!(json!(opened.item.shopping), expected["shopping"]);
    let lines: Vec<Value> = opened
        .item
        .lines
        .iter()
        .flatten()
        .map(|l| {
            json!({
                "id": l.id,
                "text": l.text,
                "indent": l.indent,
                "checked": l.checked,
                "reappear": l.reappear.map(Reappear::code),
            })
        })
        .collect();
    assert_eq!(json!(lines), expected["lines"]);
    let got = ben
        .accept_sent_item(&opened.item, false)?
        .ok_or("accepted")?;
    assert_eq!(got, expected["accepted"].as_str().ok_or("accepted")?);
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    assert_eq!(read_shopping_of(&ben, &got)?, expected["first"]);

    // Ben checks a Line and adds one; Ada renames, deletes and adds.
    at("2026-01-05T09:00:00.000Z")?;
    counted_ids(&mut ben, 0xc00);
    let mark = ben.current_seq()?;
    ShoppingLists::new(&ben).check(&line(&ben, &got, "Eggs")?, &utc)?;
    ShoppingLists::new(&ben).add(&got, "Coffee", &utc)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("receiver.jsonl"))?
    );
    at("2026-01-06T10:00:00.000Z")?;
    counted_ids(&mut ada, 0xd00);
    let mark = ada.current_seq()?;
    let lists = ShoppingLists::new(&ada);
    lists.rename(&line(&ada, &note, "Eggs")?, "Free-range eggs")?;
    lists.delete(&line(&ada, &note, "Milk")?)?;
    lists.add(&note, "Tea", &utc)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("changed.jsonl"))?
    );
    at("2026-01-06T11:00:00.000Z")?;
    let mark = ada.current_seq()?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("update.jsonl"))?
    );
    let update = std::fs::read(dir.join("update.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == update);

    // Ben applies it as the Dart core does.
    at("2026-01-07T08:00:00.000Z")?;
    counted_ids(&mut ben, 0xe00);
    let opened = ben.open_sent_item(&update)?.map_err(|_| "update")?;
    let changes = opened.changes.as_ref().ok_or("changes")?;
    assert_eq!(shopping_changes_json(changes), expected["update"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("updated.jsonl"))?
    );
    assert_eq!(read_shopping_of(&ben, &got)?, expected["second"]);

    // Ada turns it back into a plain Note and sends that; Ben applies it.
    at("2026-01-08T07:00:00.000Z")?;
    counted_ids(&mut ada, 0xf00);
    let mark = ada.current_seq()?;
    ShoppingLists::new(&ada).to_plain(&note, &utc)?;
    let item = ada.sent_item_of(&note, false)?;
    assert_eq!(
        lines_after(&ada, mark)?,
        lines_of(&dir.join("plain.jsonl"))?
    );
    let plain = std::fs::read(dir.join("plain.oldbrain"))?;
    assert!(sent::encode(&item, &key, &[], &mut counted_after(0))? == plain);
    at("2026-01-08T12:00:00.000Z")?;
    counted_ids(&mut ben, 0x1000);
    let opened = ben.open_sent_item(&plain)?.map_err(|_| "plain")?;
    let changes = opened.changes.as_ref().ok_or("changes")?;
    assert_eq!(shopping_changes_json(changes), expected["plain"]);
    let mark = ben.current_seq()?;
    ben.accept_sent_item(&opened.item, false)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("plained.jsonl"))?
    );
    assert_eq!(read_shopping_of(&ben, &got)?, expected["third"]);
    Ok(())
}

#[test]
fn code_is_coloured_as_the_dart_core_colours_it() -> TestResult {
    use oldbrainfix_core::highlight::{CodeRegex, CodeSpan, Grammar, Grammars};
    let fixture = read_json(&fixtures().join("highlight.json"))?;
    let grammars = Grammars::built_in();
    // The built-in grammars, all read, in the same order.
    let listed: Vec<Value> = grammars
        .all
        .iter()
        .map(|g| json!({"name": g.name, "scope": g.scope, "fenceNames": g.file_extensions}))
        .collect();
    assert_eq!(Value::Array(listed), fixture["grammars"]);
    assert_eq!(grammars.all.len(), 15);
    // Spans in code points, as the fixture counts them.
    let points = |text: &str, spans: Vec<CodeSpan>| -> Value {
        let point = |byte: usize| text[..byte].chars().count();
        Value::Array(
            spans
                .iter()
                .map(|s| json!([point(s.start), point(s.end), s.colour.name()]))
                .collect(),
        )
    };
    for sample in fixture["samples"].as_array().ok_or("samples")? {
        let scope = sample["scope"].as_str().ok_or("scope")?;
        let text = sample["text"].as_str().ok_or("text")?;
        let g = grammars.by_scope(Some(scope)).ok_or("the grammar")?;
        assert!(
            !sample["spans"].as_array().ok_or("spans")?.is_empty(),
            "{scope}"
        );
        assert_eq!(points(text, g.colour(text)), sample["spans"], "{scope}");
    }
    for corner in fixture["corners"].as_array().ok_or("corners")? {
        let g = Grammar::parse(corner["grammar"].as_str().ok_or("grammar")?)
            .map_err(|e| format!("{e:?}"))?;
        let text = corner["text"].as_str().ok_or("text")?;
        assert_eq!(
            points(text, g.colour(text)),
            corner["spans"],
            "{}",
            corner["about"]
        );
    }
    for fence in fixture["fences"].as_array().ok_or("fences")? {
        let name = fence["name"].as_str().ok_or("name")?;
        assert_eq!(
            json!(grammars.for_fence(name).map(|g| &g.scope)),
            fence["scope"],
            "{name}"
        );
    }
    for guess in fixture["guesses"].as_array().ok_or("guesses")? {
        let text = guess["text"].as_str().ok_or("text")?;
        assert_eq!(
            json!(grammars.guess(text).map(|g| &g.scope)),
            guess["scope"],
            "{text}"
        );
    }
    for refused in fixture["refused"].as_array().ok_or("refused")? {
        let source = refused["grammar"].as_str().ok_or("grammar")?;
        assert_eq!(
            json!(Grammar::parse(source).is_err()),
            refused["refused"],
            "{}",
            refused["about"]
        );
    }
    for regex in fixture["regexes"].as_array().ok_or("regexes")? {
        let source = regex["regex"].as_str().ok_or("regex")?;
        assert_eq!(
            json!(CodeRegex::parse(source).is_err()),
            regex["refused"],
            "{source}"
        );
    }
    Ok(())
}

/// A value of the AXT library as JSON in the form of the Dart library's
/// generic values: an enum by its symbol, a union by its branch's value.
fn axt_json(value: &axt_protocol::Value) -> Value {
    use axt_protocol::Value as V;
    match value {
        V::Null => Value::Null,
        V::Boolean(b) => json!(b),
        V::Int(i) => json!(i),
        V::Long(l) => json!(l),
        V::Float(f) => json!(f),
        V::Double(d) => json!(d),
        V::Bytes(b) | V::Fixed(b) => json!(hex::encode(b)),
        V::String(s) => json!(s),
        V::Enum { symbol, .. } => json!(symbol),
        V::Array(items) => Value::Array(items.iter().map(axt_json).collect()),
        V::Map(entries) => Value::Object(
            entries
                .iter()
                .map(|(k, v)| (k.clone(), axt_json(v)))
                .collect(),
        ),
        V::Record(fields) => Value::Object(
            fields
                .iter()
                .map(|(k, v)| (k.clone(), axt_json(v)))
                .collect(),
        ),
        V::Union { value, .. } => axt_json(value),
    }
}

/// An AXT file as the generator's `_axtFileJson` writes it.
fn axt_file_json(file: &oldbrainfix_core::axt::AxtFile) -> Value {
    let mut json = axt_file_json_without_measures(file);
    // A numeric Measurement's entry (obf-1290), only where there is one.
    for (r, out) in file.records.iter().zip(
        json["records"]
            .as_array_mut()
            .map(|a| a.iter_mut())
            .into_iter()
            .flatten(),
    ) {
        if let (Some(m), Some(draft)) = (
            r.draft.as_ref().and_then(|d| d.measure.as_ref()),
            out["draft"].as_object_mut(),
        ) {
            draft.insert(
                "measure".into(),
                json!({
                    "quantity": m.quantity,
                    "unit": m.unit,
                    "value": m.value,
                    "at": dart_iso(m.at),
                    "line": m.line,
                }),
            );
        }
    }
    json
}

fn axt_file_json_without_measures(file: &oldbrainfix_core::axt::AxtFile) -> Value {
    json!({
        "sender": file.sender,
        "shortFingerprint": file.short_fingerprint,
        "appName": file.app_name,
        "fromOwnDevice": file.from_own_device,
        "asks": file.asks,
        "records": file.records.iter().map(|r| json!({
            "id": r.id,
            "version": r.version,
            "type": r.type_name,
            "result": r.result,
            "kind": r.kind.code(),
            "noteId": r.note_id,
            "kept": r.kept,
            "draft": r.draft.as_ref().map(|d| json!({
                "text": d.text,
                "format": d.format,
                "schedule": d.schedule.as_ref().map(|s| json!({
                    "start": s.start.to_string(),
                    "times": s.times.iter().map(|t| t.to_string()).collect::<Vec<_>>(),
                    "rule": s.rule.as_ref().map(|r| r.format()),
                })),
                "done": d.done,
                "doneAt": d.done_at.map(dart_iso),
                "headsUps": d.heads_ups,
                "person": d.person.as_ref().map(|p| json!({
                    "prefix": p.prefix,
                    "givenName": p.given_name,
                    "middleName": p.middle_name,
                    "familyName": p.family_name,
                    "suffix": p.suffix,
                    "birthday": p.birthday.map(|b| b.value()),
                    "phones": p.phones.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                    "emails": p.emails.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                    "addresses": p.addresses.iter().map(|x| x.to_json()).collect::<Vec<_>>(),
                })),
                "relations": d.relations.iter().map(|x| json!({
                    "id": x.id,
                    "kind": x.kind,
                    "target": x.target,
                    "sender": x.sender,
                    "note": x.note,
                })).collect::<Vec<_>>(),
            })),
        })).collect::<Vec<_>>(),
    })
}

/// AXT files (obf-1144, ADR 0056): Ada's Notes go as the records the
/// Dart core makes of them; the files of both cores and of another app
/// read as the Dart core reads them; Ben takes them into the same
/// entries, and another person's `axtFrom` counts for nothing. With
/// `UPDATE_AXT=1`, or when it is missing, this writes
/// `tests/axt/from-rust.axt` again, which the generator then reads.
#[test]
fn axt_files_go_as_the_dart_core_writes_reads_and_takes_them() -> TestResult {
    use oldbrainfix_core::axt::{self, AxtFrom};
    let dir = fixtures().join("axt");
    let files = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/axt");
    let expected = read_json(&dir.join("expected.json"))?;
    let times = &expected["times"];
    let clock = held_clock(times["taken"].as_str().ok_or("taken")?)?;

    // Ada's Notes, each the same record, the types and the manifest too.
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    // Her Profile, made after her Notes, and its AXT key (ADR 0084) of
    // the generator's counted bytes, which signs every file of hers.
    counted_ids(&mut ada, 0x1f00);
    oldbrainfix_core::OwnProfile::new(&ada).apply_defaults("Ada", None)?;
    ada.make_axt_key(&mut counted_after(8100))?;
    let axt_key = &expected["axtKey"];
    assert_eq!(
        json!(ada.local_setting(axt::AXT_KEY_SETTING)?),
        axt_key["setting"]
    );
    assert_eq!(json!(ada.axt_key_to_send()?), axt_key["toSend"]);
    assert_eq!(
        json!(ada.axt_public_key()?.map(hex::encode)),
        axt_key["publicKey"]
    );
    // Another Device of hers takes AXT keys as they are sent.
    let held = clock.clone();
    let mut twin = Store::in_memory(Box::new(move || *held.lock()), || {
        Ok(SigningKey::from_seed([98; 32]))
    })?;
    counted_ids(&mut twin, 0x1f10);
    oldbrainfix_core::OwnProfile::new(&twin).apply_defaults("Ada", None)?;
    for take in expected["takes"].as_array().ok_or("takes")? {
        if let Some(plant) = take["plant"].as_str() {
            twin.set_local_setting(axt::AXT_KEY_SETTING, plant)?;
        }
        let case = take["case"].as_str().ok_or("case")?;
        assert_eq!(
            json!(twin.take_axt_key(Some(&take["sent"]))?),
            take["taken"],
            "{case}"
        );
        assert_eq!(
            json!(twin.local_setting(axt::AXT_KEY_SETTING)?),
            take["held"],
            "{case}"
        );
        assert_eq!(json!(twin.axt_key_to_send()?), take["toSend"], "{case}");
    }
    let fingerprints: serde_json::Map<String, Value> = axt::type_descriptions()?
        .iter()
        .map(|d| (d.name().to_string(), json!(hex::encode(d.fingerprint().0))))
        .collect();
    assert_eq!(Value::Object(fingerprints), expected["fingerprints"]);
    assert_eq!(axt_json(&axt::axt_manifest()), expected["manifest"]);
    let ids: Vec<String> = expected["notes"]
        .as_array()
        .ok_or("notes")?
        .iter()
        .filter_map(|id| id.as_str().map(str::to_string))
        .collect();
    for id in &ids {
        for type_name in axt::types::TAKEN {
            assert_eq!(
                json!(axt::record_id(id, type_name)),
                expected["ids"][id][type_name],
                "{id}"
            );
        }
        let record = ada
            .axt_record_of(id)?
            .map(|(t, v)| json!({"type": t, "value": axt_json(&v)}));
        let want = expected["records"].get(id).cloned();
        assert_eq!(record, want, "{id}");
    }
    let ours = files.join("from-rust.axt");
    if !ours.exists() || std::env::var("UPDATE_AXT").as_deref() == Ok("1") {
        std::fs::create_dir_all(&files)?;
        std::fs::write(&ours, ada.axt_write(&ids)?)?;
    }

    // Ben reads each file as the Dart core does.
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    let utc = |at: DateTime<Utc>| at.naive_utc();
    let mut opened = BTreeMap::new();
    for (name, want) in expected["read"].as_object().ok_or("read")? {
        let bytes = std::fs::read(files.join(format!("{name}.axt")))?;
        let file = ben.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
        assert_eq!(&axt_file_json(&file), want, "{name}");
        opened.insert(name.clone(), file);
    }
    // Both cores' files are Ada's own, by her AXT key.
    for (name, own) in expected["own"].as_object().ok_or("own")? {
        let bytes = std::fs::read(files.join(format!("{name}.axt")))?;
        let file = ada.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?;
        assert_eq!(&json!(file.from_own_device), own, "{name}");
        assert_eq!(json!(file.sender), axt_key["publicKey"], "{name}");
    }
    // The desktop core's file reads to the Notes it was written from, as
    // the Dart core's does.
    let records = |name: &str| -> Vec<Value> {
        expected["read"][name]["records"]
            .as_array()
            .map(|r| r.iter().map(|r| r["draft"].clone()).collect())
            .unwrap_or_default()
    };
    assert_eq!(records("from-rust"), records("from-dart"));

    // Ben takes the catalog into Vet and the desktop core's file into
    // Unsorted, the same entries.
    counted_ids(&mut ben, 0x2000);
    let vet = Places::new(&ben).add_area("Vet")?;
    assert_eq!(json!(vet.id), expected["vet"]);
    let mark = ben.current_seq()?;
    let all = |name: &str| -> Vec<String> {
        opened
            .get(name)
            .map(|f| f.records.iter().map(|r| r.id.clone()).collect())
            .unwrap_or_default()
    };
    let catalog = opened.get("catalog").ok_or("catalog")?;
    let taken_catalog = ben.axt_take(catalog, &all("catalog"), Some(&vet.id))?;
    let from_rust = opened.get("from-rust").ok_or("from-rust")?;
    let taken_rust = ben.axt_take(from_rust, &all("from-rust"), None)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("taken.jsonl"))?
    );
    assert_eq!(json!(taken_catalog), expected["takenCatalog"]);
    assert_eq!(json!(taken_rust), expected["takenRust"]);
    let from_of = |ben: &Store| -> Result<Value, Box<dyn std::error::Error>> {
        let mut from = serde_json::Map::new();
        for id in taken_catalog.iter().chain(&taken_rust) {
            from.insert(
                id.clone(),
                json!(ben.axt_from(id)?.map(|f: AxtFrom| f.encode())),
            );
        }
        Ok(Value::Object(from))
    };
    assert_eq!(from_of(&ben)?, expected["from"]);
    *clock.lock() = parse_time(times["foreign"].as_str().ok_or("foreign")?)?;
    let plain = Notes::new(&ben).capture("Milk", None, None)?;
    assert_eq!(json!(plain.id), expected["plain"]);
    insert_lines(&ben, &dir.join("foreign.jsonl"))?;
    assert_eq!(from_of(&ben)?, expected["fromAfterForeign"]);
    assert_eq!(ben.axt_from(&plain.id)?, None);

    // Later files of both senders (obf-1147): Ben changes Garden and
    // checks off the first Pills, reads the desktop core's file again and
    // the later ones as the Dart core reads them, takes every record of
    // them an hour later into the same entries, and reads Ada's again.
    let changed = &expected["changed"];
    *clock.lock() = parse_time(changed["at"].as_str().ok_or("at")?)?;
    let mark = ben.current_seq()?;
    let (Some(garden), Some(pills)) = (taken_rust.get(1), taken_rust.get(3)) else {
        return Err("garden and pills".into());
    };
    assert_eq!(json!(garden), changed["garden"]);
    Notes::new(&ben).edit(garden, "# Garden\nWater the roses today")?;
    let routine = Routines::new(&ben).of_note(pills)?.pop().ok_or("pills")?;
    assert_eq!(json!(routine.id), changed["pills"]);
    Routines::new(&ben).mark_done(
        &routine.id,
        &Occurrence::new(Day::new(2026, 11, 1), ClockTime::new(8, 0)),
        None,
    )?;
    let read = |name: &str| -> Result<oldbrainfix_core::axt::AxtFile, Box<dyn std::error::Error>> {
        let bytes = std::fs::read(files.join(format!("{name}.axt")))?;
        Ok(ben.axt_read(&bytes, &utc)?.map_err(|_| "no AXT file")?)
    };
    assert_eq!(axt_file_json(&read("from-rust")?), expected["again"]);
    let later = read("later")?;
    assert_eq!(axt_file_json(&later), expected["later"]["later"]);
    let catalog_later = read("catalog-later")?;
    assert_eq!(
        axt_file_json(&catalog_later),
        expected["later"]["catalog-later"]
    );
    *clock.lock() = parse_time(expected["laterAt"].as_str().ok_or("laterAt")?)?;
    let ids_of = |file: &oldbrainfix_core::axt::AxtFile| -> Vec<String> {
        file.records.iter().map(|r| r.id.clone()).collect()
    };
    let taken_later = ben.axt_take(&later, &ids_of(&later), None)?;
    let taken_catalog_later = ben.axt_take(&catalog_later, &ids_of(&catalog_later), None)?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("later.jsonl"))?
    );
    assert_eq!(json!(taken_later), expected["takenLater"]);
    assert_eq!(json!(taken_catalog_later), expected["takenCatalogLater"]);
    assert_eq!(axt_file_json(&read("later")?), expected["laterAgain"]);
    let mut from = serde_json::Map::new();
    for id in taken_catalog.iter().chain(&taken_rust).chain(&taken_later) {
        from.insert(
            id.clone(),
            json!(ben.axt_from(id)?.map(|f: AxtFrom| f.encode())),
        );
    }
    assert_eq!(Value::Object(from), expected["fromAfterLater"]);

    // The catalog's file of other types (obf-1033, ADR 0085): Ben reads
    // it as the Dart core does and takes every record into Vet, the
    // Visits into Unsorted, into the same entries and Relations.
    let types = &expected["types"];
    *clock.lock() = parse_time(types["at"].as_str().ok_or("types at")?)?;
    let file = read("types")?;
    assert_eq!(axt_file_json(&file), types["read"]);
    let mark = ben.current_seq()?;
    let taken_types = ben.axt_take(&file, &ids_of(&file), Some(&vet.id))?;
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("types.jsonl"))?
    );
    assert_eq!(json!(taken_types), types["taken"]);
    let mut relations = serde_json::Map::new();
    for id in &taken_types {
        let held = oldbrainfix_core::relations::Relations::new(&ben).held_by(id)?;
        relations.insert(
            id.clone(),
            json!(
                held.iter()
                    .map(|r| json!([r.id, r.kind, r.target, r.note]))
                    .collect::<Vec<_>>()
            ),
        );
    }
    assert_eq!(Value::Object(relations), types["relations"]);

    // The catalog's file of a cat (obf-1289): Ben reads it as the Dart
    // core does and takes every record into Vet, into the same entries,
    // each linked record a part of the Pet's Note.
    let pets = &expected["pets"];
    *clock.lock() = parse_time(pets["at"].as_str().ok_or("pets at")?)?;
    let file = read("pets")?;
    assert_eq!(axt_file_json(&file), pets["read"]);
    let mark = ben.current_seq()?;
    let taken_pets = ben.axt_take(&file, &ids_of(&file), Some(&vet.id))?;
    assert_eq!(lines_after(&ben, mark)?, lines_of(&dir.join("pets.jsonl"))?);
    assert_eq!(json!(taken_pets), pets["taken"]);
    let relations_of = oldbrainfix_core::relations::Relations::new(&ben);
    let mut relations = serde_json::Map::new();
    let mut parts = serde_json::Map::new();
    for id in &taken_pets {
        let held = relations_of.held_by(id)?;
        relations.insert(
            id.clone(),
            json!(
                held.iter()
                    .map(|r| json!([r.id, r.kind, r.target, r.note]))
                    .collect::<Vec<_>>()
            ),
        );
        parts.insert(
            id.clone(),
            json!(
                relations_of
                    .parts_of(id, &HashSet::new())?
                    .iter()
                    .map(|p| p.other.id.clone())
                    .collect::<Vec<_>>()
            ),
        );
    }
    assert_eq!(Value::Object(relations), pets["relations"]);
    assert_eq!(Value::Object(parts), pets["parts"]);
    Ok(())
}

/// Logins going out (obf-1200, ADR 0064), as the generator's
/// `_loginExportsFixture` sends them: each export without and with the
/// secrets, the Pack of the Area and the Sent Items byte for byte, and
/// Ben taking them in to the same entries.
#[test]
fn logins_go_out_as_the_dart_core_exports_them() -> TestResult {
    use oldbrainfix_core::logins::Logins;
    use oldbrainfix_core::packs::EXTENSION;
    use oldbrainfix_core::{sent, share};
    let dir = fixtures().join("login-exports");
    let expected = read_json(&dir.join("expected.json"))?;
    let times = &expected["times"];
    let clock = held_clock(times["made"].as_str().ok_or("made")?)?;
    let held = clock.clone();
    let mut ada = Store::in_memory(Box::new(move || *held.lock()), || Ok(writer_key()))?;
    ada.set_local_setting("author", "Ada")?;
    insert_lines(&ada, &dir.join("sender.jsonl"))?;
    let settings = read_json(&dir.join("settings.json"))?;
    for pair in settings.as_array().ok_or("settings")? {
        ada.set_local_setting(
            pair[0].as_str().ok_or("a key")?,
            pair[1].as_str().ok_or("a value")?,
        )?;
    }
    let ids: Vec<String> = expected["notes"]
        .as_array()
        .ok_or("notes")?
        .iter()
        .filter_map(|id| id.as_str().map(str::to_string))
        .collect();
    let [bank, shop, _] = ids.as_slice() else {
        return Err("three Notes".into());
    };
    let logins = Logins::new(&ada);
    let mut holding = ids.clone();
    holding.push(bank.clone());
    assert_eq!(json!(logins.holds_logins(&holding)?), expected["holds"]);
    let notes = Notes::new(&ada);
    for id in &ids {
        let note = notes.by_id(id)?.ok_or("the Note")?;
        let sections = notes.sections(id)?;
        let mut texts = serde_json::Map::new();
        let mut shares = serde_json::Map::new();
        let mut records = serde_json::Map::new();
        for (name, secrets) in [("without", false), ("with", true)] {
            let text = logins.export_text(id, secrets)?;
            texts.insert(name.into(), json!(text));
            let date = |at: DateTime<Utc>| dart_iso(at);
            let shared = match &text {
                Some(text) => share::login_share(&note, text, &sections, date),
                None => share::note_share(&note, &sections, date),
            };
            shares.insert(name.into(), share_json(&shared));
            let record = ada
                .axt_record_with(id, secrets)?
                .map(|(t, v)| json!({"type": t, "value": axt_json(&v)}));
            records.insert(name.into(), json!(record));
        }
        assert_eq!(Value::Object(texts), expected["texts"][id], "{id}");
        assert_eq!(Value::Object(shares), expected["shares"][id], "{id}");
        assert_eq!(Value::Object(records), expected["records"][id], "{id}");
    }

    // The Pack of the Area, without and with the secrets, byte for byte.
    let area = Places::new(&ada)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Passwords")
        .ok_or("Passwords")?;
    let none = std::collections::HashSet::new();
    let mut pack_files = Vec::new();
    for (name, secrets) in [("without", false), ("with", true)] {
        let pack = ada.pack_of_with(&area.id, &none, secrets)?;
        assert_eq!(json!(pack.logins()), expected["packLogins"][name]);
        let bytes = ada.write_pack(&pack, &pack.export_ticks(), false)?;
        assert!(
            bytes == std::fs::read(dir.join(format!("{name}.{EXTENSION}")))?,
            "{name}"
        );
        pack_files.push(bytes);
    }

    // Her Sent Items, signed only, and the entries sending writes.
    counted_ids(&mut ada, 0x500);
    let mark = ada.current_seq()?;
    let key = writer_key();
    let mut files = Vec::new();
    for (i, (id, secrets)) in [(bank, false), (bank, true), (shop, true)]
        .into_iter()
        .enumerate()
    {
        let item = ada.sent_item_with(id, false, secrets)?;
        let bytes = sent::encode(&item, &key, &[], &mut counted_after(0))?;
        let name = format!("{i}-{}", if secrets { "with" } else { "without" });
        assert!(
            bytes == std::fs::read(dir.join(format!("{name}.{}", sent::EXTENSION)))?,
            "{name}"
        );
        files.push(bytes);
    }
    assert_eq!(lines_after(&ada, mark)?, lines_of(&dir.join("sent.jsonl"))?);

    // Ben accepts each in turn, then adds both Packs: the same entries.
    *clock.lock() = parse_time(times["added"].as_str().ok_or("added")?)?;
    let held = clock.clone();
    let mut ben = Store::in_memory(Box::new(move || *held.lock()), || Ok(joiner_key()))?;
    ben.set_local_setting("author", "Ben")?;
    counted_ids(&mut ben, 0x600);
    let mark = ben.current_seq()?;
    let mut accepted = Vec::new();
    for bytes in &files {
        let opened = ben.open_sent_item(bytes)?.map_err(|_| "opened")?;
        accepted.push(ben.accept_sent_item(&opened.item, false)?);
    }
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("accepted.jsonl"))?
    );
    assert_eq!(json!(accepted), expected["accepted"]);
    counted_ids(&mut ben, 0x700);
    let mark = ben.current_seq()?;
    let wall = |at: DateTime<Utc>| at.naive_utc();
    for bytes in &pack_files {
        let opened = ben.open_pack(bytes)?.map_err(|e| e.name())?;
        let all = opened.pack.all_keys();
        ben.add_pack(&opened, &all, true, &wall, "Pack", "From a Pack")?;
    }
    assert_eq!(
        lines_after(&ben, mark)?,
        lines_of(&dir.join("added.jsonl"))?
    );
    let mut held_logins = serde_json::Map::new();
    for n in Notes::new(&ben).all()? {
        if let Some(login) = Logins::new(&ben).by_note(&n.id)? {
            held_logins.insert(
                n.id.clone(),
                json!({
                    "text": n.text,
                    "username": login.username,
                    "password": login.password,
                    "addresses": login.addresses,
                    "oneTimeCode": login.one_time_code,
                }),
            );
        }
    }
    assert_eq!(Value::Object(held_logins), expected["logins"]);
    Ok(())
}

/// Each Mail of `mail/inputs` reads into what the Dart core read it into
/// (obf-1323): its key, subject, sender, date, format and Note text, and
/// its photos and files by SHA-256 and size.
#[test]
fn mails_read_as_the_dart_core_reads_them() -> TestResult {
    use sha2::{Digest, Sha256};
    let dir = fixtures().join("mail");
    let expected = read_json(&dir.join("mail.json"))?;
    let expected = expected.as_object().ok_or("mail.json is an object")?;
    assert!(!expected.is_empty());
    let blob =
        |bytes: &[u8]| json!({"sha256": hex::encode(Sha256::digest(bytes)), "size": bytes.len()});
    for (name, want) in expected {
        let raw = std::fs::read(dir.join("inputs").join(name))?;
        let got = match oldbrainfix_core::MailNote::read(&raw) {
            None => Value::Null,
            Some(mail) => json!({
                "cut": mail.cut,
                "date": mail.date.map(dart_iso),
                "files": mail.files.iter().map(|f| {
                    let mut file = blob(&f.bytes);
                    file["mediaType"] = json!(f.media_type);
                    file["name"] = json!(f.name);
                    file
                }).collect::<Vec<_>>(),
                "format": mail.format,
                "from": mail.from,
                "key": mail.key,
                "photos": mail.photos.iter().map(|p| blob(p.as_slice())).collect::<Vec<_>>(),
                "subject": mail.subject,
                "text": mail.text(),
            }),
        };
        assert_eq!(&got, want, "{name}");
    }
    Ok(())
}
