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
