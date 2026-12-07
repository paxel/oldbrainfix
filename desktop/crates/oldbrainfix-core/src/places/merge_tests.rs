//! Areas and Topics of one name, found by Grooming and merged
//! (obf-1221), as the Dart core's `place_merge_test.dart` checks it.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::checklists::tests::{exchange, invite};
use crate::grooming::{Grooming, GroomingGroup};
use crate::signing::SigningKey;
use crate::store::tests::store;
use chrono::TimeZone;
use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering as AtomicOrdering};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// The places of one name Grooming finds, as plain data.
fn same_names(store: &Store, closed: &[&str], locked: &[&str]) -> Made<Vec<Vec<String>>> {
    let closed: HashSet<String> = closed.iter().map(|c| c.to_string()).collect();
    let locked: HashSet<String> = locked.iter().map(|c| c.to_string()).collect();
    let wall = |utc: DateTime<Utc>| utc.naive_utc();
    let groups = Grooming::new(store)
        .search(&wall, &closed, &locked, &|| false)?
        .ok_or("stopped")?;
    Ok(groups
        .into_iter()
        .filter_map(|group| match group {
            GroomingGroup::SameName(same) => Some(vec![
                same.keep,
                same.other,
                same.area_id.unwrap_or_else(|| "-".to_string()),
                same.name,
                same.mergeable.to_string(),
            ]),
            _ => None,
        })
        .collect())
}

fn row(items: &[&str]) -> Vec<String> {
    items.iter().map(|s| s.to_string()).collect()
}

/// Writes the Area `name` as [`Places::add_area`] does, past its check,
/// as it may arrive from elsewhere. Its id.
fn arrived_area(store: &Store, name: &str) -> Result<String> {
    store.batch(|| {
        let id = format!("area:{}", store.new_id()?);
        store.append(&id, keys::TYPE, Some(keys::TYPE_AREA), None)?;
        store.append(&id, keys::NAME, Some(name), None)?;
        Ok(id)
    })
}

/// Writes the Topic `name` into `area` past its check, as
/// [`arrived_area`] writes an Area. Its id.
fn arrived_topic(store: &Store, area: &str, name: &str) -> Result<String> {
    store.batch(|| {
        let id = format!("topic:{}", store.new_id()?);
        store.append(&id, keys::TYPE, Some(keys::TYPE_TOPIC), None)?;
        store.append(&id, keys::AREA, Some(area), None)?;
        store.append(&id, keys::NAME, Some(name), None)?;
        Ok(id)
    })
}

fn place_of(store: &Store, note: &str) -> Result<Option<String>> {
    store.current(note, note_keys::PLACE)
}

fn capture(store: &Store, text: &str, place: &str) -> Result<String> {
    Ok(Notes::new(store).capture(text, Some(place), None)?.id)
}

#[test]
fn two_areas_of_one_name_merge_into_the_first_written_with_their_topics_and_notes() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let garden = places.add_area("Garden")?.id;
    places.set_colour(&garden, Some("336633"))?;
    let beds = places.add_topic(&garden, "Beds")?.id;
    let roses = capture(&store, "Roses", &garden)?;
    let arrived = arrived_area(&store, "garden ")?;
    places.set_colour(&arrived, Some("FF0000"))?;
    let their_beds = arrived_topic(&store, &arrived, " BEDS")?;
    let tools = places.add_topic(&arrived, "Tools")?.id;
    let seeds = capture(&store, "Seeds", &arrived)?;
    let tulips = capture(&store, "Tulips", &their_beds)?;
    let spade = capture(&store, "Spade", &tools)?;
    let old = capture(&store, "Old plan", &arrived)?;
    Notes::new(&store).trash(&old)?;

    assert_eq!(
        same_names(&store, &[], &[])?,
        [row(&[&garden, &arrived, "-", "Garden", "true"])]
    );
    places.merge_place(&arrived, &garden)?;

    assert!(places.area_by_id(&arrived)?.is_none());
    assert!(places.topic_by_id(&their_beds)?.is_none());
    assert_eq!(
        places.topic_by_id(&tools)?.map(|t| t.area_id),
        Some(garden.clone())
    );
    assert_eq!(place_of(&store, &seeds)?, Some(garden.clone()));
    assert_eq!(place_of(&store, &tulips)?, Some(beds.clone()));
    assert_eq!(place_of(&store, &spade)?, Some(tools.clone()));
    assert_eq!(place_of(&store, &roses)?, Some(garden.clone()));
    // One in the trash comes back into the Area kept.
    assert_eq!(place_of(&store, &old)?, Some(garden.clone()));
    let kept = places.area_by_id(&garden)?.ok_or("the Area kept")?;
    assert_eq!(kept.colour.as_deref(), Some("336633"));
    assert_eq!(kept.name, "Garden");
    let topics: Vec<String> = places.topics(&garden)?.into_iter().map(|t| t.id).collect();
    assert_eq!(topics, [beds, tools]);
    assert!(same_names(&store, &[], &[])?.is_empty());
    Ok(())
}

#[test]
fn the_offer_turns_round_and_the_older_merges_into_the_newer() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let garden = places.add_area("Garden")?.id;
    let roses = capture(&store, "Roses", &garden)?;
    let arrived = arrived_area(&store, "GARDEN")?;
    places.merge_place(&garden, &arrived)?;
    assert!(places.area_by_id(&garden)?.is_none());
    assert_eq!(place_of(&store, &roses)?, Some(arrived.clone()));
    assert_eq!(
        places.area_by_id(&arrived)?.map(|a| a.name),
        Some("GARDEN".to_string())
    );
    Ok(())
}

#[test]
fn two_topics_of_one_area_of_one_name_merge_the_same_way() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let work = places.add_area("Work")?.id;
    let calls = places.add_topic(&work, "Calls")?.id;
    let arrived = arrived_topic(&store, &work, "calls")?;
    let boss = capture(&store, "Call the boss", &arrived)?;
    let home = places.add_area("Home")?.id;
    places.add_topic(&home, "Calls")?;

    assert_eq!(
        same_names(&store, &[], &[])?,
        [row(&[&calls, &arrived, &work, "Calls", "true"])]
    );
    places.merge_place(&arrived, &calls)?;
    assert!(places.topic_by_id(&arrived)?.is_none());
    assert_eq!(place_of(&store, &boss)?, Some(calls));
    assert!(same_names(&store, &[], &[])?.is_empty());
    Ok(())
}

#[test]
fn three_of_one_name_are_two_findings_each_with_the_one_kept() -> TestResult {
    let store = store();
    let first = Places::new(&store).add_area("Inbox")?.id;
    let second = arrived_area(&store, "inbox")?;
    let third = arrived_area(&store, "INBOX")?;
    assert_eq!(
        same_names(&store, &[], &[])?,
        [
            row(&[&first, &second, "-", "Inbox", "true"]),
            row(&[&first, &third, "-", "Inbox", "true"]),
        ]
    );
    Ok(())
}

#[test]
fn a_help_area_is_the_one_kept_as_its_notes_go_to_it_by_its_id() -> TestResult {
    let store = store();
    let mine = Places::new(&store).add_area("Old Brain Fix")?.id;
    let help = "area:help-someone";
    store.append(help, keys::TYPE, Some(keys::TYPE_AREA), None)?;
    store.append(help, keys::NAME, Some("Old Brain Fix"), None)?;
    assert_eq!(
        same_names(&store, &[], &[])?,
        [row(&[help, &mine, "-", "Old Brain Fix", "true"])]
    );
    Ok(())
}

#[test]
fn areas_shared_alike_merge_and_areas_shared_differently_are_only_named() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let club = places.add_area("Club")?.id;
    let arrived = arrived_area(&store, "club")?;
    let third = arrived_area(&store, "CLUB")?;
    let club = store.share(&club)?;
    let arrived = store.share(&arrived)?;
    assert_eq!(
        same_names(&store, &[], &[])?,
        [
            row(&[&club, &arrived, "-", "Club", "true"]),
            row(&[&club, &third, "-", "Club", "false"]),
        ]
    );
    assert!(places.merge_place(&third, &club).is_err());
    assert!(places.area_by_id(&third)?.is_some());
    places.merge_place(&arrived, &club)?;
    assert!(places.area_by_id(&arrived)?.is_none());
    Ok(())
}

#[test]
fn areas_shared_with_another_person_or_in_another_role_are_only_named() -> TestResult {
    use crate::shared::AreaRole;
    let store = store();
    let places = Places::new(&store);
    let club = store.share(&places.add_area("Club")?.id)?;
    let other = store.share(&arrived_area(&store, "club")?)?;
    store.invite(&club, "ben-phone", AreaRole::Member, "ben")?;
    assert!(
        store
            .grants_of(&club)?
            .is_some_and(|g| g.grant_of("ben-phone").is_some())
    );
    let named = row(&[&club, &other, "-", "Club", "false"]);
    assert_eq!(same_names(&store, &[], &[])?, std::slice::from_ref(&named));
    assert!(places.merge_place(&other, &club).is_err());
    store.invite(&other, "ben-phone", AreaRole::Manager, "ben")?;
    assert_eq!(same_names(&store, &[], &[])?, [named]);
    assert!(places.merge_place(&other, &club).is_err());
    store.invite(&other, "ben-phone", AreaRole::Member, "ben")?;
    assert_eq!(
        same_names(&store, &[], &[])?,
        [row(&[&club, &other, "-", "Club", "true"])]
    );
    Ok(())
}

#[test]
fn a_locked_area_merges_with_none_and_a_closed_ones_topics_are_not_looked_at() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let vault = places.add_area("Vault")?.id;
    let arrived = arrived_area(&store, "vault")?;
    let calls = places.add_topic(&vault, "Calls")?.id;
    let again = arrived_topic(&store, &vault, "calls")?;
    assert_eq!(
        same_names(&store, &[], &[&vault])?,
        [
            row(&[&vault, &arrived, "-", "Vault", "false"]),
            row(&[&calls, &again, &vault, "Calls", "true"]),
        ]
    );
    assert_eq!(
        same_names(&store, &[&vault], &[&vault])?,
        [row(&[&vault, &arrived, "-", "Vault", "false"])]
    );
    Ok(())
}

#[test]
fn the_area_kept_is_hidden_from_ai_when_the_other_was() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let diary = places.add_area("Diary")?.id;
    let arrived = arrived_area(&store, "diary")?;
    let entry = capture(&store, "Dear diary", &arrived)?;
    store.set_hidden_from_ai(&arrived, true)?;
    assert!(store.is_hidden_from_ai(&entry)?);
    places.merge_place(&arrived, &diary)?;
    assert!(store.is_marked_hidden_from_ai(&diary)?);
    assert!(store.is_hidden_from_ai(&entry)?);
    Ok(())
}

#[test]
fn places_of_other_names_kinds_or_areas_are_not_merged() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let garden = places.add_area("Garden")?.id;
    let house = places.add_area("House")?.id;
    let beds = places.add_topic(&garden, "Beds")?.id;
    let house_beds = places.add_topic(&house, "Beds")?.id;
    let garden_topic = places.add_topic(&house, "Garden")?.id;
    for (from, into) in [
        (&house, &garden),
        (&house_beds, &beds),
        (&garden_topic, &garden),
        (&garden, &garden),
    ] {
        assert!(!places.may_merge(from, into)?, "{from} {into}");
        assert!(places.merge_place(from, into).is_err(), "{from} {into}");
    }
    assert!(places.merge_place("area:none", &garden).is_err());
    assert_eq!(places.areas()?.len(), 2);
    Ok(())
}

#[test]
fn a_legacy_space_merges_nothing() -> TestResult {
    let store = store();
    let places = Places::new(&store);
    let garden = places.add_area("Garden")?.id;
    let arrived = arrived_area(&store, "Garden")?;
    store.set_local_setting(crate::store::LEGACY_SPACE_KEY, "yes")?;
    assert_eq!(
        same_names(&store, &[], &[])?,
        [row(&[&garden, &arrived, "-", "Garden", "false"])]
    );
    assert!(places.merge_place(&arrived, &garden).is_err());
    Ok(())
}

/// Ann's or Ben's Device, both on one clock, a second further at each
/// reading, so what was written later wins everywhere.
fn device(seed: u8, name: &str, ticks: &Arc<AtomicI64>) -> Made<Store> {
    let start = Utc
        .with_ymd_and_hms(2026, 1, 1, 10, 0, 0)
        .single()
        .ok_or("a start")?;
    let read = Arc::clone(ticks);
    let clock: crate::Clock = Box::new(move || {
        start + chrono::Duration::seconds(read.fetch_add(1, AtomicOrdering::SeqCst) + 1)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    crate::OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

#[test]
fn only_a_manager_merges_and_a_members_note_moved_stays_theirs() -> TestResult {
    let ticks = Arc::new(AtomicI64::new(0));
    let ann = device(1, "Ann", &ticks)?;
    let ben = device(2, "Ben", &ticks)?;
    let club = ann.share(&Places::new(&ann).add_area("Club")?.id)?;
    let arrived = ann.share(&arrived_area(&ann, "club")?)?;
    invite(&ann, &ben, &club)?;
    invite(&ann, &ben, &arrived)?;
    let his = capture(&ben, "Bring chairs", &arrived)?;
    exchange(&ben, &ann)?;

    assert!(!Places::new(&ben).may_merge(&arrived, &club)?);
    assert_eq!(
        same_names(&ben, &[], &[])?,
        [row(&[&club, &arrived, "-", "Club", "false"])]
    );
    assert_eq!(
        same_names(&ann, &[], &[])?,
        [row(&[&club, &arrived, "-", "Club", "true"])]
    );
    Places::new(&ann).merge_place(&arrived, &club)?;
    exchange(&ben, &ann)?;
    assert_eq!(place_of(&ben, &his)?, Some(club.clone()));
    assert!(ben.may_change(&his)?);
    Notes::new(&ben).edit(&his, "Bring six chairs")?;
    exchange(&ben, &ann)?;
    assert_eq!(
        Notes::new(&ann).by_id(&his)?.map(|n| n.text),
        Some("Bring six chairs".to_string())
    );
    Ok(())
}
