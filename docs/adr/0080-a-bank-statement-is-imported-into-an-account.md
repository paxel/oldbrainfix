# A bank statement is imported into an Account

Amends ADR 0026, 0078 and 0079. Typing every Transaction by hand is what makes a household book fail; the bank already has them (obf-1247, #578, Q17 of 2026-12-06). An Account takes the bank's exports: a CAMT.053 statement read as it is, and a CSV file whose columns the person maps once per Account. A Transaction already there is skipped, so an overlapping month imports twice safely. Both cores read the files and import them alike (`account_statements.dart`, `account_statements.rs`, the fixture `account-statements`).

## A Transaction gains its reference

A Transaction (ADR 0078) gains the field `reference`: the bank's reference of the booking, one line, trimmed, absent when none. Only an import writes it; the form neither shows nor changes it, and an edit keeps it. A Transaction typed by hand, and one imported from a CSV file, has none. It goes wherever the Transaction goes (filing, offers, the Backup) and is judged with it.

## Reading the file

A file is read from its bytes, at most 10 MiB; a bigger one is no statement. The bytes are UTF-8 without a byte-order mark when they are valid UTF-8 (a leading BOM is dropped), else Windows-1252, as German banks still write. Line breaks CR LF and CR read as LF.

A file whose first character but white space is `<` is read as XML; it is a CAMT statement when it holds an element `BkToCstmrStmt`, else it is no statement. Any other file is read as CSV. Elements are matched by their local name, whatever their namespace prefix, so every version of camt.053 reads alike.

### CAMT.053

Each `Ntry` of each `Stmt` is one row, in the order of the file; a batch booking (several `TxDtls`) stays one row, as the bank's balance counts it.

- **Status**: an entry whose `Sts` (its text, or its `Cd` in later versions) is other than `BOOK` is left out and not counted; without `Sts` it is booked.
- **Date**: `BookgDt/Dt`, else the first ten characters of `BookgDt/DtTm`, else `ValDt/Dt`, else `ValDt/DtTm` likewise.
- **Amount**: `Amt` as a decimal with `.`, signed by `CdtDbtInd`: `CRDT` money in, `DBIT` money out. Its currency is `Amt`'s `Ccy`, else the statement's `Acct/Ccy`.
- **Payee**: of the first `TxDtls` when the entry holds exactly one: for `DBIT` the `Nm` of `RltdPties/Cdtr` (or of `RltdPties/Cdtr/Pty`), for `CRDT` that of `RltdPties/Dbtr` likewise; none else.
- **Text**: the `Ustrd` lines of that one `TxDtls`'s `RmtInf`, joined by a space; when there are none, or several `TxDtls`, the entry's `AddtlNtryInf`.
- **Reference**: the entry's `AcctSvcrRef`, else the first `TxDtls/Refs/AcctSvcrRef`, else the entry's `NtryRef`, else the first `TxDtls/Refs/EndToEndId` unless it is `NOTPROVIDED`.

### CSV

- **Separator**: `;`, a tab or `,`, whichever reads the most rows of the most fields (at least two); a tie goes to the first in that order. Fields are read as RFC 4180 has them with that separator.
- **Header**: with the Account's remembered columns, the first row that holds every column they name; else the first row of the most fields. The rows before it (a bank's preamble) are left out, the rows after it are the data, and a row whose fields are all empty is left out and not counted.
- **Columns**: date and amount are needed, payee and text may be left empty. On an Account's first CSV import the app asks for them, each offered by the header's names, suggested by the first name that contains, in ASCII lower case, one of these words in their order: date `buchungstag`, `buchungsdatum`, `datum`, `date`; amount `betrag`, `amount`; payee `empf`, `zahlungspflichtig`, `auftraggeber`, `payee`, `name`; text `verwendungszweck`, `purpose`, `memo`, `description`, `text`. A column is suggested once. The step shows the first row as it would be imported, or that no row reads with these columns.
- **Date**: `YYYY-MM-DD` (what follows it after a `T` or a space is left out), `D.M.YYYY`, `D.M.YY` (20YY) or `D/M/YYYY` and `M/D/YYYY`. Slashes are read day first for the whole file, unless some row's second number is above 12 and no row's first number is: then the whole file is read month first.
- **Amount**: every character but `0` to `9`, `.`, `,`, `+` and `-` is left out (so blanks, `'`, `€` and `EUR` go), then a `+` or `-` before or a `-` after the digits signs it. When both `.` and `,` occur, the later one is the decimal sign and the other groups thousands; when one of them occurs more than once it groups; when it occurs once it is the decimal sign, unless exactly three digits follow it and the currency has fewer than three decimals, when it groups.

### Every row

A row's payee, text and reference are cleaned alike: every run of spaces, tabs, CR and LF becomes one space, then trimmed; an empty one is none. A row is refused, and counted, when its date is no calendar day, its amount does not read, has more decimals than the Account's currency but zeros, or lies beyond 10^15 minor units, or its currency (CAMT) is other than the Account's. An Account without a currency takes every currency with two decimals. When the Account keeps a currency and a CAMT entry is refused for another, the import names that currency.

## Importing

The import adds the rows in one batch, in the order of the file, through the same rule as the form (ADR 0078: in the lists, by anyone with a role in the Area). A row without a category gets its payee's rule's category (`categoryForPayee`, `category_for_payee`, ADR 0079); an import learns no rule.

**Already there**: a row is skipped when the Account holds a Transaction not removed with the same date, amount, payee and reference, a missing payee or reference matching only a missing one, compared as stored. Each Transaction there skips one row of its kind, so two equal coffees on one day both come in the first time and neither the second. A removed Transaction does not count: a bank's booking removed by mistake comes back, and the balance matches the bank's again.

The import tells how many were added, how many skipped as already there and how many rows did not read, and offers Undo, which removes those it added. A file that is no statement, or a CSV file of no readable row, adds nothing and says so.

## The columns are remembered

The columns of a CSV import are remembered for the person and that Account: the field `importColumns@` and the Account's Note id on `settings:person` (ADR 0040), read like a payee rule, by the user's own Devices' entries, the newest winning. Its value is a JSON object, written compactly with its keys in code-unit order, of the strings `amount`, `date` and, when given, `payee` and `text`, each a header name trimmed (`{"amount":"Betrag","date":"Buchungstag","payee":"Name","text":"Verwendungszweck"}`). Anything else reads as none. It is written in the batch of the import that used it, when it differs. It lies with the person and not on the Account's Note, because a Member of a Shared Area may add Transactions to an Account but not change its Note (ADR 0013), and each person exports from their own bank. An Account taken back from a Backup or taken over from a Legacy space brings its columns, written for the new Account (obf-1391, ADR 0092); a Pack's file carries none.

A later CSV import of that Account asks nothing: it reads the file with the remembered columns. When no row holds them all, or no row reads with them, the app asks again, suggesting the remembered names that the header holds.

## Where it shows

An Account's page, on the phone and the desktop, offers "Import statement" beside "Add transaction" to anyone who may add one. It opens the system's file picker for one file; on the phone the picker's copy, which holds the bank's data, is deleted in every case. Its card does not offer it.

## The AI port

The AI never imports: Transactions are the person's own data and stay read-only for the AI (ADR 0078). Its set-up is the remembered columns:

- `read_import_columns` reads an Account's remembered columns, null for none; an Account hidden from the AI is no Account there.
- `set_import_columns` sets them (an Account, a date and an amount column, a payee and a text column or none), a Pending Change reviewed under "Accounts changed".
- The trust rules change: of `settings:person`, an AI Task may also write the `importColumns@` field of an Account it sees. `read_transactions` stays as it is and hands out no reference.

## Considered Options

- One Transaction per `TxDtls` of a batch booking (rejected: the bank's statement and balance count the entry; "read as it is").
- Skipping a row when any equal Transaction is there (rejected: two equal payments on one day are two).
- Counting removed Transactions as there (rejected: the balance would stay off the bank's after a removal by mistake).
- The columns on the Account's Note (rejected: a Member who may add Transactions may not change the Note).
- The columns by their position (rejected: a bank's preamble grows and shrinks with its dates; the header names stay).
- Asking for the separator, the date order and the decimal sign (rejected: four columns are what Q17 asks; the file shows them).
- Matching header names in any case by the cores' lower case (rejected: ADR 0079 records how the two cores' lower case differ; names are matched as written, trimmed).
- A zipped CAMT file, camt.052 and camt.054, and a CSV with separate debit and credit columns (left for later).
- Handing the reference to `read_transactions` (rejected: a bank's key tells the model nothing, and Ask's bytes stay as they are).

## Consequences

- A Transaction may carry a `reference`; a version before it ignores it.
- `settings:person` gains `importColumns@` fields; the AI may write them.
- Re-importing a statement adds nothing; a statement overlapping the last adds only the new rows.

## Changes to earlier decisions

- ADR 0078: a Transaction gains `reference`, written by an import only; Transactions come from the form and from an import.
- ADR 0079: `settings:person` gains `importColumns@`; an import fills the category from a payee rule and learns none.
- ADR 0026: the AI port reads and sets an Account's import columns, reviewed; it imports nothing.
