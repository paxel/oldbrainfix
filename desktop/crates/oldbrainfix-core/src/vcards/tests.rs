use super::*;
use crate::signing::SigningKey;
use crate::store::tests::ticking;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn phone(label: &str, number: &str) -> PersonPhone {
    PersonPhone {
        label: label.to_string(),
        number: number.to_string(),
    }
}

fn card(phones: Vec<PersonPhone>) -> PersonCard {
    PersonCard {
        name: "Erika Muster".to_string(),
        phones,
        ..PersonCard::default()
    }
}

#[test]
fn a_card_of_a_number_of_the_same_digits_gives_it_its_form_the_label_kept() -> TestResult {
    // obf-1320: the export had grouped it the American way.
    let store = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let cards = PersonCards::new(&store);
    let first = cards.add(
        &[card(vec![
            phone("Handy", "017 532 3235235"),
            phone("", "0341 1234567"),
        ])],
        "People",
    )?;
    let erika = first.persons.first().ok_or("a Person")?.clone();
    let again = cards.add(&[card(vec![phone("mobile", "0175 3232 35235")])], "People")?;
    assert_eq!(again.updated, vec![erika.clone()]);
    let person = PersonNotes::new(&store)
        .by_note(&erika)?
        .ok_or("its Person")?;
    assert_eq!(
        person.phones,
        vec![phone("Handy", "0175 3232 35235"), phone("", "0341 1234567")]
    );
    let same = cards.add(&[card(vec![phone("", "0175 3232 35235")])], "People")?;
    assert!(same.updated.is_empty(), "nothing changed");
    Ok(())
}

fn address(label: &str, street: &str, postal_code: &str, locality: &str) -> PersonAddress {
    PersonAddress {
        label: label.to_string(),
        street: street.to_string(),
        postal_code: postal_code.to_string(),
        locality: locality.to_string(),
        ..PersonAddress::default()
    }
}

#[test]
fn a_card_of_an_address_in_the_same_place_gives_it_its_fields_the_label_kept() -> TestResult {
    // obf-1321: the house number had come before the street.
    let store = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let cards = PersonCards::new(&store);
    let with = |addresses| PersonCard {
        name: "Erika Muster".to_string(),
        addresses,
        ..PersonCard::default()
    };
    let first = cards.add(
        &[with(vec![
            address("Zuhause", "23 Holbeinstr.", "04229", "Leipzig"),
            address("", "Am Hang 1", "", "Dresden"),
        ])],
        "People",
    )?;
    let erika = first.persons.first().ok_or("a Person")?.clone();
    let again = cards.add(
        &[with(vec![address(
            "home",
            "Holbeinstr. 23",
            "04229",
            "leipzig ",
        )])],
        "People",
    )?;
    assert_eq!(again.updated, vec![erika.clone()]);
    let person = PersonNotes::new(&store)
        .by_note(&erika)?
        .ok_or("its Person")?;
    assert_eq!(
        person.addresses,
        vec![
            address("Zuhause", "Holbeinstr. 23", "04229", "leipzig "),
            address("", "Am Hang 1", "", "Dresden"),
        ]
    );
    Ok(())
}

#[test]
fn a_card_gives_its_picture_to_a_person_that_has_none_and_never_replaces_one() -> TestResult {
    // obf-1319: after the copies were joined no Person had a picture.
    let store = Store::in_memory(ticking(), || Ok(SigningKey::from_seed([1; 32])))?;
    let cards = PersonCards::new(&store);
    let with = |photo: Option<Vec<u8>>| PersonCard {
        name: "Erika Muster".to_string(),
        photo,
        ..PersonCard::default()
    };
    let first = cards.add(&[with(None)], "People")?;
    let erika = first.persons.first().ok_or("a Person")?.clone();
    let again = cards.add(&[with(Some(vec![0x89, 0x50, 0x4E, 0x47, 1]))], "People")?;
    assert_eq!(again.updated, vec![erika.clone()]);
    let hash = PersonNotes::new(&store)
        .by_note(&erika)?
        .ok_or("its Person")?
        .photo
        .ok_or("a picture")?;
    let other = cards.add(&[with(Some(vec![0x89, 0x50, 0x4E, 0x47, 2]))], "People")?;
    assert!(other.updated.is_empty());
    assert_eq!(
        Notes::new(&store).by_id(&erika)?.ok_or("its Note")?.photos,
        vec![hash]
    );
    Ok(())
}
