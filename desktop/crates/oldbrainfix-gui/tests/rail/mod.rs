//! The tabs of the Note's groups in a kittest (obf-1286), on the bar at
//! the bottom of the Note dialog and a Note's own window (obf-1300): only
//! the chosen group's buttons show, so a test chooses the one it reaches
//! into.

// Not every test file uses each helper; a test's helper may panic (#229).
#![allow(dead_code, clippy::panic)]

use egui_kittest::Harness;
use egui_kittest::kittest::{NodeT, Queryable};

/// Chooses the tab `name` of the Note's rail where it is not chosen yet;
/// a click on a chosen tab would fold it.
pub fn choose<S>(harness: &mut Harness<'_, S>, name: &str) {
    let chosen = {
        let tab = harness
            .query_all_by(|n| {
                n.label().as_deref() == Some(name) && n.data().is_expanded().is_some()
            })
            .next()
            .unwrap_or_else(|| panic!("no tab {name}"));
        let chosen = tab.accesskit_node().data().is_expanded() == Some(true);
        if !chosen {
            tab.click_accesskit();
        }
        chosen
    };
    if !chosen {
        harness.run();
    }
}

/// The rail's tabs, by name, in English and German.
const TABS: [&str; 8] = [
    "This Note",
    "Add",
    "Share",
    "Tidy",
    "Diese Notiz",
    "Hinzufügen",
    "Teilen",
    "Aufräumen",
];

/// Brings what is labelled `label` onto the rail where it is not shown:
/// each tab chosen in turn until it shows, as the phone's tests reveal
/// a button in the editor's groups.
pub fn reveal<S>(harness: &mut Harness<'_, S>, label: &str) {
    let shown = |harness: &Harness<'_, S>| harness.query_all_by_label(label).next().is_some();
    for tab in TABS {
        if shown(harness) {
            return;
        }
        let is_tab = harness
            .query_all_by(|n| n.label().as_deref() == Some(tab) && n.data().is_expanded().is_some())
            .next()
            .is_some();
        if is_tab {
            choose(harness, tab);
        }
    }
}

/// Whether what is labelled `label` shows under any of the rail's tabs,
/// each chosen in turn until it does: for what a Note must not offer.
pub fn shows_anywhere<S>(harness: &mut Harness<'_, S>, label: &str) -> bool {
    reveal(harness, label);
    harness.query_all_by_label(label).next().is_some()
}
