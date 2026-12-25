//! The search of an Account's Transactions in the Note dialog
//! (obf-1362), driven headless by egui_kittest: a payee, the value of a
//! bank detail, a category's name and an amount, with either decimal
//! sign, each keep only the Transactions holding them, none folded; ✕
//! shows them all again, the older folded as before; what finds nothing
//! says so; the balance and the months stay the whole Account's. The
//! field stands on a band of its own under the heading, the Transactions
//! under its line (obf-1387), All beside it, which empties it as ✕ does
//! (obf-1392).

// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use std::sync::Arc;
use std::sync::atomic::{AtomicI64, Ordering};

use chrono::{DateTime, Duration, Utc};
use egui::accesskit::Role;
use egui::{Modifiers, Rect, Shape};
use egui_kittest::Harness;
use egui_kittest::kittest::Queryable;
use oldbrainfix_core::account_categories::keys as category_keys;
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::account_statements::{
    AccountStatements, StatementKind, StatementRow, StatementRows,
};
use oldbrainfix_core::{Day, Notes, OwnProfile, Places, SigningKey, Store};
use oldbrainfix_gui::app::open_note_groups;
use oldbrainfix_gui::theme::{self, DARK, LIGHT};
use oldbrainfix_gui::{App, Selection};

type TestResult = Result<(), Box<dyn std::error::Error>>;

/// The field's name, its hint.
const FIELD: &str = "Search transactions";

/// A store on a clock that moves a microsecond per read, from Monday
/// 2 March 2026, with the Area Elsewhere, which none of the Notes is in:
/// the store and the Area.
fn store() -> Result<(Arc<Store>, String), Box<dyn std::error::Error>> {
    let start = DateTime::parse_from_rfc3339("2026-03-02T11:00:00Z")?.with_timezone(&Utc);
    let ticks = Arc::new(AtomicI64::new(0));
    let clock =
        Box::new(move || start + Duration::microseconds(ticks.fetch_add(1, Ordering::SeqCst)));
    let store = Store::in_memory(clock, || Ok(SigningKey::from_seed([7; 32])))?;
    open_note_groups(&store)?;
    OwnProfile::new(&store).apply_defaults("Desk", None)?;
    let elsewhere = Places::new(&store).add_area("Elsewhere")?.id;
    Ok((Arc::new(store), elsewhere))
}

/// The Note dialog open on `note` over a list that does not show it, in
/// English and the region DE.
fn dialog(store: &Arc<Store>, elsewhere: &str, note: &str) -> Harness<'static, App> {
    let mut app = App::new(store.clone(), "en");
    app.set_wall_clock(Arc::new(|utc: DateTime<Utc>| utc.naive_utc()));
    app.set_region(Some("DE"));
    app.select(Selection::Place(elsewhere.to_string()));
    let mut harness = Harness::builder()
        .with_accessibility_check(false)
        .with_size(egui::vec2(1280.0, 1400.0))
        .build_ui_state(
            |ui, app: &mut App| {
                App::install(ui.ctx());
                app.show(ui);
            },
            app,
        );
    harness.run();
    harness.state_mut().select_note(note);
    harness.run();
    harness
}

fn day(text: &str) -> Result<Day, Box<dyn std::error::Error>> {
    Ok(Day::parse(text).ok_or(text.to_string())?)
}

/// The Account "Giro" in EUR: an imported Transaction of the bakery, the
/// oldest, with a reference and bank details, and seven typed by hand;
/// its Note.
fn giro(store: &Store) -> Result<String, Box<dyn std::error::Error>> {
    let id = Notes::new(store).capture("Giro", None, None)?.id;
    let accounts = AccountNotes::new(store);
    accounts.make(&id, "EUR")?;
    let rows = StatementRows {
        kind: StatementKind::Csv,
        rows: vec![StatementRow {
            date: day("2026-02-20")?,
            amount: -4250,
            payee: Some("Bäckerei Müller".into()),
            text: Some("Brötchen".into()),
            reference: Some("E2E-BREAD-7".into()),
            details: vec![
                ("IBAN".into(), "DE89370400440532013000".into()),
                ("Mandatsreferenz".into(), "MANDATE-0815".into()),
            ],
        }],
        refused: 0,
        pending: 0,
        other_currency: None,
        columns: None,
    };
    AccountStatements::new(store).import_rows(&id, &rows)?;
    let hand: [(&str, i64, &str, Option<&str>); 7] = [
        (
            "2026-03-01",
            250_000,
            "Employer",
            Some(category_keys::INCOME),
        ),
        (
            "2026-03-01",
            -82_000,
            "Kern Lettings",
            Some(category_keys::RENT),
        ),
        ("2026-03-01", -1_999, "City Power", None),
        ("2026-03-02", -735, "Corner Shop", Some(category_keys::FOOD)),
        ("2026-03-02", -1_200, "Bookshop", None),
        ("2026-03-02", -900, "Cinema", None),
        ("2026-03-02", -1_850, "Pharmacy", None),
    ];
    for (date, amount, payee, category) in hand {
        accounts.add(&id, day(date)?, amount, Some(payee), category, None)?;
    }
    Ok(id)
}

/// Every payee of [`giro`].
const PAYEES: [&str; 8] = [
    "Bäckerei Müller",
    "Employer",
    "Kern Lettings",
    "City Power",
    "Corner Shop",
    "Bookshop",
    "Cinema",
    "Pharmacy",
];

fn shows(harness: &Harness<'_, App>, label: &str) -> bool {
    harness.query_all_by_label(label).next().is_some()
}

/// The payees of [`giro`] whose rows show, in [`PAYEES`]' order.
fn rows(harness: &Harness<'_, App>) -> Vec<&'static str> {
    PAYEES
        .into_iter()
        .filter(|payee| {
            harness
                .query_all_by(|n| {
                    n.role() == Role::Button && n.label().is_some_and(|l| l.starts_with(payee))
                })
                .next()
                .is_some()
        })
        .collect()
}

/// Types `text` into the search in place of what it holds.
fn search(harness: &mut Harness<'_, App>, text: &str) -> TestResult {
    harness
        .query_all_by_role_and_label(Role::TextInput, FIELD)
        .last()
        .ok_or(FIELD)?
        .click();
    harness.run_steps(2);
    harness.key_press_modifiers(Modifiers::COMMAND, egui::Key::A);
    harness.get_by(|n| n.is_focused()).type_text(text);
    harness.run_steps(4);
    Ok(())
}

/// What the whole Account shows, whatever is searched: its balance and
/// its latest month's income and spending.
fn sums_shown(harness: &Harness<'_, App>) -> bool {
    shows(harness, "Balance 1570.66 EUR")
        && shows(harness, "March 2026")
        && shows(harness, "2500.00 EUR")
        && shows(harness, "-886.84 EUR")
        && shows(harness, "Older months")
}

#[test]
fn the_search_keeps_only_the_transactions_holding_what_is_typed() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = giro(&store)?;
    let mut harness = dialog(&store, &elsewhere, &id);
    // The latest five, the bakery folded among the older.
    assert!(shows(&harness, FIELD));
    let latest = [
        "City Power",
        "Corner Shop",
        "Bookshop",
        "Cinema",
        "Pharmacy",
    ];
    assert_eq!(rows(&harness), latest);
    assert!(shows(&harness, "3 older transactions"));
    assert!(sums_shown(&harness));

    // A payee, folded as search folds it.
    search(&mut harness, "kern")?;
    assert_eq!(rows(&harness), ["Kern Lettings"]);
    assert!(!shows(&harness, "3 older transactions"));
    assert!(sums_shown(&harness));
    // The value of a bank detail: the folded bakery shows.
    search(&mut harness, "mandate-0815")?;
    assert_eq!(rows(&harness), ["Bäckerei Müller"]);
    assert!(sums_shown(&harness));
    // A category by the name shown.
    search(&mut harness, "food")?;
    assert_eq!(rows(&harness), ["Corner Shop"]);
    // An amount, with either decimal sign.
    search(&mut harness, "19.99")?;
    assert_eq!(rows(&harness), ["City Power"]);
    search(&mut harness, "19,99")?;
    assert_eq!(rows(&harness), ["City Power"]);
    // Every word typed, each found anywhere in the Transaction.
    search(&mut harness, "müller 42,50")?;
    assert_eq!(rows(&harness), ["Bäckerei Müller"]);
    assert!(!shows(&harness, "No transaction found"));

    // Nothing found: said in one line, the sums as they were.
    search(&mut harness, "Nobody")?;
    assert!(rows(&harness).is_empty());
    assert!(shows(&harness, "No transaction found"));
    assert!(sums_shown(&harness));

    // ✕ shows them all again, folded as before.
    harness
        .query_all_by_role_and_label(Role::Button, "Clear search")
        .last()
        .ok_or("Clear search")?
        .click_accesskit();
    harness.run_steps(4);
    assert!(!shows(&harness, "No transaction found"));
    assert_eq!(rows(&harness), latest);
    assert!(shows(&harness, "3 older transactions"));
    Ok(())
}

/// Every shape drawn in the last frame, out of its lists, in the order
/// drawn.
fn drawn(harness: &Harness<'_, App>) -> Vec<Shape> {
    fn flat(shape: &Shape, into: &mut Vec<Shape>) {
        match shape {
            Shape::Vec(shapes) => shapes.iter().for_each(|s| flat(s, into)),
            other => into.push(other.clone()),
        }
    }
    let mut shapes = Vec::new();
    for clipped in &harness.output().shapes {
        flat(&clipped.shape, &mut shapes);
    }
    shapes
}

/// The band the search stands on: the last drawn of the band's fill
/// around the field, over the list's band behind the dialog.
fn band(harness: &Harness<'_, App>) -> Result<Rect, Box<dyn std::error::Error>> {
    let field = harness
        .query_all_by_role_and_label(Role::TextInput, FIELD)
        .last()
        .ok_or(FIELD)?
        .rect();
    let fills = [theme::band_fill(LIGHT), theme::band_fill(DARK)];
    let band = drawn(harness)
        .into_iter()
        .rev()
        .find_map(|shape| match shape {
            Shape::Rect(r) if fills.contains(&r.fill) && r.rect.contains_rect(field) => {
                Some(r.rect)
            }
            _ => None,
        });
    Ok(band.ok_or("no band under the search")?)
}

#[test]
fn the_search_stands_on_a_band_under_the_heading_the_transactions_under_its_line() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = giro(&store)?;
    let mut harness = dialog(&store, &elsewhere, &id);
    for typed in ["", "kern"] {
        if !typed.is_empty() {
            search(&mut harness, typed)?;
        }
        let band = band(&harness)?;
        // A separator's line along its bottom, across it.
        let lined = drawn(&harness).iter().any(|shape| match shape {
            Shape::LineSegment { points, stroke } => {
                stroke.width > 0.0
                    && (points[0].y - band.bottom()).abs() <= 1.0
                    && (points[1].y - band.bottom()).abs() <= 1.0
                    && (points[0].x - band.left()).abs() <= 1.0
                    && (points[1].x - band.right()).abs() <= 1.0
            }
            _ => false,
        });
        assert!(lined, "no line along the band's bottom");
        // Under the heading, the first row under the line.
        let heading = harness
            .query_all_by_label("Transactions")
            .last()
            .ok_or("the heading")?
            .rect();
        assert!(heading.bottom() <= band.top(), "{heading:?} over {band:?}");
        // The topmost Transaction's row, whichever it is.
        let payees = [
            "City Power",
            "Corner Shop",
            "Bookshop",
            "Cinema",
            "Pharmacy",
            "Kern Lettings",
        ];
        let row = harness
            .query_all_by(|n| {
                n.role() == Role::Button
                    && n.label()
                        .is_some_and(|l| payees.iter().any(|p| l.starts_with(p)))
            })
            .map(|n| n.rect())
            .filter(|r| r.top() >= band.top())
            .min_by(|a, b| a.top().total_cmp(&b.top()))
            .ok_or("a Transaction's row")?;
        let first = "the first Transaction";
        let gap = row.top() - band.bottom();
        assert!(
            (0.0..=8.0).contains(&gap),
            "{first} is {gap} under the line"
        );
    }
    Ok(())
}

/// The button beside the field, the phone's word.
const ALL: &str = "All";

#[test]
fn all_beside_the_search_empties_it_and_lists_every_transaction_again() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = giro(&store)?;
    let mut harness = dialog(&store, &elsewhere, &id);
    let latest = [
        "City Power",
        "Corner Shop",
        "Bookshop",
        "Cinema",
        "Pharmacy",
    ];
    for typed in ["", "kern"] {
        if !typed.is_empty() {
            search(&mut harness, typed)?;
            assert_eq!(rows(&harness), ["Kern Lettings"]);
        }
        // On the band right of the field, whatever is typed, as on the
        // phone.
        let band = band(&harness)?;
        let field = harness
            .query_all_by_role_and_label(Role::TextInput, FIELD)
            .last()
            .ok_or(FIELD)?
            .rect();
        let all = harness
            .query_all_by_role_and_label(Role::Button, ALL)
            .last()
            .ok_or(ALL)?
            .rect();
        assert!(band.contains_rect(all), "{all:?} off {band:?}");
        assert!(field.right() <= all.left(), "{field:?} under {all:?}");
    }

    // The search emptied, every Transaction listed again, the older
    // folded as before.
    harness
        .query_all_by_role_and_label(Role::Button, ALL)
        .last()
        .ok_or(ALL)?
        .click_accesskit();
    harness.run_steps(4);
    let typed = harness
        .query_all_by_role_and_label(Role::TextInput, FIELD)
        .last()
        .and_then(|n| n.value());
    assert!(typed.unwrap_or_default().is_empty());
    assert!(!shows(&harness, "No transaction found"));
    assert_eq!(rows(&harness), latest);
    assert!(shows(&harness, "3 older transactions"));
    assert!(sums_shown(&harness));
    Ok(())
}

#[test]
fn an_account_without_transactions_has_no_search() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = Notes::new(&store).capture("Wallet", None, None)?.id;
    AccountNotes::new(&store).make(&id, "EUR")?;
    let harness = dialog(&store, &elsewhere, &id);
    assert!(shows(&harness, "No transactions yet."));
    assert!(!shows(&harness, FIELD));
    assert!(
        harness
            .query_all_by_role_and_label(Role::Button, ALL)
            .next()
            .is_none()
    );
    Ok(())
}

#[test]
fn another_note_opened_starts_with_nothing_typed() -> TestResult {
    let (store, elsewhere) = store()?;
    let id = giro(&store)?;
    let mut harness = dialog(&store, &elsewhere, &id);
    search(&mut harness, "kern")?;
    assert_eq!(rows(&harness), ["Kern Lettings"]);
    let other = Notes::new(&store).capture("Plain", None, None)?.id;
    harness.state_mut().select_note(&other);
    harness.run();
    harness.state_mut().select_note(&id);
    harness.run();
    assert_eq!(rows(&harness).len(), 5);
    assert!(shows(&harness, "3 older transactions"));
    let typed = harness
        .query_all_by_role_and_label(Role::TextInput, FIELD)
        .last()
        .and_then(|n| n.value());
    assert!(typed.unwrap_or_default().is_empty());
    Ok(())
}
