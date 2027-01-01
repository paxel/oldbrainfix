//! Persons, the kind of Note (obf-1241, ADR 0075), on the desktop, not
//! another person's Profile ([`crate::person_view`]): the fields of a
//! Person in the Note dialog and a Note's own window, under its name and
//! description as every kind's content (#188), and what its card shows.
//! Its picture, one of the Note's photos a click picks; its name parts;
//! its birthday as a day, a month and a year that may stay empty; its
//! phone numbers, email and postal addresses, each with what it is for,
//! a phone number and an email copied with a click, as the desktop has
//! no dialer; its company, job title and website, a link the browser
//! opens. What is typed into a field is written once the field is left
//! or the Note is, never a key at a time, as a Login's is: each write is
//! a row of the Note's History.

use egui::{Id, RichText, TextEdit, Ui};
use oldbrainfix_core::person_notes::{
    Birthday, PersonAddress, PersonEmail, PersonNote, PersonNotes, PersonPhone, keys,
};
use oldbrainfix_core::{Notes, Result, Store};

use crate::app::{icon_button, name_field};
use crate::bank_account_view::{self, HeldAsk, HeldShown};
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::login_view;
use crate::media_view::PhotoCache;
use crate::month_view;
use crate::pictograms::Symbol;
use crate::theme;

/// The Person of the Note open, whether this Device may change it, the
/// Note's photos, one of which is its picture, and the bank accounts it
/// holds (obf-1363).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PersonShown {
    pub person: PersonNote,
    pub changes: bool,
    pub photos: Vec<String>,
    pub held: HeldShown,
}

/// The Person the Note `note_id` is, as its page shows it; `None` while
/// it is none.
pub fn read(store: &Store, note_id: &str) -> Result<Option<PersonShown>> {
    let persons = PersonNotes::new(store);
    let Some(person) = persons.by_note(note_id)? else {
        return Ok(None);
    };
    let changes = persons.may_change(note_id)?;
    let photos = Notes::new(store)
        .by_id(note_id)?
        .map(|n| n.photos)
        .unwrap_or_default();
    let held = bank_account_view::held_of(store, note_id)?;
    Ok(Some(PersonShown {
        person,
        changes,
        photos,
        held,
    }))
}

/// What the card of the Note `note_id` shows of it while it is a Person.
pub fn card_of(store: &Store, note_id: &str) -> Result<Option<PersonNote>> {
    PersonNotes::new(store).by_note(note_id)
}

/// What a Person's page asks of the window.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum PersonAsk {
    /// Writes what is typed into its fields: one was left, or a row
    /// removed.
    Keep,
    /// Puts a phone number or an email address on the clipboard.
    Copy(String),
    /// Opens its website in the browser.
    Open(String),
    /// Makes the Note's photo with this hash its picture.
    Picture(String),
    /// "Add bank account…" (obf-1363): asks "New bank account".
    AddBankAccount,
}

/// What is typed into the fields of the Person open, and the Person as it
/// was stored when they were filled.
#[derive(Debug, Clone, Default)]
pub struct Typed {
    from: Option<PersonNote>,
    /// The fields of one line, in the order of [`keys::LINES`].
    pub lines: [String; 8],
    /// The birthday's day, month (1 to 12) and year.
    pub birthday: [String; 3],
    pub phones: Vec<PersonPhone>,
    pub emails: Vec<PersonEmail>,
    pub addresses: Vec<PersonAddress>,
    /// Whether the birthday typed is no day of the calendar, which is not
    /// written, until it is one.
    pub no_such_day: bool,
}

/// The field of one line `field` ([`keys::LINES`]) of `person`.
fn line_of<'a>(person: &'a PersonNote, field: &str) -> Option<&'a String> {
    match field {
        keys::PREFIX => person.prefix.as_ref(),
        keys::GIVEN_NAME => person.given_name.as_ref(),
        keys::MIDDLE_NAME => person.middle_name.as_ref(),
        keys::FAMILY_NAME => person.family_name.as_ref(),
        keys::SUFFIX => person.suffix.as_ref(),
        keys::COMPANY => person.company.as_ref(),
        keys::ROLE => person.role.as_ref(),
        keys::WEBSITE => person.website.as_ref(),
        _ => None,
    }
}

/// The fields of one line of `person` as typed, in the order of
/// [`keys::LINES`].
fn lines_of(person: &PersonNote) -> [String; 8] {
    keys::LINES.map(|field| line_of(person, field).cloned().unwrap_or_default())
}

/// The day, month and year of `birthday` as typed; empty for none.
fn birthday_of(birthday: Option<Birthday>) -> [String; 3] {
    match birthday {
        Some(b) => [
            b.day.to_string(),
            b.month.to_string(),
            b.year.map(|y| y.to_string()).unwrap_or_default(),
        ],
        None => Default::default(),
    }
}

/// `typed` on one line: a line break pasted in goes.
fn one_line(typed: &str) -> String {
    typed.replace(['\r', '\n'], "")
}

impl Typed {
    /// Follows `person`, the Person open as stored now: another Note's
    /// fills the fields anew; the same one stored otherwise meanwhile, by
    /// a save or a sync, fills those not typed into; none empties them.
    /// A row added and not filled in yet stays.
    pub fn follow(&mut self, person: Option<&PersonNote>) {
        let Some(person) = person else {
            *self = Typed::default();
            return;
        };
        match &self.from {
            Some(from) if from.note_id == person.note_id => {
                if from == person {
                    return;
                }
                let was = lines_of(from);
                let now = lines_of(person);
                for ((typed, was), now) in self.lines.iter_mut().zip(was).zip(now) {
                    if *typed == was {
                        *typed = now;
                    }
                }
                if self.birthday == birthday_of(from.birthday) {
                    self.birthday = birthday_of(person.birthday);
                    self.no_such_day = false;
                }
                if self.phones == from.phones {
                    self.phones.clone_from(&person.phones);
                }
                if self.emails == from.emails {
                    self.emails.clone_from(&person.emails);
                }
                if self.addresses == from.addresses {
                    self.addresses.clone_from(&person.addresses);
                }
            }
            _ => {
                *self = Typed {
                    from: None,
                    lines: lines_of(person),
                    birthday: birthday_of(person.birthday),
                    phones: person.phones.clone(),
                    emails: person.emails.clone(),
                    addresses: person.addresses.clone(),
                    no_such_day: false,
                };
            }
        }
        self.from = Some(person.clone());
    }

    /// What is typed into the field of one line `field`
    /// ([`keys::LINES`]).
    fn line_mut(&mut self, field: &str) -> Option<&mut String> {
        let i = keys::LINES.iter().position(|f| *f == field)?;
        self.lines.get_mut(i)
    }

    /// The Note whose Person the fields hold.
    pub fn note(&self) -> Option<&str> {
        self.from.as_ref().map(|p| p.note_id.as_str())
    }

    /// The birthday typed: `Some(None)` while its fields are empty, `None`
    /// while they hold no day of the calendar.
    fn typed_birthday(&self) -> Option<Option<Birthday>> {
        let [day, month, year] = self.birthday.each_ref().map(|s| s.trim());
        if day.is_empty() && month.is_empty() && year.is_empty() {
            return Some(None);
        }
        let year = match year {
            "" => None,
            year => Some(year.parse::<i32>().ok()?),
        };
        let birthday = Birthday {
            year,
            month: month.parse().ok()?,
            day: day.parse().ok()?,
        };
        birthday.is_valid().then_some(Some(birthday))
    }

    /// Writes what is typed and differs from the Person as stored, where
    /// this Device may change it; a field emptied empties it. A birthday
    /// that is no day is not written and says so; nothing typed fails.
    pub fn keep(&mut self, store: &Store) -> Result<()> {
        let Some(from) = self.from.clone() else {
            return Ok(());
        };
        let note = from.note_id.as_str();
        let persons = PersonNotes::new(store);
        if !persons.may_change(note)? {
            return Ok(());
        }
        for (field, typed) in keys::LINES.iter().zip(&self.lines) {
            let value = one_line(typed);
            let value = value.trim();
            if value != line_of(&from, field).map_or("", String::as_str) {
                persons.set_text(note, field, Some(value))?;
            }
        }
        match self.typed_birthday() {
            Some(birthday) => {
                self.no_such_day = false;
                if birthday != from.birthday {
                    persons.set_birthday(note, birthday)?;
                }
            }
            None => self.no_such_day = true,
        }
        // Rows without a number, and those twice, the core leaves out,
        // writing nothing where that is what is stored.
        if self.phones != from.phones {
            let phones: Vec<PersonPhone> = self
                .phones
                .iter()
                .map(|p| PersonPhone {
                    label: one_line(&p.label),
                    number: one_line(&p.number),
                })
                .collect();
            persons.set_phones(note, &phones)?;
        }
        if self.emails != from.emails {
            let emails: Vec<PersonEmail> = self
                .emails
                .iter()
                .map(|e| PersonEmail {
                    label: one_line(&e.label),
                    address: one_line(&e.address),
                })
                .collect();
            persons.set_emails(note, &emails)?;
        }
        if self.addresses != from.addresses {
            let addresses: Vec<PersonAddress> = self
                .addresses
                .iter()
                .map(|a| PersonAddress {
                    label: one_line(&a.label),
                    // Of one or more lines.
                    street: a.street.clone(),
                    postal_code: one_line(&a.postal_code),
                    locality: one_line(&a.locality),
                    region: one_line(&a.region),
                    country: one_line(&a.country),
                })
                .collect();
            persons.set_addresses(note, &addresses)?;
        }
        Ok(())
    }
}

/// The name of the field `field` of a Person ([`keys::ALL`]), as its
/// page and the review of an AI Task show it.
pub fn field_label(t: &L10n, field: &str) -> &'static str {
    match field {
        keys::PREFIX => t.desk_person_prefix(),
        keys::GIVEN_NAME => t.desk_person_given_name(),
        keys::MIDDLE_NAME => t.desk_person_middle_name(),
        keys::FAMILY_NAME => t.desk_person_family_name(),
        keys::SUFFIX => t.desk_person_suffix(),
        keys::BIRTHDAY => t.desk_person_birthday(),
        keys::PHONES => t.desk_person_phones(),
        keys::EMAILS => t.desk_person_emails(),
        keys::ADDRESSES => t.desk_person_addresses(),
        keys::COMPANY => t.desk_person_company(),
        keys::ROLE => t.desk_person_role(),
        keys::WEBSITE => t.desk_person_website(),
        _ => t.desk_person_picture(),
    }
}

/// The stored value `value` of the field `field` of a Person in words,
/// as the review of an AI Task shows it: a birthday as a date, the
/// phone numbers, email and postal addresses one a line; "None" for
/// none.
pub fn field_text(t: &L10n, field: &str, value: Option<&str>) -> String {
    use oldbrainfix_core::person_notes::{addresses_of, emails_of, phones_of};
    let Some(value) = value else {
        return t.desk_login_none().to_string();
    };
    let lines: Vec<String> = match field {
        keys::BIRTHDAY => match Birthday::parse(Some(value)) {
            Some(b) => vec![birthday_text(t, b)],
            None => vec![value.to_string()],
        },
        keys::PHONES => phones_of(Some(value))
            .iter()
            .map(|p| labelled(&p.label, &p.number))
            .collect(),
        keys::EMAILS => emails_of(Some(value))
            .iter()
            .map(|e| labelled(&e.label, &e.address))
            .collect(),
        keys::ADDRESSES => addresses_of(Some(value))
            .iter()
            .map(|a| labelled(&a.label, &address_line(a)))
            .collect(),
        _ => vec![value.to_string()],
    };
    match lines.is_empty() {
        true => t.desk_login_none().to_string(),
        false => lines.join("\n"),
    }
}

/// A birthday as a date in words: "3 May 1980", "3 May" without its year;
/// "3. Mai 1980" in German.
pub fn birthday_text(t: &L10n, birthday: Birthday) -> String {
    let month = month_view::month_long(t, birthday.month);
    let day = birthday.day;
    let day = match t.locale() {
        "de" => format!("{day}. {month}"),
        _ => format!("{day} {month}"),
    };
    match birthday.year {
        Some(year) => format!("{day} {year}"),
        None => day,
    }
}

/// A value after what it is for: "mobile: 0170 123", the value alone
/// without a label.
fn labelled(label: &str, value: &str) -> String {
    match label.trim() {
        "" => value.to_string(),
        label => format!("{label}: {value}"),
    }
}

/// A postal address on one line: its street's lines, the postal code
/// with the city, the region and the country, those given.
pub fn address_line(address: &PersonAddress) -> String {
    let town = [address.postal_code.as_str(), address.locality.as_str()]
        .into_iter()
        .filter(|s| !s.is_empty())
        .collect::<Vec<_>>()
        .join(" ");
    address
        .street
        .lines()
        .map(str::to_string)
        .chain([town, address.region.clone(), address.country.clone()])
        .filter(|s| !s.trim().is_empty())
        .collect::<Vec<_>>()
        .join(", ")
}

/// How wide a Person's fields are.
const FIELD_WIDTH: f32 = 280.0;
/// How wide the field of a label is, before a number or an address.
const LABEL_WIDTH: f32 = 120.0;
/// How tall a photo of the Picture row is.
const PICTURE_HEIGHT: f32 = 56.0;

/// The page of the Person `shown` (obf-1241): its picture among the
/// Note's photos, its name parts, birthday, phone numbers, email and
/// postal addresses, company, job title and website, each in a row after
/// its label; fields where this Device may change it, its words to read
/// otherwise, a row without any left out; under them the bank accounts
/// it holds (obf-1363). What it asks goes into `asks`.
pub fn page(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    shown: &PersonShown,
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) {
    let person = &shown.person;
    // Its fields hold another Note's until the window follows.
    let changes = shown.changes && typed.note() == Some(person.note_id.as_str());
    let weak = ui.visuals().weak_text_color();
    let drawn = ui.scope(|ui| {
        ui.spacing_mut().item_spacing.y = 8.0;
        egui::Grid::new(Id::unique(("person page", &person.note_id)))
            .num_columns(2)
            .spacing(egui::vec2(16.0, 8.0))
            .show(ui, |ui| {
                let label = |ui: &mut Ui, words: &str| {
                    ui.label(RichText::new(words).color(weak));
                };
                if !shown.photos.is_empty() {
                    label(ui, t.desk_person_picture());
                    picture(ui, t, (cache, store), shown, changes, asks);
                    ui.end_row();
                }
                for field in keys::LINES.iter().take(5) {
                    if line_row(ui, t, (person, changes), field, typed, asks) {
                        ui.end_row();
                    }
                }
                if changes || person.birthday.is_some() {
                    label(ui, t.desk_person_birthday());
                    birthday(ui, t, (person, changes), typed, asks);
                    ui.end_row();
                }
                if changes || !person.phones.is_empty() {
                    label(ui, t.desk_person_phones());
                    phones(ui, t, (person, changes), typed, asks);
                    ui.end_row();
                }
                if changes || !person.emails.is_empty() {
                    label(ui, t.desk_person_emails());
                    emails(ui, t, (person, changes), typed, asks);
                    ui.end_row();
                }
                if changes || !person.addresses.is_empty() {
                    label(ui, t.desk_person_addresses());
                    addresses(ui, t, (person, changes), typed, asks);
                    ui.end_row();
                }
                for field in keys::LINES.iter().skip(5) {
                    if line_row(ui, t, (person, changes), field, typed, asks) {
                        ui.end_row();
                    }
                }
            });
    });
    crate::spotlight::anchor(ui, "note-person", drawn.response.rect);
    // The bank accounts it holds under its fields (obf-1363).
    match bank_account_view::person_section(ui, t, &person.note_id, &shown.held) {
        Some(HeldAsk::Copy(iban)) => asks.push(PersonAsk::Copy(iban)),
        Some(HeldAsk::Add) => asks.push(PersonAsk::AddBankAccount),
        None => {}
    }
}

/// The row of the field of one line `field` ([`keys::LINES`]): its label and its field, or its words; the website a
/// link the browser opens under it. Whether it drew one.
fn line_row(
    ui: &mut Ui,
    t: &L10n,
    (person, changes): (&PersonNote, bool),
    field: &str,
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) -> bool {
    let stored = line_of(person, field);
    if !changes && stored.is_none() {
        return false;
    }
    let text = ui.visuals().text_color();
    let accent = ui.visuals().hyperlink_color;
    let name = field_label(t, field);
    ui.label(RichText::new(name).color(ui.visuals().weak_text_color()));
    ui.vertical(|ui| {
        if changes && let Some(value) = typed.line_mut(field) {
            let field_drawn = ui.add(
                theme::field(ui, value)
                    .id(Id::unique(("person field", &person.note_id, field)))
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &field_drawn, name);
            if field_drawn.lost_focus() {
                asks.push(PersonAsk::Keep);
            }
        }
        let url = stored
            .filter(|_| field == keys::WEBSITE)
            .and_then(|w| login_view::web_address(w));
        if let (Some(url), Some(website)) = (url, stored) {
            let link = egui::Button::new(RichText::new(website).color(accent)).frame(false);
            if crate::alt_keys::add(ui, link, Symbol::bare(icons::OPEN_IN_NEW), website, accent)
                .on_hover_cursor(egui::CursorIcon::PointingHand)
                .on_hover_text(&url)
                .clicked()
            {
                asks.push(PersonAsk::Open(url));
            }
        } else if let Some(words) = stored.filter(|_| !changes) {
            ui.label(RichText::new(words).color(text));
        }
    });
    true
}

/// The Picture row: the Note's photos small, the picture marked; where
/// the Person may be changed a click on another makes it the picture.
fn picture(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    shown: &PersonShown,
    changes: bool,
    asks: &mut Vec<PersonAsk>,
) {
    let accent = ui.visuals().selection.stroke.color;
    let weak = ui.visuals().weak_text_color();
    // Wrapped right in a Grid's cell, its rows are as tall as a line of
    // text and the photos reach into the row below (obf-1354); a vertical
    // scope gives the cell the photos' height.
    ui.vertical(|ui| {
        crate::pictograms::wrapped(ui, |ui| {
            for hash in &shown.photos {
                let current = shown.person.photo.as_deref() == Some(hash.as_str());
                let Some(texture) = cache.get(ui, store, hash) else {
                    icons::show(ui, icons::PHOTO, 32.0, weak);
                    continue;
                };
                let size = texture.resolution_vec2();
                let width = size.x * PICTURE_HEIGHT / size.y.max(1.0);
                let sense = match changes {
                    true => egui::Sense::click(),
                    false => egui::Sense::hover(),
                };
                let said = t.desk_person_pick_picture();
                let resp = ui.add(
                    egui::Image::new(&texture)
                        .fit_to_exact_size(egui::vec2(width, PICTURE_HEIGHT))
                        .corner_radius(6.0)
                        .alt_text(t.photo())
                        .sense(sense),
                );
                if current {
                    ui.painter().rect_stroke(
                        resp.rect.expand(2.0),
                        8.0,
                        egui::Stroke::new(2.0, accent),
                        egui::StrokeKind::Outside,
                    );
                }
                if !changes {
                    continue;
                }
                resp.widget_info(|| {
                    egui::WidgetInfo::selected(egui::accesskit::Role::Button, true, current, said)
                });
                if resp
                    .on_hover_cursor(egui::CursorIcon::PointingHand)
                    .on_hover_text(said)
                    .clicked()
                    && !current
                {
                    asks.push(PersonAsk::Picture(hash.clone()));
                }
            }
        })
    });
}

/// The Birthday row: its day, month and year, the year optional, and
/// under them why what is typed is not kept; its date in words to read.
fn birthday(
    ui: &mut Ui,
    t: &L10n,
    (person, changes): (&PersonNote, bool),
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) {
    let text = ui.visuals().text_color();
    if !changes {
        if let Some(b) = person.birthday {
            ui.label(RichText::new(birthday_text(t, b)).color(text));
        }
        return;
    }
    let drawn = ui.vertical(|ui| {
        ui.horizontal(|ui| {
            let parts = [
                (t.desk_person_day(), 48.0),
                (t.desk_person_month(), 64.0),
                (t.desk_person_year(), 72.0),
            ];
            let fields = parts.into_iter().zip(typed.birthday.iter_mut());
            for (i, ((name, width), value)) in fields.enumerate() {
                let field = ui.add(
                    theme::field(ui, value)
                        .id(Id::unique(("person birthday", &person.note_id, i)))
                        .hint_text(name)
                        .desired_width(width),
                );
                name_field(ui, &field, name);
                if field.lost_focus() {
                    asks.push(PersonAsk::Keep);
                }
            }
        });
        if typed.no_such_day {
            let error = ui.visuals().error_fg_color;
            ui.label(RichText::new(t.desk_person_no_such_day()).color(error));
        }
    });
    // Its tip says a birthday reminds every year (obf-1243).
    crate::spotlight::anchor(ui, "note-person-birthday", drawn.response.rect);
}

/// The field of what a row is for, before its value.
fn label_field(ui: &mut Ui, t: &L10n, id: Id, label: &mut String) -> egui::Response {
    let field = ui.add(
        theme::field(ui, label)
            .id(id)
            .hint_text(t.desk_person_label_hint())
            .desired_width(LABEL_WIDTH),
    );
    name_field(ui, &field, t.desk_person_label());
    field
}

/// The words of a value to read after what it is for, and Copy.
fn read_row(ui: &mut Ui, (label, value): (&str, &str), copy: &str, asks: &mut Vec<PersonAsk>) {
    let text = ui.visuals().text_color();
    ui.horizontal(|ui| {
        ui.label(RichText::new(labelled(label, value)).color(text));
        if icon_button(ui, icons::COPY, copy, text).clicked() {
            asks.push(PersonAsk::Copy(value.to_string()));
        }
    });
}

/// The phone numbers row: each with what it is for, its number, Copy
/// and Remove, and "Add phone number" under them; to read, each with
/// Copy.
fn phones(
    ui: &mut Ui,
    t: &L10n,
    (person, changes): (&PersonNote, bool),
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) {
    let text = ui.visuals().text_color();
    ui.vertical(|ui| {
        if !changes {
            for phone in &person.phones {
                let row = (phone.label.as_str(), phone.number.as_str());
                read_row(ui, row, t.desk_person_copy_phone(), asks);
            }
            return;
        }
        let mut removed = None;
        for (i, phone) in typed.phones.iter_mut().enumerate() {
            ui.horizontal(|ui| {
                let id = Id::unique(("person phone", &person.note_id, i));
                let label = label_field(ui, t, id.with("label"), &mut phone.label);
                let number = ui.add(
                    theme::field(ui, &mut phone.number)
                        .id(id.with("number"))
                        .hint_text(t.desk_person_phone())
                        .desired_width(FIELD_WIDTH - LABEL_WIDTH),
                );
                name_field(ui, &number, t.desk_person_phone());
                if label.lost_focus() || number.lost_focus() {
                    asks.push(PersonAsk::Keep);
                }
                let copy = icon_button(ui, icons::COPY, t.desk_person_copy_phone(), text);
                if copy.clicked() && !phone.number.trim().is_empty() {
                    asks.push(PersonAsk::Copy(phone.number.trim().to_string()));
                }
                if icon_button(ui, icons::CLOSE, t.desk_person_remove_phone(), text).clicked() {
                    removed = Some(i);
                }
            });
        }
        if let Some(i) = removed {
            typed.phones.remove(i);
            asks.push(PersonAsk::Keep);
        }
        if design::text_button(ui, icons::ADD, t.desk_person_add_phone()).clicked() {
            typed.phones.push(PersonPhone::default());
        }
    });
}

/// The email addresses row, as the phone numbers row.
fn emails(
    ui: &mut Ui,
    t: &L10n,
    (person, changes): (&PersonNote, bool),
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) {
    let text = ui.visuals().text_color();
    ui.vertical(|ui| {
        if !changes {
            for email in &person.emails {
                let row = (email.label.as_str(), email.address.as_str());
                read_row(ui, row, t.desk_person_copy_email(), asks);
            }
            return;
        }
        let mut removed = None;
        for (i, email) in typed.emails.iter_mut().enumerate() {
            ui.horizontal(|ui| {
                let id = Id::unique(("person email", &person.note_id, i));
                let label = label_field(ui, t, id.with("label"), &mut email.label);
                let address = ui.add(
                    theme::field(ui, &mut email.address)
                        .id(id.with("address"))
                        .hint_text(t.desk_person_email())
                        .desired_width(FIELD_WIDTH - LABEL_WIDTH),
                );
                name_field(ui, &address, t.desk_person_email());
                if label.lost_focus() || address.lost_focus() {
                    asks.push(PersonAsk::Keep);
                }
                let copy = icon_button(ui, icons::COPY, t.desk_person_copy_email(), text);
                if copy.clicked() && !email.address.trim().is_empty() {
                    asks.push(PersonAsk::Copy(email.address.trim().to_string()));
                }
                if icon_button(ui, icons::CLOSE, t.desk_person_remove_email(), text).clicked() {
                    removed = Some(i);
                }
            });
        }
        if let Some(i) = removed {
            typed.emails.remove(i);
            asks.push(PersonAsk::Keep);
        }
        if design::text_button(ui, icons::ADD, t.desk_person_add_email()).clicked() {
            typed.emails.push(PersonEmail::default());
        }
    });
}

/// The postal addresses row: each with what it is for and Remove, its
/// street of one or more lines, postal code and city, region and
/// country, and "Add address" under them; to read, each on its lines.
fn addresses(
    ui: &mut Ui,
    t: &L10n,
    (person, changes): (&PersonNote, bool),
    typed: &mut Typed,
    asks: &mut Vec<PersonAsk>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.vertical(|ui| {
        if !changes {
            for address in &person.addresses {
                if !address.label.trim().is_empty() {
                    ui.label(RichText::new(&address.label).color(weak));
                }
                ui.label(RichText::new(address_line(address)).color(text));
            }
            return;
        }
        let mut removed = None;
        let mut left = false;
        for (i, address) in typed.addresses.iter_mut().enumerate() {
            let id = Id::unique(("person address", &person.note_id, i));
            if i > 0 {
                ui.separator();
            }
            ui.horizontal(|ui| {
                left |= label_field(ui, t, id.with("label"), &mut address.label).lost_focus();
                if icon_button(ui, icons::CLOSE, t.desk_person_remove_address(), text).clicked() {
                    removed = Some(i);
                }
            });
            let street = ui.add(
                TextEdit::multiline(&mut address.street)
                    .id(id.with("street"))
                    .hint_text(t.desk_person_street())
                    .desired_rows(1)
                    .desired_width(FIELD_WIDTH),
            );
            name_field(ui, &street, t.desk_person_street());
            left |= street.lost_focus();
            let mut part = |ui: &mut Ui, value: &mut String, name: &str, width: f32| {
                let field = ui.add(
                    theme::field(ui, value)
                        .id(id.with(name))
                        .hint_text(name)
                        .desired_width(width),
                );
                name_field(ui, &field, name);
                left |= field.lost_focus();
            };
            ui.horizontal(|ui| {
                part(
                    ui,
                    &mut address.postal_code,
                    t.desk_person_postal_code(),
                    96.0,
                );
                let rest = FIELD_WIDTH - 96.0 - ui.spacing().item_spacing.x;
                part(ui, &mut address.locality, t.desk_person_city(), rest);
            });
            part(ui, &mut address.region, t.desk_person_region(), FIELD_WIDTH);
            part(
                ui,
                &mut address.country,
                t.desk_person_country(),
                FIELD_WIDTH,
            );
        }
        if left {
            asks.push(PersonAsk::Keep);
        }
        if let Some(i) = removed {
            typed.addresses.remove(i);
            asks.push(PersonAsk::Keep);
        }
        if design::text_button(ui, icons::ADD, t.desk_person_add_address()).clicked() {
            typed.addresses.push(PersonAddress::default());
        }
    });
}

/// A Person's lines on its card under its name (obf-1241): its company
/// and job title, its birthday, and its first phone number and email
/// address, small; on a detailed card all its phone numbers and email
/// addresses and its postal addresses.
pub fn card_rows(ui: &mut Ui, t: &L10n, person: &PersonNote, full: bool) {
    let weak = ui.visuals().weak_text_color();
    let work = [person.company.as_deref(), person.role.as_deref()]
        .into_iter()
        .flatten()
        .collect::<Vec<_>>()
        .join(" · ");
    let mut rows: Vec<String> = Vec::new();
    rows.extend((!work.is_empty()).then_some(work));
    rows.extend(person.birthday.map(|b| birthday_text(t, b)));
    let take = match full {
        true => usize::MAX,
        false => 1,
    };
    rows.extend(
        person
            .phones
            .iter()
            .take(take)
            .map(|p| labelled(&p.label, &p.number)),
    );
    rows.extend(
        person
            .emails
            .iter()
            .take(take)
            .map(|e| labelled(&e.label, &e.address)),
    );
    if full {
        rows.extend(
            person
                .addresses
                .iter()
                .map(|a| labelled(&a.label, &address_line(a))),
        );
    }
    for words in rows {
        ui.add(
            egui::Label::new(
                RichText::new(words)
                    .size(theme::content(ui, 13.0))
                    .color(weak),
            )
            .truncate(),
        );
    }
}
