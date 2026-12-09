//! The person's categories and payee rules (obf-1246, ADR 0079), under
//! the keys and in the forms the Dart core's `account_categories.dart`
//! uses: settings of the person, one list for all their Accounts, read
//! from the log alone by the user's own Devices' entries, the newest
//! winning, so another person's Device changes nothing. A Transaction
//! keeps a category's value; the list gives each value the name shown.
//!
//! `shown` is the app's word for each built-in value it shows, by value
//! (`oldbrainfix.transfer` and the starter set); a built-in value it does
//! not hold shows by its English word ([`keys::ENGLISH`]). Inside
//! [`Store::drafting`] an AI Task reads what it drafted itself too, so a
//! second change of it builds on the first.

use std::collections::{HashMap, HashSet};

use serde_json::{Value, json};

use crate::account_notes::keys::TRANSFER_CATEGORY;
use crate::entry::Entry;
use crate::person_notes::one_line;
use crate::person_settings::keys::ENTITY;
use crate::search::lower_case;
use crate::store::{Store, utf16_cmp};
use crate::{Error, Result};

/// Where the person's categories and payee rules lie: fields of
/// [`ENTITY`].
pub mod keys {
    /// The person's list of categories: a JSON list of objects in their
    /// order, each with the string `value` and, once renamed, the string
    /// `name`, written compactly with `name` before `value`. Absent, null
    /// or anything not a list reads as the starter set ([`STARTERS`]).
    pub const CATEGORIES: &str = "categories";

    /// A payee rule: the field [`payee_rule`] of the payee's key
    /// ([`super::payee_key`]), holding the category's value; null once
    /// removed. A value that is empty or of more than one line reads as
    /// no rule.
    pub const PAYEE_RULE_PREFIX: &str = "payeeRule@";

    /// The field of the payee rule of the payee key `key`.
    pub fn payee_rule(key: &str) -> String {
        format!("{PAYEE_RULE_PREFIX}{key}")
    }

    /// What every built-in value starts with; no category the person
    /// adds does.
    pub const BUILT_IN_PREFIX: &str = "oldbrainfix.";

    pub const INCOME: &str = "oldbrainfix.income";
    pub const RENT: &str = "oldbrainfix.rent";
    pub const FOOD: &str = "oldbrainfix.food";
    pub const TRANSPORT: &str = "oldbrainfix.transport";
    pub const HEALTH: &str = "oldbrainfix.health";
    pub const INSURANCE: &str = "oldbrainfix.insurance";
    pub const LEISURE: &str = "oldbrainfix.leisure";
    pub const SHOPPING: &str = "oldbrainfix.shopping";

    /// The starter set, in its order: the list of a person who never
    /// changed it, the same in every language.
    pub const STARTERS: [&str; 8] = [
        INCOME, RENT, FOOD, TRANSPORT, HEALTH, INSURANCE, LEISURE, SHOPPING,
    ];

    /// The English word of each built-in value, "Transfer" and the
    /// starter set: what the cores show without the app's word, and what
    /// the AI reads.
    pub const ENGLISH: [(&str, &str); 9] = [
        (crate::account_notes::keys::TRANSFER_CATEGORY, "Transfer"),
        (INCOME, "Income"),
        (RENT, "Rent"),
        (FOOD, "Food"),
        (TRANSPORT, "Transport"),
        (HEALTH, "Health"),
        (INSURANCE, "Insurance"),
        (LEISURE, "Leisure"),
        (SHOPPING, "Shopping"),
    ];
}

/// The app's word for each built-in value it shows, by value.
pub type ShownWords = HashMap<String, String>;

/// One category of the person's list: its `value`, which a Transaction
/// keeps, and the `name` the person gave it, none while it was never
/// renamed.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AccountCategory {
    pub value: String,
    pub name: Option<String>,
}

impl AccountCategory {
    fn of(value: &str) -> AccountCategory {
        AccountCategory {
            value: value.to_string(),
            name: None,
        }
    }
}

/// One payee rule: every later Transaction of the payee of the key
/// `payee` gets the category of the value `category`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PayeeRule {
    /// The payee trimmed and in lower case ([`payee_key`]).
    pub payee: String,
    pub category: String,
}

/// The list a stored `value` of [`keys::CATEGORIES`] reads as
/// ([`AccountCategories::categories`]): the starter set for none or what
/// is no JSON list. An item that is no object, has no non-empty one-line
/// string `value`, holds the value of "Transfer" or one an earlier item
/// has, is skipped; a `name` that is no non-empty one-line string is
/// ignored.
pub fn list_of(value: Option<&str>) -> Vec<AccountCategory> {
    let starters = || {
        keys::STARTERS
            .iter()
            .map(|v| AccountCategory::of(v))
            .collect()
    };
    let Some(value) = value else {
        return starters();
    };
    let Ok(Value::Array(items)) = serde_json::from_str::<Value>(value) else {
        return starters();
    };
    let mut seen = HashSet::new();
    let mut read = Vec::new();
    for item in &items {
        let Value::Object(item) = item else {
            continue;
        };
        let Some(value) = item.get("value").and_then(Value::as_str) else {
            continue;
        };
        if !is_one_line(value) || value == TRANSFER_CATEGORY || !seen.insert(value) {
            continue;
        }
        let name = item
            .get("name")
            .and_then(Value::as_str)
            .filter(|name| is_one_line(name));
        read.push(AccountCategory {
            value: value.to_string(),
            name: name.map(str::to_string),
        });
    }
    read
}

/// Whether `value` is built in: "Transfer" or one of the starter set.
pub fn is_built_in(value: &str) -> bool {
    keys::ENGLISH.iter().any(|(v, _)| *v == value)
}

/// The word shown for the built-in `value`: the app's in `shown`, else
/// the English one; none for a value not built in.
pub fn built_in_word(value: &str, shown: &ShownWords) -> Option<String> {
    let english = keys::ENGLISH.iter().find(|(v, _)| *v == value)?.1;
    Some(shown.get(value).map_or(english, String::as_str).to_string())
}

/// The payee `payee` as a rule keeps it: trimmed and in lower case.
pub fn payee_key(payee: &str) -> String {
    lower_case(payee.trim())
}

/// The name the list `list` shows for `value`.
pub(crate) fn name_in(list: &[AccountCategory], value: &str, shown: &ShownWords) -> String {
    if let Some(name) = list
        .iter()
        .find(|c| c.value == value)
        .and_then(|c| c.name.as_ref())
    {
        return name.clone();
    }
    built_in_word(value, shown).unwrap_or_else(|| value.to_string())
}

/// `text` trimmed and in lower case: a name as names are compared.
fn fold(text: &str) -> String {
    lower_case(text.trim())
}

/// Whether `text` is not empty when trimmed and holds no line break.
fn is_one_line(text: &str) -> bool {
    !text.trim().is_empty() && !text.contains(['\n', '\r'])
}

/// Whether `name` may be a new name: of a category to add, or of the
/// value `renamed` of `list` when given, compared against the names of
/// the others then.
fn may_name(
    list: &[AccountCategory],
    name: &str,
    renamed: Option<&str>,
    shown: &ShownWords,
) -> bool {
    let kept = name.trim();
    if kept.is_empty() || !is_one_line(kept) || kept.starts_with(keys::BUILT_IN_PREFIX) {
        return false;
    }
    let folded = lower_case(kept);
    let transfer =
        built_in_word(TRANSFER_CATEGORY, shown).unwrap_or_else(|| TRANSFER_CATEGORY.to_string());
    if fold(&transfer) == folded {
        return false;
    }
    list.iter().all(|c| {
        Some(c.value.as_str()) == renamed
            || !((renamed.is_none() && c.value == kept)
                || fold(&name_in(list, &c.value, shown)) == folded)
    })
}

/// `list` as the person's list is written: compactly, `name` before
/// `value`.
fn encode(list: &[AccountCategory]) -> String {
    let items: Vec<Value> = list
        .iter()
        .map(|c| match &c.name {
            Some(name) => json!({"name": name, "value": c.value}),
            None => json!({"value": c.value}),
        })
        .collect();
    Value::Array(items).to_string()
}

/// The person's categories and payee rules in the log.
pub struct AccountCategories<'a> {
    store: &'a Store,
}

impl<'a> AccountCategories<'a> {
    pub fn new(store: &'a Store) -> AccountCategories<'a> {
        AccountCategories { store }
    }

    /// The entries of [`ENTITY`] the user's own Devices wrote, from the
    /// log alone; inside [`Store::drafting`] with what the AI Task
    /// drafted, which are this Device's.
    fn own_entries(&self) -> Result<Vec<Entry>> {
        let all = match self.store.drafting_into() {
            Some(_) => self.store.history(ENTITY)?,
            None => self.store.logged_history(ENTITY)?,
        };
        let mut own = HashMap::new();
        let mut kept = Vec::new();
        for e in all {
            if self.store.written_by_own_in(&e.device, &mut own)? {
                kept.push(e);
            }
        }
        Ok(kept)
    }

    /// The newest value of `field` the user's own Devices wrote, as an
    /// Account's import columns are read too (obf-1247).
    pub(crate) fn own_latest(&self, field: &str) -> Result<Option<String>> {
        let entries = self.own_entries()?;
        self.store
            .latest_by_own(&entries, field, &mut HashMap::new())
    }

    /// The person's list in their order ([`list_of`]): the starter set
    /// while none was written.
    pub fn categories(&self) -> Result<Vec<AccountCategory>> {
        let read = || Ok(list_of(self.own_latest(keys::CATEGORIES)?.as_deref()));
        if self.store.drafting_into().is_some() {
            return read();
        }
        Ok((*self.store.worked_out("account_categories:list", read)?).clone())
    }

    /// The name shown for the category `value`: the name the person gave
    /// it in their list, else the word for a built-in value
    /// ([`built_in_word`]), else the value itself. A value not in the
    /// list, removed from it, typed by another person or imported shows
    /// so too.
    pub fn name_of(&self, value: &str, shown: &ShownWords) -> Result<String> {
        Ok(name_in(&self.categories()?, value, shown))
    }

    /// Whether "Add category" takes `name`: one line, not empty when
    /// trimmed, not starting with `oldbrainfix.`, neither a value of the
    /// list nor a name the list or "Transfer" shows, in lower case.
    pub fn may_add(&self, name: &str, shown: &ShownWords) -> Result<bool> {
        Ok(may_name(&self.categories()?, name, None, shown))
    }

    /// "Add category": appends a category whose value is `name` as typed,
    /// trimmed. Refused, writing nothing, when [`Self::may_add`] refuses
    /// it.
    pub fn add_category(&self, name: &str, shown: &ShownWords) -> Result<()> {
        let mut list = self.categories()?;
        if !may_name(&list, name, None, shown) {
            return Err(Error::Invalid(format!("not a new category: {name}")));
        }
        list.push(AccountCategory::of(name.trim()));
        self.store_list(&list)
    }

    /// Whether Rename gives the category `value` of the list the name
    /// `name`: as [`Self::may_add`], against the names of the others
    /// only.
    pub fn may_rename(&self, value: &str, name: &str, shown: &ShownWords) -> Result<bool> {
        let list = self.categories()?;
        Ok(list.iter().any(|c| c.value == value) && may_name(&list, name, Some(value), shown))
    }

    /// Rename: gives the category `value` of the list the name `name`,
    /// trimmed. The name it shows already writes nothing; the name it
    /// shows unnamed, the word of a built-in value or the value itself,
    /// takes the person's name off. Refused, writing nothing, when
    /// [`Self::may_rename`] refuses it.
    pub fn rename_category(&self, value: &str, name: &str, shown: &ShownWords) -> Result<()> {
        let list = self.categories()?;
        if !list.iter().any(|c| c.value == value) || !may_name(&list, name, Some(value), shown) {
            return Err(Error::Invalid(format!("not a new name of {value}: {name}")));
        }
        let kept = name.trim();
        if kept == name_in(&list, value, shown) {
            return Ok(());
        }
        let unnamed = built_in_word(value, shown).unwrap_or_else(|| value.to_string());
        let renamed: Vec<AccountCategory> = list
            .iter()
            .map(|c| {
                if c.value != value {
                    return c.clone();
                }
                AccountCategory {
                    value: value.to_string(),
                    name: (kept != unnamed).then(|| kept.to_string()),
                }
            })
            .collect();
        self.store_list(&renamed)
    }

    /// Remove: takes the category `value` out of the list and removes
    /// every payee rule that gives it, in one batch. Its Transactions
    /// keep their value. Nothing when the list does not hold it.
    pub fn remove_category(&self, value: &str) -> Result<()> {
        let list = self.categories()?;
        if !list.iter().any(|c| c.value == value) {
            return Ok(());
        }
        self.store.batch(|| {
            let kept: Vec<AccountCategory> =
                list.iter().filter(|c| c.value != value).cloned().collect();
            self.store_list(&kept)?;
            for rule in self.payee_rules()? {
                if rule.category == value {
                    self.store
                        .append(ENTITY, &keys::payee_rule(&rule.payee), None, None)?;
                }
            }
            Ok(())
        })
    }

    /// The value a Transaction's form keeps for `typed`: none when it is
    /// empty, "Transfer" for its name or its value, the value of a name
    /// the list shows, else the text as typed, trimmed. Names are
    /// compared trimmed and in lower case.
    pub fn category_value(&self, typed: &str, shown: &ShownWords) -> Result<Option<String>> {
        let kept = typed.trim();
        if kept.is_empty() {
            return Ok(None);
        }
        let folded = lower_case(kept);
        let transfer = built_in_word(TRANSFER_CATEGORY, shown)
            .unwrap_or_else(|| TRANSFER_CATEGORY.to_string());
        if kept == TRANSFER_CATEGORY || fold(&transfer) == folded {
            return Ok(Some(TRANSFER_CATEGORY.to_string()));
        }
        let list = self.categories()?;
        Ok(Some(
            list.iter()
                .find(|c| fold(&name_in(&list, &c.value, shown)) == folded)
                .map_or(kept, |c| c.value.as_str())
                .to_string(),
        ))
    }

    /// Save on a Transaction's form, added or edited (obf-1246): with
    /// the category `category` as typed, adds it to the end of the list
    /// when the list does not show it and Add takes it, and gives the
    /// payee `payee` the rule of its value when it differs, "Transfer"
    /// included, in one batch. Without a category nothing is written, so
    /// the payee's rule stays; without a payee, no rule. Refused for a
    /// payee or category of more than one line.
    pub fn remember_category(
        &self,
        payee: Option<&str>,
        category: Option<&str>,
        shown: &ShownWords,
    ) -> Result<()> {
        let Some(value) = self.category_value(category.unwrap_or_default(), shown)? else {
            return Ok(());
        };
        let key = payee_key(payee.unwrap_or_default());
        self.store.batch(|| {
            let mut list = self.categories()?;
            if value != TRANSFER_CATEGORY
                && !list.iter().any(|c| c.value == value)
                && may_name(&list, &value, None, shown)
            {
                list.push(AccountCategory::of(&value));
                self.store_list(&list)?;
            }
            if !key.is_empty() {
                self.set_payee_rule(&key, Some(&value))?;
            }
            Ok(())
        })
    }

    /// The category value the payee rule of `payee` gives; none when
    /// there is none. A Transaction's form fills it in while its category
    /// is empty, and an import gives it to a Transaction it adds without
    /// one.
    pub fn category_for_payee(&self, payee: &str) -> Result<Option<String>> {
        let key = payee_key(payee);
        if key.is_empty() {
            return Ok(None);
        }
        Ok(self
            .own_latest(&keys::payee_rule(&key))?
            .filter(|value| is_one_line(value)))
    }

    /// Gives the payee `payee` the rule of the category `value`; none
    /// removes its rule. The same again writes nothing. Refused for a
    /// payee that is empty when trimmed, or a payee or value of more than
    /// one line.
    pub fn set_payee_rule(&self, payee: &str, value: Option<&str>) -> Result<()> {
        let key = payee_key(payee);
        if key.is_empty() || !is_one_line(&key) {
            return Err(Error::Invalid(format!("not a payee: {payee}")));
        }
        let kept = one_line(value)?;
        if self.category_for_payee(&key)? == kept {
            return Ok(());
        }
        self.store
            .append(ENTITY, &keys::payee_rule(&key), kept.as_deref(), None)
            .map(drop)
    }

    /// Remove on a payee rule: the payee `payee` has none any more. A
    /// key as [`Self::payee_rules`] lists it is removed as written, so a
    /// rule the other core folded otherwise goes too; any other payee is
    /// folded first.
    pub fn remove_payee_rule(&self, payee: &str) -> Result<()> {
        let field = keys::payee_rule(payee);
        if self.own_latest(&field)?.is_some() {
            return self.store.append(ENTITY, &field, None, None).map(drop);
        }
        self.set_payee_rule(payee, None)
    }

    /// The payee rules, by their key in code-unit order, every key as
    /// written, so both cores list one log alike even where their lower
    /// case differs.
    pub fn payee_rules(&self) -> Result<Vec<PayeeRule>> {
        let mut held: HashMap<String, Entry> = HashMap::new();
        for e in self.own_entries()? {
            if !e.field.starts_with(keys::PAYEE_RULE_PREFIX) {
                continue;
            }
            let newer = held
                .get(&e.field)
                .is_none_or(|had| Store::latest_wins(&e, had) == std::cmp::Ordering::Greater);
            if newer {
                held.insert(e.field.clone(), e);
            }
        }
        let mut rules: Vec<PayeeRule> = held
            .into_iter()
            .filter_map(|(field, e)| {
                let key = field.get(keys::PAYEE_RULE_PREFIX.len()..)?;
                let value = e.value?;
                (!key.is_empty() && is_one_line(&value)).then(|| PayeeRule {
                    payee: key.to_string(),
                    category: value,
                })
            })
            .collect();
        rules.sort_by(|a, b| utf16_cmp(&a.payee, &b.payee));
        Ok(rules)
    }

    /// Writes `list` as the person's list; the list as read already
    /// writes nothing.
    fn store_list(&self, list: &[AccountCategory]) -> Result<()> {
        let text = encode(list);
        if text == encode(&self.categories()?) {
            return Ok(());
        }
        self.store
            .append(ENTITY, keys::CATEGORIES, Some(&text), None)
            .map(drop)
    }

    /// The value of the category `given` names, as the AI port takes it:
    /// "Transfer" by its value or English word, a value of the list, or
    /// a name the list shows with the English words, compared trimmed and
    /// in lower case; none for anything else.
    pub(crate) fn value_named(&self, given: &str) -> Result<Option<String>> {
        let kept = given.trim();
        let english = ShownWords::new();
        let list = self.categories()?;
        if let Some(c) = list.iter().find(|c| c.value == kept) {
            return Ok(Some(c.value.clone()));
        }
        Ok(self
            .category_value(kept, &english)?
            .filter(|v| v == TRANSFER_CATEGORY || list.iter().any(|c| c.value == *v)))
    }

    /// The values an AI Task may not take out of the list (ADR 0079):
    /// those of the list as the log holds it, and as the task reads it
    /// with what it drafted.
    pub(crate) fn kept_values(&self) -> Result<HashSet<String>> {
        let logged = self.store.log_only(|| self.categories())?;
        let drafted = self.categories()?;
        Ok(logged.into_iter().chain(drafted).map(|c| c.value).collect())
    }
}

#[cfg(test)]
mod tests;
