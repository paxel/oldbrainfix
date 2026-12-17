# Two Persons that are one are joined field by field

Amends ADR 0026, 0071 and 0075. Two Persons that are the same person, one typed and one imported, say, could not become one: Merge refuses Persons (ADR 0071, 0075), as it folds a Note into a Section of another and two people of one name are common. The person wants to join them on the People page, picking where they differ (obf-1281, #609, Q6, Q7 and Q21 of 2026-12-11).

## The rule

- **Join** is its own operation, not a Merge: one Person is kept, the other moves to the trash, and nothing becomes a Section. Both cores do it alike (`PersonJoin` in `person_join.dart`, `person_join.rs`, the fixture `person-join`), and it is called with two Person ids, so Grooming's "Same Person" (obf-1282) offers the same Join.
- **Who may.** `mayJoin` (`may_join`): two Persons in the lists, each one this Device may change (`PersonNotes.mayChange`), in one Area or neither in a Shared Area, and nothing Hidden from AI meeting a Shared Area, as Merge refuses it (`Notes.refuseHiddenMerge`).
- **The fields.** `differences` lists, in a fixed order, the fields both hold with a value and differently: the Name, the Description, the picture (by its photo's hash, obf-1319), the name parts, the birthday (as stored), the company, the role and the website. Each takes the pick the user makes: Left (the kept Person's, the default), Right (the other's), or Both, offered for the Name and the Description only: Both on the Name keeps the other name as the first line of the Description, Both on the Description keeps the kept text, a line break, then the other's. A field only one of them holds takes that value. The phones, emails and postal addresses are combined without a question: the kept Person's in their order, then the other's that are not among them, a phone the same by its ASCII digits and `+`, an email by its address in either case of ASCII letters, a postal address by all its parts but the label. A tag (ADR 0032) of either text that the joined text lacks goes on a last line of the Description, so the tags of both stay. The picture picked becomes the kept Person's picture, and the other's picture goes onto the kept Note as one of its photos, so the one not picked stays there as an ordinary photo (obf-1319); a picture only the other holds becomes the kept Person's.
- **What moves.** In one batch, after the fields: the other's Routines and Reminders but its birthday ones point at the kept Person where this Device may change them (in a Shared Area a Manager's; the others go to the trash with it), which then counts as having spawned one; the Relations it holds are held by the kept one (but those to the kept one and those it holds already), and those pointing at it point at the kept one where this Device may change their holder (one that would point twice of a kind is removed); every app link to it in a formatted text of a Note or Section this Device may change points at the kept one, as Grooming relinks (ADR 0067). Then it moves to the trash with its birthday Routines (`Routines.trashNote`). A birthday the Join changes moves the kept Person's birthday Routine as entering it does (ADR 0076).
- **No page for copies.** Two Persons with no difference are joined at once, the apps showing no page.
- **Undo.** `join` gives back what it did (`JoinDone`): every value it wrote with what the field held before, and the kept Person's birthday before. `undo` brings the other back from the trash with its birthday Routines, writes back each value that still holds what the Join wrote, last first, and sets the birthday back with its Routine. It is the phone's announcement's Undo and the desktop's Ctrl+Z.

## Where it shows

- **The People page** (obf-1280): **Join two Persons** in its actions acts on the two Persons selected, the first as the page lists them, by name, kept and on the left. With not exactly two selected it says to select two; the phone starts Select. Phone: `joinPersons` and `JoinPersonsScreen` in `join_persons_screen.dart`; desktop: `join_persons.rs` and `Undo::Join`.
- **The AI port** (ADR 0026): `join_persons` takes the kept Person's id, the other's and `picks` by the names `set_person` uses (`name`, `description`, `givenName`, …, each `left`, `right`, or `both` for the name and description), a Pending Change as every change. Ask reads only and does not see it.

## Considered Options

- Allowing Merge for Persons (rejected: a Merge makes a Section and keeps both entities; a Person's fields would not show, and two of one name are often two people).
- A field `person:nickname` for Both on the Name (rejected for now: a new stored field for both cores, both editors, Search, vCard and the AI port; the Description holds the other name and Search finds it there).
- Asking about every phone, email and address too (rejected: decided in the interview, combined with duplicates dropped).
- Moving the other's birthday Routine (rejected: the kept Person's birthday Routine follows the joined birthday; two would ring twice).
- Moving the other's photos (rejected for now: a photo moved is a write of the Note's photos the Undo would have to take back; the trash keeps them for 30 days).
- Undo by restoring the trashed Person only (rejected: the moved Routines, Relations and links would stay on the kept one).

## Changes to earlier decisions

- ADR 0071 and 0075: a Person still never merges; two Persons join instead.
- ADR 0026: the AI port gains `join_persons`. The trust rules stay: an AI Task still never writes a Routine's `note` after it was made. Only inside `join_persons` may it move a Routine of the Person going to the Person kept, to a Note whose Area this Device manages; the review groups the writes as before.
