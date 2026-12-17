use super::*;
use crate::signing::SigningKey;
use crate::store::tests::ticking;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn store() -> std::result::Result<Store, Box<dyn std::error::Error>> {
    Ok(Store::in_memory(ticking(), || {
        Ok(SigningKey::from_seed([1; 32]))
    })?)
}

fn person(store: &Store, text: &str) -> std::result::Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture(text, None, None)?.id;
    PersonNotes::new(store).make(&id)?;
    Ok(id)
}

#[test]
fn two_pictures_are_a_difference_the_one_picked_is_the_picture_and_undo_takes_it_back() -> TestResult
{
    // obf-1319: the copies of a contact had different pictures.
    let store = store()?;
    let (notes, persons, join) = (
        Notes::new(&store),
        PersonNotes::new(&store),
        PersonJoin::new(&store),
    );
    let anna = person(&store, "Anna Schmidt")?;
    let copy = person(&store, "Anna Schmidt")?;
    let mine = notes.add_photo(&anna, &[0x89, 0x50, 0x4E, 0x47, 1])?;
    let theirs = notes.add_photo(&copy, &[0x89, 0x50, 0x4E, 0x47, 2])?;
    let differences = join.differences(&anna, &copy)?;
    assert_eq!(
        differences,
        vec![JoinDifference {
            field: fields::PICTURE.to_string(),
            left: mine.clone(),
            right: theirs.clone(),
        }]
    );
    let picks = BTreeMap::from([(fields::PICTURE.to_string(), JoinPick::Right)]);
    let done = join.join(&anna, &copy, &picks)?;
    let mut photos = notes.by_id(&anna)?.ok_or("Anna")?.photos;
    photos.sort();
    let mut both = vec![mine.clone(), theirs.clone()];
    both.sort();
    assert_eq!(photos, both);
    assert_eq!(
        persons.by_note(&anna)?.ok_or("her Person")?.photo,
        Some(theirs)
    );
    join.undo(&done)?;
    assert_eq!(
        notes.by_id(&anna)?.ok_or("Anna")?.photos,
        vec![mine.clone()]
    );
    assert_eq!(
        persons.by_note(&anna)?.ok_or("her Person")?.photo,
        Some(mine)
    );
    Ok(())
}

#[test]
fn a_picture_only_the_other_holds_becomes_the_picture() -> TestResult {
    let store = store()?;
    let (notes, persons, join) = (
        Notes::new(&store),
        PersonNotes::new(&store),
        PersonJoin::new(&store),
    );
    let ben = person(&store, "Ben Berg")?;
    let copy = person(&store, "Ben Berg")?;
    let his = notes.add_photo(&copy, &[0x89, 0x50, 0x4E, 0x47, 3])?;
    assert!(join.differences(&ben, &copy)?.is_empty());
    join.join(&ben, &copy, &BTreeMap::new())?;
    assert_eq!(persons.by_note(&ben)?.ok_or("his Person")?.photo, Some(his));
    Ok(())
}
