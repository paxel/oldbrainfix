use super::*;
use std::collections::HashMap;
use std::path::PathBuf;

fn env(vars: &[(&str, &str)]) -> impl Fn(&str) -> Option<String> {
    let vars: HashMap<String, String> = vars
        .iter()
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .collect();
    move |name| vars.get(name).cloned()
}

fn method(vars: &[(&str, &str)], exe: Option<&str>, deb: bool, os: &str) -> String {
    let exe = exe.map(PathBuf::from);
    install_method(&env(vars), exe.as_deref(), deb, os)
}

#[test]
fn the_install_method_comes_from_the_packaging_and_says_unknown_when_unsure() {
    let image = [("APPIMAGE", "/home/ann/Old.AppImage")];
    assert_eq!(
        method(
            &image,
            Some("/tmp/.mount/usr/bin/oldbrainfix"),
            false,
            "linux"
        ),
        "AppImage"
    );
    for exe in [
        "/home/linuxbrew/.linuxbrew/Cellar/oldbrainfix/0.4.0/bin/oldbrainfix",
        "/opt/homebrew/Caskroom/oldbrainfix/0.4.0/Old Brain Fix.app/Contents/MacOS/oldbrainfix",
    ] {
        assert_eq!(method(&[], Some(exe), false, "linux"), "Homebrew", "{exe}");
    }
    let scoop = r"C:\Users\Ann\scoop\apps\oldbrainfix\current\oldbrainfix.exe";
    assert_eq!(method(&[], Some(scoop), false, "windows"), "Scoop");
    assert_eq!(
        method(&[], Some("/usr/bin/oldbrainfix"), true, "linux"),
        ".deb"
    );
    assert_eq!(
        method(&[], Some("/usr/bin/oldbrainfix"), false, "linux"),
        "binary"
    );
    assert_eq!(
        method(&[], Some("/home/ann/bin/oldbrainfix"), false, "linux"),
        "binary"
    );
    let app = "/Applications/Old Brain Fix.app/Contents/MacOS/oldbrainfix";
    assert_eq!(method(&[], Some(app), false, "macos"), "unknown");
    assert_eq!(method(&[], None, false, "linux"), "unknown");
}

#[test]
fn a_flatpak_id_says_nothing_of_where_the_app_came_from() {
    // No Flatpak is offered any more (obf-1151): the path counts.
    let id = [("FLATPAK_ID", "io.github.paxel.oldbrainfix")];
    assert_eq!(
        method(&id, Some("/usr/bin/oldbrainfix"), true, "linux"),
        ".deb"
    );
    assert_eq!(method(&id, None, false, "linux"), "unknown");
}

#[test]
fn the_system_line_names_the_distribution_and_the_processor() {
    let release = "NAME=\"Fedora Linux\"\nPRETTY_NAME=\"Fedora Linux 44 (KDE Plasma)\"\n";
    assert_eq!(
        system_line(Some(release), "linux", "x86_64"),
        "Fedora Linux 44 (KDE Plasma), x86_64"
    );
    assert_eq!(
        system_line(Some("NAME=Debian\n"), "linux", "aarch64"),
        "Debian, aarch64"
    );
    assert_eq!(system_line(None, "windows", "x86_64"), "windows, x86_64");
}

#[test]
fn the_body_is_the_words_then_each_fact_ticked_as_the_phone_writes_it() {
    assert_eq!(
        feedback_body(
            " It counts wrong. ",
            Some("0.4.0"),
            Some("Debian, x86_64"),
            Some(".deb")
        ),
        "It counts wrong.\n\nVersion: 0.4.0\nSystem: Debian, x86_64\nInstalled from: .deb"
    );
    assert_eq!(
        feedback_body("Hi", None, Some("Debian, x86_64"), None),
        "Hi\n\nSystem: Debian, x86_64"
    );
    assert_eq!(feedback_body("Hi", None, None, None), "Hi");
}

#[test]
fn the_mail_link_goes_to_the_developer_with_the_body_as_it_is() {
    assert_eq!(
        mail_url("A & B\n#1"),
        "mailto:taum@tuta.io?subject=Old%20Brain%20Fix%20feedback&body=A%20%26%20B%0A%231"
    );
}

#[test]
fn the_latest_hang_goes_last_while_ticked() {
    let facts = FeedbackFacts {
        version: "1.0.1".into(),
        system: "Debian, x86_64".into(),
        install: ".deb".into(),
    };
    let mut form = FeedbackForm {
        text: "It froze.".into(),
        system: false,
        install: false,
        hangs: Some((
            "Hang 2026-12-05 10:00:00Z, no frame for 12 s\nIn: frame (ui)\n".into(),
            3,
        )),
        ..FeedbackForm::default()
    };
    assert_eq!(
        form.body(&facts),
        "It froze.\n\nVersion: 1.0.1\n\nHang 2026-12-05 10:00:00Z, no frame for 12 s\nIn: frame (ui)"
    );
    form.hang = false;
    assert_eq!(form.body(&facts), "It froze.\n\nVersion: 1.0.1");
}
