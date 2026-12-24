//! Persons (obf-1241, ADR 0075) as the Dart core's `person_notes.dart`
//! reads and writes them: a kind of Note (ADR 0038) that keeps a
//! person's names, birthday, phone numbers, email and postal addresses,
//! company, role, website and picture, as AXT's `Person` holds them. Its
//! kind lies in the Note's `kind` as a Login's does, `person:<making
//! id>`, and its fields on the entity of its Note, each by latest wins
//! on its own. Its display name is the Note's Name and its notes the
//! Note's Description. Every write appends the same entries, in the same
//! order and read from the clock as often, as the Dart core's.

use chrono::Datelike;
use serde_json::{Map, Value, json};

use crate::checklists::{keys as checklist_keys, parse_list_kind, split_lines};
use crate::entry::dart_iso;
use crate::note_kinds::NoteKind;
use crate::notes::{Notes, keys as note_keys};
use crate::places::{Area, Places};
use crate::routines::{Routine, Routines, keys as routine_keys};
use crate::schedule::{ClockTime, Day, Frequency, Recurrence, Schedule};
use crate::sessions::Sessions;
use crate::store::{Fields, Store};
use crate::tallies::Tallies;
use crate::text_format;
use crate::{Error, Result};

/// The schedule of the Routine of `birthday` (obf-1243): every year
/// from its day in `year`, all day unless `times` are given; 29 February
/// on 28 February, so it rings every year, a day early in a leap year.
pub fn birthday_schedule(birthday: Birthday, year: i32, times: &[ClockTime]) -> Result<Schedule> {
    let leap_day = birthday.month == 2 && birthday.day == 29;
    let day = if leap_day { 28 } else { birthday.day };
    let start = Day::new(i64::from(year), i64::from(birthday.month), i64::from(day));
    Schedule::new(start, times, Some(Recurrence::every(Frequency::Yearly, 1)))
        .ok_or_else(|| Error::Invalid(format!("no schedule for the birthday {}", birthday.value())))
}

/// Field keys of a Person, on the entity of its Note.
pub mod keys {
    /// The kind's name in the Note's `kind`
    /// ([`crate::checklists::keys::KIND`]).
    pub const PERSON: &str = "person";

    /// The value of the Note's `kind` for a Person of the making `making`.
    pub fn kind_of(making: &str) -> String {
        format!("{PERSON}:{making}")
    }

    /// Titles before the name, such as "Dr."; null for none.
    pub const PREFIX: &str = "person:prefix";
    /// The given name; null for none.
    pub const GIVEN_NAME: &str = "person:given_name";
    /// Further given names; null for none.
    pub const MIDDLE_NAME: &str = "person:middle_name";
    /// The family name; null for none.
    pub const FAMILY_NAME: &str = "person:family_name";
    /// Additions after the name, such as "Jr."; null for none.
    pub const SUFFIX: &str = "person:suffix";
    /// The birthday, `YYYY-MM-DD`, or `--MM-DD` without its year
    /// ([`super::Birthday`]); null for none.
    pub const BIRTHDAY: &str = "person:birthday";
    /// The phone numbers, JSON ([`super::PersonPhone`]); null for none.
    pub const PHONES: &str = "person:phones";
    /// The email addresses, JSON ([`super::PersonEmail`]); null for none.
    pub const EMAILS: &str = "person:emails";
    /// The postal addresses, JSON ([`super::PersonAddress`]); null for
    /// none.
    pub const ADDRESSES: &str = "person:addresses";
    /// The company the person works for; null for none.
    pub const COMPANY: &str = "person:company";
    /// The person's role or job there; null for none.
    pub const ROLE: &str = "person:role";
    /// The person's web address; null for none.
    pub const WEBSITE: &str = "person:website";
    /// The hash of the Note's photo that is its picture; null for its
    /// first photo.
    pub const PHOTO: &str = "person:photo";

    /// The fields of one line [`super::PersonNotes::set_text`] sets.
    pub const LINES: [&str; 8] = [
        PREFIX,
        GIVEN_NAME,
        MIDDLE_NAME,
        FAMILY_NAME,
        SUFFIX,
        COMPANY,
        ROLE,
        WEBSITE,
    ];

    /// Every field of a Person.
    pub const ALL: [&str; 13] = [
        PREFIX,
        GIVEN_NAME,
        MIDDLE_NAME,
        FAMILY_NAME,
        SUFFIX,
        BIRTHDAY,
        PHONES,
        EMAILS,
        ADDRESSES,
        COMPANY,
        ROLE,
        WEBSITE,
        PHOTO,
    ];
}

/// A birthday as far as it is known (obf-1241): its day and month, and
/// its year when known, as AXT's `Date` of a birthday holds it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Birthday {
    /// 1 to 9999, or `None` when not known.
    pub year: Option<i32>,
    /// 1 (January) to 12.
    pub month: u32,
    /// 1 to the days of the month, of a leap year without a year.
    pub day: u32,
}

impl Birthday {
    /// The birthday `value` holds, `YYYY-MM-DD` or `--MM-DD`, of a day
    /// there is; `None` for none.
    pub fn parse(value: Option<&str>) -> Option<Birthday> {
        let value = value?;
        let digits = |s: &str| s.bytes().all(|b| b.is_ascii_digit());
        let (year, rest) = if let Some(rest) = value.strip_prefix("--") {
            (None, rest)
        } else {
            let head = value.get(..4)?;
            let rest = value.get(4..)?.strip_prefix('-')?;
            if !digits(head) {
                return None;
            }
            (Some(head.parse::<i32>().ok()?), rest)
        };
        let (month, day) = rest.split_once('-')?;
        if month.len() != 2 || day.len() != 2 || !digits(month) || !digits(day) {
            return None;
        }
        let birthday = Birthday {
            year,
            month: month.parse().ok()?,
            day: day.parse().ok()?,
        };
        birthday.is_valid().then_some(birthday)
    }

    /// Whether it is a day there is: a year of 1 to 9999, a month of 1 to
    /// 12 and a day of that month, of a leap year without a year.
    pub fn is_valid(&self) -> bool {
        if let Some(y) = self.year
            && !(1..=9999).contains(&y)
        {
            return false;
        }
        (1..=12).contains(&self.month)
            && self.day >= 1
            && self.day <= days_in(self.month, self.year)
    }

    /// The value of [`keys::BIRTHDAY`]: `YYYY-MM-DD`, or `--MM-DD`.
    pub fn value(&self) -> String {
        let head = match self.year {
            Some(y) => format!("{y:04}"),
            None => "-".to_string(),
        };
        format!("{head}-{:02}-{:02}", self.month, self.day)
    }
}

fn days_in(month: u32, year: Option<i32>) -> u32 {
    match month {
        2 => {
            let leap = |y: i32| y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
            if year.is_none_or(leap) { 29 } else { 28 }
        }
        4 | 6 | 9 | 11 => 30,
        _ => 31,
    }
}

/// A phone number of a Person, as AXT's `PersonPhone`: what it is for
/// and the number as typed.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonPhone {
    pub label: String,
    pub number: String,
}

impl PersonPhone {
    pub fn to_json(&self) -> Value {
        json!({"label": self.label, "number": self.number})
    }
}

/// An email address of a Person, as AXT's `PersonEmail`.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonEmail {
    pub label: String,
    pub address: String,
}

impl PersonEmail {
    pub fn to_json(&self) -> Value {
        json!({"address": self.address, "label": self.label})
    }
}

/// A postal address of a Person, as AXT's `PersonAddress`: each part
/// empty when not given, the street of one or more lines.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonAddress {
    pub label: String,
    pub street: String,
    pub postal_code: String,
    pub locality: String,
    pub region: String,
    pub country: String,
}

impl PersonAddress {
    /// Whether it holds no part but maybe a label.
    pub fn is_empty(&self) -> bool {
        self.street.is_empty()
            && self.postal_code.is_empty()
            && self.locality.is_empty()
            && self.region.is_empty()
            && self.country.is_empty()
    }

    pub fn to_json(&self) -> Value {
        json!({
            "country": self.country,
            "label": self.label,
            "locality": self.locality,
            "postal_code": self.postal_code,
            "region": self.region,
            "street": self.street,
        })
    }
}

/// A Person as its Note holds it (obf-1241): its display name and notes
/// are the Note's text ([`crate::note_kinds::name`],
/// [`crate::note_kinds::description`]).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonNote {
    /// The Note that is the Person.
    pub note_id: String,
    pub prefix: Option<String>,
    pub given_name: Option<String>,
    pub middle_name: Option<String>,
    pub family_name: Option<String>,
    pub suffix: Option<String>,
    /// `None` for none, and for a value that is no birthday.
    pub birthday: Option<Birthday>,
    pub phones: Vec<PersonPhone>,
    pub emails: Vec<PersonEmail>,
    pub addresses: Vec<PersonAddress>,
    pub company: Option<String>,
    pub role: Option<String>,
    pub website: Option<String>,
    /// The hash of its picture: the photo [`keys::PHOTO`] names while the
    /// Note holds it, else the Note's first photo; `None` for none.
    pub photo: Option<String>,
}

impl PersonNote {
    /// The texts Search finds it by beside its Name and Description: its
    /// names, company, email addresses and phone numbers.
    pub fn search_texts(&self) -> Vec<String> {
        let mut out: Vec<String> = [
            &self.prefix,
            &self.given_name,
            &self.middle_name,
            &self.family_name,
            &self.suffix,
            &self.company,
        ]
        .into_iter()
        .flatten()
        .cloned()
        .collect();
        out.extend(self.emails.iter().map(|e| e.address.clone()));
        out.extend(self.phones.iter().map(|p| p.number.clone()));
        out
    }
}

/// What of a Person only a Backup's Notes taken back and a Legacy
/// space's Area taken over bring (obf-1382, obf-1390, ADR 0092), as the
/// Dart core's `PersonWhole`: whether it is a Person, and its fields as
/// they lie on its Note, those of a Note that was a Person once and lie
/// there unseen too. It lies in a Pack read here alone: no Pack's file
/// writes or reads it, so a Pack handed to others still carries a Person
/// as a Plain Note of its text, its contact details home.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PersonWhole {
    /// Whether the Note is a Person; `false` for one of another kind now
    /// that was a Person once, whose fields lie on it unseen (obf-1390).
    pub is_person: bool,
    /// Its fields that hold a value, by their keys in the order of
    /// [`keys::ALL`], each as it is stored.
    pub fields: Vec<(String, String)>,
}

impl PersonWhole {
    /// What of a Person the Note `note_id` of `store` holds, a Person
    /// when `is_person`: its fields as they lie there. `None` for a Note
    /// that is no Person and holds no field of one.
    pub fn of(store: &Store, note_id: &str, is_person: bool) -> Result<Option<PersonWhole>> {
        let held = store.current_fields(note_id)?;
        let fields: Vec<(String, String)> = keys::ALL
            .iter()
            .filter_map(|key| held.get(key).map(|v| (key.to_string(), v.to_string())))
            .collect();
        Ok((is_person || !fields.is_empty()).then_some(PersonWhole { is_person, fields }))
    }

    /// Makes the new Note `note_id` a Person of a new making, where it is
    /// one, and writes its fields as they were, in the order of
    /// [`keys::ALL`]; its picture only where the Note holds its photo,
    /// written before. Not spawned, as a Login a Pack brings: the Note is
    /// filed already. A Note that is no Person keeps them unseen, to come
    /// back when it is made one (obf-1390). Its birthday writes no
    /// Routine, as on a Device that hears of it by sync: its birthday
    /// Routine comes as the Note's other Routines do, with the mark that
    /// ties it to the birthday (obf-1390, ADR 0076).
    pub fn write_to(&self, store: &Store, note_id: &str) -> Result<()> {
        if self.is_person {
            let kind = keys::kind_of(&store.new_id()?);
            store.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
        }
        for (key, value) in &self.fields {
            if key == keys::PHOTO && store.current(note_id, &note_keys::photo(value))?.is_none() {
                continue;
            }
            store.append(note_id, key, Some(value), None)?;
        }
        Ok(())
    }
}

/// The Person `note_id` of the current `fields`, whose Note holds the
/// photos `photos`.
pub fn read(note_id: &str, fields: &Fields, photos: &[String]) -> PersonNote {
    let text = |key: &str| fields.get(key).map(str::to_string);
    let picked = fields.get(keys::PHOTO);
    PersonNote {
        note_id: note_id.to_string(),
        prefix: text(keys::PREFIX),
        given_name: text(keys::GIVEN_NAME),
        middle_name: text(keys::MIDDLE_NAME),
        family_name: text(keys::FAMILY_NAME),
        suffix: text(keys::SUFFIX),
        birthday: Birthday::parse(fields.get(keys::BIRTHDAY)),
        phones: phones_of(fields.get(keys::PHONES)),
        emails: emails_of(fields.get(keys::EMAILS)),
        addresses: addresses_of(fields.get(keys::ADDRESSES)),
        company: text(keys::COMPANY),
        role: text(keys::ROLE),
        website: text(keys::WEBSITE),
        photo: match picked {
            Some(hash) if photos.iter().any(|p| p == hash) => Some(hash.to_string()),
            _ => photos.first().cloned(),
        },
    }
}

/// The texts Search finds the Note of `fields` by while it is a Person
/// ([`PersonNote::search_texts`]); none for any other Note.
pub fn search_texts_of(fields: &Fields) -> Vec<String> {
    if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list) == Some(keys::PERSON)
    {
        read("", fields, &[]).search_texts()
    } else {
        Vec::new()
    }
}

/// The objects of the JSON list `value`; none for a value that is no
/// list.
fn objects(value: Option<&str>) -> Vec<Map<String, Value>> {
    let Some(Ok(Value::Array(items))) = value.map(serde_json::from_str::<Value>) else {
        return Vec::new();
    };
    items
        .into_iter()
        .filter_map(|item| match item {
            Value::Object(o) => Some(o),
            _ => None,
        })
        .collect()
}

fn text_in(o: &Map<String, Value>, key: &str) -> String {
    o.get(key)
        .and_then(Value::as_str)
        .unwrap_or_default()
        .to_string()
}

/// The phone numbers a value of [`keys::PHONES`] holds: each object of
/// its list with a number, its texts as they are, others left out.
pub fn phones_of(value: Option<&str>) -> Vec<PersonPhone> {
    objects(value)
        .iter()
        .map(|o| PersonPhone {
            label: text_in(o, "label"),
            number: text_in(o, "number"),
        })
        .filter(|p| !p.number.is_empty())
        .collect()
}

/// The email addresses a value of [`keys::EMAILS`] holds, as
/// [`phones_of`] reads phones.
pub fn emails_of(value: Option<&str>) -> Vec<PersonEmail> {
    objects(value)
        .iter()
        .map(|o| PersonEmail {
            label: text_in(o, "label"),
            address: text_in(o, "address"),
        })
        .filter(|e| !e.address.is_empty())
        .collect()
}

/// The postal addresses a value of [`keys::ADDRESSES`] holds: each
/// object of its list with a part, a part that is no text empty.
pub fn addresses_of(value: Option<&str>) -> Vec<PersonAddress> {
    objects(value)
        .iter()
        .map(|o| PersonAddress {
            label: text_in(o, "label"),
            street: text_in(o, "street"),
            postal_code: text_in(o, "postal_code"),
            locality: text_in(o, "locality"),
            region: text_in(o, "region"),
            country: text_in(o, "country"),
        })
        .filter(|a| !a.is_empty())
        .collect()
}

/// `items` as a field holds them, JSON; `None` for none.
fn as_json(items: Vec<Value>) -> Option<String> {
    (!items.is_empty()).then(|| Value::Array(items).to_string())
}

/// `value` as a field of one line holds it: trimmed, `None` when empty;
/// a value of more than one line is refused.
pub fn one_line(value: Option<&str>) -> Result<Option<String>> {
    let Some(value) = value else {
        return Ok(None);
    };
    if value.contains(['\n', '\r']) {
        return Err(Error::Invalid("more than one line".into()));
    }
    let kept = value.trim();
    Ok((!kept.is_empty()).then(|| kept.to_string()))
}

/// The street `street` as an address holds it: its lines each trimmed,
/// those empty left out, joined by LF.
pub fn street_of(street: &str) -> String {
    split_lines(street)
        .iter()
        .map(|line| line.trim())
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

/// The icon of the Area for people.
pub const PEOPLE_ICON: &str = "meetings";

/// Making Persons of Plain Notes and back, reading and setting their
/// fields (obf-1241, ADR 0075). A Person's fields are changed as its
/// Note is: by its author, or by a Manager of its Area (ADR 0013).
pub struct PersonNotes<'a> {
    store: &'a Store,
}

impl<'a> PersonNotes<'a> {
    pub fn new(store: &'a Store) -> PersonNotes<'a> {
        PersonNotes { store }
    }

    /// Whether the Note `note_id` is a Person.
    pub fn is_person(&self, note_id: &str) -> Result<bool> {
        Ok(NoteKind::of(self.store, note_id)? == NoteKind::Person)
    }

    /// The Person the Note `note_id` is, trashed or not; `None` when it
    /// is none.
    pub fn by_note(&self, note_id: &str) -> Result<Option<PersonNote>> {
        if !self.is_person(note_id)? {
            return Ok(None);
        }
        let photos = Notes::new(self.store)
            .by_id(note_id)?
            .map(|n| n.photos)
            .unwrap_or_default();
        Ok(Some(read(
            note_id,
            &self.store.current_fields(note_id)?,
            &photos,
        )))
    }

    /// Whether this Device may make the Note `note_id` a Person: a Note in
    /// the lists, of a text known here and not code, neither a Tally, a
    /// Session nor a list, Login or Person already, which it may change.
    pub fn may_make(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && note.text_editable
            && note.text_format != text_format::CODE
            && parse_list_kind(
                self.store
                    .current(note_id, checklist_keys::KIND)?
                    .as_deref(),
            )
            .is_none()
            && !Tallies::new(self.store).is_tally(note_id)?
            && !Sessions::new(self.store).is_session_note(note_id)?
            && self.store.may_change(note_id)?)
    }

    /// Makes the Plain Note `note_id` a Person: its text stays, its first
    /// line the display name and the rest its notes. The fields it held
    /// as a Person before come back with it. Takes it out of Unsorted, as
    /// a list does.
    pub fn make(&self, note_id: &str) -> Result<()> {
        let note = Notes::new(self.store).by_id(note_id)?;
        let refused = || Error::Invalid(format!("{note_id} may not be made a Person here"));
        let Some(note) = note else {
            return Err(refused());
        };
        if !self.may_make(note_id)? {
            return Err(refused());
        }
        self.store.batch(|| {
            let s = self.store;
            let kind = keys::kind_of(&s.new_id()?);
            s.append(note_id, checklist_keys::KIND, Some(&kind), None)?;
            if !note.spawned {
                let at = dart_iso(s.now());
                s.append(note_id, note_keys::SPAWNED, Some(&at), None)?;
            }
            Ok(())
        })
    }

    /// Makes a new Person named `name` in `place`, or in none
    /// (obf-1244): a Note of the name made a Person at once, as "Met
    /// with …" makes one; returns its id. Refused for a name without
    /// words.
    pub fn add(&self, name: &str, place: Option<&str>) -> Result<String> {
        let who = name.trim();
        if who.is_empty() {
            return Err(Error::Invalid("a Person's name must not be empty".into()));
        }
        self.store.batch(|| {
            let id = Notes::new(self.store).capture(who, place, None)?.id;
            self.make(&id)?;
            Ok(id)
        })
    }

    /// Whether this Device may change the Person `note_id`: its fields,
    /// and back to a Plain Note. A Person in the lists, of a text known
    /// here, which it may change.
    pub fn may_change(&self, note_id: &str) -> Result<bool> {
        let Some(note) = Notes::new(self.store).by_id(note_id)? else {
            return Ok(false);
        };
        Ok(!note.is_trashed()
            && !note.is_merged()
            && note.text_editable
            && self.is_person(note_id)?
            && self.store.may_change(note_id)?)
    }

    /// Turns the Person `note_id` back into a Plain Note of its text. Its
    /// fields stay on the Note unseen and come back when it is a Person
    /// again.
    pub fn to_plain(&self, note_id: &str) -> Result<()> {
        self.require_changeable(note_id)?;
        self.store
            .append(note_id, checklist_keys::KIND, None, None)?;
        Ok(())
    }

    /// Sets the field `field` of one line ([`keys::LINES`]) of the Person
    /// `note_id`, trimmed; empty or `None` for none. Nothing is written
    /// when it is the same.
    pub fn set_text(&self, note_id: &str, field: &str, value: Option<&str>) -> Result<()> {
        if !keys::LINES.contains(&field) {
            return Err(Error::Invalid(format!("no field of one line: {field}")));
        }
        self.set(note_id, field, one_line(value)?)
    }

    /// Sets the birthday of the Person `note_id`; `None` for none. Its
    /// Routine follows it in the same batch (obf-1243, ADR 0076): a new
    /// birthday moves the Person's birthday Routines not in the trash, or
    /// makes one when there is none; none trashes them. The same birthday
    /// again writes nothing, so a birthday Routine the user deleted stays
    /// deleted until the birthday changes. Only where this Device may
    /// change the Routines of the Note's Area (ADR 0013), and only here,
    /// where the birthday is written: a Device that hears of it by sync
    /// makes none.
    pub fn set_birthday(&self, note_id: &str, birthday: Option<Birthday>) -> Result<()> {
        if let Some(b) = birthday
            && !b.is_valid()
        {
            return Err(Error::Invalid(format!("no such day: {}", b.value())));
        }
        self.require_changeable(note_id)?;
        let value = birthday.map(|b| b.value());
        if self.store.current(note_id, keys::BIRTHDAY)?.as_deref() == value.as_deref() {
            return Ok(());
        }
        self.store.batch(|| {
            self.store
                .append(note_id, keys::BIRTHDAY, value.as_deref(), None)?;
            self.follow_birthday(note_id, birthday)
        })
    }

    /// The birthday Routines of the Note `note_id` that are not in the
    /// trash (obf-1243): those of it holding
    /// [`routine_keys::BIRTHDAY`], by id.
    pub fn birthday_routines(&self, note_id: &str) -> Result<Vec<Routine>> {
        let routines = Routines::new(self.store);
        let all = self
            .store
            .current_fields_of_type(routine_keys::TYPE_ROUTINE)?;
        let mut ids: Vec<&String> = all
            .iter()
            .filter(|(_, fields)| {
                fields.get(routine_keys::NOTE) == Some(note_id)
                    && fields.get(routine_keys::BIRTHDAY).is_some()
                    && fields.get(routine_keys::TRASHED).is_none()
            })
            .map(|(id, _)| id)
            .collect();
        ids.sort();
        let mut out = Vec::new();
        for id in ids {
            if let Some(routine) = routines.by_id(id)? {
                out.push(routine);
            }
        }
        Ok(out)
    }

    /// Makes, moves or trashes the birthday Routine of the Person
    /// `note_id` for its new `birthday` ([`PersonNotes::set_birthday`]):
    /// moved, a Routine keeps its times of day.
    fn follow_birthday(&self, note_id: &str, birthday: Option<Birthday>) -> Result<()> {
        let store = self.store;
        if !store.may_manage(store.area_of(note_id)?.as_deref())? {
            return Ok(());
        }
        let routines = Routines::new(store);
        let live = self.birthday_routines(note_id)?;
        let Some(birthday) = birthday else {
            for routine in &live {
                routines.trash(&routine.id)?;
            }
            return Ok(());
        };
        let year = store.now().year();
        let value = birthday.value();
        if live.is_empty() {
            let schedule = birthday_schedule(birthday, year, &[])?;
            routines.spawn_with(note_id, &schedule, |id| {
                store
                    .append(id, routine_keys::BIRTHDAY, Some(&value), None)
                    .map(drop)
            })?;
            return Ok(());
        }
        for routine in &live {
            let schedule = birthday_schedule(birthday, year, &routine.schedule.times)?;
            routines.reschedule(&routine.id, &schedule)?;
            if store
                .current(&routine.id, routine_keys::BIRTHDAY)?
                .as_deref()
                != Some(&value)
            {
                store.append(&routine.id, routine_keys::BIRTHDAY, Some(&value), None)?;
            }
        }
        Ok(())
    }

    /// Sets the phone numbers of the Person `note_id` in their order: each
    /// label and number trimmed, those without a number and those twice
    /// left out.
    pub fn set_phones(&self, note_id: &str, phones: &[PersonPhone]) -> Result<()> {
        let mut kept: Vec<PersonPhone> = Vec::new();
        for p in phones {
            let phone = PersonPhone {
                label: one_line(Some(&p.label))?.unwrap_or_default(),
                number: one_line(Some(&p.number))?.unwrap_or_default(),
            };
            if !phone.number.is_empty() && !kept.contains(&phone) {
                kept.push(phone);
            }
        }
        let value = as_json(kept.iter().map(PersonPhone::to_json).collect());
        self.set(note_id, keys::PHONES, value)
    }

    /// Sets the email addresses of the Person `note_id` in their order:
    /// each label and address trimmed, those without an address and those
    /// twice left out.
    pub fn set_emails(&self, note_id: &str, emails: &[PersonEmail]) -> Result<()> {
        let mut kept: Vec<PersonEmail> = Vec::new();
        for e in emails {
            let email = PersonEmail {
                label: one_line(Some(&e.label))?.unwrap_or_default(),
                address: one_line(Some(&e.address))?.unwrap_or_default(),
            };
            if !email.address.is_empty() && !kept.contains(&email) {
                kept.push(email);
            }
        }
        let value = as_json(kept.iter().map(PersonEmail::to_json).collect());
        self.set(note_id, keys::EMAILS, value)
    }

    /// Sets the postal addresses of the Person `note_id` in their order:
    /// each part trimmed, the street's lines each trimmed without empty
    /// ones, those without any part and those twice left out.
    pub fn set_addresses(&self, note_id: &str, addresses: &[PersonAddress]) -> Result<()> {
        let mut kept: Vec<PersonAddress> = Vec::new();
        for a in addresses {
            let part = |v: &str| -> Result<String> { Ok(one_line(Some(v))?.unwrap_or_default()) };
            let address = PersonAddress {
                label: part(&a.label)?,
                street: street_of(&a.street),
                postal_code: part(&a.postal_code)?,
                locality: part(&a.locality)?,
                region: part(&a.region)?,
                country: part(&a.country)?,
            };
            if !address.is_empty() && !kept.contains(&address) {
                kept.push(address);
            }
        }
        let value = as_json(kept.iter().map(PersonAddress::to_json).collect());
        self.set(note_id, keys::ADDRESSES, value)
    }

    /// Makes the photo `hash` of the Note the picture of the Person
    /// `note_id`; `None` for its first photo. Refused for a photo the
    /// Note does not hold.
    pub fn set_photo(&self, note_id: &str, hash: Option<&str>) -> Result<()> {
        if let Some(hash) = hash {
            let holds = Notes::new(self.store)
                .by_id(note_id)?
                .is_some_and(|n| n.photos.iter().any(|p| p == hash));
            if !holds {
                return Err(Error::Invalid(format!("no photo of the Note: {hash}")));
            }
        }
        self.set(note_id, keys::PHOTO, hash.map(str::to_string))
    }

    /// Whether to offer the Area "People" for the Person `note_id` made
    /// just now (obf-1241): it is the only Person in the lists.
    pub fn offers_people_area(&self, note_id: &str) -> Result<bool> {
        if !self.is_person(note_id)? {
            return Ok(false);
        }
        let mut persons: usize = 0;
        for (id, fields) in self.store.current_fields_of_type(note_keys::TYPE_NOTE)? {
            if fields.get(note_keys::TRASHED).is_some() || fields.get(note_keys::MERGED).is_some() {
                continue;
            }
            if parse_list_kind(fields.get(checklist_keys::KIND)).map(|(list, _)| list)
                != Some(keys::PERSON)
            {
                continue;
            }
            persons = persons.saturating_add(1);
            if id != note_id || persons > 1 {
                return Ok(false);
            }
        }
        Ok(persons == 1)
    }

    /// Makes the Area `name` for people (obf-1241), or the first free
    /// name after it ([`Places::free_area_name`]), with the icon
    /// [`PEOPLE_ICON`], the Person `note_id` filed into it when one is
    /// given, all at once.
    pub fn make_people_area(&self, name: &str, note_id: Option<&str>) -> Result<Area> {
        let places = Places::new(self.store);
        let area = self.store.batch(|| {
            let area = places.add_area(&places.free_area_name(name)?)?;
            places.set_icon(&area.id, Some(PEOPLE_ICON))?;
            if let Some(note_id) = note_id {
                Notes::new(self.store).file(note_id, &area.id)?;
            }
            Ok(area)
        })?;
        Ok(places.area_by_id(&area.id)?.unwrap_or(area))
    }

    fn require_changeable(&self, note_id: &str) -> Result<()> {
        if !self.may_change(note_id)? {
            return Err(Error::Invalid(format!(
                "the Person {note_id} may not be changed here"
            )));
        }
        Ok(())
    }

    fn set(&self, note_id: &str, field: &str, value: Option<String>) -> Result<()> {
        self.require_changeable(note_id)?;
        if self.store.current(note_id, field)?.as_deref() == value.as_deref() {
            return Ok(());
        }
        self.store.append(note_id, field, value.as_deref(), None)?;
        Ok(())
    }
}
