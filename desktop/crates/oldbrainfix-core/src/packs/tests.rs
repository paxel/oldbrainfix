// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::people::PersonFilter;
use crate::store::tests::ticking;
use crate::{ClockTime, OwnProfile, Recurrence};
use chrono::TimeZone;
use std::sync::Arc;
use std::sync::atomic::AtomicI64;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

fn wall(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device of its own person named `name`.
fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    OwnProfile::new(&store).rename(name)?;
    Ok(store)
}

fn own_id(store: &Store) -> Made<String> {
    Ok(OwnProfile::new(store).get()?.ok_or("a Profile")?.id)
}

fn bytes(seed: usize, length: usize) -> Vec<u8> {
    (0..length).map(|i| ((seed + i) % 251) as u8).collect()
}

/// The payload of the Pack file `bytes`, as a text.
fn payload_of(bytes: &[u8]) -> Made<String> {
    let json: Value = serde_json::from_slice(bytes)?;
    Ok(json["pack"].as_str().ok_or("a payload")?.to_string())
}

/// Ann's Health: a Note of the Area itself, and in its Topic Running
/// a Tally, a Session picking it and a Tally of her Garden, a
/// Checklist and a Note with a photo, a recording and their texts.
struct Health {
    area: String,
    running: String,
    plain: String,
    tally: String,
    session: String,
    checklist: String,
    media: String,
}

fn health(ann: &Store) -> Made<Health> {
    let places = Places::new(ann);
    let notes = Notes::new(ann);
    let area = places.add_area("Health")?;
    let running = places.add_topic(&area.id, "Running")?;
    let garden_area = places.add_area("Garden")?;
    let plain = notes.capture("Drink water", Some(&area.id), None)?;
    let tally = notes.capture("Laps", Some(&running.id), None)?;
    Tallies::new(ann).add_field(&tally.id, "Laps", "", Some(10.0), None)?;
    let garden = notes.capture("Digging", Some(&garden_area.id), None)?;
    Tallies::new(ann).add_field(&garden.id, "Minutes", "min", None, None)?;
    let session = notes.capture("Training", Some(&running.id), None)?;
    Sessions::new(ann).make(
        &session.id,
        &[tally.id.clone(), garden.id.clone()],
        1,
        SessionRule::Rolling,
    )?;
    let checklist = notes.capture("Bag\nShoes\nBottle", Some(&running.id), None)?;
    Checklists::new(ann).make(&checklist.id)?;
    let media = notes.capture_with(
        "Route",
        Some(&running.id),
        None,
        &[bytes(1, 300)],
        &[bytes(2, 600)],
    )?;
    let m = notes.by_id(&media.id)?.ok_or("the Note")?;
    // Texts beside the files, as versions before obf-1234 kept them.
    let ocr = crate::notes::keys::ocr(&m.photos[0]);
    ann.append(&media.id, &ocr, Some("Map text"), None)?;
    let heard = crate::notes::keys::transcript(&m.recordings[0]);
    ann.append(&media.id, &heard, Some("Go left"), None)?;
    Ok(Health {
        area: area.id,
        running: running.id,
        plain: plain.id,
        tally: tally.id,
        session: session.id,
        checklist: checklist.id,
        media: media.id,
    })
}

/// The Note of `pack` whose text starts with `text`.
fn index_of(pack: &Pack, text: &str) -> Made<usize> {
    Ok(pack
        .notes
        .iter()
        .position(|n| n.text.starts_with(text))
        .ok_or("the Note")?)
}

fn opened(store: &Store, bytes: &[u8]) -> Made<OpenedPack> {
    Ok(store
        .open_pack(bytes)?
        .map_err(|e| format!("not opened: {}", e.name()))?)
}

fn add(store: &Store, opened: &OpenedPack, claim: bool) -> Result<PackAdded> {
    store.add_pack(
        opened,
        &opened.pack.all_keys(),
        claim,
        &wall,
        "Pack",
        "From a Pack",
    )
}

fn refused(store: &Store, bytes: &[u8]) -> Made<Option<PackError>> {
    Ok(store.open_pack(bytes)?.err())
}

fn texts(store: &Store) -> Made<Vec<Note>> {
    Ok(Notes::new(store).all()?)
}

#[test]
fn the_tree_of_an_area_holds_its_notes_then_its_topics_and_a_tally_from_outside_under_its_session()
-> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.area, &HashSet::new())?;
    let tree = pack.tree();
    assert_eq!(tree.len(), 1);
    let area = &tree[0];
    assert_eq!(area.kind, PackItemKind::Area);
    assert_eq!(pack.areas[0].name, "Health");
    let kinds: Vec<_> = area.children.iter().map(|i| i.kind).collect();
    assert_eq!(kinds, [PackItemKind::Note, PackItemKind::Topic]);
    let text = |i: &PackItem| i.note.map(|n| pack.notes[n].text.clone());
    assert_eq!(text(&area.children[0]).as_deref(), Some("Drink water"));
    let topic = &area.children[1];
    let in_topic: Vec<_> = topic.children.iter().filter_map(text).collect();
    for t in ["Laps", "Training", "Route"] {
        assert!(in_topic.iter().any(|n| n.starts_with(t)), "{t}");
    }
    assert!(!in_topic.iter().any(|n| n == "Digging"));
    let session = topic
        .children
        .iter()
        .find(|i| text(i).as_deref() == Some("Training"))
        .ok_or("the Session")?;
    let under: Vec<_> = session.children.iter().filter_map(text).collect();
    assert_eq!(under, ["Digging"]);
    let garden = &pack.notes[index_of(&pack, "Digging")?];
    assert!(garden.outside);
    assert_eq!(pack.areas[garden.area.ok_or("an Area")?].name, "Garden");

    // From a Topic only its Notes; from a Note that Note and the
    // Tallies its Session picks from.
    let of_topic = ann.pack_of(&h.running, &HashSet::new())?;
    assert!(!of_topic.notes.iter().any(|n| n.text == "Drink water"));
    let of_note = ann.pack_of(&h.session, &HashSet::new())?;
    let all: Vec<_> = of_note.notes.iter().map(|n| n.text.as_str()).collect();
    assert_eq!(all, ["Training", "Laps", "Digging"]);
    assert!(of_note.notes[1..].iter().all(|n| n.outside));
    Ok(())
}

#[test]
fn the_pack_of_everything_follows_the_persons_order_and_the_name_shown() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    PersonSettings::new(&ann).move_area(&h.area, 0)?;
    let places = Places::new(&ann);
    let notes = Notes::new(&ann);
    notes.capture("Boxes", Some(&places.add_area("attic")?.id), None)?;
    notes.capture("Tyres", Some(&places.add_area("Bike")?.id), None)?;
    let names =
        |pack: &Pack| -> Vec<String> { pack.areas.iter().map(|a| a.name.clone()).collect() };
    let pack = ann.pack_of_all(&HashSet::new())?;
    assert_eq!(names(&pack), ["Health", "Garden", "attic", "Bike"]);
    let shown = ann.pack_of_all_by(&HashSet::new(), |a| {
        if a.name == "attic" {
            "Loft".to_string()
        } else {
            a.name.clone()
        }
    })?;
    assert_eq!(names(&shown), ["Health", "Garden", "Bike", "attic"]);
    Ok(())
}

#[test]
fn the_pack_of_everything_holds_every_open_area_by_name_then_the_notes_without_one() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let notes = Notes::new(&ann);
    notes.capture("Loose thought", None, None)?;
    // Filed by another Device into a place deleted here meanwhile.
    let stray = notes.capture("Stray", None, None)?;
    ann.append(&stray.id, note_keys::PLACE, Some("gone"), None)?;
    let trashed = notes.capture("Gone", Some(&h.area), None)?;
    notes.trash(&trashed.id)?;
    let pack = ann.pack_of_all(&HashSet::new())?;
    let areas: Vec<_> = pack.areas.iter().map(|a| a.name.as_str()).collect();
    assert_eq!(areas, ["Garden", "Health"]);
    let tree = pack.tree();
    let kinds: Vec<_> = tree.iter().map(|i| i.kind).collect();
    assert_eq!(
        kinds,
        [
            PackItemKind::Area,
            PackItemKind::Area,
            PackItemKind::Note,
            PackItemKind::Note
        ]
    );
    let text = |i: &PackItem| i.note.map(|n| pack.notes[n].text.clone());
    let loose: Vec<_> = tree[2..].iter().filter_map(text).collect();
    assert_eq!(loose, ["Stray", "Loose thought"]);
    assert!(!pack.notes.iter().any(|n| n.text == "Gone"));
    assert!(!pack.notes.iter().any(|n| n.outside));
    assert_eq!(pack.notes[0].text, "Digging");
    assert_eq!(pack.notes.len(), 8);

    let garden = Places::new(&ann)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Garden")
        .ok_or("Garden")?;
    let closed = ann.pack_of_all(&HashSet::from([garden.id]))?;
    let areas: Vec<_> = closed.areas.iter().map(|a| a.name.as_str()).collect();
    assert_eq!(areas, ["Health"]);
    assert!(!closed.notes.iter().any(|n| n.text == "Digging"));
    let session = &closed.notes[index_of(&closed, "Training")?];
    let pool = session.session.as_ref().map(|s| s.pool.clone());
    assert_eq!(pool, Some(vec![index_of(&closed, "Laps")?]));
    Ok(())
}

#[test]
fn a_tally_of_a_closed_area_never_goes_along_with_a_session() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let garden = Places::new(&ann)
        .areas()?
        .into_iter()
        .find(|a| a.name == "Garden")
        .ok_or("Garden")?;
    let pack = ann.pack_of(&h.session, &HashSet::from([garden.id]))?;
    let all: Vec<_> = pack.notes.iter().map(|n| n.text.as_str()).collect();
    assert_eq!(all, ["Training", "Laps"]);
    let pool = pack.notes[0].session.as_ref().map(|s| s.pool.clone());
    assert_eq!(pool, Some(vec![1]));
    let areas: Vec<_> = pack.areas.iter().map(|a| a.name.as_str()).collect();
    assert_eq!(areas, ["Health"]);
    Ok(())
}

#[test]
fn everything_is_ticked_but_reminders_and_files_and_the_size_follows_the_ticks() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let routines = Routines::new(&ann);
    let eight = ClockTime::new(8, 0).ok_or("a time")?;
    let daily = Recurrence::parse("FREQ=DAILY")?;
    let schedule = Schedule::new(Day::new(2026, 3, 2), &[eight], Some(daily));
    routines.spawn(&h.plain, &schedule.ok_or("a schedule")?)?;
    let once = Schedule::new(Day::new(2026, 3, 9), &[eight], None);
    routines.spawn(&h.plain, &once.ok_or("a schedule")?)?;
    let pack = ann.pack_of(&h.area, &HashSet::new())?;
    let ticks = pack.export_ticks();
    let p = index_of(&pack, "Drink water")?;
    let m = index_of(&pack, "Route")?;
    let schedules = &pack.notes[p].routines;
    let daily = schedules.iter().position(|r| !r.once()).ok_or("daily")?;
    let once = schedules.iter().position(|r| r.once()).ok_or("once")?;
    assert!(ticks.contains(&item_keys::routine(p, daily)));
    assert!(!ticks.contains(&item_keys::routine(p, once)));
    assert!(!ticks.contains(&item_keys::photo(m, 0)));
    assert!(!ticks.contains(&item_keys::recording(m, 0)));
    assert!(ticks.contains(&item_keys::photo_text(m, 0)));
    assert!(ticks.contains(&item_keys::transcript(m, 0)));
    let before = pack.size(&ticks);
    let mut with_photo = ticks.clone();
    with_photo.insert(item_keys::photo(m, 0));
    assert_eq!(pack.size(&with_photo) - before, 400);
    assert!(pack.size(&pack.all_keys()) > pack.size(&with_photo));
    assert_eq!(pack.size(&PackTicks::new()), 0);
    // A file of a Note not ticked counts for nothing.
    let without = pack.tick(&ticks, &item_keys::note(m), false);
    let mut photo_alone = without.clone();
    photo_alone.insert(item_keys::photo(m, 0));
    assert_eq!(pack.size(&photo_alone), pack.size(&without));
    Ok(())
}

#[test]
fn ticking_a_session_ticks_its_pool_and_unticking_its_last_tally_unticks_it() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.session, &HashSet::new())?;
    let (s, laps, digging) = (item_keys::note(0), item_keys::note(1), item_keys::note(2));
    let mut ticks = pack.tick(&PackTicks::new(), &s, true);
    assert!(ticks.contains(&laps) && ticks.contains(&digging));
    ticks = pack.tick(&ticks, &laps, false);
    assert!(ticks.contains(&s));
    let picked = pack.picked(&ticks);
    assert_eq!(
        picked.notes[0].session.as_ref().map(|s| s.pool.clone()),
        Some(vec![1])
    );
    ticks = pack.tick(&ticks, &digging, false);
    assert!(!ticks.contains(&s));
    // A Session ticked without any Tally of its pool still stays out.
    let forced = PackTicks::from([s.clone()]);
    assert!(pack.picked(&forced).notes.is_empty());

    // The same in the tree of a Pack opened: nothing is added.
    let ben = device(2, "Ben")?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    let mut ticks = open.pack.all_keys();
    ticks = open.pack.tick(&ticks, &laps, false);
    ticks = open.pack.tick(&ticks, &digging, false);
    assert!(!ticks.contains(&s));
    ticks.insert(s);
    let added = ben.add_pack(&open, &ticks, true, &wall, "Pack", "From a Pack")?;
    assert_eq!(added.notes, 0);
    assert!(texts(&ben)?.is_empty());
    Ok(())
}

#[test]
fn a_note_brings_no_entry_check_off_capture_context_or_eaten_frog() -> TestResult {
    let ann = device(1, "Ann")?;
    let h = health(&ann)?;
    let tallies = Tallies::new(&ann);
    let field = tallies.by_note(&h.tally)?.ok_or("a Tally")?.fields[0]
        .id
        .clone();
    tallies.add(
        &h.tally,
        &BTreeMap::from([(field, 7777.0)]),
        "secret entry line",
        None,
    )?;
    let checklists = Checklists::new(&ann);
    let first = checklists.by_note(&h.checklist)?.ok_or("a list")?.lines[0]
        .id
        .clone();
    checklists.check(&first)?;
    ann.append(&h.plain, note_keys::LOCATION, Some("52.52,13.405"), None)?;
    let notes = Notes::new(&ann);
    let eaten = notes.capture("Eaten frog", Some(&h.area), None)?;
    let frog = Frogs::new(&ann).spawn(&eaten.id)?;
    Frogs::new(&ann).mark_done(&frog.id, None)?;
    let open = notes.capture("Open frog", Some(&h.area), None)?;
    Frogs::new(&ann).spawn(&open.id)?;
    let pack = ann.pack_of(&h.area, &HashSet::new())?;
    let payload = payload_of(&ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    for leak in ["7777", "secret entry line", "52.52", "\"checked\""] {
        assert!(!payload.contains(leak), "{leak}");
    }
    assert!(payload.contains("\"text\":\"Shoes\""));
    let json: Value = serde_json::from_str(&payload)?;
    let frogs: Vec<_> = json["notes"]
        .as_array()
        .ok_or("notes")?
        .iter()
        .filter(|n| n["frog"] == json!(true))
        .map(|n| n["text"].clone())
        .collect();
    assert_eq!(frogs, [json!("Open frog")]);
    Ok(())
}

#[test]
fn a_photo_and_a_recording_go_only_when_ticked_and_their_texts_without_them() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.media, &HashSet::new())?;
    let ticks = pack.export_ticks();
    let open = opened(&ben, &ann.write_pack(&pack, &ticks, false)?)?;
    let note = &open.pack.notes[0];
    assert!(!note.photos[0].has_file);
    assert_eq!(note.photos[0].text.as_deref(), Some("Map text"));
    assert!(!note.recordings[0].has_file);
    assert_eq!(note.recordings[0].text.as_deref(), Some("Go left"));
    add(&ben, &open, true)?;
    let added = texts(&ben)?.into_iter().next().ok_or("the Note")?;
    assert!(added.photos.is_empty());
    assert_eq!(added.removed_photos.len(), 1);
    assert_eq!(added.photo_texts.values().collect::<Vec<_>>(), ["Map text"]);
    assert_eq!(added.transcripts.values().collect::<Vec<_>>(), ["Go left"]);

    let mut whole_ticks = ticks.clone();
    whole_ticks.insert(item_keys::photo(0, 0));
    whole_ticks.insert(item_keys::recording(0, 0));
    whole_ticks.remove(&item_keys::transcript(0, 0));
    let whole = opened(&ben, &ann.write_pack(&pack, &whole_ticks, false)?)?;
    assert!(whole.pack.notes[0].photos[0].bytes.is_some());
    assert_eq!(whole.pack.notes[0].recordings[0].text, None);
    add(&ben, &whole, true)?;
    let second = texts(&ben)?
        .into_iter()
        .find(|n| !n.photos.is_empty())
        .ok_or("the Note with its photo")?;
    assert!(ben.photo(&second.photos[0]).is_some());
    assert_eq!(ben.audio(&second.recordings[0]), Some(bytes(2, 600)));
    assert!(second.transcripts.is_empty());
    Ok(())
}

#[test]
fn an_attached_file_goes_with_its_name_only_when_ticked_and_its_text_without_it() -> TestResult {
    use crate::notes::NewFile;
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let papers = Places::new(&ann).add_area("Papers")?.id;
    let notes = Notes::new(&ann);
    let lease = notes.capture_with_files(
        "Lease",
        Some(&papers),
        None,
        &[],
        &[],
        &[
            NewFile {
                name: "Lease.pdf",
                media_type: "application/pdf",
                bytes: b"%PDF-1.4 lease",
                pages: Some(12),
            },
            NewFile {
                name: "plan.dwg",
                media_type: "",
                bytes: b"dwg",
                pages: None,
            },
        ],
    )?;
    let pdf = lease.attachments[0].hash.clone();
    // A text beside the file, as versions before obf-1234 kept one.
    let rent = crate::notes::keys::file_text(&pdf);
    ann.append(&lease.id, &rent, Some("Rent due"), None)?;
    let pack = ann.pack_of(&lease.id, &HashSet::new())?;
    let kinds: Vec<PackItemKind> = pack.tree()[0].children[0]
        .children
        .iter()
        .map(|c| c.kind)
        .collect();
    assert_eq!(
        kinds,
        [
            PackItemKind::File,
            PackItemKind::FileText,
            PackItemKind::File
        ]
    );
    let ticks = pack.export_ticks();
    assert!(ticks.contains(&item_keys::file_text(0, 0)));
    assert!(!ticks.contains(&item_keys::file(0, 0)));
    let open = opened(&ben, &ann.write_pack(&pack, &ticks, false)?)?;
    let files = &open.pack.notes[0].attachments;
    assert_eq!(files.len(), 1, "the file without a text stays out");
    assert!(!files[0].has_file);
    assert_eq!(files[0].text.as_deref(), Some("Rent due"));
    add(&ben, &open, true)?;
    let added = texts(&ben)?.into_iter().next().ok_or("the Note")?;
    assert!(added.attachments.is_empty());
    assert_eq!(added.removed_attachments.len(), 1);
    assert_eq!(
        added.attachment_texts.values().collect::<Vec<_>>(),
        ["Rent due"]
    );

    let whole = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    add(&ben, &whole, true)?;
    let second = texts(&ben)?
        .into_iter()
        .find(|n| !n.attachments.is_empty())
        .ok_or("the Note with its files")?;
    let names: Vec<&str> = second.attachments.iter().map(|a| a.name.as_str()).collect();
    assert_eq!(names, ["Lease.pdf", "plan.dwg"]);
    assert_eq!(second.attachments[0].pages, Some(12));
    assert!(second.attachments[0].computer, "more than ten pages");
    assert_eq!(second.attachments[1].media_type, "application/octet-stream");
    assert_eq!(ben.file(&pdf).as_deref(), Some(&b"%PDF-1.4 lease"[..]));
    assert_eq!(
        second.attachment_texts.get(&pdf).map(String::as_str),
        Some("Rent due")
    );
    Ok(())
}

#[test]
fn a_checklist_arrives_unticked_a_tally_without_entries_and_a_session_with_its_pool() -> TestResult
{
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let checklists = Checklists::new(&ann);
    let first = checklists.by_note(&h.checklist)?.ok_or("a list")?.lines[0]
        .id
        .clone();
    checklists.check(&first)?;
    let pack = ann.pack_of(&h.running, &HashSet::new())?;
    add(
        &ben,
        &opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?,
        true,
    )?;
    let notes = texts(&ben)?;
    let id = |text: &str| -> Made<String> {
        Ok(notes
            .iter()
            .find(|n| n.text.starts_with(text))
            .ok_or(format!("no {text}"))?
            .id
            .clone())
    };
    let list = Checklists::new(&ben)
        .by_note(&id("Bag")?)?
        .ok_or("a list")?;
    let lines: Vec<_> = list.lines.iter().map(|l| l.text.as_str()).collect();
    assert_eq!(lines, ["Shoes", "Bottle"]);
    assert!(!list.lines.iter().any(|l| l.checked));
    let tally = Tallies::new(&ben).by_note(&id("Laps")?)?.ok_or("a Tally")?;
    assert_eq!(tally.fields[0].name, "Laps");
    assert_eq!(tally.fields[0].target, Some(10.0));
    let entries = Tallies::new(&ben).entries(&id("Laps")?, &PersonFilter::default())?;
    assert!(entries.is_empty());
    let setup = Sessions::new(&ben)
        .setup_of(&id("Training")?)?
        .ok_or("a Session")?;
    assert_eq!(setup.pool, [id("Laps")?, id("Digging")?]);
    assert_eq!(setup.rule, SessionRule::Rolling);
    Ok(())
}

#[test]
fn a_pack_lands_in_new_areas_with_a_suffix_where_a_name_is_taken() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    Places::new(&ben).add_area("Health")?;
    Places::new(&ben).add_area("Health (Pack)")?;
    let pack = ann.pack_of(&h.running, &HashSet::new())?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    let added = add(&ben, &open, true)?;
    let places = Places::new(&ben);
    let name = |id: &String| -> Made<String> { Ok(places.area_by_id(id)?.ok_or("an Area")?.name) };
    let names = added.areas.iter().map(name).collect::<Made<Vec<_>>>()?;
    assert_eq!(names, ["Health (Pack 2)", "Garden"]);
    let topics = places.topics(&added.areas[0])?;
    assert_eq!(topics.len(), 1);
    assert_eq!(topics[0].name, "Running");
    let notes = texts(&ben)?;
    let place = |text: &str| {
        notes
            .iter()
            .find(|n| n.text == text)
            .and_then(|n| n.place.clone())
    };
    assert_eq!(place("Laps"), Some(topics[0].id.clone()));
    assert_eq!(place("Digging"), added.areas.last().cloned());
    assert!(Notes::new(&ben).unsorted()?.is_empty());
    // The same Pack again adds the copies again.
    let again = add(&ben, &open, true)?;
    let names = again.areas.iter().map(name).collect::<Made<Vec<_>>>()?;
    assert_eq!(names, ["Health (Pack 3)", "Garden (Pack)"]);
    Ok(())
}

#[test]
fn routines_start_on_the_day_of_add_and_a_past_reminder_is_left_out() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let plain = Notes::new(&ann).capture("Pills", None, None)?;
    let routines = Routines::new(&ann);
    let eight = ClockTime::new(8, 0).ok_or("a time")?;
    let nine = ClockTime::new(9, 0).ok_or("a time")?;
    let thrice = Recurrence::parse("FREQ=DAILY;COUNT=3")?;
    for schedule in [
        Schedule::new(Day::new(2025, 1, 6), &[eight], Some(thrice)),
        Schedule::new(Day::new(2026, 3, 9), &[nine], None),
        // Ben's clock reads 2026-01-01: a Reminder of the day before.
        Schedule::new(Day::new(2025, 12, 31), &[eight], None),
    ] {
        routines.spawn(&plain.id, &schedule.ok_or("a schedule")?)?;
    }
    let pack = ann.pack_of(&plain.id, &HashSet::new())?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    assert_eq!(open.pack.notes[0].routines.len(), 3);
    let added = add(&ben, &open, true)?;
    let area = Places::new(&ben)
        .area_by_id(&added.areas[0])?
        .ok_or("an Area")?;
    assert_eq!(area.name, "From a Pack");
    let note = texts(&ben)?.into_iter().next().ok_or("the Note")?;
    let kept = Routines::new(&ben).of_note(&note.id)?;
    assert_eq!(kept.len(), 2);
    let daily = kept.iter().find(|r| !r.schedule.once()).ok_or("daily")?;
    assert_eq!(daily.schedule.start, Day::new(2026, 1, 1));
    let rule = daily.schedule.rule.as_ref().map(Recurrence::format);
    assert_eq!(rule.as_deref(), Some("FREQ=DAILY;COUNT=3"));
    assert_eq!(daily.schedule.times, [eight]);
    let once = kept.iter().find(|r| r.schedule.once()).ok_or("once")?;
    assert_eq!(once.schedule.start, Day::new(2026, 3, 9));
    Ok(())
}

#[test]
fn a_reminder_today_is_past_only_before_this_minute() -> TestResult {
    let today = Day::new(2026, 1, 1);
    let at = |h: u32, m: u32| -> Made<Schedule> {
        let time = ClockTime::new(h, m).ok_or("a time")?;
        Ok(Schedule::new(today, &[time], None).ok_or("a schedule")?)
    };
    let minute = 10 * 60;
    assert!(past(&at(9, 59)?, today, minute));
    assert!(!past(&at(10, 0)?, today, minute));
    assert!(!past(
        &Schedule::new(today, &[], None).ok_or("a schedule")?,
        today,
        minute
    ));
    assert!(!past(&at(8, 0)?, Day::new(2025, 12, 31), minute));
    Ok(())
}

#[test]
fn without_claim_each_note_has_a_from_badge_the_receiver_can_remove() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.plain, &HashSet::new())?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), true)?)?;
    let from = open.from.as_ref().ok_or("from Ann")?;
    assert_eq!(from.name, "Ann");
    assert_eq!(from.id, own_id(&ann)?);
    add(&ben, &open, false)?;
    let note = texts(&ben)?.into_iter().next().ok_or("the Note")?;
    let badge = PackFrom {
        id: own_id(&ann)?,
        name: "Ann".into(),
    };
    assert_eq!(ben.pack_from(&note.id)?, Some(badge.clone()));
    ben.remove_pack_from(&note.id)?;
    assert_eq!(ben.pack_from(&note.id)?, None);
    // Undone (#268): the badge comes back as it was, in one entry.
    let before = ben.all_entries()?.len();
    ben.restore_pack_from(&note.id)?;
    assert_eq!(ben.pack_from(&note.id)?, Some(badge.clone()));
    assert_eq!(ben.all_entries()?.len(), before + 1);
    ben.restore_pack_from(&note.id)?;
    assert_eq!(ben.all_entries()?.len(), before + 1);
    ben.remove_pack_from(&note.id)?;
    add(&ben, &open, true)?;
    for n in texts(&ben)? {
        assert_eq!(ben.pack_from(&n.id)?, None);
    }
    Ok(())
}

#[test]
fn what_another_persons_device_wrote_neither_sets_changes_nor_hides_the_badge() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.plain, &HashSet::new())?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), true)?)?;
    add(&ben, &open, false)?;
    let badged = texts(&ben)?.into_iter().next().ok_or("the Note")?.id;
    let own = Notes::new(&ben).capture("Milk", None, None)?.id;
    let badge = PackFrom {
        id: own_id(&ann)?,
        name: "Ann".into(),
    };
    // As a modified app in a Shared Area would: Cy's Device writes the
    // field of Ben's Notes, later than anything Ben wrote.
    let cy = device(3, "Cy")?;
    let from = json!({"id": "cy", "name": "Cy"}).to_string();
    let later = |days: i64| Some(ben.now() + chrono::Duration::days(days));
    for note in [&badged, &own] {
        ben.insert(&cy.append(note, keys::FROM, Some(&from), later(1))?.wire())?;
    }
    assert_eq!(ben.pack_from(&badged)?, Some(badge.clone()));
    assert_eq!(ben.pack_from(&own)?, None);
    // Read for many Notes at once, the same (obf-1069).
    let both = [badged.clone(), own.clone()];
    let only_badged = HashMap::from([(badged.clone(), badge.clone())]);
    assert_eq!(ben.pack_froms_of(&both)?, only_badged);
    ben.insert(&cy.append(&badged, keys::FROM, None, later(2))?.wire())?;
    assert_eq!(ben.pack_from(&badged)?, Some(badge.clone()));
    assert_eq!(ben.pack_froms_of(&both)?, only_badged);
    ben.remove_pack_from(&badged)?;
    assert_eq!(ben.pack_from(&badged)?, None);
    ben.remove_pack_from(&own)?;
    assert_eq!(ben.current(&own, keys::FROM)?, Some(from));
    // Undone, it is Ann's again, never Cy's; a Note that never had
    // one gets none.
    ben.restore_pack_from(&badged)?;
    assert_eq!(ben.pack_from(&badged)?, Some(badge));
    assert_eq!(ben.pack_froms_of(&both)?, only_badged);
    let before = ben.all_entries()?.len();
    ben.restore_pack_from(&own)?;
    assert_eq!(ben.pack_from(&own)?, None);
    assert_eq!(ben.all_entries()?.len(), before);
    Ok(())
}

#[test]
fn add_my_profile_signs_the_pack_and_a_changed_one_is_no_pack() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.plain, &HashSet::new())?;
    let signed = ann.write_pack(&pack, &pack.all_keys(), true)?;
    let json: Value = serde_json::from_slice(&signed)?;
    let keys: Vec<_> = json.as_object().ok_or("a file")?.keys().cloned().collect();
    assert_eq!(keys, ["pack", "sig", "type"]);
    let open = opened(&ben, &signed)?;
    assert_eq!(open.from.map(|f| f.name).as_deref(), Some("Ann"));
    let changed = String::from_utf8(signed.clone())?.replacen("Drink water", "Drink wine", 1);
    assert_eq!(
        refused(&ben, changed.as_bytes())?,
        Some(PackError::NotAPack)
    );
    let mut unsigned = json.as_object().ok_or("a file")?.clone();
    unsigned.remove("sig");
    let unsigned = Value::Object(unsigned).to_string();
    assert_eq!(
        refused(&ben, unsigned.as_bytes())?,
        Some(PackError::NotAPack)
    );
    let plain = ann.write_pack(&pack, &pack.all_keys(), false)?;
    let plain_json: Value = serde_json::from_slice(&plain)?;
    assert!(plain_json.get("sig").is_none());
    assert_eq!(opened(&ben, &plain)?.from, None);
    Ok(())
}

/// obf-1142: the card a Pack carries holds the picture, longer than a
/// link's; the Pack opens for its maker and its receiver.
#[test]
fn add_my_profile_with_a_picture_opens_for_its_maker_and_its_receiver() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let image = image::RgbImage::from_fn(600, 600, |x, y| {
        image::Rgb([
            ((x * 7 + y * 13) % 256) as u8,
            ((x * y) % 256) as u8,
            ((x ^ y) % 256) as u8,
        ])
    });
    let mut png = std::io::Cursor::new(Vec::new());
    image::DynamicImage::ImageRgb8(image).write_to(&mut png, image::ImageFormat::Png)?;
    let picture = crate::profile::square_picture(png.get_ref()).ok_or("a picture")?;
    OwnProfile::new(&ann).set_picture(Some(picture))?;
    let card = ann.profile_card_text()?.ok_or("a card")?;
    assert!(card.len() > crate::cards::MAX_CHARS);
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.plain, &HashSet::new())?;
    let signed = ann.write_pack(&pack, &pack.all_keys(), true)?;
    assert_eq!(opened(&ann, &signed)?.from, None);
    let from = opened(&ben, &signed)?.from.ok_or("who it is from")?;
    assert_eq!(from.name, "Ann");
    assert!(from.picture.is_some());
    let changed = String::from_utf8(signed)?.replacen("Drink water", "Drink wine", 1);
    assert_eq!(
        refused(&ben, changed.as_bytes())?,
        Some(PackError::NotAPack)
    );
    Ok(())
}

#[test]
fn a_blocked_senders_pack_is_refused_and_a_later_format_needs_an_update() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let h = health(&ann)?;
    let pack = ann.pack_of(&h.plain, &HashSet::new())?;
    let signed = ann.write_pack(&pack, &pack.all_keys(), true)?;
    let card = ann.profile_card(false)?.ok_or("a card")?;
    ben.open_profile_card(&card, false)?;
    ben.block_person(&own_id(&ann)?, false)?;
    assert_eq!(refused(&ben, &signed)?, Some(PackError::FromBlocked));
    let json: Value = serde_json::from_slice(&signed)?;
    for later in [json!(2), json!("1"), json!(1.5), json!(1.0), Value::Null] {
        let mut file = json.as_object().ok_or("a file")?.clone();
        file.insert("format".into(), later.clone());
        let file = Value::Object(file).to_string();
        assert_eq!(
            refused(&ben, file.as_bytes())?,
            Some(PackError::NeedsUpdate),
            "{later}"
        );
    }
    let mut one = json.as_object().ok_or("a file")?.clone();
    one.insert("format".into(), json!(1));
    let one = Value::Object(one).to_string();
    assert_eq!(refused(&ben, one.as_bytes())?, Some(PackError::FromBlocked));
    assert!(looks_like_pack(&signed));
    let card_file = ann.profile_card_file(false)?.ok_or("a card file")?;
    assert!(!looks_like_pack(&card_file));
    assert!(!crate::cards::looks_like_profile_card(&signed));
    assert_eq!(refused(&ben, b"{}")?, Some(PackError::NotAPack));
    assert_eq!(refused(&ben, b"hello")?, Some(PackError::NotAPack));
    Ok(())
}

#[test]
fn the_card_and_the_signature_are_checked_before_the_areas_and_notes_are_read() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let card = ann.profile_card_text()?.ok_or("a card")?;
    // A payload with a Note that is none: it does not parse.
    let payload = json!({"areas": [], "notes": [{"bad": true}], "profile": card}).to_string();
    let file = |sig: String| {
        json!({"pack": payload, "sig": sig, "type": PACK_TYPE})
            .to_string()
            .into_bytes()
    };
    let key = ann.signing_key()?;
    let signed = file(key.sign(&pack_bytes(&payload)));
    let bad_sig = file(key.sign(&pack_bytes(&format!("{payload} "))));
    assert_eq!(refused(&ben, &signed)?, Some(PackError::NotAPack));
    assert_eq!(refused(&ben, &bad_sig)?, Some(PackError::NotAPack));
    ben.open_profile_card(&ann.profile_card(false)?.ok_or("a card")?, false)?;
    ben.block_person(&own_id(&ann)?, false)?;
    // Only the order tells the two apart: the sender is refused before
    // the Notes fail.
    assert_eq!(refused(&ben, &signed)?, Some(PackError::FromBlocked));
    assert_eq!(refused(&ben, &bad_sig)?, Some(PackError::NotAPack));
    Ok(())
}

#[test]
fn a_payload_whose_indices_point_at_nothing_is_no_pack() {
    let note = |extra: &str| {
        format!(r#"{{"areas":[{{"name":"A","topics":["T"]}}],"notes":[{{"text":"x"{extra}}}]}}"#)
    };
    assert!(parse(&note("")).is_some());
    assert!(parse(&note(r#","area":0,"topic":0"#)).is_some());
    assert!(parse(&note(r#","area":0,"v":null,"format":null"#)).is_some());
    for bad in [
        r#","area":1"#,
        r#","topic":0"#,
        r#","area":0,"topic":1"#,
        r#","area":-1"#,
        r#","area":0.0"#,
        r#","v":0"#,
        r#","format":1"#,
        r#","session":{"count":1,"pool":[0],"rule":"least"}"#,
        r#","list":"checklist""#,
        r#","lines":[],"list":"other""#,
    ] {
        assert!(parse(&note(bad)).is_none(), "{bad}");
    }
    // A Shopping List's Line is under none, so its indent is not read.
    let shop = note(r#","lines":[{"indent":"x","text":"Milk"}],"list":"shopping""#);
    assert!(parse(&shop).is_some());
    let list = note(r#","lines":[{"indent":"x","text":"Milk"}],"list":"checklist""#);
    assert!(parse(&list).is_none());
}

#[test]
fn weekday_counts_and_file_bytes_read_as_the_dart_core_reads_them() {
    for (text, n) in [
        ("3", Some(3)),
        (" 3 ", Some(3)),
        ("+3", Some(3)),
        ("03", Some(3)),
        ("0x3", Some(3)),
        ("\u{feff}3", Some(3)),
        ("-0", Some(0)),
        ("3.0", None),
        ("", None),
        ("\u{663}", None),
    ] {
        assert_eq!(dart_int(text), n, "{text:?}");
    }
    for (text, bytes) in [
        ("-_8=", Some(vec![251, 255])),
        ("AQ==", Some(vec![1])),
        ("AQ%3D%3D", Some(vec![1])),
        ("", Some(vec![])),
        ("AQ", None),
        ("AR==", None),
        ("A Q==", None),
    ] {
        assert_eq!(dart_base64(text), bytes, "{text:?}");
    }
}

/// A Pack Note with `text`, in Area `area` and Topic `topic`.
fn named(area: Option<usize>, topic: Option<usize>, text: &str) -> PackNote {
    PackNote {
        area,
        topic,
        outside: false,
        text: text.to_string(),
        format: crate::text_format::PLAIN.to_string(),
        version: crate::text_format::VERSION,
        sections: Vec::new(),
        lines: None,
        shopping: false,
        fields: Vec::new(),
        bar: None,
        sets: false,
        set_count: None,
        session: None,
        routines: Vec::new(),
        frog: false,
        photos: Vec::new(),
        recordings: Vec::new(),
        attachments: Vec::new(),
        login: None,
        account: None,
        whole: None,
        person: None,
        whole_id: None,
        parts_order: Vec::new(),
    }
}

#[test]
fn a_pack_is_named_for_what_it_was_made_from_and_when() -> TestResult {
    let at = chrono::NaiveDate::from_ymd_opt(2026, 12, 21)
        .and_then(|d| d.and_hms_opt(14, 5, 0))
        .ok_or("no time")?;
    let name = |notes: Vec<PackNote>| {
        file_name(
            &Pack {
                areas: vec![
                    PackArea {
                        name: "Home".into(),
                        topics: vec!["Shop".into(), "Garden".into()],
                    },
                    PackArea {
                        name: "Work".into(),
                        topics: Vec::new(),
                    },
                ],
                notes,
                relations: Vec::new(),
                whole_relations: Vec::new(),
                card: None,
            },
            at,
        )
    };
    assert_eq!(
        name(vec![named(None, None, "# Groceries\nmilk")]),
        "Groceries 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![
            named(Some(0), Some(0), "Milk"),
            named(Some(0), Some(0), "Eggs")
        ]),
        "Shop 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![
            named(Some(0), Some(0), "Milk"),
            named(Some(0), Some(1), "Roses")
        ]),
        "Home 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![
            named(Some(0), None, "Milk"),
            named(Some(1), None, "Report"),
            named(None, None, "Loose"),
        ]),
        "Milk +2 2026-12-21 14-05.obfpack"
    );
    let laps = PackNote {
        outside: true,
        ..named(None, None, "Laps")
    };
    assert_eq!(
        name(vec![named(None, None, "Run"), laps]),
        "Run 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![named(None, None, "\n  a/b: c?*  d. ")]),
        "ab c d 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![named(None, None, "/// ")]),
        "oldbrainfix-pack 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(Vec::new()),
        "oldbrainfix-pack 2026-12-21 14-05.obfpack"
    );
    assert_eq!(
        name(vec![named(None, None, &"x".repeat(70))]),
        format!("{} 2026-12-21 14-05.obfpack", "x".repeat(60))
    );
    Ok(())
}

// ------------------------------------------- Accounts in Packs (obf-1363)

const IBAN: &str = "DE89370400440532013000";
const OWN_IBAN: &str = "GB82WEST12345698765432";

/// Ann's People: the Person Anna Weber holding her Sparkasse, an Account
/// in EUR with IBAN, BIC and holder, and Ann's own card Account Visa with
/// an IBAN, a card and a Transaction, as the Dart core's
/// `pack_accounts_test.dart` sets them up.
struct People {
    area: String,
    anna: String,
    sparkasse: String,
    visa: String,
}

fn people(ann: &Store) -> Made<People> {
    use crate::account_notes::{AccountDetails, CardDetails};
    let accounts = AccountNotes::new(ann);
    let area = Places::new(ann).add_area("People")?.id;
    let anna = crate::person_notes::PersonNotes::new(ann).add("Anna Weber", Some(&area))?;
    let sparkasse = accounts.add_bank_account(
        &anna,
        "Sparkasse",
        &AccountDetails {
            iban: Some("de89 3704 0044 0532 0130 00".into()),
            bic: Some("cobadeffxxx".into()),
            holder: Some("Anna M. Weber".into()),
        },
    )?;
    accounts.set_currency(&sparkasse, "EUR")?;
    // Ann's own card Account: its card, Mine and a Transaction stay home.
    let visa = Notes::new(ann).capture("Visa", Some(&area), None)?.id;
    accounts.make(&visa, "EUR")?;
    accounts.set_details(
        &visa,
        &AccountDetails {
            iban: Some(OWN_IBAN.into()),
            bic: None,
            holder: Some("Ann Own".into()),
        },
    )?;
    accounts.set_card(
        &visa,
        &CardDetails {
            number: Some("4111 1111 1111 1111".into()),
            expiry: Some("05/27".into()),
            name_on_card: Some("ADA LOVELACE".into()),
            code: Some("737".into()),
        },
    )?;
    accounts.add(
        &visa,
        Day::new(2026, 1, 1),
        -7777,
        Some("Secret payee"),
        None,
        None,
    )?;
    Ok(People {
        area,
        anna,
        sparkasse,
        visa,
    })
}

/// The pairs of `pack`'s Relations.
fn pairs(pack: &Pack) -> Vec<(usize, usize)> {
    pack.relations.iter().map(|r| (r.from, r.to)).collect()
}

/// The newest Note of `store` whose text is `text`.
fn note_of(store: &Store, text: &str) -> Made<String> {
    Ok(texts(store)?
        .into_iter()
        .filter(|n| n.text == text)
        .map(|n| n.id)
        .max()
        .ok_or("the Note")?)
}

/// The Pack file of the payload `json`, unsigned, keys sorted.
fn file_of(json: &Value) -> Vec<u8> {
    let mut json = json.clone();
    json.sort_all_objects();
    object(vec![
        ("pack", json!(json.to_string())),
        ("type", json!(PACK_TYPE)),
    ])
    .to_string()
    .into_bytes()
}

#[test]
fn an_account_carries_its_bank_details_and_the_holds_relation_never_mine_card_or_transactions()
-> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    let (a, s, v) = (
        index_of(&pack, "Anna Weber")?,
        index_of(&pack, "Sparkasse")?,
        index_of(&pack, "Visa")?,
    );
    assert_eq!(pack.notes[a].kind(), NoteKind::Plain);
    assert_eq!(pack.notes[s].kind(), NoteKind::Account);
    assert_eq!(pack.notes[v].kind(), NoteKind::Account);
    assert_eq!(pairs(&pack), [(a, s)]);
    let payload = payload_of(&ann.write_pack(&pack, &pack.export_ticks(), false)?)?;
    assert!(payload.contains(&format!(
        r#"{{"account":{{"bic":"COBADEFFXXX","currency":"EUR","holder":"Anna M. Weber","iban":"{IBAN}"}},"area":0,"#
    )));
    assert!(payload.contains(&format!(
        r#"{{"account":{{"currency":"EUR","holder":"Ann Own","iban":"{OWN_IBAN}"}},"area":0,"#
    )));
    assert!(payload.ends_with(&format!(
        r#""relations":[{{"from":{a},"kind":"oldbrainfix.holds","to":{s}}}]}}"#
    )));
    for leak in [
        "4111",
        "1111",
        "ADA LOVELACE",
        "737",
        "2027-05",
        "7777",
        "Secret payee",
        "\"mine\"",
        "card",
        crate::account_notes::keys::MINE,
        crate::account_notes::transaction_keys::PREFIX,
    ] {
        assert!(!payload.contains(leak), "{leak}");
    }
    Ok(())
}

#[test]
fn the_size_counts_the_bank_details() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.sparkasse, &HashSet::new())?;
    let plain = Pack {
        areas: pack.areas.clone(),
        notes: pack
            .notes
            .iter()
            .map(|n| PackNote {
                format: n.format.clone(),
                version: n.version,
                ..named(n.area, n.topic, &n.text)
            })
            .collect(),
        ..Pack::default()
    };
    let account = format!(
        r#""account":{{"bic":"COBADEFFXXX","currency":"EUR","holder":"Anna M. Weber","iban":"{IBAN}"}},"#
    );
    assert_eq!(
        pack.size(&pack.all_keys()) - plain.size(&plain.all_keys()),
        account.len()
    );
    Ok(())
}

#[test]
fn a_relation_goes_only_with_both_of_its_notes_renumbered() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    let (a, s, v) = (
        index_of(&pack, "Anna Weber")?,
        index_of(&pack, "Sparkasse")?,
        index_of(&pack, "Visa")?,
    );
    let all = pack.all_keys();
    let without_visa = pack.picked(&pack.tick(&all, &item_keys::note(v), false));
    let (a2, s2) = (
        index_of(&without_visa, "Anna Weber")?,
        index_of(&without_visa, "Sparkasse")?,
    );
    assert_eq!(pairs(&without_visa), [(a2, s2)]);
    for left in [a, s] {
        let picked = pack.picked(&pack.tick(&all, &item_keys::note(left), false));
        assert!(picked.relations.is_empty());
        let payload = payload_of(&ann.write_pack(&picked, &picked.all_keys(), false)?)?;
        assert!(!payload.contains("\"relations\""));
    }
    // A Pack of one of the two carries no Relation at all.
    assert!(ann.pack_of(&p.anna, &HashSet::new())?.relations.is_empty());
    let alone = ann.pack_of(&p.sparkasse, &HashSet::new())?;
    assert!(alone.relations.is_empty());
    assert_eq!(
        alone.notes[0]
            .account
            .as_ref()
            .and_then(|a| a.iban.as_deref()),
        Some(IBAN)
    );
    Ok(())
}

#[test]
fn no_other_kind_of_relation_goes_along() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    let relations = Relations::new(&ann);
    relations.relate(&p.anna, &p.visa, relation_kinds::RELATED, "")?;
    relations.relate(&p.sparkasse, &p.anna, relation_kinds::ABOUT, "")?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    assert_eq!(
        pairs(&pack),
        [(
            index_of(&pack, "Anna Weber")?,
            index_of(&pack, "Sparkasse")?
        )]
    );
    Ok(())
}

#[test]
fn an_account_hidden_from_ai_is_refused_and_left_out_of_feedback_with_its_relation() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    ann.set_hidden_from_ai(&p.sparkasse, true)?;
    assert!(matches!(
        ann.pack_of(&p.area, &HashSet::new()),
        Err(Error::HiddenFromAi(_))
    ));
    let feedback = ann.pack_of_all(&HashSet::new())?;
    assert!(feedback.notes.iter().all(|n| n.text != "Sparkasse"));
    assert!(
        feedback
            .notes
            .iter()
            .all(|n| n.account.as_ref().and_then(|a| a.iban.as_deref()) != Some(IBAN))
    );
    assert!(feedback.relations.is_empty());
    let payload = payload_of(&ann.write_pack(&feedback, &feedback.all_keys(), false)?)?;
    assert!(!payload.contains(IBAN));
    assert!(!payload.contains("\"relations\""));
    Ok(())
}

#[test]
fn feedback_carries_an_account_as_a_plain_note_its_bank_details_staying_home() -> TestResult {
    let ann = device(1, "Ann")?;
    people(&ann)?;
    let feedback = ann.pack_of_all(&HashSet::new())?;
    assert!(feedback.notes.iter().any(|n| n.text == "Sparkasse"));
    assert!(feedback.notes.iter().all(|n| n.account.is_none()));
    let payload = payload_of(&ann.write_pack(&feedback, &feedback.all_keys(), false)?)?;
    assert!(!payload.contains(IBAN));
    assert!(!payload.contains("\"account\""));
    Ok(())
}

#[test]
fn a_sent_item_still_carries_an_account_as_a_plain_note() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    let item = ann.sent_item_of(&p.sparkasse, false)?.encode()?;
    for leak in [IBAN, "COBADEFFXXX", "Anna M. Weber"] {
        assert!(!item.contains(leak), "{leak}");
    }
    Ok(())
}

#[test]
fn an_account_lands_not_mine_with_its_bank_details_held_by_the_persons_copy() -> TestResult {
    use crate::search::Search;
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    let opened = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    add(&ben, &opened, true)?;
    let accounts = AccountNotes::new(&ben);
    let (person, held, own) = (
        note_of(&ben, "Anna Weber")?,
        note_of(&ben, "Sparkasse")?,
        note_of(&ben, "Visa")?,
    );
    assert_eq!(NoteKind::of(&ben, &person)?, NoteKind::Plain);
    let got = accounts.by_note(&held)?.ok_or("the Account")?;
    assert_eq!(got.iban.as_deref(), Some(IBAN));
    assert!(got.iban_valid());
    assert_eq!(got.bic.as_deref(), Some("COBADEFFXXX"));
    assert_eq!(got.holder.as_deref(), Some("Anna M. Weber"));
    assert_eq!(got.currency.as_deref(), Some("EUR"));
    assert!(!got.is_mine);
    assert!(got.card.is_none());
    let card = accounts.by_note(&own)?.ok_or("the card Account")?;
    assert_eq!(card.iban.as_deref(), Some(OWN_IBAN));
    assert!(!card.is_mine);
    assert!(card.card.is_none());
    assert!(accounts.transactions(&own)?.is_empty());
    assert!(accounts.accounts()?.is_empty());
    let holds: Vec<(String, String)> = Relations::new(&ben)
        .held_by(&person)?
        .into_iter()
        .map(|r| (r.kind, r.target))
        .collect();
    assert_eq!(holds, [(relation_kinds::HOLDS.to_string(), held.clone())]);
    for search in [Search::new(&ben), Search::scanning(&ben)] {
        for query in [IBAN, "de89 3704 0044", "05320130"] {
            let found: Vec<String> = search
                .notes(query, None)?
                .into_iter()
                .map(|n| n.id)
                .collect();
            assert_eq!(found, std::slice::from_ref(&held), "{query}");
        }
    }
    Ok(())
}

#[test]
fn a_wrong_iban_is_kept_and_a_currency_that_is_no_code_and_empty_fields_read_as_none() -> TestResult
{
    let ben = device(2, "Ben")?;
    let file = file_of(&json!({
        "areas": [],
        "notes": [
            {
                "account": {
                    "bic": " ",
                    "currency": "eur",
                    "holder": "  Bo  ",
                    "iban": "de88 3704 0044 0532 0130 00",
                    "later": 1
                },
                "format": "plain",
                "text": "Old"
            },
            {"account": {}, "format": "plain", "text": "Bare"}
        ]
    }));
    let opened = opened(&ben, &file)?;
    let [old, bare] = &opened.pack.notes[..] else {
        return Err("two Notes".into());
    };
    let read = old.account.clone().ok_or("an Account")?;
    assert_eq!(read.iban.as_deref(), Some("DE88370400440532013000"));
    assert_eq!(read.bic, None);
    assert_eq!(read.currency, None);
    assert_eq!(read.holder.as_deref(), Some("Bo"));
    assert_eq!(bare.kind(), NoteKind::Account);
    add(&ben, &opened, true)?;
    let accounts = AccountNotes::new(&ben);
    let got = accounts
        .by_note(&note_of(&ben, "Old")?)?
        .ok_or("the Account")?;
    assert_eq!(got.iban.as_deref(), Some("DE88370400440532013000"));
    assert!(!got.iban_valid());
    assert_eq!(got.currency, None);
    assert!(!got.is_mine);
    let none = note_of(&ben, "Bare")?;
    assert!(accounts.is_account(&none)?);
    assert_eq!(accounts.by_note(&none)?.and_then(|a| a.iban), None);
    assert!(accounts.may_set_currency(&none, Some("EUR"))?);
    Ok(())
}

#[test]
fn an_account_that_is_no_object_of_texts_or_another_kind_too_is_no_pack() {
    let note =
        |extra: &str| format!(r#"{{"areas":[],"notes":[{{"format":"plain","text":"x"{extra}}}]}}"#);
    assert!(parse(&note("")).is_some());
    let kind = |extra: &str| parse(&note(extra)).map(|p| p.notes[0].kind());
    assert_eq!(kind(r#","account":null"#), Some(NoteKind::Plain));
    assert_eq!(kind(r#","account":{"iban":null}"#), Some(NoteKind::Account));
    for bad in [
        r#","account":"DE89""#,
        r#","account":[]"#,
        r#","account":5"#,
        r#","account":{"iban":5}"#,
        r#","account":{"bic":true}"#,
        r#","account":{"holder":["Bo"]}"#,
        r#","account":{"currency":1}"#,
        r#","account":{},"login":{"username":"bo"}"#,
        r#","account":{},"lines":[],"list":"checklist""#,
        r#","account":{},"fields":[{"name":"Laps","rule":"sum"}]"#,
    ] {
        assert!(parse(&note(bad)).is_none(), "{bad}");
    }
}

#[test]
fn a_holds_relation_naming_no_note_of_the_pack_is_no_pack_and_another_kind_is_left() {
    let pack = |relations: &str| {
        format!(
            r#"{{"areas":[],"notes":[{{"format":"plain","text":"Anna"}},{{"account":{{}},"format":"plain","text":"Giro"}}],"relations":{relations}}}"#
        )
    };
    let read = |relations: &str| parse(&pack(relations)).map(|p| pairs(&p));
    let holds = r#""kind":"oldbrainfix.holds""#;
    assert_eq!(read("[]"), Some(vec![]));
    assert_eq!(read("null"), Some(vec![]));
    assert_eq!(
        read(&format!(r#"[{{"from":0,{holds},"to":1}}]"#)),
        Some(vec![(0, 1)])
    );
    assert_eq!(
        read(&format!(
            r#"[{{"from":1,{holds},"to":0}},{{"from":0,{holds},"to":1}}]"#
        )),
        Some(vec![(0, 1), (1, 0)])
    );
    assert_eq!(
        read(&format!(
            r#"[{{"from":0,{holds},"to":1}},{{"from":0,{holds},"to":1}}]"#
        )),
        Some(vec![(0, 1)])
    );
    assert_eq!(
        read(&format!(r#"[{{"from":0,{holds},"later":true,"to":1}}]"#)),
        Some(vec![(0, 1)])
    );
    for other in [
        r#"[{"from":0,"kind":"axt.related","to":1}]"#,
        r#"[{"from":0,"to":1}]"#,
        r#"[{"from":"x","kind":5,"to":9}]"#,
    ] {
        assert_eq!(read(other), Some(vec![]), "{other}");
    }
    for bad in [
        "{}".to_string(),
        r#""holds""#.to_string(),
        "[5]".to_string(),
        "[null]".to_string(),
        format!(r#"[{{"from":0,{holds}}}]"#),
        format!(r#"[{{"from":0,{holds},"to":"1"}}]"#),
        format!(r#"[{{"from":0,{holds},"to":1.0}}]"#),
        format!(r#"[{{"from":0,{holds},"to":2}}]"#),
        format!(r#"[{{"from":-1,{holds},"to":1}}]"#),
        format!(r#"[{{"from":1,{holds},"to":1}}]"#),
    ] {
        assert_eq!(read(&bad), None, "{bad}");
    }
}

#[test]
fn ticks_on_the_way_in_drop_a_relation_with_either_note() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    let opened = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    let o = &opened.pack;
    let person = item_keys::note(index_of(o, "Anna Weber")?);
    let ticks = o.tick(&o.all_keys(), &person, false);
    ben.add_pack(&opened, &ticks, true, &wall, "Pack", "From a Pack")?;
    let held = note_of(&ben, "Sparkasse")?;
    assert_eq!(
        AccountNotes::new(&ben)
            .by_note(&held)?
            .and_then(|a| a.iban)
            .as_deref(),
        Some(IBAN)
    );
    assert!(Relations::new(&ben).pointing_at(&held)?.is_empty());
    Ok(())
}

#[test]
fn a_pack_with_accounts_and_relations_still_reads_without_the_two_keys_as_plain_notes() -> TestResult
{
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let p = people(&ann)?;
    let pack = ann.pack_of(&p.area, &HashSet::new())?;
    let payload = payload_of(&ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    let mut json: Value = serde_json::from_str(&payload)?;
    let body = json.as_object_mut().ok_or("a payload")?;
    assert!(body.remove("relations").is_some());
    for n in body
        .get_mut("notes")
        .and_then(Value::as_array_mut)
        .ok_or("the Notes")?
    {
        n.as_object_mut().ok_or("a Note")?.remove("account");
    }
    let opened = opened(&ben, &file_of(&json))?;
    assert!(opened.pack.relations.is_empty());
    assert_eq!(opened.pack.notes.len(), 3);
    assert!(
        opened
            .pack
            .notes
            .iter()
            .all(|n| n.kind() == NoteKind::Plain)
    );
    Ok(())
}

#[test]
fn a_pack_read_here_keeps_a_relation_through_ticks_renumbered_and_only_with_both_notes() {
    let pack = Pack {
        notes: vec![
            named(None, None, "Milk"),
            named(None, None, "Anna"),
            PackNote {
                account: Some(AccountFields {
                    iban: Some(IBAN.into()),
                    ..AccountFields::default()
                }),
                ..named(None, None, "Giro")
            },
        ],
        relations: vec![PackRelation { from: 1, to: 2 }],
        ..Pack::default()
    };
    let all = pack.all_keys();
    let kept = |ticks: &PackTicks| pairs(&pack.picked(ticks));
    assert_eq!(kept(&all), [(1, 2)]);
    assert_eq!(kept(&pack.tick(&all, &item_keys::note(0), false)), [(0, 1)]);
    assert!(kept(&pack.tick(&all, &item_keys::note(1), false)).is_empty());
    assert!(kept(&pack.tick(&all, &item_keys::note(2), false)).is_empty());
    let picked = pack.picked(&pack.tick(&all, &item_keys::note(0), false));
    assert_eq!(
        picked
            .notes
            .last()
            .and_then(|n| n.account.as_ref())
            .and_then(|a| a.iban.as_deref()),
        Some(IBAN)
    );
}

// ------------- Accounts taken back and taken over (obf-1383)

/// Ann's book holds more, as the Dart core's test sets it up: a transfer,
/// one removed, and the Sparkasse she keeps for Anna holds a refund.
fn more_transactions(ann: &Store, p: &People) -> TestResult {
    use crate::account_notes::keys;
    let accounts = AccountNotes::new(ann);
    accounts.add(
        &p.visa,
        Day::new(2026, 1, 2),
        250000,
        Some("Employer"),
        Some(keys::TRANSFER_CATEGORY),
        Some("Salary"),
    )?;
    accounts.add(
        &p.visa,
        Day::new(2026, 1, 2),
        -1250,
        Some("Bakery"),
        None,
        None,
    )?;
    let gone = accounts.add(&p.visa, Day::new(2026, 1, 3), -100, None, None, None)?;
    accounts.trash_transaction(&gone.id)?;
    accounts.add(
        &p.sparkasse,
        Day::new(2026, 1, 4),
        5000,
        Some("Refund"),
        None,
        None,
    )?;
    Ok(())
}

/// The Transactions of the Account `id` of `store` as rows to compare,
/// in the order they list.
fn rows(store: &Store, id: &str) -> Made<Vec<String>> {
    Ok(AccountNotes::new(store)
        .transactions(id)?
        .iter()
        .map(|t| format!("{:?}", (t.date, t.amount, &t.payee, &t.category, &t.text)))
        .collect())
}

/// The Notes of the Area `area` of `store` by their texts.
fn copies_in(store: &Store, area: &str) -> Made<HashMap<String, String>> {
    Ok(Notes::new(store)
        .inside(area)?
        .into_iter()
        .map(|n| (n.text, n.id))
        .collect())
}

/// The id of the Note `text` among `copies`.
fn copy(copies: &HashMap<String, String>, text: &str) -> Made<String> {
    Ok(copies.get(text).ok_or("the copy")?.clone())
}

#[test]
fn a_backups_account_comes_back_as_it_was_mine_as_before_with_its_card_and_transactions()
-> TestResult {
    use crate::backup::{Kdf, add_notes, open_notes, set_up, system_random, write_backup};
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    more_transactions(&ann, &p)?;
    let cheap = Kdf {
        memory: 64,
        iterations: 1,
        parallelism: 1,
    };
    set_up(&ann, "correct horse battery", cheap, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join(format!("ann.{}", crate::backup::EXTENSION));
    write_backup(&ann, &path, &mut system_random)?;
    let key = ann.backup_key()?.ok_or("a Backup key")?;
    let opened = open_notes(&ann, &path, &key, &HashSet::new(), |a| a.name.clone())?;
    let mut ticks = opened.pack.backup_ticks();
    for text in ["Sparkasse", "Visa"] {
        let i = index_of(&opened.pack, text)?;
        ticks = opened.pack.tick(&ticks, &item_keys::note(i), true);
    }
    let added = add_notes(&ann, &opened, &ticks, &wall, "Backup", "From a Backup")?;

    let copies = copies_in(&ann, added.areas.first().ok_or("an Area")?)?;
    let (own, held) = (copy(&copies, "Visa")?, copy(&copies, "Sparkasse")?);
    let accounts = AccountNotes::new(&ann);
    let got = accounts.by_note(&own)?.ok_or("the Account")?;
    assert!(got.is_mine);
    assert_eq!(got.iban.as_deref(), Some(OWN_IBAN));
    let card = got.card.ok_or("its card")?;
    assert_eq!(card.number.as_deref(), Some("4111111111111111"));
    assert_eq!(card.expiry.as_deref(), Some("2027-05"));
    assert_eq!(card.name_on_card.as_deref(), Some("ADA LOVELACE"));
    assert_eq!(card.code.as_deref(), Some("737"));
    assert_eq!(rows(&ann, &own)?.len(), 3);
    assert_eq!(rows(&ann, &own)?, rows(&ann, &p.visa)?);
    assert_eq!(accounts.balance(&own)?, accounts.balance(&p.visa)?);
    let other = accounts.by_note(&held)?.ok_or("the held Account")?;
    assert!(!other.is_mine);
    assert_eq!(other.iban.as_deref(), Some(IBAN));
    assert_eq!(rows(&ann, &held)?, rows(&ann, &p.sparkasse)?);
    let mine = accounts.accounts()?;
    assert!(mine.contains(&p.visa) && mine.contains(&own));
    assert!(!mine.contains(&held));
    Ok(())
}

#[test]
fn an_account_taken_over_from_a_legacy_space_comes_with_its_card_and_transactions_not_mine()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let p = people(&ann)?;
    more_transactions(&ann, &p)?;
    ann.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ann")?;
    let added =
        crate::legacy_space::take_over_area(&ben, &ann, &p.area, &wall, "taken over", "No Area")?;

    let copies = copies_in(&ben, added.areas.first().ok_or("an Area")?)?;
    let (own, held) = (copy(&copies, "Visa")?, copy(&copies, "Sparkasse")?);
    let accounts = AccountNotes::new(&ben);
    let got = accounts.by_note(&own)?.ok_or("the Account")?;
    assert!(!got.is_mine);
    let card = got.card.ok_or("its card")?;
    assert_eq!(card.number.as_deref(), Some("4111111111111111"));
    assert_eq!(card.code.as_deref(), Some("737"));
    assert_eq!(rows(&ben, &own)?, rows(&ann, &p.visa)?);
    assert_eq!(rows(&ben, &held)?, rows(&ann, &p.sparkasse)?);
    assert!(!accounts.by_note(&held)?.ok_or("the held Account")?.is_mine);
    assert!(accounts.accounts()?.is_empty());
    let all = accounts.all_accounts()?;
    assert!(all.contains(&own) && all.contains(&held));
    Ok(())
}

#[test]
fn a_pack_written_of_a_backups_or_a_legacy_spaces_notes_carries_nothing_more_than_a_pack_exported()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let p = people(&ann)?;
    more_transactions(&ann, &p)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let everything = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let taken = ann.pack_of_area(&p.area)?;
    for pack in [&everything, &taken] {
        let whole = pack.notes[index_of(pack, "Visa")?].whole.as_ref();
        assert_eq!(whole.map(|w| w.transactions.len()), Some(3));
        let file = ann.write_pack(pack, &pack.all_keys(), false)?;
        let payload = payload_of(&file)?;
        for leak in [
            "4111",
            "ADA LOVELACE",
            "737",
            "2027-05",
            "7777",
            "Secret payee",
            "Salary",
            "Refund",
            "\"mine\"",
            "card",
            "whole",
            crate::account_notes::transaction_keys::PREFIX,
        ] {
            assert!(!payload.contains(leak), "{leak}");
        }
        let read = opened(&ben, &file)?;
        assert!(read.pack.notes.iter().all(|n| n.whole.is_none()));
    }
    // The same bytes and size as the Area exported with its secrets.
    let exported = ann.pack_of_with(&p.area, &HashSet::new(), true)?;
    let (bytes, out) = (
        ann.write_pack(&taken, &taken.all_keys(), false)?,
        ann.write_pack(&exported, &exported.all_keys(), false)?,
    );
    assert!(bytes == out);
    assert_eq!(
        taken.size(&taken.all_keys()),
        exported.size(&exported.all_keys())
    );
    Ok(())
}

#[test]
fn a_packs_file_makes_no_account_mine_and_brings_no_card_or_transactions() -> TestResult {
    let ben = device(2, "Ben")?;
    let file = file_of(&json!({
        "areas": [],
        "notes": [
            {
                "account": {
                    "card_number": "4111111111111111",
                    "iban": IBAN,
                    "mine": true,
                    "transactions": [{"amount": "-100", "date": "2026-01-01"}]
                },
                "format": "plain",
                "text": "Giro",
                "whole": {
                    "card": {"code": "737", "number": "4111111111111111"},
                    "mine": true,
                    "transactions": [{"amount": "-100", "date": "2026-01-01"}]
                }
            }
        ]
    }));
    let opened = opened(&ben, &file)?;
    assert!(opened.pack.notes.iter().all(|n| n.whole.is_none()));
    add(&ben, &opened, true)?;
    let accounts = AccountNotes::new(&ben);
    let giro = note_of(&ben, "Giro")?;
    let got = accounts.by_note(&giro)?.ok_or("the Account")?;
    assert_eq!(got.iban.as_deref(), Some(IBAN));
    assert!(!got.is_mine);
    assert!(got.card.is_none());
    assert!(accounts.transactions(&giro)?.is_empty());
    assert!(accounts.accounts()?.is_empty());
    Ok(())
}

#[test]
fn an_account_unticked_brings_nothing_of_it() -> TestResult {
    let ann = device(1, "Ann")?;
    let p = people(&ann)?;
    more_transactions(&ann, &p)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let pack = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let ticks = pack.tick(
        &pack.all_keys(),
        &item_keys::note(index_of(&pack, "Visa")?),
        false,
    );
    assert!(index_of(&pack.picked(&ticks), "Visa").is_err());
    let opened = OpenedPack {
        pack,
        from: None,
        from_kept: false,
    };
    ann.add_pack(&opened, &ticks, true, &wall, "Backup", "From a Backup")?;
    let notes = Notes::new(&ann);
    let mut texts = Vec::new();
    for id in AccountNotes::new(&ann).all_accounts()? {
        texts.push(notes.by_id(&id)?.ok_or("a Note")?.text);
    }
    texts.sort();
    assert_eq!(texts, ["Sparkasse", "Sparkasse", "Visa"]);
    assert_eq!(rows(&ann, &p.visa)?.len(), 3);
    Ok(())
}

// ----------------------------------- Persons holding Accounts (obf-1382)

/// Anna's text: her name and a line of notes.
const ANNA: &str = "Anna Weber\nMet at the bakery";

/// Ann's People with the Person Anna Weber, two photos the second her
/// picture, her name parts, company, phone, email, address and
/// birthday, holding her Sparkasse, as the Dart core's
/// `pack_persons_test.dart` sets them up.
struct Anna {
    area: String,
    anna: String,
    picture: String,
}

fn anna(ann: &Store) -> Made<Anna> {
    use crate::account_notes::AccountDetails;
    use crate::person_notes::{
        Birthday, PersonAddress, PersonEmail, PersonNotes, PersonPhone, keys,
    };
    let area = Places::new(ann).add_area("People")?.id;
    let notes = Notes::new(ann);
    let anna = notes
        .capture_with(
            ANNA,
            Some(&area),
            None,
            &[bytes(7, 300), bytes(9, 300)],
            &[],
        )?
        .id;
    let persons = PersonNotes::new(ann);
    persons.make(&anna)?;
    // The second photo her picture, so it is no first photo by default.
    let picture = notes
        .by_id(&anna)?
        .and_then(|n| n.photos.last().cloned())
        .ok_or("no photo")?;
    persons.set_text(&anna, keys::GIVEN_NAME, Some("Anna"))?;
    persons.set_text(&anna, keys::FAMILY_NAME, Some("Weber"))?;
    persons.set_text(&anna, keys::COMPANY, Some("Bäckerei Weber"))?;
    persons.set_phones(
        &anna,
        &[PersonPhone {
            label: "mobile".into(),
            number: "0171 5550199".into(),
        }],
    )?;
    persons.set_emails(
        &anna,
        &[PersonEmail {
            label: "home".into(),
            address: "anna.weber@example.org".into(),
        }],
    )?;
    persons.set_addresses(
        &anna,
        &[PersonAddress {
            label: "home".into(),
            street: "Lindenweg 4".into(),
            postal_code: "10115".into(),
            locality: "Berlin".into(),
            region: String::new(),
            country: "Germany".into(),
        }],
    )?;
    persons.set_birthday(&anna, Birthday::parse(Some("1980-04-12")))?;
    persons.set_photo(&anna, Some(&picture))?;
    AccountNotes::new(ann).add_bank_account(
        &anna,
        "Sparkasse",
        &AccountDetails {
            iban: Some(IBAN.into()),
            bic: None,
            holder: Some("Anna M. Weber".into()),
        },
    )?;
    Ok(Anna {
        area,
        anna,
        picture,
    })
}

/// The names of the holders of the Account `id` of `store`.
fn holder_names(store: &Store, id: &str) -> Made<Vec<String>> {
    Ok(AccountNotes::new(store)
        .holders_of(id, &HashSet::new())?
        .into_iter()
        .map(|h| h.name)
        .collect())
}

/// The Person fields `store` holds on the Note `id`.
fn person_fields(store: &Store, id: &str) -> Made<Vec<(String, String)>> {
    let mut out = Vec::new();
    for key in crate::person_notes::keys::ALL {
        if let Some(value) = store.current(id, key)? {
            out.push((key.to_string(), value));
        }
    }
    Ok(out)
}

/// The Person `id` of `store` as its fields read, but its Note and its
/// picture.
fn person_of(store: &Store, id: &str) -> Made<Option<crate::person_notes::PersonNote>> {
    Ok(crate::person_notes::PersonNotes::new(store)
        .by_note(id)?
        .map(|p| crate::person_notes::PersonNote {
            note_id: String::new(),
            photo: None,
            ..p
        }))
}

/// The picture of the Person `id` of `store`.
fn picture_of(store: &Store, id: &str) -> Made<Option<String>> {
    Ok(crate::person_notes::PersonNotes::new(store)
        .by_note(id)?
        .and_then(|p| p.photo))
}

#[test]
fn an_account_received_with_the_plain_note_of_its_person_names_who_holds_it_without_the_person_nobody()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let a = anna(&ann)?;
    let pack = ann.pack_of(&a.area, &HashSet::new())?;
    // A Pack exported holds no Person whole, but as a Plain Note.
    assert!(pack.notes.iter().all(|n| n.person.is_none()));
    let i = index_of(&pack, "Anna Weber")?;
    assert_eq!(pack.notes[i].kind(), NoteKind::Plain);
    let file = ann.write_pack(&pack, &pack.all_keys(), false)?;
    let opened = opened(&ben, &file)?;
    let added = add(&ben, &opened, true)?;
    let copies = copies_in(&ben, added.areas.first().ok_or("an Area")?)?;
    let (person, held) = (copy(&copies, ANNA)?, copy(&copies, "Sparkasse")?);
    assert_eq!(NoteKind::of(&ben, &person)?, NoteKind::Plain);
    assert!(person_fields(&ben, &person)?.is_empty());
    assert_eq!(holder_names(&ben, &held)?, ["Anna Weber"]);
    let ids: Vec<String> = AccountNotes::new(&ben)
        .holders_of(&held, &HashSet::new())?
        .into_iter()
        .map(|h| h.person.id)
        .collect();
    assert_eq!(ids, std::slice::from_ref(&person));
    // A holder "Anna Weber" shows on the card, and the Person's Accounts
    // stay a Person's: her Plain copy offers no bank account.
    assert!(!AccountNotes::new(&ben).may_add_bank_account(&person)?);

    let ticks = opened.pack.tick(
        &opened.pack.all_keys(),
        &item_keys::note(index_of(&opened.pack, "Anna Weber")?),
        false,
    );
    let again = ben.add_pack(&opened, &ticks, true, &wall, "Pack", "From a Pack")?;
    let again = copies_in(&ben, again.areas.first().ok_or("an Area")?)?;
    assert_eq!(again.keys().collect::<Vec<_>>(), ["Sparkasse"]);
    assert!(holder_names(&ben, &copy(&again, "Sparkasse")?)?.is_empty());
    Ok(())
}

#[test]
fn a_backups_person_comes_back_a_person_with_its_fields_and_its_picture_holding_its_account()
-> TestResult {
    use crate::backup::{Kdf, add_notes, open_notes, set_up, system_random, write_backup};
    let ann = device(1, "Ann")?;
    let a = anna(&ann)?;
    let cheap = Kdf {
        memory: 64,
        iterations: 1,
        parallelism: 1,
    };
    set_up(&ann, "correct horse battery", cheap, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join(format!("ann.{}", crate::backup::EXTENSION));
    write_backup(&ann, &path, &mut system_random)?;
    let key = ann.backup_key()?.ok_or("a Backup key")?;
    let opened = open_notes(&ann, &path, &key, &HashSet::new(), |a| a.name.clone())?;
    let mut ticks = opened.pack.backup_ticks();
    for text in ["Anna Weber", "Sparkasse"] {
        let i = index_of(&opened.pack, text)?;
        ticks = opened.pack.tick(&ticks, &item_keys::note(i), true);
    }
    let added = add_notes(&ann, &opened, &ticks, &wall, "Backup", "From a Backup")?;

    let copies = copies_in(&ann, added.areas.first().ok_or("an Area")?)?;
    let (person, held) = (copy(&copies, ANNA)?, copy(&copies, "Sparkasse")?);
    assert_eq!(NoteKind::of(&ann, &person)?, NoteKind::Person);
    assert_eq!(person_fields(&ann, &person)?, person_fields(&ann, &a.anna)?);
    assert_eq!(person_of(&ann, &person)?, person_of(&ann, &a.anna)?);
    assert_eq!(picture_of(&ann, &person)?, Some(a.picture));
    assert_eq!(holder_names(&ann, &held)?, ["Anna Weber"]);
    let accounts: Vec<String> = AccountNotes::new(&ann)
        .accounts_held_by(&person, &HashSet::new())?
        .into_iter()
        .map(|h| h.note.id)
        .collect();
    assert_eq!(accounts, [held]);
    Ok(())
}

#[test]
fn a_person_whose_photo_stays_behind_comes_back_without_its_picture() -> TestResult {
    let ann = device(1, "Ann")?;
    let a = anna(&ann)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let pack = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let i = index_of(&pack, "Anna Weber")?;
    let last = pack.notes[i].photos.len() - 1;
    let ticks = pack.tick(
        &pack.tick(&pack.backup_ticks(), &item_keys::note(i), true),
        &item_keys::photo(i, last),
        false,
    );
    let opened = OpenedPack {
        pack,
        from: None,
        from_kept: false,
    };
    let added = ann.add_pack(&opened, &ticks, true, &wall, "Backup", "From a Backup")?;
    let copies = copies_in(&ann, added.areas.first().ok_or("an Area")?)?;
    let person = copy(&copies, ANNA)?;
    assert_eq!(NoteKind::of(&ann, &person)?, NoteKind::Person);
    let photo = crate::person_notes::keys::PHOTO;
    assert!(ann.current(&person, photo)?.is_none());
    assert_eq!(person_of(&ann, &person)?, person_of(&ann, &a.anna)?);
    Ok(())
}

#[test]
fn a_person_taken_over_from_a_legacy_space_comes_a_person_with_its_fields() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let a = anna(&ann)?;
    ann.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ann")?;
    let added =
        crate::legacy_space::take_over_area(&ben, &ann, &a.area, &wall, "taken over", "No Area")?;

    let copies = copies_in(&ben, added.areas.first().ok_or("an Area")?)?;
    let (person, held) = (copy(&copies, ANNA)?, copy(&copies, "Sparkasse")?);
    assert_eq!(NoteKind::of(&ben, &person)?, NoteKind::Person);
    assert_eq!(person_fields(&ben, &person)?, person_fields(&ann, &a.anna)?);
    assert_eq!(person_of(&ben, &person)?, person_of(&ann, &a.anna)?);
    assert_eq!(picture_of(&ben, &person)?, Some(a.picture));
    assert_eq!(holder_names(&ben, &held)?, ["Anna Weber"]);
    Ok(())
}

#[test]
fn a_pack_written_of_a_backups_or_a_legacy_spaces_notes_carries_a_person_as_a_pack_exported_does()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let a = anna(&ann)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let everything = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let taken = ann.pack_of_area(&a.area)?;
    for pack in [&everything, &taken] {
        let note = &pack.notes[index_of(pack, "Anna Weber")?];
        assert_eq!(note.kind(), NoteKind::Person);
        assert_eq!(note.person.as_ref().map(|p| p.fields.len()), Some(8));
        let file = ann.write_pack(pack, &pack.all_keys(), false)?;
        let payload = payload_of(&file)?;
        for leak in [
            "0171",
            "anna.weber@example.org",
            "Lindenweg",
            "10115",
            "1980-04-12",
            "Bäckerei",
            "person:",
            "given_name",
            crate::person_notes::keys::PHOTO,
        ] {
            assert!(!payload.contains(leak), "{leak}");
        }
        let read = opened(&ben, &file)?;
        assert!(read.pack.notes.iter().all(|n| n.person.is_none()));
        let i = index_of(&read.pack, "Anna Weber")?;
        assert_eq!(read.pack.notes[i].kind(), NoteKind::Plain);
    }
    // The same bytes and size as the Area exported with its secrets.
    let exported = ann.pack_of_with(&a.area, &HashSet::new(), true)?;
    let (bytes, out) = (
        ann.write_pack(&taken, &taken.all_keys(), false)?,
        ann.write_pack(&exported, &exported.all_keys(), false)?,
    );
    assert!(bytes == out);
    assert_eq!(
        taken.size(&taken.all_keys()),
        exported.size(&exported.all_keys())
    );
    Ok(())
}

#[test]
fn a_packs_file_makes_no_person_whatever_it_says() -> TestResult {
    let ben = device(2, "Ben")?;
    let file = file_of(&json!({
        "areas": [],
        "notes": [
            {
                "format": "plain",
                "kind": "person",
                "person": {
                    "fields": [["person:given_name", "Anna"]],
                    "given_name": "Anna"
                },
                "text": "Anna Weber"
            }
        ]
    }));
    let opened = opened(&ben, &file)?;
    let note = opened.pack.notes.first().ok_or("a Note")?;
    assert!(note.person.is_none());
    assert_eq!(note.kind(), NoteKind::Plain);
    let added = add(&ben, &opened, true)?;
    let copies = copies_in(&ben, added.areas.first().ok_or("an Area")?)?;
    let person = copy(&copies, "Anna Weber")?;
    assert_eq!(NoteKind::of(&ben, &person)?, NoteKind::Plain);
    assert!(person_fields(&ben, &person)?.is_empty());
    Ok(())
}

// ----------------------------- A Person brought back whole (obf-1390)

/// Ann's People as the Dart core's `pack_persons_whole_test.dart` sets
/// them up: Anna, a Person with every field, her birthday Routine at nine
/// and a daily Routine beside it; Carl, a Person she is related to; Bert,
/// a Person once and a Plain Note now, his fields kept unseen; a Note
/// about her; and a Note in another Area.
struct WholePeople {
    area: String,
    anna: String,
    bert: String,
}

fn whole_people(ann: &Store) -> Made<WholePeople> {
    use crate::person_notes::{
        PersonAddress, PersonEmail, PersonNotes, PersonPhone, keys as person_keys,
    };
    let places = Places::new(ann);
    let area = places.add_area("People")?.id;
    let notes = Notes::new(ann);
    let persons = PersonNotes::new(ann);
    let anna = notes
        .capture_with(ANNA, Some(&area), None, &[bytes(7, 300)], &[])?
        .id;
    persons.make(&anna)?;
    let picture = notes
        .by_id(&anna)?
        .and_then(|n| n.photos.first().cloned())
        .ok_or("no photo")?;
    for (key, value) in [
        (person_keys::PREFIX, "Dr."),
        (person_keys::GIVEN_NAME, "Anna"),
        (person_keys::MIDDLE_NAME, "Maria"),
        (person_keys::FAMILY_NAME, "Weber"),
        (person_keys::SUFFIX, "Jr."),
        (person_keys::COMPANY, "Bäckerei Weber"),
        (person_keys::ROLE, "Baker"),
        (person_keys::WEBSITE, "https://weber.example.org"),
    ] {
        persons.set_text(&anna, key, Some(value))?;
    }
    persons.set_phones(
        &anna,
        &[PersonPhone {
            label: "mobile".into(),
            number: "0171 5550199".into(),
        }],
    )?;
    persons.set_emails(
        &anna,
        &[PersonEmail {
            label: "home".into(),
            address: "anna.weber@example.org".into(),
        }],
    )?;
    persons.set_addresses(
        &anna,
        &[PersonAddress {
            label: "home".into(),
            street: "Lindenweg 4".into(),
            postal_code: "10115".into(),
            locality: "Berlin".into(),
            region: String::new(),
            country: "Germany".into(),
        }],
    )?;
    persons.set_birthday(&anna, Birthday::parse(Some("1980-04-12")))?;
    persons.set_photo(&anna, Some(&picture))?;
    let routines = Routines::new(ann);
    let birthday = persons
        .birthday_routines(&anna)?
        .into_iter()
        .next()
        .ok_or("a birthday Routine")?;
    let nine = ClockTime::new(9, 0).ok_or("a time")?;
    let at_nine = Schedule::new(
        birthday.schedule.start,
        &[nine],
        birthday.schedule.rule.clone(),
    )
    .ok_or("a schedule")?;
    routines.reschedule(&birthday.id, &at_nine)?;
    let eight = ClockTime::new(8, 0).ok_or("a time")?;
    let daily = Schedule::new(
        Day::new(2026, 3, 1),
        &[eight],
        Some(Recurrence::parse("FREQ=DAILY")?),
    )
    .ok_or("a schedule")?;
    routines.spawn(&anna, &daily)?;
    let carl = persons.add("Carl Weber", Some(&area))?;
    let bert = notes.capture("Bert", Some(&area), None)?.id;
    persons.make(&bert)?;
    persons.set_text(&bert, person_keys::GIVEN_NAME, Some("Bert"))?;
    persons.set_phones(
        &bert,
        &[PersonPhone {
            label: "work".into(),
            number: "030 1234567".into(),
        }],
    )?;
    persons.to_plain(&bert)?;
    let vet = notes.capture("Call the vet", Some(&area), None)?.id;
    let other = places.add_area("Other")?.id;
    let elsewhere = notes.capture("Elsewhere", Some(&other), None)?.id;
    let relations = Relations::new(ann);
    relations.relate(&anna, &carl, relation_kinds::RELATED, "Her cousin")?;
    relations.relate(&vet, &anna, relation_kinds::ABOUT, "Her cat")?;
    relations.relate(&bert, &anna, relation_kinds::FOLLOWS, "")?;
    relations.relate(&anna, &elsewhere, relation_kinds::RELATED, "")?;
    Ok(WholePeople { area, anna, bert })
}

/// The Notes `added` made in `store`, by their first lines.
fn copies_by_line(store: &Store, added: &PackAdded) -> Made<HashMap<String, String>> {
    let mut out = HashMap::new();
    for area in &added.areas {
        for n in Notes::new(store).inside(area)? {
            out.insert(n.text.lines().next().unwrap_or_default().to_string(), n.id);
        }
    }
    Ok(out)
}

/// The birthday Routines of the Note `id` of `store`: the mark, start,
/// times and rule of each Routine of it that holds the mark.
fn birthday_routines_of(store: &Store, id: &str) -> Made<Vec<String>> {
    let mut out = Vec::new();
    for r in Routines::new(store).of_note(id)? {
        if let Some(mark) = store.current(&r.id, routine_keys::BIRTHDAY)? {
            let times: Vec<String> = r.schedule.times.iter().map(|t| t.to_string()).collect();
            let rule = r.schedule.rule.as_ref().map(|rule| rule.format());
            out.push(format!(
                "{mark} {} {} {rule:?}",
                r.schedule.start,
                times.join(",")
            ));
        }
    }
    Ok(out)
}

/// The Relations the Note `id` of `store` holds: kind, note and the
/// first line of the copy among `copies` it points at, sorted.
fn relations_of(store: &Store, id: &str, copies: &HashMap<String, String>) -> Made<Vec<String>> {
    let names: HashMap<&String, &String> = copies.iter().map(|(line, id)| (id, line)).collect();
    let mut out: Vec<String> = Relations::new(store)
        .held_by(id)?
        .iter()
        .map(|r| {
            let to = names.get(&r.target).map_or("no copy", |line| line.as_str());
            format!("{} \"{}\" {to}", r.kind, r.note)
        })
        .collect();
    out.sort();
    Ok(out)
}

/// What a Person and the Notes about it keep, taken back or taken over
/// into `store` as `copies`: every stored field compared with Ann's.
fn expect_whole(
    store: &Store,
    copies: &HashMap<String, String>,
    ann: &Store,
    w: &WholePeople,
) -> TestResult {
    use crate::person_notes::{PersonNotes, keys as person_keys};
    let person = copy(copies, "Anna Weber")?;
    assert_eq!(NoteKind::of(store, &person)?, NoteKind::Person);
    assert_eq!(person_fields(store, &person)?.len(), person_keys::ALL.len());
    assert_eq!(person_fields(store, &person)?, person_fields(ann, &w.anna)?);
    // Her birthday Routine is hers again: marked, on her birthday from
    // this year, at nine as before.
    let marked = birthday_routines_of(store, &person)?;
    assert_eq!(marked, birthday_routines_of(ann, &w.anna)?);
    assert!(
        marked.len() == 1 && marked[0].starts_with("1980-04-12 "),
        "{marked:?}"
    );
    // Bert came a Plain Note with his fields unseen; a Person again, they
    // show.
    let plain = copy(copies, "Bert")?;
    assert_eq!(NoteKind::of(store, &plain)?, NoteKind::Plain);
    assert_eq!(person_fields(store, &plain)?, person_fields(ann, &w.bert)?);
    assert_eq!(person_fields(store, &plain)?.len(), 2);
    let persons = PersonNotes::new(store);
    persons.make(&plain)?;
    assert_eq!(
        persons
            .by_note(&plain)?
            .and_then(|p| p.given_name)
            .as_deref(),
        Some("Bert")
    );
    // Her Relations to the Notes that came along, each to the copy; the
    // one to a Note left behind stays behind.
    assert_eq!(
        relations_of(store, &person, copies)?,
        [format!(
            "{} \"Her cousin\" Carl Weber",
            relation_kinds::RELATED
        )]
    );
    assert_eq!(
        relations_of(store, &copy(copies, "Call the vet")?, copies)?,
        [format!("{} \"Her cat\" Anna Weber", relation_kinds::ABOUT)]
    );
    assert_eq!(
        relations_of(store, &plain, copies)?,
        [format!("{} \"\" Anna Weber", relation_kinds::FOLLOWS)]
    );
    // A new birthday moves her birthday Routine; no second one is made.
    persons.set_birthday(&person, Birthday::parse(Some("1980-05-01")))?;
    let moved = persons.birthday_routines(&person)?;
    assert_eq!(moved.len(), 1);
    assert_eq!(moved[0].schedule.start.month, 5);
    Ok(())
}

#[test]
fn a_person_taken_back_from_a_backup_comes_back_whole() -> TestResult {
    use crate::backup::{Kdf, add_notes, open_notes, set_up, system_random, write_backup};
    let ann = device(1, "Ann")?;
    let w = whole_people(&ann)?;
    let cheap = Kdf {
        memory: 64,
        iterations: 1,
        parallelism: 1,
    };
    set_up(&ann, "correct horse battery", cheap, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join(format!("ann.{}", crate::backup::EXTENSION));
    write_backup(&ann, &path, &mut system_random)?;
    let key = ann.backup_key()?.ok_or("a Backup key")?;
    let opened = open_notes(&ann, &path, &key, &HashSet::new(), |a| a.name.clone())?;
    let mut ticks = opened.pack.backup_ticks();
    for text in ["Anna Weber", "Carl Weber", "Bert", "Call the vet"] {
        let i = index_of(&opened.pack, text)?;
        ticks = opened.pack.tick(&ticks, &item_keys::note(i), true);
    }
    let added = add_notes(&ann, &opened, &ticks, &wall, "Backup", "From a Backup")?;
    let copies = copies_by_line(&ann, &added)?;
    // Her own Routine comes too, as an ordinary one.
    let person = copy(&copies, "Anna Weber")?;
    assert_eq!(Routines::new(&ann).of_note(&person)?.len(), 2);
    expect_whole(&ann, &copies, &ann, &w)
}

#[test]
fn a_person_taken_over_from_a_legacy_space_comes_whole_with_its_birthday_routine_the_other_routines_staying_there()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_people(&ann)?;
    ann.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ann")?;
    let added =
        crate::legacy_space::take_over_area(&ben, &ann, &w.area, &wall, "taken over", "No Area")?;
    let copies = copies_by_line(&ben, &added)?;
    let person = copy(&copies, "Anna Weber")?;
    assert_eq!(Routines::new(&ben).of_note(&person)?.len(), 1);
    expect_whole(&ben, &copies, &ann, &w)
}

#[test]
fn a_pack_written_of_a_backups_or_a_legacy_spaces_notes_carries_no_birthday_mark_unseen_field_or_other_relation()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_people(&ann)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let everything = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let taken = ann.pack_of_area(&w.area)?;
    assert_eq!(everything.whole_relations.len(), 4);
    assert_eq!(taken.whole_relations.len(), 3);
    for pack in [&everything, &taken] {
        let routines = &pack.notes[index_of(pack, "Anna Weber")?].routines;
        assert!(
            routines
                .iter()
                .any(|r| r.birthday.as_deref() == Some("1980-04-12"))
        );
        let plain = &pack.notes[index_of(pack, "Bert")?];
        assert_eq!(plain.person.as_ref().map(|p| p.is_person), Some(false));
        assert_eq!(plain.kind(), NoteKind::Plain);
        let file = ann.write_pack(pack, &pack.all_keys(), false)?;
        let payload = payload_of(&file)?;
        for leak in [
            "birthday",
            "1980-04-12",
            "Her cousin",
            "Her cat",
            relation_kinds::RELATED,
            relation_kinds::ABOUT,
            relation_kinds::FOLLOWS,
            "030 1234567",
            "person:",
        ] {
            assert!(!payload.contains(leak), "{leak}");
        }
        let read = opened(&ben, &file)?;
        assert!(read.pack.whole_relations.is_empty());
        assert!(
            read.pack
                .notes
                .iter()
                .flat_map(|n| &n.routines)
                .all(|r| r.birthday.is_none())
        );
        assert!(read.pack.notes.iter().all(|n| n.person.is_none()));
    }
    // The same bytes and size as the Area exported with its secrets.
    let exported = ann.pack_of_with(&w.area, &HashSet::new(), true)?;
    let (bytes, out) = (
        ann.write_pack(&taken, &taken.all_keys(), false)?,
        ann.write_pack(&exported, &exported.all_keys(), false)?,
    );
    assert!(bytes == out);
    assert_eq!(
        taken.size(&taken.all_keys()),
        exported.size(&exported.all_keys())
    );
    Ok(())
}

#[test]
fn a_packs_file_marks_no_birthday_routine_and_makes_no_other_relation_whatever_it_says()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_people(&ann)?;
    let pack = ann.pack_of(&w.area, &HashSet::new())?;
    let file = ann.write_pack(&pack, &pack.all_keys(), false)?;
    let mut json: Value = serde_json::from_str(&payload_of(&file)?)?;
    for note in json["notes"].as_array_mut().ok_or("notes")? {
        let Some(routines) = note.get_mut("routines").and_then(Value::as_array_mut) else {
            continue;
        };
        for r in routines.iter_mut().filter_map(Value::as_object_mut) {
            r.insert("birthday".into(), json!("1980-04-12"));
        }
    }
    let (a, c) = (
        index_of(&pack, "Anna Weber")?,
        index_of(&pack, "Carl Weber")?,
    );
    json["relations"] = json!([
        {"from": a, "kind": relation_kinds::RELATED, "note": "Her cousin", "to": c}
    ]);
    json["wholeRelations"] = json!([{"from": a, "kind": relation_kinds::RELATED, "to": c}]);
    let opened = opened(&ben, &file_of(&json))?;
    assert!(opened.pack.whole_relations.is_empty());
    let added = add(&ben, &opened, true)?;
    let copies = copies_by_line(&ben, &added)?;
    let person = copy(&copies, "Anna Weber")?;
    assert_eq!(Routines::new(&ben).of_note(&person)?.len(), 2);
    assert!(birthday_routines_of(&ben, &person)?.is_empty());
    assert!(
        Relations::new(&ben)
            .held_by(&person)?
            .iter()
            .all(|r| r.kind != relation_kinds::RELATED)
    );
    Ok(())
}

// ------- An Account's columns and removed Transactions, holds notes,
// ------- parts' orders and app links brought back whole (obf-1391)

/// Ann's Money as the Dart core's `pack_accounts_whole_test.dart` sets it
/// up: Anna holding the Giro, the Relation with a note; her Visa with a
/// card, import columns and Transactions, the bank's reference and
/// details on one, two removed; a Trip of three parts in an order set by
/// hand, the third in another Area, its text linking to the first and the
/// third, its Amend to the second; and a plain text with a link.
struct WholeBook {
    area: String,
    giro: String,
    visa: String,
    one: String,
    two: String,
    three: String,
    trip: String,
}

/// The import columns of Ann's Visa.
fn book_columns() -> Made<crate::account_statements::ImportColumns> {
    let columns = crate::account_statements::ImportColumns::of(
        "Buchungstag",
        "Betrag",
        Some("Empfänger"),
        Some("Auftraggeber"),
        &["Verwendungszweck", "Info"],
        Some("Status"),
        Some("Kundenreferenz"),
    );
    Ok(columns.ok_or("columns")?)
}

fn whole_book(ann: &Store) -> Made<WholeBook> {
    use crate::account_notes::{AccountDetails, CardDetails, encode_details, keys};
    let places = Places::new(ann);
    let area = places.add_area("Money")?.id;
    let notes = Notes::new(ann);
    let accounts = AccountNotes::new(ann);
    let anna = crate::person_notes::PersonNotes::new(ann).add("Anna Weber", Some(&area))?;
    let giro = accounts.add_bank_account(
        &anna,
        "Giro",
        &AccountDetails {
            iban: Some("DE89370400440532013000".into()),
            bic: None,
            holder: None,
        },
    )?;
    let relations = Relations::new(ann);
    let holds = relations
        .held_by(&anna)?
        .into_iter()
        .next()
        .ok_or("the Relation holds")?;
    relations.edit(&anna, &holds.id, relation_kinds::HOLDS, "Joint with Bert")?;
    let visa = notes.capture("Visa", Some(&area), None)?.id;
    accounts.make(&visa, "EUR")?;
    accounts.set_card(
        &visa,
        &CardDetails {
            number: Some("4111 1111 1111 1111".into()),
            expiry: Some("05/27".into()),
            name_on_card: Some("ANN OWN".into()),
            code: Some("737".into()),
        },
    )?;
    accounts.add(
        &visa,
        Day::new(2026, 1, 2),
        -1250,
        Some("Bakery"),
        None,
        None,
    )?;
    let booked = accounts.add(
        &visa,
        Day::new(2026, 1, 3),
        250000,
        Some("Employer"),
        Some(keys::TRANSFER_CATEGORY),
        Some("Salary"),
    )?;
    let info = [("Info".to_string(), "January".to_string())];
    let details = encode_details(&info).ok_or("details")?;
    ann.append(
        &booked.id,
        transaction_keys::REFERENCE,
        Some("REF-42"),
        None,
    )?;
    ann.append(&booked.id, transaction_keys::DETAILS, Some(&details), None)?;
    let kiosk = accounts.add(&visa, Day::new(2026, 1, 4), -100, Some("Kiosk"), None, None)?;
    let also = accounts.add(
        &visa,
        Day::new(2026, 1, 1),
        -5000,
        None,
        None,
        Some("Twice"),
    )?;
    ann.append(&also.id, transaction_keys::REFERENCE, Some("REF-7"), None)?;
    accounts.trash_transaction(&kiosk.id)?;
    accounts.trash_transaction(&also.id)?;
    let statements = AccountStatements::new(ann);
    let columns = book_columns()?;
    statements.set_import_columns(&visa, Some(&columns))?;
    let trip = notes.capture("Trip", Some(&area), None)?.id;
    let one = notes.capture("Day one", Some(&area), None)?.id;
    let two = notes.capture("Day two", Some(&area), None)?.id;
    let other = places.add_area("Other")?.id;
    let three = notes.capture("Day three", Some(&other), None)?.id;
    for part in [&one, &two, &three] {
        relations.relate(part, &trip, relation_kinds::PART_OF, "")?;
    }
    relations.order_parts(&trip, &[two.clone(), three.clone(), one.clone()])?;
    let link = |id: &str| crate::app_link::AppLink::Note(id.to_string()).url();
    let text = format!(
        "Trip\nFirst [one]({}), last [three]({})",
        link(&one),
        link(&three)
    );
    notes.edit_as(&trip, &text, crate::text_format::MARKDOWN)?;
    let then = format!("Then [two]({})", link(&two));
    notes.amend_as(&trip, &then, crate::text_format::MARKDOWN)?;
    notes.capture(&format!("Plain {}", link(&one)), Some(&area), None)?;
    Ok(WholeBook {
        area,
        giro,
        visa,
        one,
        two,
        three,
        trip,
    })
}

/// The fields of the Account `id` of `store` as stored, its kind but for
/// its making.
fn account_fields_of(store: &Store, id: &str) -> Made<BTreeMap<String, String>> {
    Ok(store
        .current_fields(id)?
        .iter()
        .filter(|(key, _)| key.starts_with("account:"))
        .filter_map(|(key, value)| Some((key.to_string(), value?.to_string())))
        .collect())
}

/// Every Transaction of the Account `id` of `store`, removed ones
/// included, as rows of every stored field but the Account it names,
/// with when it was written, sorted.
fn transaction_rows_of(store: &Store, id: &str) -> Made<Vec<String>> {
    let accounts = AccountNotes::new(store);
    let mut all = accounts.transactions(id)?;
    all.extend(accounts.removed_transactions(id)?);
    let mut rows = Vec::new();
    for t in all {
        let mut values: BTreeMap<String, String> = store
            .current_fields(&t.id)?
            .iter()
            .filter(|(key, _)| *key != transaction_keys::NOTE)
            .filter_map(|(key, value)| Some((key.to_string(), value?.to_string())))
            .collect();
        values.insert("written".into(), dart_iso(t.written));
        rows.push(format!("{values:?}"));
    }
    rows.sort();
    Ok(rows)
}

/// The Notes of `copies` the text `text` links to, by their first lines;
/// a link to a Note not among them as its id.
fn links_in(text: &str, copies: &HashMap<String, String>) -> Vec<String> {
    use crate::app_link::{AppLink, SCHEME, parse};
    let names: HashMap<&String, &String> = copies.iter().map(|(line, id)| (id, line)).collect();
    let mut out = Vec::new();
    let mut rest = text;
    while let Some(at) = rest.find(SCHEME) {
        let run = &rest[at..];
        let end = run
            .find(|c: char| c == ')' || c.is_whitespace())
            .unwrap_or(run.len());
        if let Some(AppLink::Note(id)) = parse(&run[..end]) {
            out.push(names.get(&id).map_or(id.clone(), |line| line.to_string()));
        }
        rest = &run[end..];
    }
    out
}

/// What the Notes of Ann's Money taken back or taken over into `store` as
/// `copies` keep: every stored field compared with Ann's, Mine as `mine`
/// says.
fn expect_book(
    store: &Store,
    copies: &HashMap<String, String>,
    ann: &Store,
    (w, mine): (&WholeBook, bool),
) -> TestResult {
    use crate::account_categories::AccountCategories;
    use crate::account_notes::keys;
    use crate::account_statements::keys as statement_keys;
    let (own, held) = (copy(copies, "Visa")?, copy(copies, "Giro")?);
    let accounts = AccountNotes::new(store);
    // Its fields, Mine left out where it comes not Mine.
    let mut fields = account_fields_of(ann, &w.visa)?;
    if !mine {
        fields.insert(keys::MINE.into(), keys::NOT_MINE.into());
    }
    assert_eq!(account_fields_of(store, &own)?, fields);
    assert_eq!(
        account_fields_of(store, &held)?,
        account_fields_of(ann, &w.giro)?
    );
    // Every Transaction with every field, the removed ones removed as they
    // were, each written when it was.
    let rows = transaction_rows_of(store, &own)?;
    assert_eq!(rows, transaction_rows_of(ann, &w.visa)?);
    assert_eq!(rows.len(), 4);
    assert_eq!(accounts.transactions(&own)?.len(), 2);
    assert_eq!(accounts.removed_transactions(&own)?.len(), 2);
    assert_eq!(
        accounts.balance(&own)?,
        AccountNotes::new(ann).balance(&w.visa)?
    );
    assert!(transaction_rows_of(store, &held)?.is_empty());
    // A removed one can be put back.
    let kiosk = accounts
        .removed_transactions(&own)?
        .into_iter()
        .find(|t| t.payee.as_deref() == Some("Kiosk"))
        .ok_or("the removed Kiosk")?;
    accounts.restore_transaction(&kiosk.id)?;
    assert!(
        accounts
            .transactions(&own)?
            .iter()
            .any(|t| t.payee.as_deref() == Some("Kiosk"))
    );
    // The import columns, as stored, for the copy alone.
    let statements = AccountStatements::new(store);
    assert_eq!(statements.import_columns(&own)?, Some(book_columns()?));
    let field = statement_keys::import_columns(&own);
    let original = statement_keys::import_columns(&w.visa);
    assert_eq!(
        AccountCategories::new(store).own_latest(&field)?,
        AccountCategories::new(ann).own_latest(&original)?
    );
    assert_eq!(statements.import_columns(&held)?, None);
    // The Relation "holds" with its note.
    let holds: Vec<String> = Relations::new(store)
        .held_by(&copy(copies, "Anna Weber")?)?
        .iter()
        .map(|r| format!("{} {} {}", r.kind, r.note, r.target))
        .collect();
    assert_eq!(
        holds,
        [format!("{} Joint with Bert {held}", relation_kinds::HOLDS)]
    );
    // The parts in the order set, the one left behind left out.
    let copied = copy(copies, "Trip")?;
    let order = vec![copy(copies, "Day two")?, copy(copies, "Day one")?];
    let relations = Relations::new(store);
    assert_eq!(relations.parts_order_of(&copied)?, order);
    let parts: Vec<String> = relations
        .parts_of(&copied, &HashSet::new())?
        .into_iter()
        .map(|p| p.other.id)
        .collect();
    assert_eq!(parts, order);
    // The links to the Notes that came along point at the copies; the one
    // to the Note left behind as it was; a plain text keeps its link.
    let notes = Notes::new(store);
    let trip = notes.by_id(&copied)?.ok_or("the Trip")?;
    assert_eq!(
        links_in(&trip.text, copies),
        ["Day one".to_string(), w.three.clone()]
    );
    assert_eq!(trip.text_format, crate::text_format::MARKDOWN);
    let sections = notes.sections(&copied)?;
    let section = sections.first().ok_or("its Amend")?;
    assert_eq!(links_in(&section.text, copies), ["Day two"]);
    let plain = copies
        .keys()
        .find(|k| k.starts_with("Plain "))
        .ok_or("the plain text")?;
    assert_eq!(links_in(plain, copies), std::slice::from_ref(&w.one));
    Ok(())
}

#[test]
fn a_backups_account_and_notes_come_back_with_their_import_columns_removed_transactions_holds_note_parts_order_and_links()
-> TestResult {
    use crate::backup::{Kdf, add_notes, open_notes, set_up, system_random, write_backup};
    let ann = device(1, "Ann")?;
    let w = whole_book(&ann)?;
    let cheap = Kdf {
        memory: 64,
        iterations: 1,
        parallelism: 1,
    };
    set_up(&ann, "correct horse battery", cheap, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join(format!("ann.{}", crate::backup::EXTENSION));
    write_backup(&ann, &path, &mut system_random)?;
    let key = ann.backup_key()?.ok_or("a Backup key")?;
    let opened = open_notes(&ann, &path, &key, &HashSet::new(), |a| a.name.clone())?;
    let mut ticks = opened.pack.backup_ticks();
    for text in [
        "Anna Weber",
        "Giro",
        "Visa",
        "Trip",
        "Day one",
        "Day two",
        "Plain ",
    ] {
        let i = index_of(&opened.pack, text)?;
        ticks = opened.pack.tick(&ticks, &item_keys::note(i), true);
    }
    let added = add_notes(&ann, &opened, &ticks, &wall, "Backup", "From a Backup")?;
    let copies = copies_by_line(&ann, &added)?;
    expect_book(&ann, &copies, &ann, (&w, true))
}

#[test]
fn an_account_and_notes_taken_over_from_a_legacy_space_come_so_not_mine() -> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_book(&ann)?;
    ann.set_local_setting(crate::store::LEGACY_SPACE_KEY, "ann")?;
    let added =
        crate::legacy_space::take_over_area(&ben, &ann, &w.area, &wall, "taken over", "No Area")?;
    let copies = copies_by_line(&ben, &added)?;
    expect_book(&ben, &copies, &ann, (&w, false))
}

#[test]
fn a_pack_written_of_a_backups_or_a_legacy_spaces_notes_carries_no_import_columns_removed_transaction_holds_note_or_parts_order()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_book(&ann)?;
    let none = |_: &str, _: &str| -> Option<usize> { None };
    let everything = ann
        .pack_of_everything(&HashSet::new(), |a| a.name.clone(), &none)?
        .pack;
    let taken = ann.pack_of_area(&w.area)?;
    for pack in [&everything, &taken] {
        let visa = &pack.notes[index_of(pack, "Visa")?];
        let whole = visa.whole.as_ref().ok_or("the Visa whole")?;
        assert_eq!(whole.removed.len(), 2);
        assert_eq!(whole.columns, Some(book_columns()?));
        let trip = &pack.notes[index_of(pack, "Trip")?];
        assert_eq!(
            trip.parts_order,
            [w.two.clone(), w.three.clone(), w.one.clone()]
        );
        assert_eq!(trip.whole_id.as_deref(), Some(w.trip.as_str()));
        assert!(
            pack.whole_relations
                .iter()
                .any(|r| r.note == "Joint with Bert")
        );
        let file = ann.write_pack(pack, &pack.all_keys(), false)?;
        let payload = payload_of(&file)?;
        for leak in [
            "Buchungstag",
            "Kundenreferenz",
            "importColumns",
            "Kiosk",
            "Twice",
            "REF-7",
            transaction_keys::TRASHED,
            "Joint with Bert",
            relation_keys::PARTS_ORDER,
            "partsOrder",
            "wholeId",
            "removed",
            "columns",
        ] {
            assert!(!payload.contains(leak), "{leak}");
        }
        let read = opened(&ben, &file)?;
        assert!(read.pack.whole_relations.is_empty());
        let notes = &read.pack.notes;
        assert!(notes.iter().all(|n| n.whole.is_none()));
        assert!(notes.iter().all(|n| n.whole_id.is_none()));
        assert!(notes.iter().all(|n| n.parts_order.is_empty()));
    }
    // The same bytes and size as the Area exported with its secrets.
    let exported = ann.pack_of_with(&w.area, &HashSet::new(), true)?;
    assert!(exported.notes.iter().all(|n| n.whole_id.is_none()));
    let (bytes, out) = (
        ann.write_pack(&taken, &taken.all_keys(), false)?,
        ann.write_pack(&exported, &exported.all_keys(), false)?,
    );
    assert!(bytes == out);
    assert_eq!(
        taken.size(&taken.all_keys()),
        exported.size(&exported.all_keys())
    );
    Ok(())
}

#[test]
fn a_packs_file_brings_no_import_columns_removed_transaction_holds_note_parts_order_or_relinked_link_whatever_it_says()
-> TestResult {
    let ann = device(1, "Ann")?;
    let ben = device(2, "Ben")?;
    let w = whole_book(&ann)?;
    let columns = book_columns()?.encode();
    let link = crate::app_link::AppLink::Note(w.trip.clone()).url();
    let removed = json!([{"amount": "-100", "date": "2026-01-01", "trashed": "now"}]);
    let holds = json!([{
        "from": 0,
        "kind": relation_kinds::HOLDS,
        "note": "Joint with Bert",
        "to": 1,
    }]);
    let json = json!({
        "areas": [],
        "notes": [
            {
                "format": "plain",
                "text": "Anna",
                "wholeId": w.trip,
                "partsOrder": [w.giro],
            },
            {
                "account": {"iban": "DE89370400440532013000"},
                "columns": columns,
                "format": "markdown",
                "removed": removed,
                "text": format!("Giro [Anna]({link})"),
                "whole": {"columns": columns, "removed": removed},
                "wholeId": w.giro,
            },
        ],
        "relations": holds,
        "wholeRelations": holds,
    });
    let opened = opened(&ben, &file_of(&json))?;
    assert!(opened.pack.notes.iter().all(|n| n.whole_id.is_none()));
    assert!(opened.pack.whole_relations.is_empty());
    add(&ben, &opened, true)?;
    let person = note_of(&ben, "Anna")?;
    let held = note_of(&ben, &format!("Giro [Anna]({link})"))?;
    let accounts = AccountNotes::new(&ben);
    assert_eq!(
        accounts.by_note(&held)?.and_then(|a| a.iban).as_deref(),
        Some("DE89370400440532013000")
    );
    assert!(accounts.removed_transactions(&held)?.is_empty());
    assert!(accounts.transactions(&held)?.is_empty());
    assert_eq!(AccountStatements::new(&ben).import_columns(&held)?, None);
    let notes: Vec<String> = Relations::new(&ben)
        .held_by(&person)?
        .into_iter()
        .map(|r| r.note)
        .collect();
    assert_eq!(notes, [""]);
    assert!(Relations::new(&ben).parts_order_of(&person)?.is_empty());
    Ok(())
}

/// A Routine of `rule` from `start` at 08:00 as Add starts it on
/// `today`, its rule and times as they were (obf-1396).
fn from_on(rule: &str, start: Day, today: Day) -> Made<Schedule> {
    let eight = ClockTime::new(8, 0).ok_or("a time")?;
    let s = Schedule::new(start, &[eight], Some(Recurrence::parse(rule)?)).ok_or("a schedule")?;
    let moved = from_day(&s, today);
    assert_eq!(moved.rule, s.rule, "{rule}");
    assert_eq!(moved.times, [eight], "{rule}");
    Ok(moved)
}

/// The days of the first `n` Occurrences of `s`.
fn days(s: &Schedule, n: usize) -> Vec<Day> {
    s.next(s.start, n).into_iter().map(|o| o.day).collect()
}

#[test]
fn a_routine_whose_rule_takes_its_day_from_its_start_keeps_that_day() -> TestResult {
    // Add on Thursday, 24 December 2026.
    let today = Day::new(2026, 12, 24);
    assert_eq!(today.weekday(), 4);
    let valentine = from_on("FREQ=YEARLY", Day::new(2024, 2, 14), today)?;
    assert_eq!(valentine.start, Day::new(2027, 2, 14));
    assert_eq!(
        days(&valentine, 2),
        [Day::new(2027, 2, 14), Day::new(2028, 2, 14)]
    );
    let third = from_on("FREQ=MONTHLY", Day::new(2026, 3, 3), today)?;
    assert_eq!(third.start, Day::new(2027, 1, 3));
    assert_eq!(
        days(&third, 2),
        [Day::new(2027, 1, 3), Day::new(2027, 2, 3)]
    );
    let tuesday = Day::new(2026, 3, 3);
    assert_eq!(tuesday.weekday(), 2);
    let weekly = from_on("FREQ=WEEKLY", tuesday, today)?;
    assert_eq!(weekly.start, Day::new(2026, 12, 29));
    assert_eq!(weekly.start.weekday(), 2);
    assert_eq!(
        days(&weekly, 2),
        [Day::new(2026, 12, 29), Day::new(2027, 1, 5)]
    );
    // Named months keep the day in them; an INTERVAL keeps the day, not
    // the years it fell in.
    let months = from_on("FREQ=YEARLY;BYMONTH=2,3", Day::new(2025, 3, 14), today)?;
    assert_eq!(months.start, Day::new(2027, 2, 14));
    assert_eq!(
        days(&months, 2),
        [Day::new(2027, 2, 14), Day::new(2027, 3, 14)]
    );
    let second = from_on("FREQ=YEARLY;INTERVAL=2", Day::new(2024, 2, 14), today)?;
    assert_eq!(second.start, Day::new(2027, 2, 14));
    assert_eq!(
        days(&second, 2),
        [Day::new(2027, 2, 14), Day::new(2029, 2, 14)]
    );
    Ok(())
}

#[test]
fn a_start_still_to_come_a_count_a_29_february_and_a_31st_are_kept() -> TestResult {
    let today = Day::new(2026, 12, 24);
    // A start still to come is the start; a daily one starts today.
    let later = Day::new(2027, 3, 3);
    assert_eq!(from_on("FREQ=MONTHLY", later, today)?.start, later);
    assert_eq!(from_on("FREQ=DAILY", later, today)?.start, today);
    // A COUNT stays and counts from the new start.
    let twice = from_on("FREQ=YEARLY;COUNT=2", Day::new(2020, 2, 14), today)?;
    assert_eq!(twice.start, Day::new(2027, 2, 14));
    assert_eq!(
        days(&twice, 3),
        [Day::new(2027, 2, 14), Day::new(2028, 2, 14)]
    );
    // A 29 February starts on the next one, a 31st on the next month
    // that has it; one that falls on no day starts today.
    let leap = from_on("FREQ=YEARLY", Day::new(2024, 2, 29), today)?;
    assert_eq!(leap.start, Day::new(2028, 2, 29));
    let last = from_on("FREQ=MONTHLY", Day::new(2026, 10, 31), today)?;
    assert_eq!(last.start, Day::new(2026, 12, 31));
    assert_eq!(
        days(&last, 2),
        [Day::new(2026, 12, 31), Day::new(2027, 1, 31)]
    );
    let never = from_on("FREQ=MONTHLY;BYMONTH=2", Day::new(2026, 1, 30), today)?;
    assert_eq!(never.start, today);
    Ok(())
}

#[test]
fn a_daily_routine_one_naming_its_days_and_one_of_every_other_day_start_on_the_day_of_add()
-> TestResult {
    let today = Day::new(2026, 12, 24);
    for (rule, start) in [
        ("FREQ=DAILY", Day::new(2025, 1, 6)),
        ("FREQ=WEEKLY;BYDAY=TU", Day::new(2026, 3, 3)),
        ("FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=14", Day::new(2024, 2, 14)),
        ("FREQ=MONTHLY;BYMONTHDAY=3", Day::new(2026, 3, 3)),
        ("FREQ=DAILY;INTERVAL=2", Day::new(2025, 1, 7)),
    ] {
        assert_eq!(from_on(rule, start, today)?.start, today, "{rule}");
    }
    Ok(())
}

/// A Device of its own person named `name`, its clock ticking on `ticks`
/// from Thursday, 24 December 2026, 10:00 UTC.
fn on_christmas_eve(seed: u8, name: &str, ticks: &Arc<AtomicI64>) -> Made<Store> {
    let ticks = Arc::clone(ticks);
    let start = Utc
        .with_ymd_and_hms(2026, 12, 24, 10, 0, 0)
        .single()
        .ok_or("a time")?;
    let clock: crate::store::Clock = Box::new(move || {
        let n = ticks.fetch_add(1, std::sync::atomic::Ordering::SeqCst) + 1;
        start + chrono::Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    OwnProfile::new(&store).rename(name)?;
    Ok(store)
}

#[test]
fn a_pack_and_a_backup_bring_a_yearly_routine_on_its_day_of_the_year() -> TestResult {
    use crate::backup::{Kdf, add_notes, open_notes, set_up, system_random, write_backup};
    let clock = Arc::new(AtomicI64::new(0));
    let ann = on_christmas_eve(1, "Ann", &clock)?;
    let ben = on_christmas_eve(2, "Ben", &clock)?;
    let note = Notes::new(&ann).capture("Valentine", None, None)?;
    let eight = ClockTime::new(8, 0).ok_or("a time")?;
    let yearly = Recurrence::parse("FREQ=YEARLY")?;
    let schedule =
        Schedule::new(Day::new(2024, 2, 14), &[eight], Some(yearly)).ok_or("a schedule")?;
    Routines::new(&ann).spawn(&note.id, &schedule)?;
    let copied = |store: &Store, id: &str| -> TestResult {
        let routines = Routines::new(store).of_note(id)?;
        let [routine] = routines.as_slice() else {
            return Err("one Routine".into());
        };
        let s = &routine.schedule;
        assert_eq!(s.start, Day::new(2027, 2, 14));
        let rule = s.rule.as_ref().map(Recurrence::format);
        assert_eq!(rule.as_deref(), Some("FREQ=YEARLY"));
        assert_eq!(s.times, [eight]);
        Ok(())
    };

    // From a Pack.
    let pack = ann.pack_of(&note.id, &HashSet::new())?;
    let open = opened(&ben, &ann.write_pack(&pack, &pack.all_keys(), false)?)?;
    add(&ben, &open, true)?;
    let copy_of = texts(&ben)?
        .into_iter()
        .find(|n| n.text == "Valentine")
        .ok_or("the copy")?;
    copied(&ben, &copy_of.id)?;

    // From a Backup.
    let cheap = Kdf {
        memory: 64,
        iterations: 1,
        parallelism: 1,
    };
    set_up(&ann, "correct horse battery", cheap, &mut system_random)?;
    let dir = tempfile::tempdir()?;
    let path = dir.path().join(format!("ann.{}", crate::backup::EXTENSION));
    write_backup(&ann, &path, &mut system_random)?;
    let key = ann.backup_key()?.ok_or("a Backup key")?;
    let backup = open_notes(&ann, &path, &key, &HashSet::new(), |a| a.name.clone())?;
    let i = index_of(&backup.pack, "Valentine")?;
    let ticks = backup
        .pack
        .tick(&backup.pack.backup_ticks(), &item_keys::note(i), true);
    let added = add_notes(&ann, &backup, &ticks, &wall, "Backup", "From a Backup")?;
    let copies = copies_in(&ann, added.areas.first().ok_or("an Area")?)?;
    copied(&ann, &copy(&copies, "Valentine")?)?;
    Ok(())
}
