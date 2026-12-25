//! Generates the string tables from the phone app's ARB files, so the
//! desktop and the phone share every translation. The few strings only
//! the desktop needs lie over them from `desktop/l10n`.

use std::path::Path;

fn main() {
    let manifest = Path::new(env!("CARGO_MANIFEST_DIR"));
    let phone = manifest.join("../../../lib/l10n");
    let desktop = manifest.join("../../l10n");
    println!("cargo:rerun-if-changed={}", phone.display());
    println!("cargo:rerun-if-changed={}", desktop.display());
    let written = oldbrainfix_l10n::generate_dirs(&[&phone, &desktop], "en").and_then(|source| {
        let out = std::env::var("OUT_DIR").map_err(|e| format!("OUT_DIR: {e}"))?;
        std::fs::write(Path::new(&out).join("l10n.rs"), source).map_err(|e| format!("l10n.rs: {e}"))
    });
    if let Err(e) = written {
        println!("cargo:warning=l10n: {e}");
        std::process::exit(1);
    }
    exe_icon(manifest);
}

/// Puts `packaging/icon/icon.ico` into `oldbrainfix.exe`, so Explorer,
/// the Start menu and a pinned taskbar button show the app's icon.
#[cfg(windows)]
fn exe_icon(manifest: &Path) {
    let icon = manifest.join("../../packaging/icon/icon.ico");
    println!("cargo:rerun-if-changed={}", icon.display());
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }
    if let Err(e) = winresource::WindowsResource::new()
        .set_icon(&icon.to_string_lossy())
        .compile()
    {
        println!("cargo:warning=exe icon: {e}");
        std::process::exit(1);
    }
}

/// Only Windows builds an icon into the program file.
#[cfg(not(windows))]
fn exe_icon(_manifest: &Path) {}
