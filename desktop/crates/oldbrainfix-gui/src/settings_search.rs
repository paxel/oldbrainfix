//! The search at the top of the Settings (#282), as the phone's
//! `settings_search.dart` has it: a setting shows when every word typed
//! is in its label, its detail line or, without a label of its own, the
//! names of its options, in any case, in the language on screen; a
//! section's heading that matches shows the section whole.

use crate::l10n::L10n;

/// The groups the Settings are sorted into (obf-1284), as the phone's
/// `SettingsPage`: each a row on the first page that opens a page of its
/// own, in the order of the rows.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum SettingsGroup {
    Look,
    Agenda,
    Capture,
    Privacy,
    Other,
    Help,
}

impl SettingsGroup {
    /// Every group, in the order of their rows.
    pub const ALL: [SettingsGroup; 6] = [
        SettingsGroup::Look,
        SettingsGroup::Agenda,
        SettingsGroup::Capture,
        SettingsGroup::Privacy,
        SettingsGroup::Other,
        SettingsGroup::Help,
    ];

    /// Its name, its row's and its page's title.
    pub fn title(self, t: &L10n) -> &'static str {
        match self {
            SettingsGroup::Look => t.settings_look(),
            SettingsGroup::Agenda => t.settings_page_agenda(),
            SettingsGroup::Capture => t.settings_capture(),
            SettingsGroup::Privacy => t.settings_privacy(),
            SettingsGroup::Other => t.settings_page_other(),
            SettingsGroup::Help => t.settings_page_help(),
        }
    }

    /// The group of the section an app link or a search hit names, by
    /// its link's name; none for a name the desktop has no section of.
    pub fn of_section(section: &str) -> Option<SettingsGroup> {
        Some(match section {
            "computer" | "units" => SettingsGroup::Look,
            "agenda" | "alarms" | "nudges" => SettingsGroup::Agenda,
            "quick-capture" | "quick-note" | "capture" | "speech" => SettingsGroup::Capture,
            "history" => SettingsGroup::Privacy,
            "ai" | "grammars" | "categories" => SettingsGroup::Other,
            "tips" | "features" | "feedback" => SettingsGroup::Help,
            _ => return None,
        })
    }
}

/// The query the field gives: trimmed and lowercased, empty while
/// nothing is typed.
pub fn query_of(typed: &str) -> String {
    typed.trim().to_lowercase()
}

/// Whether `words` match `query`: each of its words is in one of them,
/// in any case; everything matches an empty query.
pub fn matches(words: &[&str], query: &str) -> bool {
    if query.is_empty() {
        return true;
    }
    let text = words.join("\n").to_lowercase();
    query.split_whitespace().all(|word| text.contains(word))
}

/// Which of a section's `rows`, each by its words, show for `query`
/// under the section's `heading`: all of them while nothing is searched
/// or the heading matches, else those that match.
pub fn rows<const N: usize>(query: &str, heading: Option<&str>, rows: [&[&str]; N]) -> [bool; N] {
    let whole = heading_matches(query, heading);
    rows.map(|words| whole || matches(words, query))
}

/// Whether a section's `heading` shows it whole for `query`: while
/// nothing is searched, or when it matches.
pub fn heading_matches(query: &str, heading: Option<&str>) -> bool {
    query.is_empty() || heading.is_some_and(|h| matches(&[h], query))
}

#[cfg(test)]
mod tests;
