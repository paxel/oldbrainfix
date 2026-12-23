# A bank statement keeps every column

Amends ADR 0080. A CSV import kept four columns of a bank's file: the date, the amount, one payee column and one text column (obf-1362, #698, grilled 2026-12-21). Everything else the bank writes was dropped, and a DKB file, which names the recipient and the payer in two columns, lost the person who paid on every payment in. The person wants their finances as fully as the banks give them. ADR 0080 stays as it is; this record changes it where it says so. Both cores read and import alike (`account_statements.dart`, `account_statements.rs`, the fixture `account-statements`).

## The payee by the amount's sign

The column step has two payee columns instead of one: the payee of money out and the payee of money in. A row whose amount is below zero, or zero, takes its payee from the first; a row above zero from the second. Either may be left empty, and a bank with one name column picks it for both.

They are suggested by the first name that contains, in ASCII lower case, one of these words in their order: money out `empf`, `payee`, `name`; money in `zahlungspflichtig`, `auftraggeber`, `name`. A column is still suggested once, but the payee of money in may be the column suggested for money out, so one name column is suggested for both; and when only one of the two is found, the other is suggested the same, so Sparkasse's "Beguenstigter/Zahlungspflichtiger" stands in both.

## Status

The column step has an optional status column, suggested by a name that contains `status`. A data row whose status, trimmed and in ASCII lower case, is `vorgemerkt` or `pending` is left out before its date and amount are read, and counted apart from the rows that did not read; every other value, an empty one too, is booked. The import tells how many it left out as pending. The bank books such a row later, often on another day, and the next statement brings it.

A CAMT entry other than `BOOK` stays left out and not counted, as ADR 0080 has it.

## Text from several columns

The text is a list of columns in the order picked. The cleaned values of a row's text columns that are not empty are joined by " · " (a space, U+00B7, a space); none is no text. It is suggested by the words of ADR 0080, one column.

## Reference

The column step has an optional reference column, suggested by a name that contains `kundenreferenz`, `end-to-end` or `reference`, not a bare `referenz`, which DKB's "Mandatsreferenz" would match. Its cleaned value is the row's reference, as a CAMT entry's (ADR 0080), and takes part in the check for what is already there.

## Details

Every column of the header that no column of the step picked is kept on the row as its details: pairs of the column's name and the row's value, each cleaned as a payee is, in the order of the file, a pair whose name or value is empty left out. Columns are picked by their place, the first of a name; a second column of the same name is a detail.

A Transaction gains the field `details`: a JSON array of arrays of two strings, name and value, written compactly (`[["Wertstellung","30.03.26"],["IBAN","DE02…"]]`), absent when there are none. A name may come twice. Any other value reads as none. As the reference, only an import writes it; the form neither shows nor changes it, and an edit keeps it. It goes wherever the Transaction goes (filing, offers, the Backup). The phone and the desktop show the details under the Transaction, read-only.

### CAMT details

A CAMT entry fills its details from a fixed list, under the names of DKB's CSV columns, so both kinds of statement read alike, in this order and each only when it is there:

- **Wertstellung**: the entry's `ValDt/Dt`, else the first ten characters of `ValDt/DtTm`.
- **Umsatztyp**: the entry's `BkTxCd/Prtry/Cd`, else its `BkTxCd/Domn/Cd`, `Domn/Fmly/Cd` and `Domn/Fmly/SubFmlyCd`, those there joined by `/`.
- **IBAN**: the other party's account of the entry's one `TxDtls`: `RltdPties/CdtrAcct/Id/IBAN` for `DBIT`, `RltdPties/DbtrAcct/Id/IBAN` for `CRDT`.
- **Gläubiger-ID**: `RltdPties/Cdtr/Id/PrvtId/Othr/Id` of that `TxDtls`, else the same below `Cdtr/Pty`.
- **Mandatsreferenz**: `Refs/MndtId` of that `TxDtls`.

An entry of several `TxDtls` keeps only the first two, as its payee is none.

## Already there

ADR 0080's rule stays, and one is added: a Transaction not removed that has neither a reference nor details, typed by hand or imported before this change, matches a row by its date and amount alone. Each Transaction still takes one row. The rows are matched in two passes, each in the order of the file: first every row that matches a Transaction fully (date, amount, payee and reference), a Transaction with a reference or details taken before one with neither; then every row left by date and amount among those with neither. So a row's full twin is never taken by another row first, and a statement imported before this change, whose payee may now read otherwise, comes in once more as nothing new.

## AI reads the bank details

The Finances page has one switch, "AI reads the bank details", off at first. It is a setting of the person: the field `aiReadsBankDetails` on `settings:person` (ADR 0040), `on` while it is on, any other value off, read by the user's own Devices' entries, the newest winning. The AI neither reads nor sets it; an AI Task's writes of `settings:person` stay those of ADR 0079 and 0080.

While it is on, `read_transactions`, in Ask and on the AI port, hands out each Transaction's `details` as a list of objects of `name` and `value`, empty for none; while it is off, its output is as before, byte for byte. A Member's details in a Shared Area are read as their payee and text are. The tool's description says so in both cores.

## The columns are remembered

`importColumns@<note>` keeps its JSON object, written compactly with its keys in code-unit order: the strings `amount` and `date`; when given, the strings `payeeIn`, `payeeOut`, `reference` and `status`; and when not empty, `text`, a list of strings (`{"amount":"Betrag (€)","date":"Buchungsdatum","payeeIn":"Zahlungspflichtige*r","payeeOut":"Zahlungsempfänger*in","reference":"Kundenreferenz","status":"Status","text":["Verwendungszweck"]}`). Each name is trimmed, an empty one is none, and a text column named twice is kept once.

A value written before reads still: when it holds neither `payeeOut` nor `payeeIn`, its `payee` is both; a `text` string is a list of one. So an Account imports by its old columns as before, and they are written in the new shape only when an import uses others. A file is read by the remembered columns when one row holds every name they name.

## The AI port

- `read_import_columns` answers the columns in the new shape: `date`, `amount`, `payeeOut`, `payeeIn`, `status` and `reference`, null where none, and `text`, a list.
- `set_import_columns` takes `payeeOut`, `payeeIn`, `status`, `reference` and `text`, a list of header names, instead of `payee` and one `text`; a Pending Change reviewed under "Accounts changed" as before. Ask's change tool of the same name says the same, word for word.

## Found by search

Amended by obf-1362, the "found by search" of its point 6, which the import was first built without.

- **Search** (ADR 0048), with the index and without it, reads beside a Note's texts every Transaction not removed that names an Account and holds a readable day and amount: its payee, its text and its reference as they are, and the values of its details, never their names. A hit finds the Transaction's Account, whoever wrote the Transaction and whether the Account is Mine or not, as a Tally entry's line finds its Tally; the find bar shows no places for it. Its category and amount are not read there.
- **An Account's own search** (`AccountNotes.transactionsMatching`, `transactions_matching`), which the Transactions lists of the phone and the desktop use, gives the Account's Transactions not removed, in the list's order, that hold every word of the query. The query is cut at white space (Unicode's White_Space, as Rust's `char::is_whitespace`), and each word is folded as search folds; a word may be found in another text than the next: the payee, the text, the reference, a detail's value, the category by the name shown (the app's words for the built-in ones) and the amount as written, without grouping, with "." and with "," as the decimal sign, "-" before money out, so "42,50" and "42.50" both find -42.50. A blank query gives them all; one whose words fold to nothing, such as an accent alone, none. It reads that Account's Transactions alone, without the index.
- **The AI.** `find_notes` and the AI port's `list_notes` with `search` read a Transaction's reference and details only while "AI reads the bank details" is on, as the AI is never handed the reference otherwise; its payee and text always. `read_transactions` takes a `search`, in Ask and on the AI port alike: only the Transactions the Account's own search finds, the categories by their English words, as the tool names them, the details only while the switch is on; `found` and the months reckon only those, and the balance stays the Account's. What is Hidden from AI stays as it was: a hidden Account's Transactions do not exist for the AI and find nothing. The reference is searched though `read_transactions` does not hand it out, so a search tells the AI only whether a reference holds a word.
- `find_notes`' description names the transactions' payees and texts; `read_transactions`' says what its `search` reads.

## Considered Options

- Payees by the user's own name, read from the Profile (rejected: a name is written many ways, and the sign needs no knowledge of the person).
- One payee column with a fallback list (rejected: the second column is the payer, not a spare).
- Pending rows imported and replaced once booked (rejected: a booked row may come on another day and with another reference; it would be a duplicate).
- The other columns joined into the text (rejected: the text grows long and the payee rules and search of the text read worse; the details stay apart).
- Details as a JSON object of name to value (rejected: a bank may write a name twice, and an object's key order differs by build).
- Details read by the AI always (rejected: IBANs and mandate references are the person's bank data; they choose).
- The AI may switch the setting (rejected: a model would ask itself for more of the person's data).
- A bare `referenz` as the reference's word (rejected: DKB's "Mandatsreferenz").
- Counting CAMT's pending entries as well (left: ADR 0080 leaves them out uncounted, and a camt.053 is a booked statement).
- Searching the details (left at first: no search read Transactions, their payee and text neither; done since, see Found by search).

## Consequences

- A Transaction may carry `details`; a version before it ignores them and shows nothing of them.
- `settings:person` gains `aiReadsBankDetails`, which the AI may not write.
- An Account's remembered columns are rewritten in the new shape on the next import that uses other columns; a version before it reads the new shape as none and asks again.
- A Transaction without a reference and without details now skips a row of the same date and amount, whatever its payee.
- `read_transactions`' description grows by one sentence; its output changes only while the person lets the AI read the details.
- Search finds an Account by its Transactions; the index is built anew once (version 7).

## Changes to earlier decisions

- ADR 0080: the column step has a payee for money out and one for money in, a list of text columns, a status and a reference; pending rows are left out and counted; every column not picked is kept as the Transaction's details; a CAMT entry keeps five details; a Transaction with neither a reference nor details matches by date and amount; the remembered columns take the new shape and read the old.
- ADR 0078: a Transaction gains `details`, written by an import only.
- ADR 0026: `read_transactions` hands out the details while the person lets it; the import tools take the new columns; it takes a `search`, and `find_notes` and the AI port's `list_notes` search the details only while the person lets the AI read them.
- ADR 0048: the index reads a Transaction's payee, text, reference and the values of its details, and search finds its Account by them.
