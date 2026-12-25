# Categories and payee rules are settings of the person

Amends ADR 0026, 0040 and 0078. Sums per category need categories, and a way to fill them without sorting every row by hand (obf-1246, #577, Q14 of 2026-12-06). The person keeps one list of categories for all their Accounts, starting with a starter set they rename or remove, and giving a payee a category makes a payee rule: every later Transaction of that payee, typed or imported, gets that category. Both cores read and write them alike (`account_categories.dart`, `account_categories.rs`, the fixture `account-categories`).

## A Transaction keeps its category's value, the list its name

A Transaction's `category` stays as ADR 0078 stores it: a value that never changes once written. The list gives each value the name shown for it. So renaming a category changes no Transaction: one written later on another own Device, one of another person in a Shared Area, one behind a closed lock and one an AI Task can never change all show the new name, and the sums keep one row for it.

The name shown for a value is, in this order: the name the person gave it in their list; the app's word for a built-in value ("Transfer" and the starter set, in the app's language); the value itself. A value not in the list, removed from it, typed by another person or imported, still shows by that rule and still sums on its own row.

## The list

The list is the field `categories` of the entity `settings:person` (ADR 0040): a JSON list of objects in the person's order, each with the string `value` and, once renamed, the string `name`, written compactly with `name` before `value` (`[{"value":"oldbrainfix.food"},{"name":"Pets","value":"Animals"}]`). It is read from the log alone, by the user's own Devices' entries, the newest winning, so it is the same on all of the user's own Devices and another person's Device changes nothing. Two own Devices changing it apart end on the one written later, as the order of the Areas does.

Absent, null or anything not a JSON list reads as the starter set. An item that is no object, has no non-empty one-line string `value`, a `value` of `oldbrainfix.transfer`, or a `value` an earlier item has is skipped; a `name` that is no non-empty one-line string is ignored. An empty list stays empty: the person removed everything.

The starter set is the values `oldbrainfix.income`, `oldbrainfix.rent`, `oldbrainfix.food`, `oldbrainfix.transport`, `oldbrainfix.health`, `oldbrainfix.insurance`, `oldbrainfix.leisure` and `oldbrainfix.shopping`, in that order, the same in every language as "Transfer" is: English Income, Rent, Food, Transport, Health, Insurance, Leisure, Shopping; German Einkommen, Miete, Lebensmittel, Verkehr, Gesundheit, Versicherungen, Freizeit, Einkäufe. The cores hold the English words, for the AI. Nothing is written until the person changes the list, so a Device that never touched it holds no `categories` field.

Changing it writes the whole list as read, with the change, and the same list again writes nothing. Every name is trimmed and one line; names are compared as the person sees them, trimmed and in lower case by the cores' one rule (Dart `toLowerCase`, Rust `search::lower_case`), against the names shown for the list's values and for "Transfer". The app passes the name it shows for a built-in value (`shown`); without it the cores use the English word.

- **Add** (`addCategory`, `add_category`) appends a category whose value is the name as typed. It is refused when the name is empty, more than one line, starts with `oldbrainfix.`, is a name the list or "Transfer" already shows, or is a value of the list shown by another name ("Pets" while Pets shows as "Animals").
- **Rename** (`renameCategory`, `rename_category`) gives a value of the list a new name. It is refused like Add, but against the other names only; the name it already shows, compared exactly after trimming, writes nothing, so a change of case alone is a rename. A name equal to what the value shows without one, the app's word for a built-in value or the value itself, drops `name`. "Transfer" is not in the list and is not renamed.
- **Remove** (`removeCategory`, `remove_category`) takes a value out of the list and removes every payee rule that gives it, so no rule fills a category the person no longer has. Its Transactions keep their value and show it by the rule above: a starter value by the app's word, any other by the value as first typed.

## Payee rules

A payee rule is the field `payeeRule@` and the payee's key on the same entity, holding the category value; null once removed. The key is the payee trimmed and in lower case by the same rule, so "REWE " and "Rewe" are one payee. It is read like the list, by the user's own Devices' entries, the newest of each field winning; a value that is empty or of more than one line reads as no rule. Rules are kept per field, so two own Devices that learn two payees apart keep both; one payee learnt apart ends on the later.

- **Learning** (`rememberCategory`, `remember_category`): Save on a Transaction's form, added or edited, with a payee and a category, writes the rule for that payee when it differs, "Transfer" included; Save without a category leaves the payee's rule as it is. The same call adds a category typed there that the list does not show to the end of the list, as Add does, so the next Transaction offers it. A Transaction's form turns what was typed into a value (`categoryValue`, `category_value`): empty is none, "Transfer"'s name or `oldbrainfix.transfer` is "Transfer", a name the list shows is that value, anything else is the text as typed.
- **Using** (`categoryForPayee`, `category_for_payee`): when the person types or picks a payee on the form and the category is still empty, the form fills in the rule's category; the person may change it before Save. An import (obf-1247) asks the same call for each Transaction it adds without a category. A rule changes no Transaction already written: "later" means from now on.
- **Seeing and removing** (`payeeRules`, `payee_rules`): the Finances page's Payee rules (Settings ▸ Categories before obf-1283) list the rules by their key in code-unit order, each key as written, each with the category's name shown and Remove; Remove of a listed key nulls that field as written. A field whose value is empty or of more than one line lists nothing.

## Where it shows

- **The Finances page's Categories and Payee rules** on the phone and the desktop (obf-1283; until then one section, Settings ▸ Categories): Categories, the list in its order, each with Rename and Remove, and "Add category"; Payee rules, a page of its own, the rules with Remove. "Transfer" shows as built in, without Rename or Remove. A link made before, `oldbrainfix://settings/categories`, opens Categories.
- **A Transaction's form** offers the list's names and "Transfer" to pick, still takes any name typed, and fills the category from a payee rule as above.
- **The months** on an Account's card and page show each category by its name shown.

## Ask and the AI port

- `read_transactions` (Ask and the AI port) gives a category by its name shown with the English word for a built-in value: `category` is the person's name for it, else `Income`, `Food` and so on for a starter value, else the value; still null for none and for "Transfer", with `transfer` true for "Transfer". So the model reads "Food", not a stored key.
- The AI port gains `read_categories`: the list in its order, each with its `value` and `name` shown. The list is set-up, like a Tally's fields, so it is read whole, a name first typed on a Transaction of an Account hidden from the AI included; a category is a word such as "Pets", not who was paid. It hands out no payee rules: their keys are payees, which may come from Accounts and Areas hidden from the AI.
- The AI port sets them up as Pending Changes reviewed under "Categories changed": `add_category`, `rename_category` and `set_payee_rule` (a payee and a category by its value or name, an empty category removing the payee's rule). It removes no category, as that removes rules it cannot read.
- The trust rules change: of `settings:person`, an AI Task may write `categories` when every value the list held before stays in it, and `payeeRule@` fields; no other field of it. Transactions stay read-only for the AI (ADR 0078). While an AI Task drafts, the desktop core reads its own drafts, so a second call builds on the first; `read_categories` reads the log alone, as `list_favourites` does, and shows a change once it is accepted.

## Considered Options

- Renaming by rewriting the Transactions' `category` (rejected: it misses another person's Transactions in a Shared Area, those behind a closed lock and those another own Device writes later, and an AI Task never writes a Transaction).
- Categories as ids with names (rejected: the value as typed is what ADR 0078 stores and what an import fills; an id adds a lookup for no case a name does not cover).
- The starter set stored in the language of the Device that first writes it, as the Areas' names are (rejected: a Transaction in a Shared Area would read in one person's language for both, and the AI would read whatever language came first).
- One JSON field for all payee rules (rejected: two own Devices learning payees apart would lose one).
- Applying a rule to the Transactions already written (rejected by Q14: every later Transaction).
- Handing the rules to the AI (rejected: payees of hidden Accounts would leak).
- Rules matching a part of the payee, such as "REWE" in "REWE SAGT DANKE 1234" (left for later: the import (obf-1247) shows what bank statements write).

## Consequences

- Every Device shows the starter set in its language until the person changes the list; from then on all their own Devices show the same list.
- The two cores' lower-case rules differ for some rare letters, so a payee written with such a letter may have one key on the phone and another on the desktop; a rule of the other key fills nothing there. Both cores still list and remove every rule as written, so the list and Remove agree on both.
- A removed category's Transactions show its value as first typed, not a name given later.
- An AI Task can add and rename categories and set payee rules, reviewed; it never removes a category nor writes a Transaction.

## Changes to earlier decisions

- ADR 0040: the person's categories and payee rules are settings of the person, fields of `settings:person`.
- ADR 0078: the person's list names the values; a renamed one shows by its new name, and `read_transactions` names categories as shown.
- ADR 0026: the AI port writes `settings:person`'s `categories` and `payeeRule@` fields, and no other setting.

## Amended by obf-1364: a Note without words

The AI tools of both cores, in Ask and the AI port, title a Note without words by the English word the app shows for it, as they read a built-in category by its English word: "Photo", "Voice recording", a file by its name or "Attachment" when it has none, "Checklist", "Shopping List", "Login", "Person", and "Account" for an Account with no photo (`_noteTitle`, `note_title`, the fixture `ask-tools`).

## Amended by obf-1395: a Note that holds nothing

The AI tools title a Tally and a Session without words "Tally" and "Session" (obf-1389), and a Plain Note that holds nothing, no text, photo, recording or file, "Plain Note", as the apps name the kind, no longer "Photo" (`Wordless.plain`, `Wordless::Plain`).
