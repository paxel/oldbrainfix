//! Any type, a Person and Relations (obf-1033, ADR 0085), as the Dart
//! core's `axt_types_test.dart`.

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::store::tests::ticking;
use crate::{OwnProfile, SigningKey};

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

fn utc(at: DateTime<Utc>) -> chrono::NaiveDateTime {
    at.naive_utc()
}

/// A Device of its own person named `name`.
fn device(seed: u8, name: &str) -> Made<Store> {
    let store = Store::in_memory(ticking(), move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn read(store: &Store, bytes: &[u8]) -> Made<AxtFile> {
    Ok(store.axt_read(bytes, &utc)?.map_err(|_| "no AXT file")?)
}

/// Another app, whose state lives on from file to file, so an unchanged
/// record keeps its version: its key is `seed`, its files written at the
/// hour `hour` of 20 November 2026 and later.
pub(super) struct App {
    pub(super) seed: [u8; 32],
    state: MemoryStore,
}

impl App {
    pub(super) fn new(first: u8) -> App {
        let mut seed = [0u8; 32];
        for (i, b) in (0u8..).zip(seed.iter_mut()) {
            *b = first.wrapping_sub(i);
        }
        App {
            seed,
            state: MemoryStore::default(),
        }
    }

    pub(super) fn key(&self) -> [u8; 32] {
        SigningKey::from_seed(self.seed).public_key()
    }

    pub(super) fn write(&mut self, hour: u64, records: &[OutgoingRecord]) -> Made<Vec<u8>> {
        let mut config = NodeConfig::new(record(vec![
            ("app_name", s("cat-a-log")),
            ("app_url", Value::Null),
            ("formats", Value::Array(vec![Value::Int(1)])),
            ("takes", Value::Array(Vec::new())),
            ("any_type", Value::Null),
            ("sends", Value::Null),
            ("encryption_key", Value::Null),
            ("relay", Value::Null),
        ]));
        config.clock =
            Box::new(move || UNIX_EPOCH + StdDuration::from_secs(1_795_651_200 + hour * 3600));
        let mut node = AxtNode::open(
            self.state.clone(),
            SigningSeed::new(self.seed),
            EncryptionSeed::new([3; 32]),
            config,
        );
        let file = node
            .write_file(records, None, false)
            .map_err(|e| e.to_string())?;
        self.state = node.store().clone();
        Ok(file)
    }
}

/// The description of `org.example.v1.Visit`, a type no example of AXT
/// names, with a field of each kind the text shows, as the Dart test's.
pub(super) fn visit_type() -> Made<TypeDescription> {
    let field = |name: &str, label: &str, kind: Json| {
        json!({
            "name": name,
            "doc": "A field.",
            "texts": if label.is_empty() { json!({}) } else { json!({"label": label}) },
            "kind": kind,
        })
    };
    let item = json!({
        "name": "items",
        "doc": "One item.",
        "texts": {},
        "kind": {"axt.ObjectField": {
            "name": "VisitItem",
            "fields": [
                field("name", "", json!({"axt.StringField": {}})),
                field("count", "", json!({"axt.IntField": {}})),
            ],
        }},
    });
    Ok(TypeDescription::from_json(&json!({
        "name": "visit",
        "doc": "A visit.",
        "texts": {"label": "Visit"},
        "kind": {"axt.ObjectField": {
            "name": "org.example.v1.Visit",
            "version": 1,
            "title": "title",
            "fields": [
                field("title", "Title", json!({"axt.StringField": {}})),
                field("day", "Day", json!({"axt.DateField": {}})),
                field("since", "Since", json!({"axt.DateField": {}})),
                field("starts", "Starts", json!({"axt.DateTimeField": {"anchor": "LOCAL"}})),
                field("at", "At", json!({"axt.TimeField": {}})),
                field("kind", "Kind", json!({"axt.EnumField": {
                    "name": "VisitKind",
                    "symbols": [
                        {"symbol": "CHECK", "texts": {"label": "Check-up"}},
                        {"symbol": "SHOT", "texts": {}},
                    ],
                    "fallback": "CHECK",
                }})),
                field("paid", "Paid", json!({"axt.BooleanField": {}})),
                field("weight", "Weight", json!({"axt.DoubleField": {}})),
                field("took", "Took", json!({"axt.DurationField": {}})),
                field("items", "Items", json!({"axt.ListField": {"items": item}})),
                field("tags", "Tags", json!({"axt.MapField": {"values": {
                    "name": "tags",
                    "doc": "A tag.",
                    "texts": {},
                    "kind": {"axt.StringField": {}},
                }}})),
                field("code", "", json!({"axt.LongField": {}})),
                field("notes", "Notes", json!({"axt.StringField": {"multiline": true}})),
                field("empty", "Empty", json!({"axt.StringField": {}})),
                field("scan", "Scan", json!({"axt.BytesField": {}})),
                field("links", "Links", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?)
}

fn int(n: i32) -> Value {
    Value::Int(n)
}

/// A relation `id` of `kind` to the record `target` of `sender`, the
/// file's own with `None`.
pub(super) fn relation(id: &str, kind: &str, target: &str, sender: Option<[u8; 32]>) -> Value {
    ax::AxtRelation {
        id: id.into(),
        kind: kind.into(),
        target: ax::AxtRelationTarget::RelationRecordTarget(ax::AxtRelationRecordTarget {
            id: target.into(),
            sender,
            r#type: String::new(),
            text: String::new(),
        }),
        note: String::new(),
        start: None,
        end: None,
        attributes: BTreeMap::new(),
    }
    .into()
}

/// A visit titled `title`, with `links`.
pub(super) fn visit(title: &str, links: Vec<Value>) -> Value {
    record(vec![
        ("title", s(title)),
        (
            "day",
            record(vec![
                ("year", int(2026)),
                ("month", int(12)),
                ("day", int(24)),
            ]),
        ),
        (
            "since",
            record(vec![
                ("year", Value::Null),
                ("month", int(3)),
                ("day", int(15)),
            ]),
        ),
        (
            "starts",
            record(vec![
                ("year", int(2026)),
                ("month", int(12)),
                ("day", int(3)),
                ("hour", int(10)),
                ("minute", int(30)),
                ("second", int(0)),
                ("millisecond", int(0)),
                ("zone", s("Europe/Berlin")),
                ("offset_seconds", int(3600)),
                ("instant_ms", Value::Long(1_796_290_200_000)),
            ]),
        ),
        (
            "at",
            record(vec![
                ("hour", int(9)),
                ("minute", int(45)),
                ("second", int(0)),
                ("millisecond", int(0)),
            ]),
        ),
        (
            "kind",
            Value::Enum {
                index: 0,
                symbol: "CHECK".into(),
            },
        ),
        ("paid", Value::Boolean(true)),
        ("weight", Value::Double(4.25)),
        (
            "took",
            record(vec![
                ("months", int(1)),
                ("days", int(2)),
                ("millis", Value::Long(10_800_000)),
            ]),
        ),
        (
            "items",
            Value::Array(vec![
                record(vec![("name", s("Food")), ("count", int(2))]),
                record(vec![("name", s("Toy")), ("count", Value::Null)]),
            ]),
        ),
        (
            "tags",
            Value::Map(BTreeMap::from([
                ("size".to_string(), s("small")),
                ("colour".to_string(), s("brown")),
            ])),
        ),
        ("code", Value::Long(1_234_567_890_123)),
        ("notes", s("First line\r\nSecond line  ")),
        ("empty", s("")),
        ("scan", Value::Bytes(vec![1, 2, 3])),
        ("links", Value::Array(links)),
    ])
}

/// A visit without a title, of the symbol without a label, its other
/// fields none but a few.
pub(super) fn bare_visit() -> Value {
    record(vec![
        ("title", s("")),
        ("day", Value::Null),
        ("since", Value::Null),
        ("starts", Value::Null),
        ("at", Value::Null),
        (
            "kind",
            Value::Enum {
                index: 1,
                symbol: "SHOT".into(),
            },
        ),
        ("paid", Value::Boolean(false)),
        ("weight", Value::Double(72.0)),
        (
            "took",
            record(vec![
                ("months", int(0)),
                ("days", int(0)),
                ("millis", Value::Long(-900_000)),
            ]),
        ),
        ("items", Value::Array(Vec::new())),
        ("tags", Value::Map(BTreeMap::new())),
        ("code", Value::Null),
        ("notes", Value::Null),
        ("empty", Value::Null),
        ("scan", Value::Null),
        ("links", Value::Array(Vec::new())),
    ])
}

/// The text the visit of [`visit`] shows.
pub(super) const VISIT_TEXT: &str = "Vet visit\n\
    Day: 2026-12-24\n\
    Since: --03-15\n\
    Starts: 2026-12-03 10:30 Europe/Berlin\n\
    At: 09:45\n\
    Kind: Check-up\n\
    Paid: yes\n\
    Weight: 4.25\n\
    Took: P1M2DT3H\n\
    Items: Food, 2, Toy\n\
    Tags: colour: brown, size: small\n\
    code: 1234567890123\n\
    Notes: First line\nSecond line";

/// A `Person` of `display_name`, with `relations`.
pub(super) fn person(display_name: &str, relations: Vec<ax::AxtRelation>) -> Value {
    ax::Person {
        display_name: display_name.into(),
        prefix: "Dr.".into(),
        given_name: " Ada ".into(),
        middle_name: String::new(),
        family_name: "Lovelace\nByron".into(),
        suffix: String::new(),
        birthday: Some(ax::AxtDate {
            year: None,
            month: Some(12),
            day: Some(10),
        }),
        phones: vec![
            ax::PersonPhone {
                label: "mobile".into(),
                number: " 0171 555 ".into(),
            },
            ax::PersonPhone {
                label: "work".into(),
                number: String::new(),
            },
        ],
        emails: vec![ax::PersonEmail {
            label: String::new(),
            address: "ada@example.org".into(),
        }],
        addresses: vec![
            ax::PersonAddress {
                label: "home".into(),
                street: "12 St James's Square\n\n  Flat 2 ".into(),
                postal_code: "SW1".into(),
                locality: "London".into(),
                region: String::new(),
                country: "GB".into(),
            },
            ax::PersonAddress {
                label: "empty".into(),
                street: String::new(),
                postal_code: String::new(),
                locality: String::new(),
                region: String::new(),
                country: String::new(),
            },
        ],
        notes: "Met at the museum\n".into(),
        relations,
        extensions: Vec::new(),
    }
    .into()
}

fn description_of(type_name: &str) -> Made<TypeDescription> {
    type_descriptions()?
        .into_iter()
        .find(|d| d.name() == type_name)
        .ok_or_else(|| "a type".into())
}

#[test]
fn the_manifest_takes_four_types_with_their_sentences_and_any_other() -> TestResult {
    let manifest = axt_manifest();
    let Some(Value::Array(takes)) = manifest.field("takes") else {
        return Err("takes".into());
    };
    let names: Vec<_> = takes.iter().filter_map(|t| t.field("type")).collect();
    assert_eq!(
        names,
        vec![
            &s(types::APPOINTMENT),
            &s(types::TASK),
            &s(types::NOTE),
            &s(types::PERSON)
        ]
    );
    assert_eq!(
        takes.get(3).and_then(|t| t.field("purpose")),
        Some(&s(
            "A Person becomes a Person with its names, birthday, phone numbers, email and \
             postal addresses."
        ))
    );
    let any = manifest.field("any_type").ok_or("any_type")?;
    assert_eq!(
        any.field("purpose"),
        Some(&s(
            "Any other type becomes a Note that shows its fields by their names, filed into \
             Unsorted."
        ))
    );
    assert_eq!(
        any.field("purpose_translations"),
        Some(&Value::Map(BTreeMap::from([(
            "de".to_string(),
            s(
                "Jeder andere Typ wird zu einer Notiz, die seine Felder mit ihren Namen zeigt, \
               abgelegt in Unsortiert."
            )
        )])))
    );
    Ok(())
}

#[test]
fn a_type_of_its_own_shows_its_fields_by_their_names() -> TestResult {
    let ben = device(2, "Ben")?;
    let visit_type = visit_type()?;
    let mut app = App::new(150);
    let bytes = app.write(
        0,
        &[
            OutgoingRecord::new(
                "6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d",
                &visit_type,
                visit("Vet visit", Vec::new()),
            ),
            OutgoingRecord::new(
                "7b8c9d0e-1f2a-4b3c-9d4e-5f6a7b8c9d0e",
                &visit_type,
                bare_visit(),
            ),
        ],
    )?;
    let file = read(&ben, &bytes)?;
    let [first, second] = file.records.as_slice() else {
        return Err("two records".into());
    };
    assert_eq!(first.kind, AxtRecordKind::New);
    assert_eq!(first.type_name.as_deref(), Some("org.example.v1.Visit"));
    let draft = first.draft.as_ref().ok_or("a draft")?;
    assert_eq!(draft.text, VISIT_TEXT);
    assert_eq!(draft.format, text_format::PLAIN);
    assert!(draft.schedule.is_none());
    // No title: the type's label.
    let bare = second.draft.as_ref().ok_or("a draft")?;
    assert_eq!(
        bare.text,
        "Visit\nKind: SHOT\nPaid: no\nWeight: 72\nTook: -PT15M"
    );
    Ok(())
}

#[test]
fn doubles_and_durations_read_the_same_in_both_cores() {
    for (x, shown) in [
        (4.25, "4.25"),
        (72.0, "72"),
        (0.1, "0.1"),
        (-0.0, "-0"),
        (1e21, "1000000000000000000000"),
        (1.5e-7, "0.00000015"),
        (123_456_789.125, "123456789.125"),
        (f64::NAN, "NaN"),
        (f64::INFINITY, "Infinity"),
        (f64::NEG_INFINITY, "-Infinity"),
    ] {
        assert_eq!(double_text(x), shown, "{x}");
    }
    let duration = |months: i32, days: i32, millis: i64| {
        record(vec![
            ("months", Value::Int(months)),
            ("days", Value::Int(days)),
            ("millis", Value::Long(millis)),
        ])
    };
    for (value, shown) in [
        (duration(0, 0, 0), "PT0S"),
        (duration(1, 2, 10_800_000), "P1M2DT3H"),
        (duration(0, 0, -900_000), "-PT15M"),
        (duration(0, -1, 0), "-P1D"),
        (duration(0, 0, 90_000_000), "PT25H"),
        (duration(0, 0, 1500), "PT1.5S"),
        (duration(0, 0, 5), "PT0.005S"),
        (duration(0, 0, 3_723_004), "PT1H2M3.004S"),
    ] {
        assert_eq!(duration_text(&value), shown, "{shown}");
    }
}

#[test]
fn a_type_of_its_own_goes_into_unsorted_and_an_update_rewrites_its_text() -> TestResult {
    let ben = device(2, "Ben")?;
    let vet = Places::new(&ben).add_area("Vet")?;
    let visit_type = visit_type()?;
    let mut app = App::new(150);
    let id = "6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d";
    let file = read(
        &ben,
        &app.write(
            0,
            &[OutgoingRecord::new(
                id,
                &visit_type,
                visit("Vet visit", Vec::new()),
            )],
        )?,
    )?;
    let made = ben.axt_take(&file, &[id.to_string()], Some(&vet.id))?;
    let note = Notes::new(&ben).by_id(&made[0])?.ok_or("a Note")?;
    assert_eq!(note.place, None);
    assert_eq!(note.text, VISIT_TEXT);
    // A Reminder the person adds is no part of the record: an update of
    // a Note the person did not change rewrites its text alone.
    let later = read(
        &ben,
        &app.write(1, &[OutgoingRecord::new(id, &visit_type, bare_visit())])?,
    )?;
    assert_eq!(later.records[0].kind, AxtRecordKind::Update);
    ben.axt_take(&later, &[id.to_string()], None)?;
    assert_eq!(
        Notes::new(&ben).by_id(&made[0])?.ok_or("a Note")?.text,
        "Visit\nKind: SHOT\nPaid: no\nWeight: 72\nTook: -PT15M"
    );
    assert_eq!(
        ben.axt_from(&made[0])?.map(|f| f.version),
        Some(later.records[0].version)
    );
    Ok(())
}

#[test]
fn a_person_becomes_a_person_and_an_update_rewrites_its_fields() -> TestResult {
    use crate::note_kinds::NoteKind;
    use crate::person_notes::keys as person;
    let ben = device(2, "Ben")?;
    let friends = Places::new(&ben).add_area("Friends")?;
    let person_type = description_of(types::PERSON)?;
    let mut app = App::new(150);
    let id = "8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f";
    let file = read(
        &ben,
        &app.write(
            0,
            &[OutgoingRecord::new(
                id,
                &person_type,
                person("  Ada Lovelace ", Vec::new()),
            )],
        )?,
    )?;
    let draft = file.records[0].draft.as_ref().ok_or("a draft")?;
    assert_eq!(draft.text, "Ada Lovelace\nMet at the museum");
    let made = ben.axt_take(&file, &[id.to_string()], Some(&friends.id))?;
    let note_id = made.first().ok_or("a Person")?;
    let note = Notes::new(&ben).by_id(note_id)?.ok_or("a Note")?;
    assert_eq!(note.place.as_deref(), Some(friends.id.as_str()));
    assert_eq!(note.text, "Ada Lovelace\nMet at the museum");
    assert_eq!(NoteKind::of(&ben, note_id)?, NoteKind::Person);
    let current = |field: &str| ben.current(note_id, field);
    assert_eq!(current(person::PREFIX)?.as_deref(), Some("Dr."));
    assert_eq!(current(person::GIVEN_NAME)?.as_deref(), Some("Ada"));
    assert_eq!(current(person::MIDDLE_NAME)?, None);
    assert_eq!(
        current(person::FAMILY_NAME)?.as_deref(),
        Some("Lovelace Byron")
    );
    assert_eq!(current(person::BIRTHDAY)?.as_deref(), Some("--12-10"));
    assert_eq!(
        current(person::PHONES)?.as_deref(),
        Some(r#"[{"label":"mobile","number":"0171 555"}]"#)
    );
    assert_eq!(
        current(person::EMAILS)?.as_deref(),
        Some(r#"[{"address":"ada@example.org","label":""}]"#)
    );
    assert_eq!(
        current(person::ADDRESSES)?.as_deref(),
        Some(
            r#"[{"country":"GB","label":"home","locality":"London","postal_code":"SW1","region":"","street":"12 St James's Square\nFlat 2"}]"#
        )
    );
    // Its birthday has its Routine, as the Person page sets it.
    let persons = PersonNotes::new(&ben);
    assert_eq!(persons.birthday_routines(note_id)?.len(), 1);

    // Its name parts as its name; the birthday taken off with its
    // Routine, the phones replaced.
    let mut later = ax::Person::try_from(person("", Vec::new()))?;
    later.birthday = None;
    later.notes = String::new();
    later.phones = vec![ax::PersonPhone {
        label: String::new(),
        number: "030 1234".into(),
    }];
    let later = read(
        &ben,
        &app.write(1, &[OutgoingRecord::new(id, &person_type, later.into())])?,
    )?;
    assert_eq!(later.records[0].kind, AxtRecordKind::Update);
    ben.axt_take(&later, &[id.to_string()], None)?;
    let note = Notes::new(&ben).by_id(note_id)?.ok_or("a Note")?;
    assert_eq!(note.text, "Dr. Ada Lovelace Byron");
    assert_eq!(note.place.as_deref(), Some(friends.id.as_str()));
    assert_eq!(current(person::BIRTHDAY)?, None);
    assert!(persons.birthday_routines(note_id)?.is_empty());
    assert_eq!(
        current(person::PHONES)?.as_deref(),
        Some(r#"[{"label":"","number":"030 1234"}]"#)
    );
    assert_eq!(current(person::GIVEN_NAME)?.as_deref(), Some("Ada"));
    Ok(())
}

#[test]
fn relations_become_relations_of_the_notes_taken() -> TestResult {
    let ben = device(2, "Ben")?;
    let visit_type = visit_type()?;
    let person_type = description_of(types::PERSON)?;
    let note_type = description_of(types::NOTE)?;
    let mut app = App::new(150);
    let (visit_id, ada_id, memo_id, lost_id, earlier_id) = (
        "6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d",
        "8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f",
        "9d0e1f2a-3b4c-4d5e-9f6a-7b8c9d0e1f2a",
        "0e1f2a3b-4c5d-4e6f-8a7b-8c9d0e1f2a3b",
        "1f2a3b4c-5d6e-4f7a-9b8c-9d0e1f2a3b4c",
    );
    let note = |text: &str| -> Value {
        ax::Note {
            title: text.into(),
            text: text.into(),
            format: ax::NoteFormat::Plain,
            created: None,
            updated: None,
            tags: Vec::new(),
            relations: Vec::new(),
            extensions: Vec::new(),
        }
        .into()
    };
    // A Note taken from an earlier file of the same sender.
    let earlier = read(
        &ben,
        &app.write(
            0,
            &[OutgoingRecord::new(earlier_id, &note_type, note("Earlier"))],
        )?,
    )?;
    let earlier_note = ben.axt_take(&earlier, &[earlier_id.to_string()], None)?[0].clone();
    let other = App::new(90).key();
    let links = vec![
        // The Person later in the file.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000001",
            "org.example.v1.patient",
            ada_id,
            None,
        ),
        // The same kind and target again, under another id.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000002",
            "org.example.v1.patient",
            ada_id,
            None,
        ),
        // Of another sender, under the same id as a record here.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000003",
            "axt.related",
            memo_id,
            Some(other),
        ),
        // Its own sender named.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000004",
            "axt.related",
            memo_id,
            Some(app.key()),
        ),
        // A record no Note was taken from, and itself.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000005",
            "axt.related",
            lost_id,
            None,
        ),
        relation(
            "a1a1a1a1-0000-4000-8000-000000000006",
            "axt.related",
            visit_id,
            None,
        ),
        // A Note taken before.
        relation(
            "a1a1a1a1-0000-4000-8000-000000000007",
            "axt.related",
            earlier_id,
            None,
        ),
        // A thing outside AXT.
        ax::AxtRelation {
            id: "a1a1a1a1-0000-4000-8000-000000000008".into(),
            kind: "axt.related".into(),
            target: ax::AxtRelationTarget::RelationOutsideTarget(ax::AxtRelationOutsideTarget {
                uri: "https://example.org".into(),
                text: String::new(),
            }),
            note: String::new(),
            start: None,
            end: None,
            attributes: BTreeMap::new(),
        }
        .into(),
    ];
    let mut back = ax::AxtRelation::try_from(relation(
        "b2b2b2b2-0000-4000-8000-000000000001",
        "axt.related",
        visit_id,
        None,
    ))?;
    back.note = "Yearly".into();
    let records = [
        // Its links go along, as they do between apps of one person.
        OutgoingRecord::new(visit_id, &visit_type, visit("Vet visit", links)).with_links(),
        OutgoingRecord::new(memo_id, &note_type, note("Memo")),
        OutgoingRecord::new(ada_id, &person_type, person("Ada", vec![back])),
        OutgoingRecord::new(lost_id, &note_type, note("Not chosen")),
    ];
    let file = read(&ben, &app.write(1, &records)?)?;
    let relations = &file.records[0].draft.as_ref().ok_or("a draft")?.relations;
    assert_eq!(relations.len(), 7, "the outside thing is none");
    assert_eq!(relations[0].id, "a1a1a1a1000040008000000000000001");
    let chosen: Vec<String> = [visit_id, memo_id, ada_id].map(String::from).to_vec();
    let mark = ben.current_seq()?;
    let made = ben.axt_take(&file, &chosen, None)?;
    let [visit_note, memo_note, ada_note] = made.as_slice() else {
        return Err("three Notes".into());
    };
    let held = |id: &str| -> Made<Vec<(String, String, String, String)>> {
        Ok(Relations::new(&ben)
            .held_by(id)?
            .into_iter()
            .map(|r| (r.id, r.kind, r.target, r.note))
            .collect())
    };
    // Each a part of the Note it links to (obf-1289); Ada's link back
    // keeps its kind, as the visit is a part of her already.
    assert_eq!(
        held(visit_note)?,
        vec![
            (
                "a1a1a1a1000040008000000000000001".to_string(),
                relation_kinds::PART_OF.to_string(),
                ada_note.clone(),
                String::new()
            ),
            (
                "a1a1a1a1000040008000000000000004".to_string(),
                relation_kinds::PART_OF.to_string(),
                memo_note.clone(),
                String::new()
            ),
            (
                "a1a1a1a1000040008000000000000007".to_string(),
                relation_kinds::PART_OF.to_string(),
                earlier_note.clone(),
                String::new()
            ),
        ]
    );
    assert_eq!(
        held(ada_note)?,
        vec![(
            "b2b2b2b2000040008000000000000001".to_string(),
            "axt.related".to_string(),
            visit_note.clone(),
            "Yearly".to_string()
        )]
    );
    // The Notes first, then their Relations, then where each came from.
    let fields: Vec<String> = ben
        .all_entries()?
        .into_iter()
        .filter(|e| e.seq > mark && e.entity.starts_with("note:"))
        .map(|e| e.field)
        .collect();
    let first = |prefix: &str| fields.iter().position(|f| f.starts_with(prefix));
    let last = |prefix: &str| fields.iter().rposition(|f| f.starts_with(prefix));
    assert!(last("person:") < first(relation_keys::PREFIX));
    assert!(last(relation_keys::PREFIX) < first(keys::FROM));
    // The same file again: each Relation once.
    let before = ben.all_entries()?.len();
    let again = read(&ben, &app.write(2, &records)?)?;
    assert!(
        again
            .records
            .iter()
            .all(|r| r.kind == AxtRecordKind::Stale || r.kind == AxtRecordKind::New)
    );
    ben.axt_take(&again, &chosen, None)?;
    assert_eq!(held(visit_note)?.len(), 3);
    assert_eq!(ben.all_entries()?.len(), before);
    Ok(())
}

/// AXT's `Pet` and `Measurement` (`types/axt/example/v1`), their fields
/// by their names, labels and kinds, as cat(a)log sends them and as the
/// Dart test's.
fn pet_and_measurement_types() -> Made<(TypeDescription, TypeDescription)> {
    let field = |name: &str, label: &str, kind: Json| json!({"name": name, "doc": "A field.", "texts": {"label": label}, "kind": kind});
    let pet = TypeDescription::from_json(&json!({
        "name": "pet",
        "doc": "A pet.",
        "texts": {"label": "Pet"},
        "kind": {"axt.ObjectField": {
            "name": types::PET,
            "version": 1,
            "title": "name",
            "fields": [
                field("name", "Name", json!({"axt.StringField": {}})),
                field("species", "Species", json!({"axt.StringField": {}})),
                field("notes", "Notes", json!({"axt.StringField": {"multiline": true}})),
                field("relations", "Relations", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let measurement = TypeDescription::from_json(&json!({
        "name": "measurement",
        "doc": "A measurement.",
        "texts": {"label": "Measurement"},
        "kind": {"axt.ObjectField": {
            "name": types::MEASUREMENT,
            "version": 1,
            "title": "quantity",
            "fields": [
                field("quantity", "Quantity", json!({"axt.StringField": {}})),
                field("value", "Value", json!({"axt.DoubleField": {}})),
                field("unit", "Unit", json!({"axt.UcumField": {}})),
                field("subject", "Subject", json!({"axt.StringField": {}})),
                field("relations", "Relations", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?;
    Ok((pet, measurement))
}

/// A Pet named `name`, with `links`.
fn pet(name: &str, links: Vec<Value>) -> Value {
    record(vec![
        ("name", s(name)),
        ("species", s("Cat")),
        ("notes", s("")),
        ("relations", Value::Array(links)),
    ])
}

/// A weight of `value` g of `subject`, with `links`.
fn weight(value: f64, subject: &str, links: Vec<Value>) -> Value {
    record(vec![
        ("quantity", s("Weight")),
        ("value", Value::Double(value)),
        ("unit", s("g")),
        ("subject", s(subject)),
        ("relations", Value::Array(links)),
    ])
}

#[test]
fn a_pets_measurements_and_vet_visits_become_parts_of_its_note_as_catalog_sends_them() -> TestResult
{
    let ben = device(2, "Ben")?;
    let (pet_type, measurement_type) = pet_and_measurement_types()?;
    let appointment_type = description_of(types::APPOINTMENT)?;
    let mut app = App::new(150);
    let mia_id = "2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d";
    let leo_id = "3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e";
    let linked_id = "4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f";
    let named_id = "5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a";
    let stranger_id = "6e7f8a9b-0c1d-4e2f-9a3b-5c6d7e8f9a0b";
    let visit_id = "7f8a9b0c-1d2e-4f3a-8b4c-6d7e8f9a0b1c";
    let to = |id: &str, kind: &str, target: &str| -> Made<ax::AxtRelation> {
        Ok(ax::AxtRelation::try_from(relation(id, kind, target, None))?)
    };
    let vet_visit: Value = ax::Appointment {
        title: "Vet: Mia and Leo".into(),
        start: ax::AxtDateTime {
            year: 2026,
            month: 12,
            day: 3,
            hour: 10,
            minute: 0,
            second: 0,
            millisecond: 0,
            zone: None,
            offset_seconds: None,
            instant_ms: None,
        },
        end: None,
        all_day: false,
        location: String::new(),
        notes: String::new(),
        reminders: Vec::new(),
        relations: vec![
            to(
                "c3c3c3c3-0000-4000-8000-000000000003",
                "axt.related",
                mia_id,
            )?,
            to(
                "c3c3c3c3-0000-4000-8000-000000000004",
                "axt.related",
                leo_id,
            )?,
        ],
        extensions: Vec::new(),
    }
    .into();
    let records = [
        OutgoingRecord::new(mia_id, &pet_type, pet("Mia", Vec::new())),
        // A kitten, linked to its mother.
        OutgoingRecord::new(
            leo_id,
            &pet_type,
            pet(
                "Leo",
                vec![relation(
                    "c3c3c3c3-0000-4000-8000-000000000001",
                    "axt.parent",
                    mia_id,
                    None,
                )],
            ),
        ),
        // Linked to Mia, and named by its subject too: one part.
        OutgoingRecord::new(
            linked_id,
            &measurement_type,
            weight(
                4200.0,
                "Mia",
                vec![relation(
                    "c3c3c3c3-0000-4000-8000-000000000002",
                    "axt.related",
                    mia_id,
                    None,
                )],
            ),
        ),
        // Named by its subject alone.
        OutgoingRecord::new(
            named_id,
            &measurement_type,
            weight(4300.0, " Mia ", Vec::new()),
        ),
        // A subject no Pet or Person of the file is.
        OutgoingRecord::new(
            stranger_id,
            &measurement_type,
            weight(5000.0, "Tom", Vec::new()),
        ),
        // A vet visit for both.
        OutgoingRecord::new(visit_id, &appointment_type, vet_visit),
    ];
    let file = read(&ben, &app.write(0, &records)?)?;
    let subject_of = |id: &str| -> Option<AxtRelationDraft> {
        file.records
            .iter()
            .find(|r| r.id == id)?
            .draft
            .as_ref()?
            .relations
            .iter()
            .find(|r| r.id == id.replace('-', ""))
            .cloned()
    };
    let named = subject_of(named_id).ok_or("named")?;
    assert_eq!(named.target, mia_id);
    assert_eq!(named.kind, relation_kinds::RELATED);
    assert_eq!(subject_of(linked_id).ok_or("linked")?.target, mia_id);
    assert_eq!(subject_of(stranger_id), None);
    let all: Vec<String> = file.records.iter().map(|r| r.id.clone()).collect();
    let made = ben.axt_take(&file, &all, None)?;
    let [mia, leo, linked, named, stranger, visit] = made.as_slice() else {
        return Err("six Notes".into());
    };
    let parts = |id: &str| -> Made<Vec<String>> {
        Ok(Relations::new(&ben)
            .parts_of(id, &HashSet::new())?
            .into_iter()
            .map(|p| p.other.id)
            .collect::<Vec<_>>())
    };
    // In the file's order, as they were captured.
    let want = vec![leo.clone(), linked.clone(), named.clone(), visit.clone()];
    assert_eq!(parts(mia)?, want);
    assert_eq!(parts(leo)?, vec![visit.clone()]);
    assert!(parts(stranger)?.is_empty());
    assert!(Relations::new(&ben).held_by(stranger)?.is_empty());
    assert_eq!(Relations::new(&ben).held_by(linked)?.len(), 1);
    // The same file again: nothing new.
    let before = ben.all_entries()?.len();
    let again = read(&ben, &app.write(1, &records)?)?;
    ben.axt_take(&again, &all, None)?;
    assert_eq!(ben.all_entries()?.len(), before);
    assert_eq!(parts(mia)?, want);
    Ok(())
}

#[test]
fn a_subject_that_names_two_pets_of_the_file_is_a_part_of_neither_nor_of_one_of_another_file()
-> TestResult {
    let ben = device(2, "Ben")?;
    let (pet_type, measurement_type) = pet_and_measurement_types()?;
    let mut app = App::new(150);
    let first_id = "2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d";
    let second_id = "3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e";
    let weight_id = "4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f";
    let later_id = "5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a";
    let file = read(
        &ben,
        &app.write(
            0,
            &[
                OutgoingRecord::new(first_id, &pet_type, pet("Mia", Vec::new())),
                OutgoingRecord::new(second_id, &pet_type, pet("Mia", Vec::new())),
                OutgoingRecord::new(
                    weight_id,
                    &measurement_type,
                    weight(4200.0, "Mia", Vec::new()),
                ),
            ],
        )?,
    )?;
    let all: Vec<String> = file.records.iter().map(|r| r.id.clone()).collect();
    let made = ben.axt_take(&file, &all, None)?;
    let [first, second, measured] = made.as_slice() else {
        return Err("three Notes".into());
    };
    let none = HashSet::new();
    assert!(Relations::new(&ben).held_by(measured)?.is_empty());
    assert!(Relations::new(&ben).parts_of(first, &none)?.is_empty());
    assert!(Relations::new(&ben).parts_of(second, &none)?.is_empty());
    let later = read(
        &ben,
        &app.write(
            1,
            &[OutgoingRecord::new(
                later_id,
                &measurement_type,
                weight(4300.0, "Mia", Vec::new()),
            )],
        )?,
    )?;
    let alone = ben.axt_take(&later, &[later_id.to_string()], None)?;
    assert!(Relations::new(&ben).held_by(&alone[0])?.is_empty());
    Ok(())
}

#[test]
fn a_type_of_its_own_is_described_by_the_emoji_and_help_texts_of_its_description() -> TestResult {
    let ben = device(2, "Ben")?;
    let car = TypeDescription::from_json(&json!({
        "name": "car",
        "doc": "A car.",
        "texts": {"label": "Car", "emoji": "🚗", "help": "A car the user drives."},
        "kind": {"axt.ObjectField": {
            "name": "org.example.v1.Car",
            "version": 1,
            "title": "name",
            "fields": [
                {"name": "name", "doc": "A field.", "texts": {"label": "Name", "emoji": "🏷️"},
                 "kind": {"axt.StringField": {}}},
                {"name": "fuel", "doc": "A field.",
                 "texts": {"label": "Fuel", "emoji": "🔋", "help": "Its fuel."},
                 "kind": {"axt.EnumField": {
                    "name": "CarFuel",
                    "symbols": [
                        {"symbol": "PETROL", "texts": {"label": "Petrol", "emoji": "⛽"}},
                        {"symbol": "ELECTRIC", "texts": {"emoji": "⚡"}},
                    ],
                    "fallback": "PETROL",
                }}},
                {"name": "plate", "doc": "A field.", "texts": {"label": "Plate"},
                 "kind": {"axt.StringField": {}}},
            ],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let mut app = App::new(150);
    let fuel = Value::Enum {
        index: 1,
        symbol: "ELECTRIC".into(),
    };
    let value = record(vec![
        ("name", s("Rosie")),
        ("fuel", fuel),
        ("plate", s("B-OB 1")),
    ]);
    let file = read(
        &ben,
        &app.write(
            0,
            &[OutgoingRecord::new(
                "8c9d0e1f-2a3b-4c4d-8e5f-6a7b8c9d0e1f",
                &car,
                value,
            )],
        )?,
    )?;
    let draft = file.records[0].draft.as_ref().ok_or("a draft")?;
    assert_eq!(
        draft.text,
        "🚗 Rosie\nA car the user drives.\n🔋 Fuel: ⚡ ELECTRIC\nPlate: B-OB 1"
    );
    assert_eq!(draft.measure, None);
    Ok(())
}

#[test]
fn a_pets_numeric_measurements_become_entries_of_a_tally_of_each_unit_a_part_of_her_note()
-> TestResult {
    let ben = device(2, "Ben")?;
    let mut app = App::new(150);
    let mia_id = "2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d";
    let first_id = "4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f";
    let second_id = "5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a";
    let fever_id = "6e7f8a9b-0c1d-4e2f-9a3b-5c6d7e8f9a0b";
    let tom_id = "7f8a9b0c-1d2e-4f3a-8b4c-6d7e8f9a0b1c";
    let later_id = "8a9b0c1d-2e3f-4a4b-9c5d-7e8f9a0b1c2d";
    let field = |name: &str, label: &str, kind: Json| json!({"name": name, "doc": "A field.", "texts": {"label": label}, "kind": kind});
    let pet_type = TypeDescription::from_json(&json!({
        "name": "pet",
        "doc": "A pet.",
        "texts": {"label": "Pet", "emoji": "🐾"},
        "kind": {"axt.ObjectField": {
            "name": types::PET,
            "version": 1,
            "title": "name",
            "fields": [
                field("name", "Name", json!({"axt.StringField": {}})),
                field("relations", "Relations", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let measured = TypeDescription::from_json(&json!({
        "name": "measurement",
        "doc": "A measurement.",
        "texts": {"label": "Measurement", "emoji": "📈"},
        "kind": {"axt.ObjectField": {
            "name": types::MEASUREMENT,
            "version": 1,
            "title": "quantity",
            "fields": [
                field("quantity", "Quantity", json!({"axt.StringField": {}})),
                field("value", "Value", json!({"axt.DoubleField": {}})),
                field("unit", "Unit", json!({"axt.UcumField": {}})),
                field("measured_at", "Measured at", json!({"axt.DateTimeField": {"anchor": "INSTANT"}})),
                field("subject", "Subject", json!({"axt.StringField": {}})),
                field("notes", "Notes", json!({"axt.StringField": {"multiline": true}})),
                field("relations", "Relations", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let at = |day: i32| {
        record(vec![
            ("year", int(2026)),
            ("month", int(11)),
            ("day", int(day)),
            ("hour", int(8)),
            ("minute", int(30)),
            ("second", int(0)),
            ("millisecond", int(0)),
            ("zone", Value::Null),
            ("offset_seconds", Value::Null),
            ("instant_ms", Value::Null),
        ])
    };
    let measure = |value: f64,
                   day: i32,
                   subject: &str,
                   quantity: &str,
                   unit: &str,
                   notes: &str,
                   links: Vec<Value>| {
        record(vec![
            ("quantity", s(quantity)),
            ("value", Value::Double(value)),
            ("unit", s(unit)),
            ("measured_at", at(day)),
            ("subject", s(subject)),
            ("notes", s(notes)),
            ("relations", Value::Array(links)),
        ])
    };
    let mia = OutgoingRecord::new(
        mia_id,
        &pet_type,
        record(vec![
            ("name", s("Mia")),
            ("relations", Value::Array(Vec::new())),
        ]),
    );
    let records = vec![
        mia.clone(),
        // Linked to Mia.
        OutgoingRecord::new(
            first_id,
            &measured,
            measure(
                4200.0,
                1,
                "Mia",
                "Weight",
                "g",
                "",
                vec![relation(
                    "c3c3c3c3-0000-4000-8000-000000000002",
                    "axt.related",
                    mia_id,
                    None,
                )],
            ),
        ),
        // Named by its subject alone, with notes.
        OutgoingRecord::new(
            second_id,
            &measured,
            measure(
                4350.0,
                15,
                "Mia",
                "Weight",
                "g",
                "After the vet\nshe ate well",
                Vec::new(),
            ),
        ),
        // Another unit: a Tally of its own.
        OutgoingRecord::new(
            fever_id,
            &measured,
            measure(38.6, 15, "Mia", "Temperature", "Cel", "", Vec::new()),
        ),
        // A subject no Pet of the file is: a Note, as before.
        OutgoingRecord::new(
            tom_id,
            &measured,
            measure(5100.0, 15, "Tom", "Weight", "g", "", Vec::new()),
        ),
    ];
    let file = read(&ben, &app.write(0, &records)?)?;
    let first = file
        .records
        .iter()
        .find(|r| r.id == first_id)
        .and_then(|r| r.draft.as_ref())
        .and_then(|d| d.measure.clone())
        .ok_or("a measure")?;
    assert_eq!(first.quantity, "Weight");
    assert_eq!(first.unit, "g");
    assert_eq!(first.value, "4.2");
    assert_eq!(dart_iso(first.at), "2026-11-01T08:30:00.000Z");
    let all: Vec<String> = file.records.iter().map(|r| r.id.clone()).collect();
    let entry_of = |id: &str| format!("tallyEntry:{}", id.replace('-', ""));
    let made = ben.axt_take(&file, &all, None)?;
    // The Notes, then the entries: one for each record taken.
    let [mia_note, tom_note, entries @ ..] = made.as_slice() else {
        return Err("two Notes".into());
    };
    assert_eq!(
        entries.to_vec(),
        [first_id, second_id, fever_id].map(entry_of).to_vec()
    );
    let notes = Notes::new(&ben);
    let mia_text = notes.by_id(mia_note)?.ok_or("Mia")?.text;
    assert_eq!(mia_text.split('\n').next(), Some("🐾 Mia"));
    let parts = |id: &str| -> Made<Vec<String>> {
        Ok(Relations::new(&ben)
            .parts_of(id, &HashSet::new())?
            .into_iter()
            .map(|p| p.other.id)
            .collect::<Vec<_>>())
    };
    let [weights, fevers] = parts(mia_note)?.try_into().map_err(|_| "two parts")?;
    let (weights, fevers) = (&weights, &fevers);
    assert_eq!(notes.by_id(weights)?.ok_or("Weight")?.text, "Weight");
    let tallies = Tallies::new(&ben);
    let fields_of = |id: &str| -> Made<Vec<crate::tallies::TallyField>> {
        Ok(tallies.by_note(id)?.ok_or("a Tally")?.fields)
    };
    let [weight] = fields_of(weights)?.try_into().map_err(|_| "one field")?;
    assert_eq!(
        (weight.name.as_str(), weight.unit.as_str()),
        ("Weight", "g")
    );
    let [fever] = fields_of(fevers)?.try_into().map_err(|_| "one field")?;
    assert_eq!(
        (fever.name.as_str(), fever.unit.as_str()),
        ("Temperature", "°C")
    );
    let first_entry = tallies
        .entry_by_id(&entry_of(first_id))?
        .ok_or("an entry")?;
    assert_eq!(&first_entry.note_id, weights);
    assert_eq!(dart_iso(first_entry.at), "2026-11-01T08:30:00.000Z");
    assert_eq!(
        first_entry.values,
        BTreeMap::from([(weight.id.clone(), 4.2)])
    );
    let second_entry = tallies
        .entry_by_id(&entry_of(second_id))?
        .ok_or("an entry")?;
    assert_eq!(second_entry.line, "After the vet she ate well");
    let fever_entry = tallies
        .entry_by_id(&entry_of(fever_id))?
        .ok_or("an entry")?;
    assert_eq!(
        fever_entry.values,
        BTreeMap::from([(fever.id.clone(), 38.6)])
    );
    let everyone = crate::people::PersonFilter::default();
    assert_eq!(tallies.entries(weights, &everyone)?.len(), 2);
    // Tom's weight stays a Note of its own, a part of nothing.
    assert!(tallies.by_note(tom_note)?.is_none());
    assert!(Relations::new(&ben).held_by(tom_note)?.is_empty());
    assert!(tallies.entry_by_id(&entry_of(tom_id))?.is_none());
    // The same file again: the entries are what it holds, nothing new.
    let before = ben.all_entries()?.len();
    let again = read(&ben, &app.write(1, &records)?)?;
    let entered = again
        .records
        .iter()
        .find(|r| r.id == first_id)
        .ok_or("the first")?;
    assert_eq!(entered.kind, AxtRecordKind::Stale);
    assert_eq!(entered.note_id.as_deref(), Some(weights.as_str()));
    let again_ids: Vec<String> = again.records.iter().map(|r| r.id.clone()).collect();
    assert!(ben.axt_take(&again, &again_ids, None)?.is_empty());
    assert_eq!(ben.all_entries()?.len(), before);
    // A later weight joins her Tally of grams.
    let later = read(
        &ben,
        &app.write(
            2,
            &[
                mia,
                OutgoingRecord::new(
                    later_id,
                    &measured,
                    measure(4400.0, 22, "Mia", "Weight", "g", "", Vec::new()),
                ),
            ],
        )?,
    )?;
    let later_ids: Vec<String> = later.records.iter().map(|r| r.id.clone()).collect();
    assert_eq!(
        ben.axt_take(&later, &later_ids, None)?,
        [entry_of(later_id)]
    );
    assert_eq!(tallies.entries(weights, &everyone)?.len(), 3);
    let later_entry = tallies
        .entry_by_id(&entry_of(later_id))?
        .ok_or("an entry")?;
    assert_eq!(
        later_entry.values,
        BTreeMap::from([(weight.id.clone(), 4.4)])
    );
    assert_eq!(parts(mia_note)?, vec![weights.clone(), fevers.clone()]);
    Ok(())
}

/// AXT's `Measurement` with its time and notes, as cat(a)log sends it
/// and as the Dart test's `measuredType`.
pub(super) fn measured_type() -> Made<TypeDescription> {
    let field = |name: &str, label: &str, kind: Json| json!({"name": name, "doc": "A field.", "texts": {"label": label}, "kind": kind});
    Ok(TypeDescription::from_json(&json!({
        "name": "measurement",
        "doc": "A measurement.",
        "texts": {"label": "Measurement", "emoji": "📈"},
        "kind": {"axt.ObjectField": {
            "name": types::MEASUREMENT,
            "version": 1,
            "title": "quantity",
            "fields": [
                field("quantity", "Quantity", json!({"axt.StringField": {}})),
                field("value", "Value", json!({"axt.DoubleField": {}})),
                field("unit", "Unit", json!({"axt.UcumField": {}})),
                field("measured_at", "Measured at", json!({"axt.DateTimeField": {"anchor": "INSTANT"}})),
                field("subject", "Subject", json!({"axt.StringField": {}})),
                field("notes", "Notes", json!({"axt.StringField": {"multiline": true}})),
                field("relations", "Relations", json!({"axt.RelationField": {}})),
            ],
        }},
    }))
    .map_err(|e| e.to_string())?)
}

/// A floating time of 2026 at `hour`:30 on `day` of `month`, as the Dart
/// test's `floatingAt`.
pub(super) fn floating_at(day: i32, month: i32, hour: i32) -> Value {
    record(vec![
        ("year", int(2026)),
        ("month", int(month)),
        ("day", int(day)),
        ("hour", int(hour)),
        ("minute", int(30)),
        ("second", int(0)),
        ("millisecond", int(0)),
        ("zone", Value::Null),
        ("offset_seconds", Value::Null),
        ("instant_ms", Value::Null),
    ])
}

/// A Measurement of `value` in `unit`, named `quantity`, of Mia at `at`.
pub(super) fn measured(value: f64, quantity: &str, unit: &str, at: Value) -> Value {
    record(vec![
        ("quantity", s(quantity)),
        ("value", Value::Double(value)),
        ("unit", s(unit)),
        ("measured_at", at),
        ("subject", s("Mia")),
        ("notes", s("")),
        ("relations", Value::Array(Vec::new())),
    ])
}

#[test]
fn a_new_tally_is_filed_where_the_note_it_is_a_part_of_is() -> TestResult {
    let ben = device(2, "Ben")?;
    let mut app = App::new(150);
    let pet = TypeDescription::from_json(&json!({
        "name": "pet",
        "doc": "A pet.",
        "texts": {"label": "Pet"},
        "kind": {"axt.ObjectField": {
            "name": types::PET,
            "version": 1,
            "title": "name",
            "fields": [{"name": "name", "doc": "A field.", "texts": {"label": "Name"},
                        "kind": {"axt.StringField": {}}}],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let measured_type = measured_type()?;
    let (mia_id, leo_id) = (
        "2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d",
        "3b4c5d6e-7f8a-4b9c-8d0e-2f3a4b5c6d7e",
    );
    let mia = OutgoingRecord::new(mia_id, &pet, record(vec![("name", s("Mia"))]));
    let leo = OutgoingRecord::new(leo_id, &pet, record(vec![("name", s("Leo"))]));
    let first = read(&ben, &app.write(0, &[mia.clone(), leo.clone()])?)?;
    let made = ben.axt_take(&first, &[mia_id.to_string(), leo_id.to_string()], None)?;
    let [mia_note, leo_note] = made.as_slice() else {
        return Err("two Notes".into());
    };
    let pets = Places::new(&ben).add_area("Pets")?;
    Notes::new(&ben).file(mia_note, &pets.id)?;
    let with_name = |name: &str| {
        let mut value = measured(900.0, "Weight", "g", floating_at(1, 11, 8));
        if let Value::Record(fields) = &mut value {
            for (n, v) in fields.iter_mut() {
                if n == "subject" {
                    *v = s(name);
                }
            }
        }
        value
    };
    let later = read(
        &ben,
        &app.write(
            1,
            &[
                mia,
                leo,
                OutgoingRecord::new(
                    "4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f",
                    &measured_type,
                    with_name("Mia"),
                ),
                OutgoingRecord::new(
                    "5d6e7f8a-9b0c-4d1e-8f2a-4b5c6d7e8f9a",
                    &measured_type,
                    with_name("Leo"),
                ),
            ],
        )?,
    )?;
    let ids: Vec<String> = later.records.iter().map(|r| r.id.clone()).collect();
    ben.axt_take(&later, &ids, None)?;
    let none = HashSet::new();
    let [mia_tally] = Relations::new(&ben)
        .parts_of(mia_note, &none)?
        .try_into()
        .map_err(|_| "one part")?;
    assert_eq!(mia_tally.other.place.as_deref(), Some(pets.id.as_str()));
    assert!(!mia_tally.other.is_unsorted());
    let [leo_tally] = Relations::new(&ben)
        .parts_of(leo_note, &none)?
        .try_into()
        .map_err(|_| "one part")?;
    assert_eq!(leo_tally.other.place, None);
    assert!(leo_tally.other.is_unsorted());
    let fields = Tallies::new(&ben)
        .by_note(&leo_tally.other.id)?
        .ok_or("a Tally")?
        .fields;
    assert_eq!(fields.len(), 1);
    Ok(())
}

#[test]
fn a_measurements_entry_counts_at_its_time_on_this_devices_wall_clock() -> TestResult {
    // Central European time: summer time until 01:00 UTC on 25 October.
    let switch = DateTime::parse_from_rfc3339("2026-10-25T01:00:00Z")?.with_timezone(&Utc);
    let berlin = move |at: DateTime<Utc>| {
        let hours = if at < switch { 2 } else { 1 };
        (at + chrono::TimeDelta::hours(hours)).naive_utc()
    };
    let ben = device(2, "Ben")?;
    let mut app = App::new(150);
    let measured_type = measured_type()?;
    let zoned = record(vec![
        ("year", int(2026)),
        ("month", int(12)),
        ("day", int(3)),
        ("hour", int(10)),
        ("minute", int(30)),
        ("second", int(0)),
        ("millisecond", int(0)),
        ("zone", s("Europe/Berlin")),
        ("offset_seconds", int(3600)),
        ("instant_ms", Value::Long(1_796_290_200_000)),
    ]);
    let values = [
        measured(4200.0, "Weight", "g", floating_at(24, 10, 8)),
        measured(4200.0, "Weight", "g", floating_at(25, 10, 8)),
        measured(4200.0, "Weight", "g", floating_at(25, 10, 0)),
        measured(3.0, "Treats", "1", floating_at(1, 11, 8)),
        measured(38.6, "Weight", "Cel", zoned),
        measured(2e12, "Weight", "g", floating_at(1, 11, 8)),
    ];
    let records: Vec<OutgoingRecord> = values
        .into_iter()
        .enumerate()
        .map(|(i, v)| {
            OutgoingRecord::new(
                format!("1a1a1a1a-0000-4000-8000-00000000000{}", i + 1),
                &measured_type,
                v,
            )
        })
        .collect();
    let file = ben
        .axt_read(&app.write(0, &records)?, &berlin)?
        .map_err(|_| "no AXT file")?;
    let measures: Vec<Option<AxtMeasureDraft>> = file
        .records
        .iter()
        .map(|r| r.draft.as_ref().and_then(|d| d.measure.clone()))
        .collect();
    let [summer, winter, early, treats, zoned, huge] =
        measures.try_into().map_err(|_| "six records")?;
    let at = |m: &Option<AxtMeasureDraft>| m.as_ref().map(|m| dart_iso(m.at));
    assert_eq!(at(&summer).as_deref(), Some("2026-10-24T06:30:00.000Z"));
    assert_eq!(at(&winter).as_deref(), Some("2026-10-25T07:30:00.000Z"));
    assert_eq!(at(&early).as_deref(), Some("2026-10-24T22:30:00.000Z"));
    let treats = treats.ok_or("treats")?;
    assert_eq!(
        (
            treats.quantity.as_str(),
            treats.unit.as_str(),
            treats.value.as_str()
        ),
        ("Treats", "", "3")
    );
    assert_eq!(at(&zoned).as_deref(), Some("2026-12-03T09:30:00.000Z"));
    let zoned = zoned.ok_or("zoned")?;
    assert_eq!((zoned.unit.as_str(), zoned.value.as_str()), ("°C", "38.6"));
    // NaN and infinities are left out: the Dart library does not read
    // them.
    assert_eq!(huge, None);
    Ok(())
}

#[test]
fn a_measurement_taken_as_a_note_before_stays_that_note_when_its_pet_comes_later() -> TestResult {
    let ben = device(2, "Ben")?;
    let mut app = App::new(150);
    let mia_id = "2a3b4c5d-6e7f-4a8b-9c0d-1e2f3a4b5c6d";
    let weight_id = "4c5d6e7f-8a9b-4c0d-9e1f-3a4b5c6d7e8f";
    let pet_type = TypeDescription::from_json(&json!({
        "name": "pet",
        "doc": "A pet.",
        "texts": {"label": "Pet"},
        "kind": {"axt.ObjectField": {
            "name": types::PET,
            "version": 1,
            "title": "name",
            "fields": [{"name": "name", "doc": "A field.", "texts": {"label": "Name"},
                        "kind": {"axt.StringField": {}}}],
        }},
    }))
    .map_err(|e| e.to_string())?;
    let measured_type = measured_type()?;
    let records = [
        OutgoingRecord::new(mia_id, &pet_type, record(vec![("name", s("Mia"))])),
        OutgoingRecord::new(
            weight_id,
            &measured_type,
            measured(4200.0, "Weight", "g", floating_at(1, 11, 8)),
        ),
    ];
    // The weight alone, its Pet unticked: a Note, as it links to none.
    let file = read(&ben, &app.write(0, &records)?)?;
    let made = ben.axt_take(&file, &[weight_id.to_string()], None)?;
    let [weight_note] = made.as_slice() else {
        return Err("one Note".into());
    };
    let text = Notes::new(&ben).by_id(weight_note)?.ok_or("a Note")?.text;
    assert_eq!(text.split('\n').next(), Some("📈 Weight"));
    // The whole file later: the Pet comes, the weight stays that Note.
    let again = read(&ben, &app.write(1, &records)?)?;
    let last = again.records.last().ok_or("records")?;
    assert_eq!(last.kind, AxtRecordKind::Stale);
    assert_eq!(last.note_id.as_deref(), Some(weight_note.as_str()));
    let ids: Vec<String> = again.records.iter().map(|r| r.id.clone()).collect();
    let made = ben.axt_take(&again, &ids, None)?;
    let [mia_note] = made.as_slice() else {
        return Err("one Note".into());
    };
    let tallies = Tallies::new(&ben);
    assert!(tallies.all()?.is_empty());
    let entry = format!("tallyEntry:{}", weight_id.replace('-', ""));
    assert!(tallies.entry_by_id(&entry)?.is_none());
    assert!(
        Relations::new(&ben)
            .parts_of(mia_note, &HashSet::new())?
            .is_empty()
    );
    Ok(())
}

#[test]
fn a_relation_to_a_record_another_persons_device_says_a_note_came_from_is_left_out() -> TestResult {
    let ben = device(2, "Ben")?;
    let visit_type = visit_type()?;
    let mut app = App::new(150);
    let memo_id = "9d0e1f2a-3b4c-4d5e-9f6a-7b8c9d0e1f2a";
    let visit_id = "6a7b8c9d-0e1f-4a2b-8c3d-4e5f6a7b8c9d";
    // As a modified app in a Shared Area would: Cy's Device writes that
    // a Note of Ben's came from the record the visit names.
    let own = Notes::new(&ben).capture("Milk", None, None)?.id;
    let cy = device(3, "Cy")?;
    let forged = AxtFrom {
        sender: hex::encode(app.key()),
        id: memo_id.into(),
        type_name: types::NOTE.into(),
        version: 1,
    }
    .encode();
    ben.insert(&cy.append(&own, keys::FROM, Some(&forged), None)?.wire())?;
    let links = vec![relation(
        "a1a1a1a1-0000-4000-8000-000000000001",
        "axt.related",
        memo_id,
        None,
    )];
    let file = read(
        &ben,
        &app.write(
            0,
            &[OutgoingRecord::new(visit_id, &visit_type, visit("Vet visit", links)).with_links()],
        )?,
    )?;
    assert_eq!(
        file.records[0]
            .draft
            .as_ref()
            .ok_or("a draft")?
            .relations
            .len(),
        1
    );
    let made = ben.axt_take(&file, &[visit_id.to_string()], None)?;
    let visit_note = made.first().ok_or("a Note")?;
    assert!(Relations::new(&ben).held_by(visit_note)?.is_empty());
    Ok(())
}
