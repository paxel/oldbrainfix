# An Account is a kind whose transactions lie beside it

Amends ADR 0013, 0026, 0038, 0063 and 0071. The person wants to keep their household book in the app: what came in, what went out, and where it went (obf-1245, #562, Q12, Q13, Q15 and Q16 of 2026-12-06). An Account is a kind of Note, as a Tally is (ADR 0028): its text is its Name and Description, its content its currency and its Transactions, which lie beside it as a Tally's entries do. Both cores read and write it alike (`account_notes.dart`, `account_notes.rs`, the fixture `accounts`). A bank connection and exchange rates are out of scope; the person's own list of categories with a starter set and payee rules (obf-1246) and the import of CAMT and CSV statements (obf-1247) come later and build on this.

## How an Account is stored

The kind lies in the Note's `kind`, as a Person's does (ADR 0075): `account:<making id>`. `NoteKinds.of` (`NoteKind::of`) reads it after the Tally and the Session, beside the lists, the Login and the Person. A version that does not know Accounts reads it as a list it does not know and shows a Plain Note of its Name and Description.

Its currency is the field `account:currency` on the Note: an ISO 4217 code, three letters `A` to `Z`, written once, when the Note is made an Account. Anything else, or none, reads as no currency: amounts show with two decimals and no code, and its balance counts under the empty code. No change of it is offered: the amounts are kept in its minor units, and another currency would read them as other sums. An Account stays an Account, as a Tally stays a Tally: its kind badge offers no other kind, so its Transactions never hide behind a Plain Note.

How many decimals a currency has is a table in both cores (`AccountCurrencies.decimals`, `account_currencies::decimals`): none for BIF, CLP, DJF, GNF, ISK, JPY, KMF, KRW, PYG, RWF, UGX, UYI, VND, VUV, XAF, XOF and XPF; three for BHD, IQD, JOD, KWD, LYD, OMR and TND; four for CLF and UYW; two for every other code and for none. The fixture holds the table, so the cores cannot drift.

## Transactions lie beside it

A Transaction is the entity `transaction:<id>` with `$type` = `transaction`, `note` (the Account's Note) and:

- `date`: the day it counts for, `YYYY-MM-DD`, a calendar day and no instant, so every Device and both cores put it in the same month whatever their clock; a value that is no day is not read.
- `amount`: a whole number of the currency's minor units (cents for EUR, yen for JPY, fils for KWD), signed, money in positive and money out negative, written as plain integer text (`-1250`, `0`, `300000`) without a plus, a leading zero or a decimal point, at most 10^15 either way. Reading accepts only that form; a Transaction without it is not read.
- `payee`, `category`, `text`: one line each, trimmed, absent when empty. A value of more than one line is refused. Its `text`, as a Checklist Line's, is a unit of Conflicts: two Devices changing it at once open one, which those who may change the Transaction resolve.
- `trashed`: when it was removed; null when restored, as a Tally entry's.

A Transaction without a readable `date` and `amount` is not shown and not summed. They list newest first: by `date`, then by when their `$type` was written, then by id, the greater first.

The built-in category "Transfer" is the `category` value `oldbrainfix.transfer`, the same in every language; the apps show it in theirs ("Transfer", "Umbuchung"). Any other value is a category as typed: the person's own list of categories (obf-1246) will offer and rename them, and an import (obf-1247) will fill them. A transfer between two of the person's own Accounts is two ordinary Transactions, money out on one and money in on the other, each in "Transfer"; nothing links them.

A Transaction lies in the Area of its Note, as a Tally entry does (ADR 0028): it is sealed under that Area's key, goes with the Note when the Note is filed into a Shared Area (`withFiled`) and with an offer from afar, and is hidden from the AI with its Note or Area. It is judged like a Tally entry (ADR 0013): anyone with a role in the Area adds one to an Account in the lists, and only the person who wrote its first `$type`, or a Manager, changes or removes it. A blocked person's Transactions are refused and deleted like the rest of their writing (ADR 0021).

## Sums

The cores reckon every sum alike, over the minor units, held at the 64-bit limits, over the Transactions not removed, everyone's in a Shared Area, since an Account has one balance:

- **The balance** is the sum of all its amounts, transfers included: they move real money.
- **The months** (`months`): per calendar month of the date, `YYYY-MM`, newest first, its **income**, the sum of the positive amounts, and its **spending**, the sum of the negative amounts (a negative number), both leaving out "Transfer"; and its **categories**, the sum of the amounts of each category in it, "Transfer" and the empty category included, ordered by the stored value in code-unit order, the empty one first.
- **All accounts** (`totals`): the balances of several Accounts added per currency, never converted, one sum per code, ordered by code in code-unit order, the empty code first. The apps pass the Accounts they show in the lists: not in the trash, not merged, not in an Area whose lock is closed.

The cores also show an amount (`formatAmount`, `format_amount`: the minor units as a decimal with the currency's decimals, `-` before a negative one, the decimal sign the app passes, no grouping) and read one as typed (`parseAmount`, `parse_amount`: trimmed, an optional `+` or `-`, digits, and at most the currency's decimals after one `.` or `,`; anything else, more decimals than the currency has or more than 10^15 minor units is none). So `12,5` is 1250 in EUR and none in JPY, and both apps agree.

## Made

The kind badge makes a Plain Note an Account where a Person could be made (`AccountNotes.make(noteId, currency)`, `make`): a Note in the lists, of a text known here and not code, that is no list, Login, Person, Account, Tally or Session yet, by whoever may change it. It asks for the currency first, its field holding the code of the Device's region (`AccountCurrencies.forRegion`, `for_region`: a table in both cores of the regions and their currencies, none for a region it does not hold) and refusing anything but three letters. The kind and the currency are written in one batch, and the Note leaves Unsorted as a list does; its text stays, the first line its Name.

## Where it shows

- **Its card**: compact, its Name and its balance with the currency code ("Balance 1234.50 EUR"); detailed, the balance, "Add transaction", the latest five Transactions with the older folded under them, as a Tally's entries, and the months, the latest with its categories, the older folded.
- **Its page**: the balance and, when the person shows more than one Account, "All accounts" right under it, the totals per currency side by side ("1234.50 EUR · 80.00 CHF"), then "Add transaction", the Transactions and the months. This line is the only place that sums over several Accounts: it adds no screen and shows where the person looks at money anyway.
- **A Transaction** is added and edited on one form: its date (today at first), Spent or Received (Spent at first), the amount, the payee, the category with "Transfer" to pick, and the text. Its row opens it; the form also removes it, with Undo.
- **Search** (ADR 0048) finds an Account by its Name and Description as before; its Transactions' payees and texts are not indexed yet.
- **Merge** (ADR 0071): an Account never merges. Two books of one name are usually two accounts, and a merge would mix their currencies. `kindMerges` (`kind_merges`) is false and Merge into… is not offered.
- **Grooming** (ADR 0067) leaves Accounts alone, as it leaves a Tally.
- **Exports**: a Pack, a Sent Item, Share to an app, the vault and an AXT export carry an Account as a Plain Note of its Name and Description, without its currency and Transactions, as they carried a Person at first (ADR 0075). A Backup holds everything; an Account taken back from it, or taken over from a Legacy space, comes with its Transactions, the removed ones removed (obf-1383, obf-1391, ADR 0092). A Note's History names the kind; it does not list the Transactions.

## Ask and the AI port

- `read_note` names the kind `account` and hands out `account`: its `currency` (null for none), its `balance` as a decimal text with `.` (`formatAmount`) and how many `transactions` it holds; null for every other Note. `list_notes` names the kind `account`.
- `read_transactions` (Ask on the phone and on the desktop, and the AI port) reads an Account's Transactions as `read_tally_entries` reads a Tally's: newest first, everyone's, the latest 200 at most (`found` counts them all), only those of a range of days when one is given, each with its `id`, `date`, `amount` as a decimal text, `payee`, `category` (null for none and for "Transfer"), `transfer` (true for "Transfer") and `text`; beside them the Account's `currency` and `balance`, and the `months` of that range with their `income`, `spending` and `categories`, each with its `category` (null for none and for "Transfer"), `transfer` and `sum`, reckoned by the core, so the model does no sums of its own. Ask on the phone and on the desktop give the same bytes (the fixture `ask-tools`).
- The AI port gains `make_account`, which makes a Plain Note an Account in a currency given, a Pending Change reviewed under "Accounts changed". The trust rules change: an AI Task may write a Note's `account:currency` when it makes the Account, never later. The AI port makes Accounts only: Transactions are the person's own data and stay read-only for the AI, as ADR 0026 keeps a Tally's entries; an AI Task writes, changes and removes none.

## Considered Options

- A Tally with a money field (rejected: its entries count for Sessions, its charts and totals go by bar and by person, and a payee and a category have no place in its entries).
- The date as an instant, as a Tally entry's `at` (rejected: the month of a payment at midnight would differ by time zone, and a bank books by day).
- Amounts as decimal text, or in millionths as a Tally's (rejected: money is whole minor units, and sums of cents need no rounding).
- One currency per Transaction (rejected by Q15: one per account, as a bank keeps it).
- Converting sums of several currencies (rejected by Q15 and as out of scope: no exchange rates).
- "Transfer" stored as the word shown (rejected: a German and an English Device would read two categories).
- A transfer as one entity linking two Accounts (rejected by Q16: two ordinary Transactions, as the two bank statements show it, and an import of each statement makes its own).
- An "Accounts" page or a sum on an Area's list for all accounts (rejected for now: a new screen or a change of every list for one line; the Account's page is where the person looks at money).
- Back to a Plain Note from an Account (rejected: its Transactions would hide, and a forgetful person might lose a year's book on a badge).
- Searching the Transactions' payees and texts (left for later: the index would be built anew on every Device; Ask reads them through `read_transactions`).

## Consequences

- An Account read by a version before it shows as a Plain Note of its Name and Description; its currency and Transactions wait in the log.
- `read_note` gains `account`, null for every other Note, in Ask and the AI port; Ask gains `read_transactions`.
- An AI Task can make an Account, reviewed; it adds, changes and removes no Transaction.
- An Account goes out of the app as a Plain Note of its Name and Description.

## Changes to earlier decisions

- ADR 0038: the Account is a kind, read after the Tally and the Session from the Note's `kind`; the kind badge offers it from a Plain Note, and an Account stays an Account.
- ADR 0013: a Transaction is judged like a Tally entry.
- ADR 0071: an Account never merges.
- ADR 0063 and 0026: `read_note` hands out an Account's currency and balance, `read_transactions` its Transactions and sums; the AI port makes Accounts with `make_account` only, and Transactions stay read-only for the AI as ADR 0026 keeps a Tally's entries.

## Bank details and Mine (obf-1363)

Amended by obf-1363 (ADR 0092): an Account keeps an IBAN, a BIC and a holder (`account:iban`, `account:bic`, `account:holder`), and whether it is the person's own (`account:mine`, `false` for not Mine, any other value or none Mine). Only Accounts that are Mine are listed and added up on the Finances page and in "All accounts". A Person holds a bank account by the Relation `oldbrainfix.holds`; one made from a Person has no currency and may be given one once later, any while it holds no Transaction, else one of two decimals. Search finds an Account by its IBAN with or without spaces.

## A payment card (obf-1379)

Amended by obf-1379 (ADR 0093): an Account keeps a payment card, its number, expiry, name on the card and security code (`account:card_number`, `account:card_expiry`, `account:card_name`, `account:card_code`), the number and the code secrets as a Login's password is. "Add card…" in Finances makes a new Account of the person's own with only a card. Search and the AI see only the last four digits of the number, never the code.
