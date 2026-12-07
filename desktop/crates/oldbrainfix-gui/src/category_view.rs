//! Settings ▸ Categories on the desktop (obf-1246, ADR 0079), as the
//! phone's `category_settings.dart`: the person's categories of
//! Transactions, a setting of the person on all of their own Devices, in
//! their order, each with Rename and Remove; "Transfer" built in, without
//! either; "Add category"; and under them the payee rules, each with
//! Remove. Rename and Add ask for the name in a dialog that says under
//! the field why a name is refused as it is typed. Remove on a category
//! asks once, as it takes the category's payee rules with it and nothing
//! brings it back; Remove on a payee rule goes at once, and Ctrl+Z brings
//! it back.

use egui::{Align, Layout, RichText, Role, Ui, WidgetInfo};
use oldbrainfix_core::account_categories::{AccountCategories, PayeeRule, keys};
use oldbrainfix_core::{Result, Store};

use crate::account_view::category_words;
use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::settings_search;

/// The heading's link name (`oldbrainfix://settings/categories`).
pub const SECTION: &str = "categories";

/// The list and the payee rules as Settings ▸ Categories shows them.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct CategoriesShown {
    /// The list in its order: each value with its name shown.
    pub list: Vec<(String, String)>,
    /// The payee rules by their key, each with its category's name shown.
    pub rules: Vec<(PayeeRule, String)>,
}

/// Reads the person's list and payee rules, named in `t`'s language.
pub fn read(store: &Store, t: &L10n) -> Result<CategoriesShown> {
    let categories = AccountCategories::new(store);
    let words = category_words(t);
    let mut list = Vec::new();
    for category in categories.categories()? {
        let name = categories.name_of(&category.value, &words)?;
        list.push((category.value, name));
    }
    let mut rules = Vec::new();
    for rule in categories.payee_rules()? {
        let name = categories.name_of(&rule.category, &words)?;
        rules.push((rule, name));
    }
    Ok(CategoriesShown { list, rules })
}

/// What was asked on Settings ▸ Categories.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum CategoryAsk {
    /// "Add category": asks for its name.
    Add,
    /// Rename on the category `value`, shown as `name`: asks for its new
    /// name.
    Rename { value: String, name: String },
    /// Remove on the category `value`, shown as `name`: asks once.
    Remove { value: String, name: String },
    /// Remove on a payee rule: goes at once.
    RemoveRule(PayeeRule),
}

/// Why the name `typed` is refused, given that the core refuses it;
/// `None` while it is empty.
pub fn refusal(t: &L10n, typed: &str) -> Option<&'static str> {
    let name = typed.trim();
    if name.is_empty() {
        return None;
    }
    Some(match name.starts_with(keys::BUILT_IN_PREFIX) {
        true => t.category_name_reserved(),
        false => t.category_name_taken(),
    })
}

/// Whether the section shows for the search `query`, by its heading or
/// by any of its rows' words.
pub fn shows(t: &L10n, shown: &CategoriesShown, query: &str) -> bool {
    rows(t, shown, query).iter().any(|row| *row)
}

/// Which rows show for `query`, in order: the hint, each category,
/// "Transfer", "Add category", the payee rules' heading, then each rule,
/// or the line that says there is none.
fn rows(t: &L10n, shown: &CategoriesShown, query: &str) -> Vec<bool> {
    let whole = settings_search::heading_matches(query, Some(t.settings_categories()));
    let row = |words: &[&str]| whole || settings_search::matches(words, query);
    let mut out = vec![row(&[t.categories_hint()])];
    out.extend(shown.list.iter().map(|(_, name)| row(&[name])));
    out.push(row(&[t.account_transfer(), t.category_transfer_built_in()]));
    out.push(row(&[t.category_add()]));
    out.push(row(&[t.payee_rules_heading(), t.payee_rules_hint()]));
    if shown.rules.is_empty() {
        out.push(row(&[t.payee_rules_heading(), t.payee_rules_none()]));
    }
    out.extend(
        shown
            .rules
            .iter()
            .map(|(rule, name)| row(&[t.payee_rules_heading(), &rule.payee, name])),
    );
    out
}

/// A line: `title` with `under` in the weak colour beneath, and what
/// `end` draws at its end.
fn line(ui: &mut Ui, title: &str, under: Option<&str>, end: impl FnOnce(&mut Ui)) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.horizontal(|ui| {
        ui.set_min_width(ui.available_width());
        ui.vertical(|ui| {
            ui.spacing_mut().item_spacing.y = 2.0;
            ui.label(RichText::new(title).color(text));
            if let Some(under) = under {
                ui.label(RichText::new(under).small().color(weak));
            }
        });
        ui.with_layout(Layout::right_to_left(Align::Center), end);
    });
}

/// A text button `words` that a screen reader hears as `heard`, which
/// names what it acts on: every row has its Rename and Remove.
fn row_button(ui: &mut Ui, icon: char, words: &str, heard: &str) -> bool {
    let button = design::text_button(ui, icon, words);
    button.widget_info(|| WidgetInfo::labeled(Role::Button, true, heard));
    button.clicked()
}

/// The section's rows under its heading, those `query` finds; what was
/// asked of them.
pub fn section(ui: &mut Ui, t: &L10n, shown: &CategoriesShown, query: &str) -> Option<CategoryAsk> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let rows = rows(t, shown, query);
    let mut at = rows.iter().copied();
    let mut asked = None;
    if at.next().unwrap_or(false) {
        ui.label(RichText::new(t.categories_hint()).small().color(weak));
    }
    for (value, name) in &shown.list {
        if !at.next().unwrap_or(false) {
            continue;
        }
        line(ui, name, None, |ui| {
            let heard = format!("{}: {name}", t.remove());
            if row_button(ui, icons::REMOVE, t.remove(), &heard) {
                asked = Some(CategoryAsk::Remove {
                    value: value.clone(),
                    name: name.clone(),
                });
            }
            let heard = format!("{}: {name}", t.rename());
            if row_button(ui, icons::EDIT, t.rename(), &heard) {
                asked = Some(CategoryAsk::Rename {
                    value: value.clone(),
                    name: name.clone(),
                });
            }
        });
    }
    // Built in, the same in every language: neither renamed nor
    // removed.
    if at.next().unwrap_or(false) {
        let built_in = Some(t.category_transfer_built_in());
        line(ui, t.account_transfer(), built_in, |_| {});
    }
    if at.next().unwrap_or(false) {
        let add = ui.button(RichText::new(t.category_add()).color(text));
        // Its tip says what the section does (obf-1246).
        crate::spotlight::anchor(ui, "settings-categories", add.rect);
        if add.clicked() {
            asked = Some(CategoryAsk::Add);
        }
    }
    // The payee rules under the list, on the same card.
    if at.next().unwrap_or(false) {
        ui.separator();
        ui.label(RichText::new(t.payee_rules_heading()).strong());
        ui.label(RichText::new(t.payee_rules_hint()).small().color(weak));
    }
    if shown.rules.is_empty() && at.next().unwrap_or(false) {
        ui.label(RichText::new(t.payee_rules_none()).color(weak));
    }
    for (rule, name) in &shown.rules {
        if !at.next().unwrap_or(false) {
            continue;
        }
        line(ui, &rule.payee, Some(name), |ui| {
            let heard = format!("{}: {}", t.remove(), rule.payee);
            if row_button(ui, icons::REMOVE, t.remove(), &heard) {
                asked = Some(CategoryAsk::RemoveRule(rule.clone()));
            }
        });
    }
    asked
}
