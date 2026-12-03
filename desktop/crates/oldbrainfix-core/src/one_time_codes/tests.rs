use chrono::TimeZone;

use super::*;
use crate::logins::Logins;
use crate::notes::Notes;
use crate::store::tests::store;

type TestResult = std::result::Result<(), Box<dyn std::error::Error>>;

fn at(seconds: i64) -> std::result::Result<DateTime<Utc>, Box<dyn std::error::Error>> {
    Ok(Utc
        .timestamp_opt(seconds, 0)
        .single()
        .ok_or("a time in range")?)
}

/// The seeds of RFC 6238's Appendix B in base32: 20, 32 and 64 ASCII
/// bytes of "1234567890" over and over.
const SEED_SHA1: &str = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ";
const SEED_SHA256: &str = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====";
const SEED_SHA512: &str = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA=";

#[test]
fn the_codes_are_those_of_rfc_6238() -> TestResult {
    let table: [(i64, [&str; 3]); 6] = [
        (59, ["94287082", "46119246", "90693936"]),
        (1111111109, ["07081804", "68084774", "25091201"]),
        (1111111111, ["14050471", "67062674", "99943326"]),
        (1234567890, ["89005924", "91819424", "93441116"]),
        (2000000000, ["69279037", "90698825", "38618901"]),
        (20000000000, ["65353130", "77737706", "47863826"]),
    ];
    let codes = [
        ("SHA1", SEED_SHA1),
        ("SHA256", SEED_SHA256),
        ("SHA512", SEED_SHA512),
    ]
    .map(|(algorithm, seed)| {
        OneTimeCode::parse(&format!(
            "otpauth://totp/RFC?secret={seed}&algorithm={algorithm}&digits=8"
        ))
    });
    for (time, expected) in table {
        for (code, expected) in codes.iter().zip(expected) {
            let code = code.as_ref().map_err(|p| p.name())?;
            assert_eq!(
                code.code(at(time)?),
                expected,
                "{time} {:?}",
                code.algorithm
            );
        }
    }
    Ok(())
}

#[test]
fn a_link_gives_its_issuer_account_algorithm_digits_and_period() -> TestResult {
    let code = OneTimeCode::parse(
        " otpauth://TOTP/ACME%20Co:john.doe%40email.com?secret=jbsw y3dp ehpk 3pxp\
         &Issuer=ACME+Co&algorithm=sha256&digits=8&period=60 ",
    )
    .map_err(|p| p.name())?;
    assert_eq!(code.issuer.as_deref(), Some("ACME Co"));
    assert_eq!(code.account, "john.doe@email.com");
    assert_eq!(code.algorithm, OneTimeCodeAlgorithm::Sha256);
    assert_eq!(code.digits, 8);
    assert_eq!(code.period, 60);
    // The label's issuer when the link names none.
    let code =
        OneTimeCode::parse("otpauth://totp/Bank:%20emil?secret=JBSWY3DP").map_err(|p| p.name())?;
    assert_eq!(code.issuer.as_deref(), Some("Bank"));
    assert_eq!(code.account, "emil");
    assert_eq!(code.algorithm, OneTimeCodeAlgorithm::Sha1);
    assert_eq!((code.digits, code.period), (6, 30));
    Ok(())
}

#[test]
fn a_secret_alone_is_a_code_of_the_defaults() -> TestResult {
    let alone = OneTimeCode::parse(" jbsw y3dp ehpk 3pxp ").map_err(|p| p.name())?;
    let linked =
        OneTimeCode::parse("otpauth://totp/X?secret=JBSWY3DPEHPK3PXP").map_err(|p| p.name())?;
    assert_eq!(alone.issuer, None);
    assert_eq!(alone.account, "");
    let now = at(1_765_000_000)?;
    assert_eq!(alone.code(now), linked.code(now));
    assert_eq!(alone.code(now).len(), 6);
    Ok(())
}

#[test]
fn what_is_no_totp_code_is_refused_with_its_reason() {
    let refused = |value: &str| OneTimeCode::parse(value).err();
    use OneTimeCodeProblem::*;
    assert_eq!(
        refused("https://example.org/?secret=JBSWY3DP"),
        Some(NotALink)
    );
    assert_eq!(
        refused("otpauth://hotp/X?secret=JBSWY3DP&counter=1"),
        Some(CounterBased)
    );
    assert_eq!(
        refused("otpauth://steam/X?secret=JBSWY3DP"),
        Some(UnknownKind)
    );
    assert_eq!(
        refused("otpauth://totp/X%2?secret=JBSWY3DP"),
        Some(NotALink)
    );
    assert_eq!(
        refused("otpauth://totp/X%FF?secret=JBSWY3DP"),
        Some(NotALink)
    );
    assert_eq!(refused("otpauth://totp/X"), Some(Secret));
    assert_eq!(refused("otpauth://totp/X?secret="), Some(Secret));
    assert_eq!(refused("otpauth://totp/X?secret=JBSW1"), Some(Secret));
    assert_eq!(refused("otpauth://totp/X?secret=JB=SW"), Some(Secret));
    assert_eq!(refused(""), Some(Secret));
    assert_eq!(
        refused("otpauth://totp/X?secret=JBSWY3DP&algorithm=MD5"),
        Some(Algorithm)
    );
    assert_eq!(
        refused("otpauth://totp/X?secret=JBSWY3DP&digits=7"),
        Some(Digits)
    );
    assert_eq!(
        refused("otpauth://totp/X?secret=JBSWY3DP&digits=+6"),
        Some(Digits)
    );
    assert_eq!(
        refused("otpauth://totp/X?secret=JBSWY3DP&period=301"),
        Some(Period)
    );
    assert_eq!(
        refused("otpauth://totp/X?secret=JBSWY3DP&period=-30"),
        Some(Period)
    );
}

/// Another person's Device may write the link of a Login in a Shared
/// Area: a period of 0 seconds is refused, never divided by.
#[test]
fn a_period_of_no_seconds_is_refused() {
    assert_eq!(
        OneTimeCode::parse("otpauth://totp/X?secret=JBSWY3DP&period=0").err(),
        Some(OneTimeCodeProblem::Period)
    );
    assert_eq!(
        OneTimeCode::parse("otpauth://totp/X?secret=JBSWY3DP&period=000").err(),
        Some(OneTimeCodeProblem::Period)
    );
}

#[test]
fn the_seconds_left_count_down_through_a_period() -> TestResult {
    let code = OneTimeCode::parse("JBSWY3DP").map_err(|p| p.name())?;
    assert_eq!(code.seconds_left(at(60)?), 30);
    assert_eq!(code.seconds_left(at(61)?), 29);
    assert_eq!(code.seconds_left(at(89)?), 1);
    assert_eq!(code.code(at(60)?), code.code(at(89)?));
    assert_ne!(code.code(at(89)?), code.code(at(90)?));
    // Before 1970 counts as 1970.
    assert_eq!(code.code(at(-5)?), code.code(at(0)?));
    assert_eq!(code.seconds_left(at(-5)?), 30);
    Ok(())
}

#[test]
fn the_secret_is_not_shown() -> TestResult {
    let code =
        OneTimeCode::parse("otpauth://totp/X?secret=JBSWY3DPEHPK3PXP").map_err(|p| p.name())?;
    let shown = format!("{code:?}");
    assert!(!shown.contains("72, 101"), "{shown}");
    assert!(!shown.contains("secret"), "{shown}");
    Ok(())
}

#[test]
fn a_link_is_kept_as_given_and_a_secret_alone_becomes_one() {
    assert_eq!(
        OneTimeCode::link_of("  otpauth://totp/X?secret=JBSWY3DP&image=x ", "Bank"),
        Ok("otpauth://totp/X?secret=JBSWY3DP&image=x".to_string())
    );
    assert_eq!(
        OneTimeCode::link_of(" jbsw y3dp= ", "Bank: Giro & Co ü"),
        Ok("otpauth://totp/Bank%3A%20Giro%20%26%20Co%20%C3%BC?secret=JBSWY3DP".to_string())
    );
    assert_eq!(
        OneTimeCode::link_of("otpauth://hotp/X?secret=JBSWY3DP", "Bank"),
        Err(OneTimeCodeProblem::CounterBased)
    );
    assert_eq!(
        OneTimeCode::link_of("JBSW 1", "Bank"),
        Err(OneTimeCodeProblem::Secret)
    );
    // A Login keeps one line: a link across two is refused, a secret
    // across two is joined.
    assert_eq!(
        OneTimeCode::link_of("otpauth://totp/X?secret=JBSW\nY3DP", "Bank"),
        Err(OneTimeCodeProblem::NotALink)
    );
    assert_eq!(
        OneTimeCode::link_of("JBSW\r\nY3DP", "Bank"),
        Ok("otpauth://totp/Bank?secret=JBSWY3DP".to_string())
    );
}

/// The Dart core's `utf8.decode` leaves out a byte order mark at the
/// start; so does this one, so a link reads the same in both.
#[test]
fn a_byte_order_mark_at_the_start_of_a_part_is_left_out() -> TestResult {
    let code = OneTimeCode::parse("otpauth://totp/%EF%BB%BFBank:emil?%EF%BB%BFsecret=JBSWY3DP")
        .map_err(|p| p.name())?;
    assert_eq!(code.issuer.as_deref(), Some("Bank"));
    let code = OneTimeCode::parse("otpauth://totp/X?secret=JBSWY3DP&issuer=A%EF%BB%BFB")
        .map_err(|p| p.name())?;
    assert_eq!(code.issuer.as_deref(), Some("A\u{FEFF}B"));
    Ok(())
}

#[test]
fn a_login_gives_the_code_of_its_link() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = Notes::new(&store).capture("Bank", None, None)?.id;
    assert_eq!(logins.one_time_code_of(&id)?, None);
    logins.make(&id)?;
    assert_eq!(logins.one_time_code_of(&id)?, None);
    let link = OneTimeCode::link_of("JBSWY3DPEHPK3PXP", "Bank").map_err(|p| p.name())?;
    logins.set_one_time_code(&id, Some(&link))?;
    let code = logins.one_time_code_of(&id)?.ok_or("a code")?;
    assert_eq!(code.account, "Bank");
    // A link no code is computed of stays on the Login, and gives none.
    logins.set_one_time_code(&id, Some("otpauth://hotp/X?secret=JBSWY3DP"))?;
    assert_eq!(logins.one_time_code_of(&id)?, None);
    let kept = logins.by_note(&id)?.ok_or("the Login")?.one_time_code;
    assert_eq!(kept.as_deref(), Some("otpauth://hotp/X?secret=JBSWY3DP"));
    Ok(())
}

#[test]
fn a_login_made_of_a_text_gives_the_code_of_its_otp_line() -> TestResult {
    let store = store();
    let logins = Logins::new(&store);
    let id = Notes::new(&store)
        .capture("Bank\notp: jbsw y3dp", None, None)?
        .id;
    logins.make(&id)?;
    let code = logins.one_time_code_of(&id)?.ok_or("a code")?;
    let alone = OneTimeCode::parse("JBSWY3DP").map_err(|p| p.name())?;
    let now = at(1_765_000_000)?;
    assert_eq!(code.code(now), alone.code(now));
    Ok(())
}
