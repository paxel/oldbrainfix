//! Changing a Relation's kind and note (obf-1352), as the Dart core's
//! `relations_test.dart` has it.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::signing::SigningKey;
use crate::store::tests::ticking;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn store() -> std::result::Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(ticking(), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?)
}

fn capture(store: &Store, text: &str) -> std::result::Result<String, Box<dyn std::error::Error>> {
    Ok(Notes::new(store).capture(text, None, None)?.id)
}

#[test]
fn editing_a_relation_changes_its_kind_and_its_note_its_other_note_staying() -> TestResult {
    // obf-1352, as the Dart core's relations_test.
    let store = store()?;
    let relations = Relations::new(&store);
    let trip = capture(&store, "Trip")?;
    let day = capture(&store, "Day one")?;
    let id = relations.relate(&day, &trip, kinds::RELATED, "")?;
    assert!(relations.may_edit(&day)?);
    relations.edit(&day, &id, kinds::PART_OF, "The first day")?;
    assert_eq!(
        store.current(&day, &keys::of(&id))?,
        Some(format!(
            r#"{{"kind":"oldbrainfix.part_of","note":"The first day","target":"{trip}"}}"#
        ))
    );
    let shown = relations.of(&trip, &HashSet::new())?;
    assert_eq!(shown.len(), 1);
    assert_eq!(shown[0].relation.kind, kinds::PART_OF);
    assert!(!shown[0].outgoing);
    // The same again writes nothing.
    let length = store.all_entries()?.len();
    relations.edit(&day, &id, kinds::PART_OF, "The first day")?;
    assert_eq!(store.all_entries()?.len(), length);
    Ok(())
}

#[test]
fn editing_a_relation_keeps_a_kind_another_app_wrote() -> TestResult {
    let store = store()?;
    let relations = Relations::new(&store);
    let trip = capture(&store, "Trip")?;
    let day = capture(&store, "Day one")?;
    store.append(
        &day,
        &keys::of("x1"),
        Some(&format!(
            r#"{{"kind":"Some kind","note":"","target":"{trip}"}}"#
        )),
        None,
    )?;
    relations.edit(&day, "x1", "Some kind", "Kept")?;
    let held = relations.held_by(&day)?;
    assert_eq!(held.len(), 1);
    assert_eq!(held[0].kind, "Some kind");
    assert_eq!(held[0].note, "Kept");
    assert!(relations.edit(&day, "x1", "another kind", "").is_err());
    Ok(())
}

#[test]
fn editing_a_relation_refuses_what_may_not_be_changed() -> TestResult {
    let store = store()?;
    let relations = Relations::new(&store);
    let trip = capture(&store, "Trip")?;
    let day = capture(&store, "Day one")?;
    let id = relations.relate(&day, &trip, kinds::RELATED, "")?;
    relations.relate(&day, &trip, kinds::ABOUT, "")?;
    let long = "x".repeat(keys::MAX_NOTE_BYTES + 1);
    for (holder, relation, kind, note) in [
        (&day, "gone", kinds::MET, ""),
        (&trip, id.as_str(), kinds::MET, ""),
        (&day, id.as_str(), kinds::ABOUT, ""),
        (&day, id.as_str(), "related", ""),
        (&day, id.as_str(), kinds::MET, long.as_str()),
    ] {
        assert!(
            relations.edit(holder, relation, kind, note).is_err(),
            "{holder} {relation} {kind}"
        );
    }
    let kept = relations.held_by(&day)?.into_iter().find(|r| r.id == id);
    assert_eq!(kept.map(|r| r.kind).as_deref(), Some(kinds::RELATED));
    Ok(())
}
