# A Person is a kind whose fields are AXT's Person

Amends ADR 0026, 0038, 0048, 0063 and 0071. The person wants a classic database of people in the app, beside the Legacy Contacts that exist only for the Legacy (obf-1241, #561, Q6, Q7 and Q10 of 2026-12-06). A Person is a kind of Note, as a Login is (ADR 0064): synced, searchable, in Areas, able to carry Routines, Reminders and links. Both cores read and write it alike (`person_notes.dart`, `person_notes.rs`, the fixture `persons`).

## How a Person is stored

The kind lies in the Note's `kind`, as a Login's does: `person:<making id>`, a fresh id each time it is made one, null for a Plain Note again. `NoteKinds.of` (`NoteKind::of`) reads it after the Tally and the Session, beside the lists and the Login. A version that does not know Persons reads it as a list it does not know and shows a Plain Note of its Name and Description.

Its display name is the Note's Name and its notes, AXT's `notes`, the Note's Description; the text is not rewritten for it. Its other parts are fields on the entity of the Note, each going by latest wins on its own and named as AXT's `Person` names them:

- `person:prefix`, `person:given_name`, `person:middle_name`, `person:family_name`, `person:suffix`: the name parts, one line each, trimmed; null for none.
- `person:birthday`: `YYYY-MM-DD`, or `--MM-DD` when the year is not known, as address books hold birthdays (AXT's `Date` with its year null); a value that is no day there is reads as none, 29 February without a year is a day.
- `person:phones`, `person:emails`, `person:addresses`: JSON lists in the person's order, each item an object with its keys sorted, `{"label","number"}`, `{"address","label"}` and `{"country","label","locality","postal_code","region","street"}`, every key written, an empty part as `""`, the street's lines joined by LF. Written trimmed, an item without its number, address or any part and an item twice left out; null for none. Read defensively, as `Relations.of` reads: a value that is no JSON list is none, an item that is no object and a part that is no text are left out or empty, keys not known are ignored.
- `person:company`, `person:role`, `person:website`: one line each, trimmed (Q7 c: they travel in AXT as an extension of the app's own once AXT import and export carry Persons).
- `person:photo`: the hash of the Note's own photo that is its picture; null, or a photo the Note no longer holds, for its first photo. The photo itself is a photo of the Note, so it syncs, travels and is kept as every photo; the field only picks it.

The phone numbers are kept as typed, not as AXT's E.164: a forgetful person types "0171 …" and must find it again as typed; an AXT export normalises them when it comes. A value of more than one line is refused, but the street's.

The fields lie on the Note and are changed as the Note is (ADR 0013): by its author or a Manager of its Area.

## Made and back

The kind badge makes a Plain Note a Person where a Login could be made (`PersonNotes.make`, `make`): a Note in the lists, of a text known here and not code, that is no list, Login, Tally or Session yet, by whoever may change it. The kind is written, the Note leaves Unsorted as a list does, and nothing else changes: the first line is its display name, the rest its notes. Its lines are not read into fields, as nothing in a note's text says reliably which line is a phone number. Back to a Plain Note (`toPlain`, `to_plain`) writes only the kind null: the fields stay on the Note unseen, as a Login's passkeys do, and come back when it is made a Person again, as the glossary says of every kind ("what belonged to the old kind stays in the log and shows no more").

## Where it shows

- **Search** (ADR 0048) finds a Person by its Name and Description, its name parts, company, email addresses and phone numbers, never by its role, website, birthday or postal addresses. The index reads the name parts and the company as they are and the emails and phones a line each, decoded from their JSON; its version goes to 4.
- **Merge** (ADR 0071): a Person never merges. Two Persons of one name are often two people; merging would fold one person's numbers into another's. `kindMerges` (`kind_merges`) is false and Merge into… is not offered.
- **Grooming** (ADR 0067) leaves Persons alone, as it leaves a kind it does not compare: neither duplicates nor junk nor older versions, so no Person is moved to the Trash for looking like another.
- **The Area for people** (Q10): when the first Person is made, the apps offer an Area "People" (`offersPeopleArea`, `offers_people_area`: it is the only Person in the lists); taking it (`makePeopleArea`, `make_people_area`) makes the Area under the name the app gives in its language, the first free name after it, with the icon `meetings`, and files the Person into it, in one batch. Unlike the Area for passwords it is neither Hidden from AI nor locked: a Person holds no secret, and asking the AI for a birthday or a number is what the person wants it for. An Import of contacts (obf-1242) will land there too.
- **Ask and the AI port** (ADR 0026, 0063): `read_note` names the kind `person` and hands out its fields under `person`, keys sorted: `addresses` (each `country`, `label`, `locality`, `postalCode`, `region`, `street`), `birthday` as stored, `company`, `emails`, `familyName`, `givenName`, `hasPhoto`, `middleName`, `phones`, `prefix`, `role`, `suffix`, `website`; never the photo. `find_notes` matches what Search does, and `list_notes` names the kind `person`. Ask on the phone and on the desktop give the same bytes (the fixture `ask-tools`). The AI port gains `make_person`, which makes a Note a Person and sets the values given, and `set_person`, which sets any of them on a Person, one left out staying, null or empty taking it off, a list given replacing the whole list, a birthday given as `YYYY-MM-DD` or `--MM-DD` and refused otherwise; each a Pending Change. The trust rules change: an AI Task may write a Note's `person:*` fields but `person:photo`, as its role lets it change the Note; the review groups them under "Persons changed".

## Left for later tickets

The model is ready for them; nothing of them is built here.

- Birthday reminders (obf-1243) read `person:birthday`, with and without its year: built, see ADR 0076.
- "Met with" (obf-1244) relates a Note to a Person with the Relation `oldbrainfix.met` (ADR 0072): built, see below.
- An Import of contacts and vCards (obf-1242) writes these fields and files into the Area for people: built, see ADR 0077. AXT import and export of a Person map AXT's `Person` field by field: its `display_name` the Name, its `notes` the Description, its relations the Relations (ADR 0072), company, role, website and photo an extension of the app's own. AXT import is built (obf-1033, ADR 0085): a `Person` becomes a Person with its name parts, birthday, phones, emails and addresses, its relations Relations; AXT export of a Person is not yet.
- A Pack, a Sent Item, Share to an app, the vault and an AXT export still carry a Person as a Plain Note of its Name and Description, without its fields, as a Relation is not carried yet (ADR 0072). A Backup holds everything; its Notes taken back and a Legacy space's Area taken over bring a Person back as a Person with its fields since obf-1382 (below). A Note's History does not list the changes of its fields yet; they stay in the log.

## Considered Options

- The fields as lines of the Note's text, as a Plain Note with "phone:" lines (rejected: a phone number edited on one Device and an email on another would meet as one text and conflict; Search and Ask could not tell a number from a word).
- One JSON value holding all of a Person (rejected as for the Login, ADR 0064: two Devices changing different parts would lose one).
- One field per phone number or email (rejected: the person's order and the deletion of one need a list; AXT holds them as lists).
- Reading labelled lines into fields when a Plain Note is made a Person, as a Login does (rejected for now: a note about a person has free text where a Login has `user:` lines; the import of obf-1242 fills fields from a vCard, which says what each value is).
- The phone numbers normalised to E.164 when typed (rejected: what the person typed is what they search for; normalising needs a country, and AXT export can do it).
- The Area for people Hidden from AI and locked, as the one for passwords (rejected: a Person holds no secret, and the AI answering "when is Anna's birthday" is the point).
- A Person merging into a Person of the same name (rejected: two people of one name are common, and their numbers would be mixed).
- The picture as a field holding the image (rejected: a photo of the Note already syncs and is kept; the field only names which).

## Consequences

- A Person read by a version before it shows as a Plain Note of its Name and Description; its fields wait in the log.
- Search builds its index anew once on every Device.
- `read_note` gains `person`, null for every other Note, in Ask and the AI port.
- A Person goes out of the app as a Plain Note of its Name and Description until the imports and exports of obf-1242 and AXT carry its fields.

## Changes to earlier decisions

- ADR 0038: the Person is a kind, read after the Tally and the Session from the Note's `kind`; the kind badge offers it from a Plain Note and a Plain Note from it.
- ADR 0048: the index reads a Person's name parts, company, emails and phone numbers, version 4.
- ADR 0071: a Person never merges.
- ADR 0063 and 0026: `read_note` hands out a Person's fields, `find_notes` matches them, `list_notes` names the kind `person`; the AI port makes and sets Persons with `make_person` and `set_person`.

## Met with a Person (obf-1244)

Amended by obf-1244 (#576, Q11 of 2026-12-06): "Met with someone…" on the New Tally page picks a Person or makes one, and links its Tally to it.

- **Who is met.** The page lists the Persons in the lists with a name, but those of a closed locked Area, whose name holds what is typed, all while nothing is. One picked is met; a name typed with none picked makes a new Person of it (`PersonNotes.add`, `add`: a Note of the name made a Person in one batch), filed where the Tally goes. A name the same as a listed Person's is never matched to it on its own, as two people of one name are common. A new Person that is the first offers the Area for people, as the kind badge's first Person does.
- **The Tally holds the Relation.** `Tallies.makeMetWithPerson` (`make_met_with_person`) makes the Tally as `makeMetWith` does, named after the Person's name, and gives it the Relation `oldbrainfix.met` to the Person in the same batch. The Tally holds it, as the Note made holds what it makes (ADR 0072), so a Person this Device may not change, such as another's in a Shared Area, can be met too. Both cores write it alike (the fixture `persons`).
- **The Person shows it.** A Relation Met to a Tally with a Check field shows under Related, below its row, the day that Tally's first Check field was last ticked and how often this week, month and year, as the Tally's own card counts them (obf-1203), either way round; nothing is stored for it.
- **Tallies made before.** A "Met with" Tally made before this is left as it is, unlinked; Relate to… with Met links it, and the Person then shows it. Its name is not matched to a Person, for the same reason as above.
- **The AI port** has no "Met with" tool: `make_tally`, `make_person` and `relate_notes` draft the same. `read_note` of a Person lists the Relation with the Tally's id; `read_tally_entries` reads its ticks, so no counts are added to `read_note`, whose week would start on a day the AI port does not know.

## Joining two Persons (obf-1281)

Amended by ADR 0087: a Person still never merges, but two Persons that are one are joined on the People page, field by field; the other moves to the trash, its Routines, Relations and app links moved to the kept one.

## Taken back from a Backup and taken over from a Legacy space (obf-1382)

Amended by obf-1382 (#718, ADR 0092): a Person taken back from the person's own Backup came back a Plain Note, though the Notes taken back from a Backup come back whole (ADR 0064). Both ways now bring it back a Person: its kind of a new making and every field that held a value, written as it was (`PersonWhole`), its picture where its photo came along. Its birthday writes no Routine on the way back: as first built, the Backup's way brought the birthday Routine as an ordinary Routine, without the mark that ties it to the birthday, so a birthday changed later made a second Routine, and a Legacy space's Routines stayed in the space. Since obf-1390 both ways bring the birthday Routine with its mark, the fields a Note that was a Person once holds unseen, and its Relations to the other Notes that come along (ADR 0092). A Pack's file still carries a Person as a Plain Note.
