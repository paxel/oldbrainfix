//! The Finances page's Categories and Payee rules on the desktop
//! (obf-1246, ADR 0079; out of the Settings since obf-1283), as the
//! phone's `category_settings.dart`: the person's categories of
//! Transactions, a setting of the person on all of their own Devices, in
//! their order, each with Rename and Remove; "Transfer" built in, without
//! either; "Add category"; and on a page of their own the payee rules,
//! each with Remove. Rename and Add ask for the name in a dialog that says
//! under the field why a name is refused as it is typed. Remove on a
//! category asks once, as it takes the category's payee rules with it
//! and nothing brings it back; Remove on a payee rule goes at once, and
//! Ctrl+Z brings it back.

use egui::{Align, Layout, RichText, Role, Ui, WidgetInfo};
use oldbrainfix_core::account_categories::{AccountCategories, PayeeRule, keys};
use oldbrainfix_core::{Result, Store};

use crate::account_view::category_words;
use crate::design;
use crate::icons;
use crate::l10n::L10n;

/// The link name of Categories when they were in the Settings
/// (`oldbrainfix://settings/categories`), which now opens their page.
pub const SECTION: &str = "categories";

/// The list and the payee rules as their pages show them.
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

/// What was asked on the Categories or the Payee rules.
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

/// The page of the categories, or of the payee rules for `rules`; what
/// was asked of them.
pub fn page(ui: &mut Ui, t: &L10n, shown: &CategoriesShown, rules: bool) -> Option<CategoryAsk> {
    let mut asked = None;
    egui::ScrollArea::vertical()
        .auto_shrink([false, false])
        .show(ui, |ui| match rules {
            false => categories(ui, t, shown, &mut asked),
            true => payee_rules(ui, t, shown, &mut asked),
        });
    asked
}

/// The categories, "Transfer" and "Add category".
fn categories(ui: &mut Ui, t: &L10n, shown: &CategoriesShown, asked: &mut Option<CategoryAsk>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.settings_categories()).strong());
    ui.label(RichText::new(t.categories_hint()).small().color(weak));
    for (value, name) in &shown.list {
        line(ui, name, None, |ui| {
            let heard = format!("{}: {name}", t.remove());
            if row_button(ui, icons::CLOSE, t.remove(), &heard) {
                *asked = Some(CategoryAsk::Remove {
                    value: value.clone(),
                    name: name.clone(),
                });
            }
            let heard = format!("{}: {name}", t.rename());
            if row_button(ui, icons::EDIT, t.rename(), &heard) {
                *asked = Some(CategoryAsk::Rename {
                    value: value.clone(),
                    name: name.clone(),
                });
            }
        });
    }
    // Built in, the same in every language: neither renamed nor
    // removed.
    let built_in = Some(t.category_transfer_built_in());
    line(ui, t.account_transfer(), built_in, |_| {});
    let add = crate::alt_keys::button(ui, icons::ADD, t.category_add(), text);
    // Its tip says what the page does (obf-1246).
    crate::spotlight::anchor(ui, "settings-categories", add.rect);
    if add.clicked() {
        *asked = Some(CategoryAsk::Add);
    }
}

/// The payee rules, or the line that says there is none.
fn payee_rules(ui: &mut Ui, t: &L10n, shown: &CategoriesShown, asked: &mut Option<CategoryAsk>) {
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.payee_rules_heading()).strong());
    ui.label(RichText::new(t.payee_rules_hint()).small().color(weak));
    if shown.rules.is_empty() {
        ui.label(RichText::new(t.payee_rules_none()).color(weak));
    }
    for (rule, name) in &shown.rules {
        line(ui, &rule.payee, Some(name), |ui| {
            let heard = format!("{}: {}", t.remove(), rule.payee);
            if row_button(ui, icons::CLOSE, t.remove(), &heard) {
                *asked = Some(CategoryAsk::RemoveRule(rule.clone()));
            }
        });
    }
}
