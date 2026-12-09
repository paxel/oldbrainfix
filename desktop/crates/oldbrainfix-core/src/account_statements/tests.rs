// Tests may compute and slice freely; rust.yml of paxel/gates lints
// them with these lints allowed (obf-1252).
#![allow(clippy::arithmetic_side_effects, clippy::string_slice)]

use super::*;
use crate::account_categories::AccountCategories;
use crate::lan::{
    Joining, answer_sync, answer_sync_inviting, apply_answer_as, sync_request, sync_request_as,
};
use crate::shared::{AreaRole, Invite};
use crate::signing::{ImportReport, SigningKey};
use crate::store::tests::ticking;
use crate::{Notes, OwnProfile, PairedDevice, Places};
use chrono::Duration;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;
type Made<T> = std::result::Result<T, Box<dyn std::error::Error>>;

/// A camt.053.001.02 statement as banks write it, the Dart core's test's:
/// a booked debit with one transaction, a pending one, a batch booking,
/// one in another currency and a credit whose only reference is
/// NOTPROVIDED.
const CAMT_02: &str = r#"<?xml version="1.0" encoding="UTF-8"?>
<Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.02">
<BkToCstmrStmt>
<GrpHdr><MsgId>1</MsgId></GrpHdr>
<Stmt>
<Id>1</Id>
<Acct><Id><IBAN>DE00</IBAN></Id><Ccy>EUR</Ccy><Ownr><Nm>Ann</Nm></Ownr></Acct>
<Bal><Amt Ccy="EUR">100.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><Dt><Dt>2026-01-01</Dt></Dt></Bal>
<Ntry>
<Amt Ccy="EUR">12.50</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-05</Dt></BookgDt><ValDt><Dt>2026-01-06</Dt></ValDt>
<AcctSvcrRef>REF-1</AcctSvcrRef>
<NtryDtls><TxDtls>
<Refs><EndToEndId>E2E-1</EndToEndId></Refs>
<AmtDtls><TxAmt><Amt Ccy="EUR">99.99</Amt></TxAmt></AmtDtls>
<RltdPties><Dbtr><Nm>Ann</Nm></Dbtr><Cdtr><Nm>REWE  Markt
 GmbH</Nm></Cdtr></RltdPties>
<RmtInf><Ustrd>Einkauf</Ustrd><Ustrd> Filiale 12 </Ustrd></RmtInf>
</TxDtls></NtryDtls>
<AddtlNtryInf>Lastschrift</AddtlNtryInf>
</Ntry>
<Ntry>
<Amt Ccy="EUR">5.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>PDNG</Sts>
<BookgDt><Dt>2026-01-07</Dt></BookgDt>
</Ntry>
<Ntry>
<NtryRef>BATCH-7</NtryRef>
<Amt Ccy="EUR">30.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-08</Dt></BookgDt>
<NtryDtls><Btch><NbOfTxs>2</NbOfTxs></Btch>
<TxDtls><Refs><EndToEndId>A</EndToEndId></Refs><RltdPties><Cdtr><Nm>One</Nm></Cdtr></RltdPties></TxDtls>
<TxDtls><Refs><EndToEndId>B</EndToEndId></Refs><RltdPties><Cdtr><Nm>Two</Nm></Cdtr></RltdPties></TxDtls>
</NtryDtls>
<AddtlNtryInf>Sammler</AddtlNtryInf>
</Ntry>
<Ntry>
<Amt Ccy="USD">9.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
<BookgDt><Dt>2026-01-09</Dt></BookgDt>
</Ntry>
<Ntry>
<Amt>1500</Amt><CdtDbtInd>CRDT</CdtDbtInd>
<ValDt><DtTm>2026-01-10T08:00:00</DtTm></ValDt>
<NtryDtls><TxDtls><Refs><EndToEndId>NOTPROVIDED</EndToEndId></Refs>
<RltdPties><Dbtr><Nm>Employer &amp; Co</Nm></Dbtr></RltdPties></TxDtls></NtryDtls>
</Ntry>
</Stmt>
</BkToCstmrStmt>
</Document>
"#;

/// A camt.053.001.08 statement with namespace prefixes: its status in
/// `Cd`, its parties in `Pty`, its day as a date and time.
const CAMT_08: &str = r#"<?xml version="1.0"?>
<c:Document xmlns:c="urn:iso:std:iso:20022:tech:xsd:camt.053.001.08">
<c:BkToCstmrStmt><c:Stmt>
<c:Acct><c:Ccy>EUR</c:Ccy></c:Acct>
<c:Ntry>
<c:Amt Ccy="EUR">12.50</c:Amt><c:CdtDbtInd>DBIT</c:CdtDbtInd>
<c:Sts><c:Cd>BOOK</c:Cd></c:Sts>
<c:BookgDt><c:DtTm>2026-01-05T10:11:12+01:00</c:DtTm></c:BookgDt>
<c:AcctSvcrRef>REF-1</c:AcctSvcrRef>
<c:NtryDtls><c:TxDtls><c:RltdPties><c:Cdtr><c:Pty><c:Nm>REWE Markt GmbH</c:Nm></c:Pty></c:Cdtr></c:RltdPties>
<c:RmtInf><c:Ustrd><![CDATA[Einkauf <Filiale>]]></c:Ustrd></c:RmtInf></c:TxDtls></c:NtryDtls>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">2.000</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:Sts><c:Cd>BOOK</c:Cd></c:Sts>
<c:BookgDt><c:Dt>2026-01-11</c:Dt></c:BookgDt>
<c:NtryDtls><c:TxDtls><c:RltdPties><c:Dbtr><c:Pty><c:Nm>Bank</c:Nm></c:Pty></c:Dbtr></c:RltdPties></c:TxDtls></c:NtryDtls>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">1.001</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:BookgDt><c:Dt>2026-01-12</c:Dt></c:BookgDt>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">3.00</c:Amt><c:CdtDbtInd>CRDT</c:CdtDbtInd>
<c:BookgDt><c:Dt>2026-02-30</c:Dt></c:BookgDt>
</c:Ntry>
<c:Ntry>
<c:Amt Ccy="EUR">3.00</c:Amt>
<c:BookgDt><c:Dt>2026-01-13</c:Dt></c:BookgDt>
</c:Ntry>
</c:Stmt></c:BkToCstmrStmt>
</c:Document>
"#;

/// One clock for every Device of a test, a second further at each
/// reading, so what was written later wins everywhere.
static TICKS: std::sync::atomic::AtomicI64 = std::sync::atomic::AtomicI64::new(0);

fn device(seed: u8, name: &str) -> Made<Store> {
    let start = ticking()();
    let clock: crate::Clock = Box::new(move || {
        let n = TICKS.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        start + Duration::seconds(n)
    });
    let store = Store::in_memory(clock, move || Ok(SigningKey::from_seed([seed; 32])))?;
    OwnProfile::new(&store).apply_defaults(name, None)?;
    Ok(store)
}

fn remember(store: &Store, peer: &Store) -> TestResult {
    store.remember_device(&PairedDevice {
        id: peer.device_id()?,
        name: String::new(),
        fingerprint: String::new(),
        host: None,
        port: None,
        last_sync: store.now(),
        shared: true,
    })?;
    Ok(())
}

/// Ann with her Account "Giro" in EUR.
fn giro() -> Made<(Store, String)> {
    let ann = device(1, "Ann")?;
    let giro = Notes::new(&ann).capture("Giro", None, None)?.id;
    AccountNotes::new(&ann).make(&giro, "EUR")?;
    Ok((ann, giro))
}

fn day(year: i64, month: i64, d: i64) -> Day {
    Day::new(year, month, d)
}

fn row(date: Day, amount: i64) -> StatementRow {
    StatementRow {
        date,
        amount,
        payee: None,
        text: None,
        reference: None,
    }
}

fn some(text: &str) -> Option<String> {
    Some(text.to_string())
}

fn ready(reading: StatementReading) -> Made<StatementRows> {
    match reading {
        StatementReading::Ready(rows) => Ok(rows),
        other => Err(format!("not ready: {other:?}").into()),
    }
}

fn table(reading: StatementReading) -> Made<StatementTable> {
    match reading {
        StatementReading::Table(table) => Ok(table),
        other => Err(format!("no table: {other:?}").into()),
    }
}

fn csv_rows(rows: Vec<StatementRow>) -> StatementRows {
    StatementRows {
        kind: StatementKind::Csv,
        rows,
        refused: 0,
        other_currency: None,
        columns: None,
    }
}

#[test]
fn bytes_are_utf8_without_its_mark_else_windows_1252() {
    let mut marked = vec![0xef, 0xbb, 0xbf];
    marked.extend("ä\r\nb\rc".as_bytes());
    assert_eq!(decode(&marked).as_deref(), Some("ä\nb\nc"));
    assert_eq!(
        decode(&[0x80, 0xe4, 0x81, 0x9f]).as_deref(),
        Some("€ä\u{0081}Ÿ")
    );
    // A second byte order mark stays.
    assert_eq!(
        decode(&[0xef, 0xbb, 0xbf, 0xef, 0xbb, 0xbf, 0x41]).as_deref(),
        Some("\u{feff}A")
    );
    assert_eq!(decode(&vec![0; keys::MAX_BYTES + 1]), None);
    assert_eq!(
        decode(&vec![0; keys::MAX_BYTES]).map(|t| t.len()),
        Some(keys::MAX_BYTES)
    );
}

#[test]
fn xml_other_than_camt_and_one_column_are_no_statement() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    for text in ["  <html><body>x</body></html>", "one\ncolumn\n", ""] {
        assert!(
            matches!(
                statements.read(&giro, text.as_bytes())?,
                StatementReading::NoStatement
            ),
            "{text}"
        );
    }
    assert!(statements.read("note:none", b"a;b").is_err());
    Ok(())
}

#[test]
fn camt_reads_each_booked_entry_as_one_row() -> TestResult {
    let (ann, giro) = giro()?;
    let read = ready(AccountStatements::new(&ann).read(&giro, CAMT_02.as_bytes())?)?;
    assert_eq!(read.kind, StatementKind::Camt);
    assert_eq!(read.columns, None);
    assert_eq!(
        read.rows,
        [
            StatementRow {
                payee: some("REWE Markt GmbH"),
                text: some("Einkauf Filiale 12"),
                reference: some("REF-1"),
                ..row(day(2026, 1, 5), -1250)
            },
            // A batch booking stays one row, told by the entry's text.
            StatementRow {
                text: some("Sammler"),
                reference: some("BATCH-7"),
                ..row(day(2026, 1, 8), -3000)
            },
            StatementRow {
                payee: some("Employer & Co"),
                ..row(day(2026, 1, 10), 150_000)
            },
        ]
    );
    // The pending one is left out; the one in dollars is refused.
    assert_eq!(read.refused, 1);
    assert_eq!(read.other_currency.as_deref(), Some("USD"));
    Ok(())
}

#[test]
fn camt_of_later_versions_reads_with_prefixes_cd_and_pty() -> TestResult {
    let (ann, giro) = giro()?;
    let text = format!("\n  {CAMT_08}");
    let read = ready(AccountStatements::new(&ann).read(&giro, text.as_bytes())?)?;
    assert_eq!(
        read.rows,
        [
            StatementRow {
                payee: some("REWE Markt GmbH"),
                text: some("Einkauf <Filiale>"),
                reference: some("REF-1"),
                ..row(day(2026, 1, 5), -1250)
            },
            StatementRow {
                payee: some("Bank"),
                ..row(day(2026, 1, 11), 200)
            },
        ]
    );
    // More decimals than euros have, a day there is not and no credit or
    // debit.
    assert_eq!(read.refused, 3);
    assert_eq!(read.other_currency, None);
    Ok(())
}

#[test]
fn an_account_without_a_currency_takes_every_one() {
    let rows = camt_rows(CAMT_02, None);
    assert_eq!(rows.as_ref().map(|r| r.rows.len()), Some(4));
    assert_eq!(rows.map(|r| r.refused), Some(0));
    assert_eq!(camt_rows("<a><Stmt/></a>", Some("EUR")), None);
}

const SPARKASSE: &str = "Kontonummer;DE00\n\n\"Buchungstag\";\"Valutadatum\";\"Name Zahlungsbeteiligter\";\"Verwendungszweck\";\"Betrag (€)\"\n05.01.2026;05.01.2026;\"REWE\";\"Einkauf; Filiale\";-12,50\n;;;;\n06.01.26;06.01.26;Arbeitgeber;Lohn;\"1.500,00\"\nx;y;z;w;v\n";

#[test]
fn the_separator_is_the_one_of_the_most_rows_of_the_most_fields() {
    let separator = |text: &str| csv_records(text).map(|(s, _)| s);
    assert_eq!(separator(SPARKASSE), Some(';'));
    assert_eq!(
        separator("Date,Amount,Payee\n1/2/2026,\"1,234.50\",Shop, Inc\n"),
        Some(',')
    );
    assert_eq!(separator("a\tb\n1\t2\n"), Some('\t'));
    // Every one reads the same: the first wins.
    assert_eq!(separator("a;b,c\tc\n"), Some(';'));
    assert_eq!(separator("single\nfield\n"), None);
}

#[test]
fn days_read_in_every_written_way() {
    assert_eq!(csv_date(" 2026-01-05 ", false), Some(day(2026, 1, 5)));
    assert_eq!(
        csv_date("2026-01-05T10:00:00Z", false),
        Some(day(2026, 1, 5))
    );
    assert_eq!(csv_date("2026-01-05 10:00", false), Some(day(2026, 1, 5)));
    assert_eq!(csv_date("5.1.2026", false), Some(day(2026, 1, 5)));
    assert_eq!(csv_date("05.01.26", false), Some(day(2026, 1, 5)));
    assert_eq!(csv_date("5/1/2026", false), Some(day(2026, 1, 5)));
    assert_eq!(csv_date("5/1/2026", true), Some(day(2026, 5, 1)));
    for none in [
        "2026-02-30",
        "2026-1-5",
        "31.2.2026",
        "5.1.026",
        "5/1/26",
        "1.2.3.4",
        "2026-01-05X",
        "05.01.2026 10:00",
        "５.1.2026",
        "",
    ] {
        assert_eq!(csv_date(none, false), None, "{none}");
    }
    assert!(month_first(["1/13/2026", "2/1/2026"]));
    assert!(!month_first(["1/13/2026", "13/1/2026"]));
    assert!(!month_first(["5/6/2026"]));
}

#[test]
fn amounts_read_in_every_written_way() {
    let eur = |text: &str| csv_amount(text, Some("EUR"));
    assert_eq!(eur("-12,50"), Some(-1250));
    assert_eq!(eur("12,50-"), Some(-1250));
    assert_eq!(eur("+3"), Some(300));
    assert_eq!(eur("1.234,56 €"), Some(123_456));
    assert_eq!(eur("1,234.56"), Some(123_456));
    assert_eq!(eur("1'234.50 EUR"), Some(123_450));
    assert_eq!(eur("1 234,5"), Some(123_450));
    assert_eq!(eur("1.234"), Some(123_400));
    assert_eq!(eur("1.234.567"), Some(123_456_700));
    assert_eq!(eur("12,5000"), Some(1250));
    // Three digits after one sign group thousands.
    assert_eq!(eur("12,501"), Some(1_250_100));
    assert_eq!(eur(".5"), Some(50));
    assert_eq!(csv_amount("1.234", Some("KWD")), Some(1234));
    assert_eq!(csv_amount("1.234", Some("JPY")), Some(1234));
    assert_eq!(csv_amount("1.5", Some("JPY")), None);
    for none in [
        "",
        "abc",
        "12,5011",
        "1.2,3,4",
        "--1",
        "+1-",
        "1-2",
        "10000000000000,01",
    ] {
        assert_eq!(eur(none), None, "{none}");
    }
    assert_eq!(eur("10000000000000"), Some(MAX_AMOUNT));
}

#[test]
fn the_columns_are_asked_for_first_suggested_by_their_names() -> TestResult {
    let (ann, giro) = giro()?;
    let t = table(AccountStatements::new(&ann).read(&giro, SPARKASSE.as_bytes())?)?;
    assert_eq!(t.separator, ';');
    assert_eq!(
        t.columns,
        [
            "Buchungstag",
            "Valutadatum",
            "Name Zahlungsbeteiligter",
            "Verwendungszweck",
            "Betrag (€)"
        ]
    );
    assert_eq!(
        t.suggested,
        SuggestedColumns {
            date: some("Buchungstag"),
            amount: some("Betrag (€)"),
            payee: some("Name Zahlungsbeteiligter"),
            text: some("Verwendungszweck"),
        }
    );
    let columns = t.suggested.columns().ok_or("columns")?;
    assert_eq!(
        t.preview(&columns),
        Some(StatementRow {
            payee: some("REWE"),
            text: some("Einkauf; Filiale"),
            ..row(day(2026, 1, 5), -1250)
        })
    );
    let rows = t.rows_with(&columns);
    assert_eq!(rows.rows.len(), 2);
    // The empty row is not counted; the last one does not read.
    assert_eq!(rows.refused, 1);
    assert_eq!(rows.columns.as_ref(), Some(&columns));
    let wrong = ImportColumns::of("Verwendungszweck", "Betrag (€)", None, None).ok_or("wrong")?;
    assert_eq!(t.preview(&wrong), None);
    let missing = ImportColumns::of("Nothing", "Betrag (€)", None, None).ok_or("missing")?;
    assert_eq!(t.preview(&missing), None);
    Ok(())
}

#[test]
fn the_columns_are_remembered_and_nothing_is_asked_the_next_time() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let t = table(statements.read(&giro, SPARKASSE.as_bytes())?)?;
    let columns = t.suggested.columns().ok_or("columns")?;
    statements.import_rows(&giro, &t.rows_with(&columns))?;
    assert_eq!(statements.import_columns(&giro)?.as_ref(), Some(&columns));
    assert_eq!(
        ann.current(ENTITY, &keys::import_columns(&giro))?
            .as_deref(),
        Some(
            r#"{"amount":"Betrag (€)","date":"Buchungstag","payee":"Name Zahlungsbeteiligter","text":"Verwendungszweck"}"#
        )
    );
    // A longer preamble, read by the remembered names.
    let longer = format!("Bank;x;y\nZeitraum;1;2\n{SPARKASSE}");
    let next = ready(statements.read(&giro, longer.as_bytes())?)?;
    assert_eq!(next.columns.as_ref(), Some(&columns));
    assert_eq!(next.rows.len(), 2);
    // A header without them asks again, suggesting those it holds.
    let other = table(statements.read(
        &giro,
        "Buchungstag;Betrag (€);Empfänger\n05.01.2026;1;x\n".as_bytes(),
    )?)?;
    assert_eq!(
        other.suggested,
        SuggestedColumns {
            date: some("Buchungstag"),
            amount: some("Betrag (€)"),
            payee: some("Empfänger"),
            text: None,
        }
    );
    // A header with them but no row that reads with them asks again.
    let unread = table(statements.read(
        &giro,
        "Buchungstag;Betrag (€);Name Zahlungsbeteiligter;Verwendungszweck\nsoon;1;x;y\n".as_bytes(),
    )?)?;
    assert_eq!(unread.suggested.columns().as_ref(), Some(&columns));
    Ok(())
}

#[test]
fn remembered_columns_no_app_writes_read_as_none() {
    let plain = ImportColumns::of("Tag", "Betrag", None, None);
    assert_eq!(
        ImportColumns::read(Some(r#"{"date":" Tag ","amount":"Betrag","payee":""}"#)),
        plain
    );
    assert_eq!(
        ImportColumns::read(Some(
            r#"{"date":"Tag","amount":"Betrag","text":null,"x":1}"#
        )),
        plain
    );
    for value in [
        None,
        Some(""),
        Some("[]"),
        Some(r#""x""#),
        Some(r#"{"date":"Tag"}"#),
        Some(r#"{"date":"","amount":"Betrag"}"#),
        Some(r#"{"date":"Tag","amount":1}"#),
        Some(r#"{"date":"Tag","amount":"Betrag","payee":2}"#),
    ] {
        assert_eq!(ImportColumns::read(value), None, "{value:?}");
    }
}

#[test]
fn remembered_columns_are_written_once_and_forgotten_with_none() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let columns = ImportColumns::of("Tag", "Betrag", None, None).ok_or("columns")?;
    statements.set_import_columns(&giro, Some(&columns))?;
    let written = ann.all_entries()?.len();
    statements.set_import_columns(&giro, Some(&columns))?;
    assert_eq!(ann.all_entries()?.len(), written);
    statements.set_import_columns(&giro, None)?;
    assert_eq!(statements.import_columns(&giro)?, None);
    Ok(())
}

#[test]
fn what_another_persons_device_wrote_counts_for_nothing() -> TestResult {
    let (ann, giro) = giro()?;
    let ben = device(2, "Ben")?;
    let house = Places::new(&ann).add_area("Household")?;
    let area = ann.share(&house.id)?;
    let invite = Invite {
        area,
        role: AreaRole::Member,
    };
    let request = sync_request_as(
        &ben,
        &ann.version_vector()?,
        "Phone",
        &ann.device_id()?,
        "",
        Joining::Invited,
    )?;
    let (answer, _) =
        answer_sync_inviting(&ann, &request, "Desk", Some(&invite))?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    remember(&ann, &ben)?;
    remember(&ben, &ann)?;
    let statements = AccountStatements::new(&ann);
    let columns = ImportColumns::of("Tag", "Betrag", None, None).ok_or("columns")?;
    statements.set_import_columns(&giro, Some(&columns))?;
    let request = sync_request(&ben, &ann.version_vector()?, "Phone", &ann.device_id()?, "")?;
    let (answer, _) = answer_sync(&ann, &request, "Desk")?.ok_or("an answer")?;
    apply_answer_as(&ben, &answer, true, None)?;
    // As a modified app would, later than Ann's.
    let forged = ben.append(
        ENTITY,
        &keys::import_columns(&giro),
        Some(r#"{"amount":"Text","date":"Tag"}"#),
        None,
    )?;
    let mut report = ImportReport::default();
    ann.apply_entries(&[forged.wire()], &[], Some(&ben.device_id()?), &mut report)?;
    assert!(ann.all_entries()?.iter().any(|e| e.id() == forged.id()));
    assert_eq!(statements.import_columns(&giro)?, Some(columns));
    Ok(())
}

#[test]
fn an_import_adds_in_one_batch_skips_what_is_there_and_fills_categories() -> TestResult {
    let (ann, giro) = giro()?;
    AccountCategories::new(&ann).set_payee_rule("rewe markt gmbh", Some("oldbrainfix.food"))?;
    let statements = AccountStatements::new(&ann);
    let accounts = AccountNotes::new(&ann);
    let read = ready(statements.read(&giro, CAMT_02.as_bytes())?)?;
    let before = ann.all_entries()?.len();
    let done = statements.import_rows(&giro, &read)?;
    assert_eq!(done.added.len(), 3);
    assert_eq!(done.skipped, 0);
    assert_eq!(done.refused, 1);
    assert_eq!(done.other_currency.as_deref(), Some("USD"));
    let first = accounts
        .transaction_by_id(done.added.first().ok_or("added")?)?
        .ok_or("first")?;
    assert_eq!(first.category.as_deref(), Some("oldbrainfix.food"));
    assert_eq!(first.reference.as_deref(), Some("REF-1"));
    assert_eq!(first.payee.as_deref(), Some("REWE Markt GmbH"));
    let last = accounts
        .transaction_by_id(done.added.last().ok_or("added")?)?
        .ok_or("last")?;
    assert_eq!(last.reference, None);
    assert_eq!(accounts.balance(&giro)?, -1250 - 3000 + 150_000);
    // Four entries each, and one for each value there.
    assert_eq!(ann.all_entries()?.len() - before, 4 * 3 + 4 + 2 + 1);
    // Again: nothing comes in.
    let again = statements.import_rows(&giro, &read)?;
    assert!(again.added.is_empty());
    assert_eq!(again.skipped, 3);
    // An overlapping statement adds only the new rows.
    let later = ready(statements.read(&giro, CAMT_08.as_bytes())?)?;
    let later = statements.import_rows(&giro, &later)?;
    assert_eq!(later.added.len(), 1);
    assert_eq!(later.skipped, 1);
    Ok(())
}

#[test]
fn equal_rows_are_counted_each_one_there_skips_one() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let coffee = StatementRow {
        payee: some("Café"),
        ..row(day(2026, 1, 5), -300)
    };
    let rows = csv_rows(vec![coffee.clone(), coffee.clone()]);
    assert_eq!(statements.import_rows(&giro, &rows)?.added.len(), 2);
    assert!(statements.import_rows(&giro, &rows)?.added.is_empty());
    // One typed by hand without a reference does not match one with.
    AccountNotes::new(&ann).add(&giro, day(2026, 1, 6), -300, Some("Café"), None, None)?;
    let typed = StatementRow {
        payee: some("Café"),
        ..row(day(2026, 1, 6), -300)
    };
    let third = csv_rows(vec![
        coffee.clone(),
        coffee.clone(),
        coffee,
        typed.clone(),
        StatementRow {
            reference: some("R"),
            ..typed
        },
    ]);
    let done = statements.import_rows(&giro, &third)?;
    assert_eq!(done.skipped, 3);
    assert_eq!(done.added.len(), 2);
    Ok(())
}

#[test]
fn what_was_removed_comes_back_and_undo_removes_what_it_added() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let accounts = AccountNotes::new(&ann);
    let read = ready(statements.read(&giro, CAMT_02.as_bytes())?)?;
    let done = statements.import_rows(&giro, &read)?;
    accounts.trash_transaction(done.added.first().ok_or("added")?)?;
    let again = statements.import_rows(&giro, &read)?;
    assert_eq!(again.added.len(), 1);
    assert_eq!(again.skipped, 2);
    statements.undo_import(&again.added)?;
    let undone = again.added.first().ok_or("added")?;
    assert!(
        accounts
            .transaction_by_id(undone)?
            .is_some_and(|t| t.is_trashed)
    );
    assert_eq!(accounts.transactions(&giro)?.len(), 2);
    // Undone twice: nothing more.
    let written = ann.all_entries()?.len();
    statements.undo_import(&again.added)?;
    assert_eq!(ann.all_entries()?.len(), written);
    Ok(())
}

#[test]
fn an_edit_keeps_the_reference() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let accounts = AccountNotes::new(&ann);
    let read = ready(statements.read(&giro, CAMT_02.as_bytes())?)?;
    let done = statements.import_rows(&giro, &read)?;
    let id = done.added.first().ok_or("added")?;
    accounts.edit_transaction(
        id,
        day(2026, 1, 4),
        -1300,
        Some("Rewe"),
        None,
        Some("Changed"),
    )?;
    let edited = accounts.transaction_by_id(id)?.ok_or("edited")?;
    assert_eq!(edited.reference.as_deref(), Some("REF-1"));
    assert_eq!(edited.payee.as_deref(), Some("Rewe"));
    Ok(())
}

#[test]
fn nothing_is_written_for_a_row_no_form_takes_nor_where_it_may_not() -> TestResult {
    let (ann, giro) = giro()?;
    let statements = AccountStatements::new(&ann);
    let plain = Notes::new(&ann).capture("Plain", None, None)?.id;
    let written = ann.all_entries()?.len();
    let fine = row(day(2026, 1, 1), 1);
    for bad in [
        StatementRow {
            payee: some("a\nb"),
            ..fine.clone()
        },
        row(day(2026, 1, 1), MAX_AMOUNT + 1),
    ] {
        let rows = csv_rows(vec![fine.clone(), bad]);
        assert!(statements.import_rows(&giro, &rows).is_err());
    }
    assert!(!statements.may_import(&plain)?);
    assert!(
        statements
            .import_rows(&plain, &csv_rows(vec![fine]))
            .is_err()
    );
    assert_eq!(ann.all_entries()?.len(), written);
    Ok(())
}
