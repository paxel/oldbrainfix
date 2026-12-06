//! Names of Areas and of the Topics in one Area are unique (obf-1220), as
//! the Dart core's `place_names_test.dart` checks.

use super::*;
use crate::imports::{ImportFile, Imports};
use crate::logins::Logins;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

/// Whether `result` is the refusal naming `place_id`.
fn taken_by<T>(result: Result<T>, place_id: &str) -> bool {
    matches!(result, Err(Error::NameTaken(id)) if id == place_id)
}

fn area_names(places: &Places) -> Result<Vec<String>> {
    Ok(places.areas()?.into_iter().map(|a| a.name).collect())
}

#[test]
fn a_name_another_area_has_is_refused_whatever_its_case_and_spaces() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let garden = places.add_area("Garden")?;
    let written = store.all_entries()?.len();
    for name in ["Garden", "garden ", "  GARDEN", "gArDeN"] {
        assert!(taken_by(places.add_area(name), &garden.id), "{name}");
    }
    assert_eq!(store.all_entries()?.len(), written);
    assert_eq!(area_names(&places)?, ["Garden"]);
    Ok(())
}

#[test]
fn a_name_another_topic_of_the_area_has_is_refused() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?;
    let kitchen = places.add_topic(&home.id, "Kitchen")?;
    assert!(taken_by(
        places.add_topic(&home.id, " kitchen"),
        &kitchen.id
    ));
    let names: Vec<_> = places
        .topics(&home.id)?
        .into_iter()
        .map(|t| t.name)
        .collect();
    assert_eq!(names, ["Kitchen"]);
    Ok(())
}

#[test]
fn a_name_of_a_topic_of_another_area_or_of_an_area_is_free() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?;
    let work = places.add_area("Work")?;
    places.add_topic(&home.id, "Post")?;
    assert_eq!(places.add_topic(&work.id, "post")?.name, "post");
    assert_eq!(places.add_topic(&home.id, "Work")?.name, "Work");
    assert_eq!(places.add_area("Kitchen")?.name, "Kitchen");
    Ok(())
}

#[test]
fn a_rename_to_a_name_taken_is_refused_and_to_its_own_is_not() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?;
    let work = places.add_area("Work")?;
    let post = places.add_topic(&home.id, "Post")?;
    let bills = places.add_topic(&home.id, "Bills")?;
    assert!(taken_by(places.rename(&work.id, "HOME "), &home.id));
    assert!(taken_by(places.rename(&bills.id, "post"), &post.id));
    assert_eq!(
        places.area_by_id(&work.id)?.map(|a| a.name).as_deref(),
        Some("Work")
    );
    assert_eq!(
        places.topic_by_id(&bills.id)?.map(|t| t.name).as_deref(),
        Some("Bills")
    );
    places.rename(&work.id, " work ")?;
    places.rename(&post.id, "POST")?;
    assert_eq!(
        places.area_by_id(&work.id)?.map(|a| a.name).as_deref(),
        Some("work")
    );
    assert_eq!(
        places.topic_by_id(&post.id)?.map(|t| t.name).as_deref(),
        Some("POST")
    );
    Ok(())
}

#[test]
fn a_name_of_a_deleted_place_is_free_again() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?;
    let post = places.add_topic(&home.id, "Post")?;
    places.delete_topic(&post.id, NotesGo::Unsorted)?;
    assert_eq!(places.add_topic(&home.id, "Post")?.name, "Post");
    places.delete_area(&home.id, NotesGo::Unsorted)?;
    assert_eq!(places.add_area("home")?.name, "home");
    Ok(())
}

#[test]
fn names_compare_by_the_cores_own_lower_case() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    // Georgian Mtavruli lowers to Mkhedruli in both cores' table.
    let area = places.add_area("\u{1C90}\u{1C91}")?;
    assert!(taken_by(places.add_area("\u{10D0}\u{10D1}"), &area.id));
    assert_eq!(places.add_area("Bär")?.name, "Bär");
    assert_eq!(places.add_area("Bar")?.name, "Bar");
    assert_eq!(name_key(" Ÿes "), "ÿes");
    Ok(())
}

#[test]
fn a_name_that_arrived_from_elsewhere_stays_as_it_is() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    let home = places.add_area("Home")?;
    // As sync, a Pack or a Shared Area writes it: past Places.
    store.append("area:arrived", keys::TYPE, Some(keys::TYPE_AREA), None)?;
    store.append("area:arrived", keys::NAME, Some("home"), None)?;
    assert_eq!(area_names(&places)?, ["Home", "home"]);
    assert!(matches!(places.add_area("HOME"), Err(Error::NameTaken(_))));
    assert_eq!(places.free_area_name("Home")?, "Home (2)");
    // Its own name stays free for it.
    places.rename(&home.id, "HOME")?;
    assert_eq!(
        places.area_by_id(&home.id)?.map(|a| a.name).as_deref(),
        Some("HOME")
    );
    Ok(())
}

#[test]
fn an_area_the_app_makes_takes_the_first_free_name_whatever_the_case() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    places.add_area("Passwords")?;
    places.add_area("passwords (2)")?;
    assert_eq!(places.free_area_name(" Passwords ")?, "Passwords (3)");
    assert_eq!(places.free_area_name("Keys")?, "Keys");
    assert!(places.free_area_name("  ").is_err());
    Ok(())
}

#[test]
fn the_area_for_passwords_takes_a_free_name() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    places.add_area("passwords")?;
    let logins = Logins::new(&store);
    assert_eq!(
        logins.make_passwords_area("Passwords", None)?.name,
        "Passwords (2)"
    );
    assert_eq!(
        logins.make_passwords_area("Passwords", None)?.name,
        "Passwords (3)"
    );
    Ok(())
}

#[test]
fn the_area_of_an_import_takes_a_free_name() -> TestResult {
    let store = crate::store::tests::store();
    let places = Places::new(&store);
    places.add_area("from notes")?;
    let file = ImportFile {
        name: "a.txt".into(),
        modified: None,
        bytes: b"a".to_vec(),
    };
    let summary = Imports::new(&store).folder("From Notes", &[file])?;
    let area = places.area_by_id(&summary.area_id.ok_or("the Area")?)?;
    assert_eq!(area.map(|a| a.name).as_deref(), Some("From Notes (2)"));
    Ok(())
}
