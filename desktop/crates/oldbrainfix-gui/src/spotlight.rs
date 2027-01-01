//! Spotlights (obf-1043): each screen explains itself on a first visit,
//! one tip after another. The window dims around one element, a card
//! beside it says in one sentence what it does, Next shows the next tip
//! and Skip, a click beside the card, Esc and back end the screen's tour;
//! No more tips, like "Show tips" off in the Settings (obf-1060), ends
//! every tour to come. A tour never traps input: the card always has
//! Skip, and every way out of a dialog ends the tour first.
//!
//! Which tips this Device showed are settings of the Device (ADR 0008),
//! never synced: `spot:<screen>` holds the ids of the screen's tips shown,
//! comma-separated, and [`STARTED`] says this Device ran with Spotlights
//! once. A Device updated from 0.6.1 counts the tips of what it already
//! had as shown ([`BEFORE_070`], [`seed`]); Show tips again in the
//! Settings ([`show_again`]) brings every tip back and switches "Show
//! tips" on, which `tipsOff` keeps off as the phone does
//! ([`DeviceSettings::tips_on`]).
//!
//! Each element a tip points at says where it is drawn, frame by frame,
//! with [`anchor`]; [`Spotlights`] runs the tour over what the window
//! drew: the tip showing follows its element from frame to frame and
//! closes in the first frame without it (obf-1214). Tours run only where the desktop binary switches them on
//! (`App::set_spotlights`), so no test and no guide frame sees one.

use std::collections::{HashMap, HashSet};

use egui::epaint::{Mesh, Vertex, WHITE_UV};
use egui::{
    Align, Color32, Context, Frame, Id, Key, LayerId, Margin, Modifiers, Order, PointerButton,
    Pos2, Rect, RichText, Sense, Ui, UiBuilder, Vec2,
};
use oldbrainfix_core::settings::DeviceSettings;
use oldbrainfix_core::{Result, Store};

use crate::icons;
use crate::l10n::L10n;
use crate::theme::{self, Tones};

/// Set once this Device first ran with Spotlights switched on.
pub const STARTED: &str = "spotStarted";

/// The setting holding the ids of the tips of `screen` this Device
/// showed.
pub fn seen_key(screen: &str) -> String {
    format!("spot:{screen}")
}

/// One tip: its id, kept once shown; the element it points at, as
/// [`anchor`] names it; and its sentence.
pub struct Tip {
    pub id: &'static str,
    pub anchor: &'static str,
    pub text: fn(&L10n) -> &'static str,
}

/// A screen and its tips, in the order its tour shows them.
pub struct Screen {
    pub id: &'static str,
    pub tips: &'static [Tip],
}

/// The Dashboard (obf-1276), in the window with nothing over it.
pub const DASHBOARD: &str = "dashboard";
/// The Agenda, in the window with nothing over it.
pub const AGENDA: &str = "agenda";
/// The quick note's dialog.
pub const QUICK_NOTE: &str = "quickNote";
/// The Note dialog.
pub const NOTE_DIALOG: &str = "noteDialog";
/// An Area's or a Topic's list.
pub const LIST: &str = "list";
/// Unsorted's list.
pub const UNSORTED: &str = "unsorted";
/// The Routine or Reminder editor.
pub const ROUTINE_EDITOR: &str = "routineEditor";
/// The Settings.
pub const SETTINGS: &str = "settings";
/// All Routines and Reminders, in the window with nothing over it.
pub const ALL_ROUTINES: &str = "allRoutines";
/// The Ask panel, in the window with nothing over it, as the phone's Ask
/// page.
pub const ASK: &str = "ask";
/// The place Grooming (obf-1209), in the window with nothing over it, as
/// the phone's page.
pub const GROOMING: &str = "grooming";
/// The People page (obf-1280), in the window with nothing over it, as
/// the phone's page.
pub const PEOPLE: &str = "people";
/// The Finances page (obf-1283), in the window with nothing over it,
/// and its Categories, as the phone's pages.
pub const FINANCES: &str = "finances";
/// The Code languages page (obf-1285), out of the Settings, as the
/// phone's page.
pub const CODE_LANGUAGES: &str = "code-languages";
/// File ▸ Import…'s dialog, as the phone's Imports page.
pub const IMPORTS: &str = "imports";
/// The dialog of an AXT file opened (obf-1146), as the phone's page.
pub const AXT: &str = "axt";
/// The Sync dialog (obf-1298), as the phone's Sync page.
pub const SYNC: &str = "sync";
/// The page Running (obf-1078), as the phone's page.
pub const RUNNING: &str = "running";
/// The dialog of an Area's or a Topic's name, colour and icon.
pub const AREA_LOOK: &str = "area-look";
/// The page Backups (obf-1427).
pub const BACKUPS: &str = "backups";

/// Every screen's tips, in the order each tour shows them. A ticket that
/// adds something to a screen adds its tip to that screen's list here
/// (and its sentence to `desktop/l10n/desktop_*.arb`), and never adds it
/// to [`BEFORE_070`]: a Device that had the screen before then shows it
/// the new tip alone. The tip of a changelog's Added entry has
/// `// tip for obf-NNNN` above it, the entry's ticket, which
/// `tool/feature_help_check.py` looks for (obf-1248, ADR 0070).
pub const MANIFEST: &[Screen] = &[
    Screen {
        id: DASHBOARD,
        tips: &[
            // tip for obf-1276: every place of the app is a button on the Dashboard, with counts.
            Tip {
                id: "dashboard-buttons",
                anchor: "dashboard-buttons",
                text: L10n::spot_dashboard_buttons,
            },
            // tip for obf-1299: on the Logins button, Logins, Tallies and lists each open the search filtered to their Kind.
            Tip {
                id: "dashboard-kinds",
                anchor: "dashboard-kinds",
                text: L10n::spot_dashboard_kinds,
            },
            // tip for obf-1277: each Quick button captures at once; Reminder sets one up.
            Tip {
                id: "dashboard-quick",
                anchor: "dashboard-quick",
                text: L10n::spot_dashboard_quick,
            },
            // tip for obf-1278: the starred Areas, Topics and Notes are listed on the Dashboard.
            Tip {
                id: "dashboard-favourites",
                anchor: "dashboard-favourites",
                text: L10n::spot_dashboard_favourites,
            },
            // tip for obf-1329: on the phone a home screen widget opens one of these places.
            Tip {
                id: "dashboard-place-widget",
                anchor: "dashboard-favourites",
                text: L10n::spot_desk_dashboard_place_widget,
            },
        ],
    },
    Screen {
        id: AGENDA,
        // The capture "+" left the Agenda for the Dashboard's Quick
        // section (obf-1277); Favourites and Grooming left the sidebar
        // for the Dashboard (obf-1278), and their tips with them.
        tips: &[
            Tip {
                id: "agenda-places",
                anchor: "sidebar",
                text: L10n::spot_desk_agenda_places,
            },
            Tip {
                id: "agenda-back",
                anchor: "nav",
                text: L10n::spot_desk_agenda_back,
            },
            Tip {
                id: "agenda-all-routines",
                anchor: "all-routines",
                text: L10n::spot_desk_agenda_all_routines,
            },
            Tip {
                id: "agenda-new-routine",
                anchor: "new-routine",
                text: L10n::spot_desk_agenda_new_routine,
            },
            // obf-1044: on Quiet today in the bar (obf-1066), not shown
            // while it reads End quiet day.
            Tip {
                id: "agenda-quiet",
                anchor: "quiet-today",
                text: L10n::spot_desk_agenda_quiet,
            },
            // tip for obf-1305: a click on a day's heading folds or unfolds it; the days after tomorrow start folded.
            Tip {
                id: "agenda-fold",
                anchor: "agenda-fold",
                text: L10n::spot_desk_agenda_fold,
            },
        ],
    },
    Screen {
        id: QUICK_NOTE,
        tips: &[
            Tip {
                id: "quick-text",
                anchor: "quick-text",
                text: L10n::spot_desk_quick_text,
            },
            // obf-1042: shown once something is typed or held.
            Tip {
                id: "quick-more",
                anchor: "quick-more",
                text: L10n::spot_desk_quick_more,
            },
            Tip {
                id: "quick-nudges",
                anchor: "quick-nudges",
                text: L10n::spot_desk_quick_nudges,
            },
        ],
    },
    Screen {
        id: NOTE_DIALOG,
        tips: &[
            Tip {
                id: "note-window",
                anchor: "note-window",
                text: L10n::spot_desk_note_window,
            },
            Tip {
                id: "note-kind",
                anchor: "note-kind",
                text: L10n::spot_desk_note_kind,
            },
            Tip {
                id: "note-place",
                anchor: "note-place",
                text: L10n::spot_desk_note_place,
            },
            // obf-1036: on the Text format badge, while the text is Code;
            // its small editor picks the language.
            Tip {
                id: "note-code-language",
                anchor: "note-format-code",
                text: L10n::spot_desk_note_code_language,
            },
            // tip for obf-1420: on the phone a button turns a Note with code or a table sideways.
            Tip {
                id: "note-turn",
                anchor: "note-format-code",
                text: L10n::spot_desk_note_turn,
            },
            // obf-1034: on the "+" badge whose menu holds it.
            Tip {
                id: "note-remind",
                anchor: "note-add-badge",
                text: L10n::spot_desk_note_remind,
            },
            // obf-1035: only while the Note shows it.
            Tip {
                id: "note-linked-from",
                anchor: "note-linked-from",
                text: L10n::spot_desk_note_linked_from,
            },
            // obf-1208, obf-1214: on the Favourite badge.
            Tip {
                id: "note-favourite",
                anchor: "note-favourite",
                text: L10n::spot_desk_note_favourite,
            },
            // obf-1181 to obf-1184, obf-1189, obf-1190, obf-1214: on the
            // format bar of the Note's text.
            Tip {
                id: "note-format-bar",
                anchor: "note-format-bar",
                text: L10n::spot_desk_note_format_bar,
            },
            // tip for obf-1263: a password sent on an Android phone is saved into its Login.
            Tip {
                id: "note-login-password",
                anchor: "note-login-password",
                text: L10n::spot_desk_note_login_password,
            },
            // obf-1196, obf-1214: on a Login's One-time code.
            Tip {
                id: "note-login-code",
                anchor: "note-login-code",
                text: L10n::spot_desk_note_login_code,
            },
            // obf-1180, obf-1214: on Outline in the Note's bar, while the
            // text is formatted and edited here.
            Tip {
                id: "note-outline",
                anchor: "note-outline",
                text: L10n::spot_desk_note_outline,
            },
            // obf-1180, obf-1214: on Replace in the find bar, once it
            // shows.
            Tip {
                id: "note-replace",
                anchor: "note-replace",
                text: L10n::spot_desk_note_replace,
            },
            // tip for obf-1235: one click shows a text read out as Markdown formatted.
            Tip {
                id: "note-show-formatted",
                anchor: "note-show-formatted",
                text: L10n::spot_desk_note_show_formatted,
            },
            // tip for obf-1174: a paste from Word, Teams or a web page keeps its formats.
            Tip {
                id: "note-rich-paste",
                anchor: "note-rich-paste",
                text: L10n::spot_desk_note_rich_paste,
            },
            // tip for obf-1236: marked text goes into a Note of its own.
            Tip {
                id: "note-split",
                anchor: "note-split",
                text: L10n::spot_desk_note_split,
            },
            // tip for obf-1349: a Section's ⋮ deletes it or undoes its
            // Merge.
            Tip {
                id: "note-section-more",
                anchor: "note-section-more",
                text: L10n::spot_desk_note_section_more,
            },
            // tip for obf-1237: on Relate to… under Add, a Relation to another Note.
            Tip {
                id: "note-relate",
                anchor: "note-relate",
                text: L10n::spot_desk_note_relate,
            },
            // tip for obf-1287: on Make a Login… under This Note, a Login of the Note's lines.
            Tip {
                id: "note-make-login",
                anchor: "note-make-login",
                text: L10n::spot_desk_note_make_login,
            },
            // tip for obf-1238: on the first part below the Note, where its parts have their handles.
            Tip {
                id: "note-parts",
                anchor: "note-parts",
                text: L10n::spot_desk_note_parts,
            },
            // tip for obf-1240: on Back, the page number and Next under a long Note's text.
            Tip {
                id: "note-read-pages",
                anchor: "note-read-pages",
                text: L10n::spot_read_pages,
            },
            // tip for obf-1241: on a Person's fields, what it keeps and that Search finds it by them.
            Tip {
                id: "note-person",
                anchor: "note-person",
                text: L10n::spot_desk_note_person,
            },
            // tip for obf-1243: on a Person's birthday, that it reminds every year by a Routine of its own.
            Tip {
                id: "note-person-birthday",
                anchor: "note-person-birthday",
                text: L10n::spot_desk_note_person_birthday,
            },
            // tip for obf-1242: on a Person's fields, that vCard files bring Persons in and take them out.
            Tip {
                id: "note-person-vcards",
                anchor: "note-person",
                text: L10n::spot_desk_note_person_vcards,
            },
            // tip for obf-1363: on Add bank account… of a Person, that its bank accounts are kept here with IBAN, BIC and holder.
            Tip {
                id: "note-person-bank-accounts",
                anchor: "note-person-bank-accounts",
                text: L10n::spot_person_bank_accounts,
            },
            // tip for obf-1245: on an Account's balance, that it keeps transactions in one currency with balance and monthly sums and that a transfer goes into both accounts.
            Tip {
                id: "note-account",
                anchor: "note-account",
                text: L10n::spot_editor_account,
            },
            // tip for obf-1247: on Import statement, that a bank's CAMT or CSV statement comes in and transactions already there are skipped.
            Tip {
                id: "note-import-statement",
                anchor: "note-import-statement",
                text: L10n::spot_editor_import_statement,
            },
        ],
    },
    Screen {
        id: LIST,
        tips: &[
            Tip {
                id: "list-path",
                anchor: "nav",
                text: L10n::spot_desk_list_path,
            },
            Tip {
                id: "list-add",
                anchor: "add",
                text: L10n::spot_desk_list_add,
            },
            Tip {
                id: "list-compact",
                anchor: "compact",
                text: L10n::spot_desk_list_compact,
            },
            Tip {
                id: "list-search",
                anchor: "search",
                text: L10n::spot_desk_list_search,
            },
            Tip {
                id: "list-card",
                anchor: "first-card",
                text: L10n::spot_desk_card_drag,
            },
            // obf-1065: on the band's ⋮ of an Area or a Topic.
            Tip {
                id: "list-place-more",
                anchor: "place-more",
                text: L10n::spot_desk_list_place_more,
            },
            // obf-1205, obf-1214: on the selection bar, once two cards
            // are selected.
            Tip {
                id: "list-selection",
                anchor: "selection-bar",
                text: L10n::spot_desk_selection_bar,
            },
            // tip for obf-1401, obf-1404, obf-1405, obf-1407: the ⋮ of an Attachment's row on a card opens the file or saves a copy.
            Tip {
                id: "attachment-menu",
                anchor: "attachment-menu",
                text: L10n::spot_attachment_menu,
            },
        ],
    },
    Screen {
        id: UNSORTED,
        tips: &[
            Tip {
                id: "unsorted-what",
                anchor: "heading",
                text: L10n::spot_desk_unsorted_what,
            },
            Tip {
                id: "unsorted-card",
                anchor: "first-card",
                text: L10n::spot_desk_card_drag,
            },
            Tip {
                id: "unsorted-steps",
                anchor: "first-card",
                text: L10n::spot_desk_unsorted_steps,
            },
            // obf-1205, obf-1214.
            Tip {
                id: "unsorted-selection",
                anchor: "selection-bar",
                text: L10n::spot_desk_selection_bar,
            },
            // tip for obf-1401, obf-1404, obf-1405, obf-1407: the ⋮ of an Attachment's row on a card opens the file or saves a copy.
            Tip {
                id: "attachment-menu",
                anchor: "attachment-menu",
                text: L10n::spot_attachment_menu,
            },
        ],
    },
    Screen {
        id: ROUTINE_EDITOR,
        tips: &[
            Tip {
                id: "routine-schedule",
                anchor: "routine-schedule",
                text: L10n::spot_desk_routine_schedule,
            },
            Tip {
                id: "routine-next",
                anchor: "routine-next",
                text: L10n::spot_desk_routine_next,
            },
            // obf-1046.
            Tip {
                id: "routine-heads-ups",
                anchor: "routine-heads-ups",
                text: L10n::spot_desk_routine_heads_ups,
            },
            // tip for obf-1256: the sound every Device rings the Routine with, and Listen.
            Tip {
                id: "routine-ring",
                anchor: "routine-ring",
                text: L10n::spot_desk_routine_ring,
            },
            // tip for obf-1258: a sound of one's own, picked as a file or recorded.
            Tip {
                id: "routine-own-sound",
                anchor: "routine-own-sound",
                text: L10n::spot_desk_routine_own_sound,
            },
            Tip {
                id: "routine-renag",
                anchor: "routine-renag",
                text: L10n::spot_desk_routine_renag,
            },
            // tip for obf-1378: Pause… stops a repeating Routine until a day or until Unpause.
            Tip {
                id: "routine-pause",
                anchor: "routine-pause",
                text: L10n::spot_routine_pause,
            },
        ],
    },
    Screen {
        id: SETTINGS,
        tips: &[
            Tip {
                id: "settings-search",
                anchor: "settings-search",
                text: L10n::spot_desk_settings_search,
            },
            // obf-1043.
            Tip {
                id: "settings-show-tips",
                anchor: "settings-show-tips",
                text: L10n::spot_desk_settings_show_tips,
            },
            Tip {
                id: "settings-features",
                anchor: "settings-features",
                text: L10n::spot_desk_settings_features,
            },
            // obf-1060: on the switch Show tips.
            Tip {
                id: "settings-tips-switch",
                anchor: "settings-tips-switch",
                text: L10n::spot_settings_tips_switch,
            },
            // tip for obf-1328: Date format writes every date in numbers as picked, on all the person's Devices.
            Tip {
                id: "settings-date-style",
                anchor: "settings-date-style",
                text: L10n::spot_settings_date_style,
            },
            // tip for obf-1339: longer Snooze choices for something put off until the evening.
            Tip {
                id: "settings-snooze-level",
                anchor: "settings-snooze-level",
                text: L10n::spot_settings_snooze_level,
            },
            // tip for obf-1376: First day of the week sets the day the weeks start on.
            Tip {
                id: "settings-first-day",
                anchor: "settings-first-day",
                text: L10n::spot_settings_first_day,
            },
            // tip for obf-1422: Pictograms draws a large symbol over every button's text.
            Tip {
                id: "settings-pictograms",
                anchor: "settings-pictograms",
                text: L10n::spot_settings_pictograms,
            },
        ],
    },
    Screen {
        id: ALL_ROUTINES,
        tips: &[
            // tip for obf-1248: Export, the desktop's way into a calendar.
            Tip {
                id: "all-routines-export",
                anchor: "export-calendar",
                text: L10n::spot_desk_all_routines_export,
            },
        ],
    },
    Screen {
        id: ASK,
        tips: &[
            // tip for obf-1249: on the model badge left of the question, picked from the provider's list or typed, kept for later questions.
            Tip {
                id: "ask-model",
                anchor: "ask-model",
                text: L10n::spot_ask_model,
            },
            // tip for obf-1232: New chat keeps the chat under Chats to open again.
            Tip {
                id: "ask-new-chat",
                anchor: "ask-new-chat",
                text: L10n::spot_ask_new_chat,
            },
            // tip for obf-1288: on Review beside "AI Task waits for review", what Ask changed, kept only once accepted.
            Tip {
                id: "ask-review",
                anchor: "ask-review",
                text: L10n::spot_ask_review,
            },
            // tip for obf-1421: two versions of a text beside each other, in Ask, the AI review, a Note's History and a Conflict.
            Tip {
                id: "ask-side-by-side",
                anchor: "side-by-side",
                text: L10n::spot_ask_side_by_side,
            },
            // tip for obf-1337: on the phone a home screen widget opens Ask with one tap.
            Tip {
                id: "ask-widget",
                anchor: "ask-model",
                text: L10n::spot_desk_ask_widget,
            },
        ],
    },
    Screen {
        id: GROOMING,
        tips: &[
            // tip for obf-1250: on the empty Areas and Topics' group, ticked, deleted by Do it; waits while none is empty.
            Tip {
                id: "grooming-empty-places",
                anchor: "grooming-empty-places",
                text: L10n::spot_grooming_empty_places,
            },
            // tip for obf-1282: on a group of Persons that are one, Do it joins them; waits while there is none.
            Tip {
                id: "grooming-same-person",
                anchor: "grooming-same-person",
                text: L10n::spot_grooming_same_person,
            },
        ],
    },
    Screen {
        id: PEOPLE,
        tips: &[
            // tip for obf-1280: the People page makes and imports Persons; selected cards act together.
            Tip {
                id: "people-actions",
                anchor: "people-actions",
                text: L10n::spot_people_actions,
            },
            // tip for obf-1281: Join two Persons makes one of two selected.
            Tip {
                id: "people-join",
                anchor: "people-join",
                text: L10n::spot_people_join,
            },
        ],
    },
    // The Code languages page, which left the Settings (obf-1285), its
    // tip with it.
    Screen {
        id: CODE_LANGUAGES,
        tips: &[
            // obf-1037.
            Tip {
                id: "settings-grammar",
                anchor: "settings-grammar",
                text: L10n::spot_desk_settings_grammar,
            },
        ],
    },
    // The Finances page (obf-1283) and its Categories, which left the
    // Settings, their tip with them.
    Screen {
        id: FINANCES,
        tips: &[
            // tip for obf-1283: the Finances page imports statements, keeps Categories and Payee rules, and makes Accounts.
            Tip {
                id: "finances-actions",
                anchor: "finances-actions",
                text: L10n::spot_finances_actions,
            },
            // tip for obf-1246: on "Add category", that the categories of transactions are renamed, added or removed here and payee rules fill them in.
            Tip {
                id: "settings-categories",
                anchor: "settings-categories",
                text: L10n::spot_settings_categories,
            },
            // tip for obf-1379: Add card… keeps a payment card in an Account.
            Tip {
                id: "finances-add-card",
                anchor: "finances-add-card",
                text: L10n::spot_finances_add_card,
            },
        ],
    },
    Screen {
        id: IMPORTS,
        tips: &[
            // tip for obf-1033: another app on the same Wi-Fi sends its records here by a code.
            Tip {
                id: "imports-nearby",
                anchor: "imports-nearby",
                text: L10n::spot_imports_nearby,
            },
            // tip for obf-1323: Mails forwarded to a mailbox of your own become Notes in the Area Mail.
            Tip {
                id: "imports-mail",
                anchor: "imports-mail",
                text: L10n::spot_desk_imports_mail,
            },
        ],
    },
    Screen {
        id: AXT,
        tips: &[
            // tip for obf-1033: ticked, the app's later files come in without asking.
            Tip {
                id: "axt-remember",
                anchor: "axt-remember",
                text: L10n::spot_axt_remember,
            },
        ],
    },
    Screen {
        id: SYNC,
        tips: &[
            // tip for obf-1298: on the first paired Device's Sync now, whether each is reachable and Sync now with one at once.
            Tip {
                id: "sync-now",
                anchor: "sync-now",
                text: L10n::spot_sync_now,
            },
        ],
    },
    Screen {
        id: RUNNING,
        tips: &[
            // tip for obf-1325: on the first job's Pause or Resume, Pause holds a job where it is and Resume goes on from there.
            Tip {
                id: "running-pause",
                anchor: "running-pause",
                text: L10n::spot_running_pause,
            },
        ],
    },
    Screen {
        id: BACKUPS,
        tips: &[
            // tip for obf-1427: on the phone these Backups' passphrase or Recovery Sheet lets back in after a forgotten PIN.
            Tip {
                id: "backups-pin",
                anchor: "backups-pin",
                text: L10n::spot_desk_backups_pin,
            },
        ],
    },
    Screen {
        id: AREA_LOOK,
        tips: &[
            // tip for obf-1426: one emoji typed or pasted is the icon of the Area or Topic.
            Tip {
                id: "own-emoji",
                anchor: "own-emoji",
                text: L10n::spot_own_emoji,
            },
        ],
    },
];

/// The tips of what the desktop had in 0.6.1, frozen: a Device updated
/// from it counts them as shown ([`seed`]). Never computed from
/// [`MANIFEST`], and nothing is ever added to it: 0.7.0's new things
/// (Quiet today, Remind me…, Heads-ups, Linked from, the code's language,
/// Add grammar…, the quick note's More, now Open in the editor, Show
/// tips again) stay due.
pub const BEFORE_070: &[(&str, &[&str])] = &[
    (
        AGENDA,
        &[
            "agenda-add",
            "agenda-places",
            "agenda-back",
            "agenda-all-routines",
            "agenda-new-routine",
        ],
    ),
    (QUICK_NOTE, &["quick-text", "quick-nudges"]),
    (NOTE_DIALOG, &["note-window", "note-kind", "note-place"]),
    (
        LIST,
        &[
            "list-path",
            "list-add",
            "list-compact",
            "list-search",
            "list-card",
        ],
    ),
    (
        UNSORTED,
        &["unsorted-what", "unsorted-card", "unsorted-steps"],
    ),
    (
        ROUTINE_EDITOR,
        &["routine-schedule", "routine-next", "routine-renag"],
    ),
    (SETTINGS, &["settings-search", "settings-features"]),
];

/// The tips of `screen`, none for a screen the manifest does not know.
pub fn tips(screen: &str) -> &'static [Tip] {
    MANIFEST
        .iter()
        .find(|s| s.id == screen)
        .map_or(&[], |s| s.tips)
}

/// The ids in a `spot:<screen>` value.
fn ids(csv: &str) -> impl Iterator<Item = &str> {
    csv.split(',').map(str::trim).filter(|id| !id.is_empty())
}

/// The tips of `tips` not in `seen`, a `spot:<screen>` value, in their
/// order.
pub fn due<'a>(seen: &str, tips: &'a [Tip]) -> Vec<&'a Tip> {
    let seen: HashSet<&str> = ids(seen).collect();
    tips.iter().filter(|tip| !seen.contains(tip.id)).collect()
}

/// The ids of the tips of `screen` this Device showed.
pub fn seen(store: &Store, screen: &str) -> Result<String> {
    Ok(store.local_setting(&seen_key(screen))?.unwrap_or_default())
}

/// Counts the tips `shown` of `screen` as shown on this Device, with
/// those shown before.
pub fn mark_seen(store: &Store, screen: &str, shown: &[&str]) -> Result<()> {
    let before = seen(store, screen)?;
    let mut all: Vec<&str> = ids(&before).collect();
    for id in shown {
        if !all.contains(id) {
            all.push(id);
        }
    }
    let value = all.join(",");
    if value != before {
        store.set_local_setting(&seen_key(screen), &value)?;
    }
    Ok(())
}

/// Counts every tip of every screen as shown on this Device, as the
/// guide's frames are taken with none showing.
pub fn mark_all_seen(store: &Store) -> Result<()> {
    for screen in MANIFEST {
        let all: Vec<&str> = screen.tips.iter().map(|tip| tip.id).collect();
        mark_seen(store, screen.id, &all)?;
    }
    Ok(())
}

/// Show tips again: every screen shows its tips again on its next visit,
/// "Show tips" on. [`STARTED`] stays, so they are not counted as shown
/// once more.
pub fn show_again(store: &Store) -> Result<()> {
    DeviceSettings::new(store).set_tips_on(true)?;
    for screen in MANIFEST {
        store.remove_local_setting(&seen_key(screen.id))?;
    }
    Ok(())
}

/// Once, as the app starts with Spotlights on: a Device that ran an
/// earlier version (`fresh` false: its first start is not due) counts
/// the tips of [`BEFORE_070`] as shown, a fresh one (a new person, a
/// Device added, a Backup restored) none; either way [`STARTED`] is set.
/// Whether it did anything.
pub fn seed(store: &Store, fresh: bool) -> Result<bool> {
    if store.local_setting(STARTED)?.is_some() {
        return Ok(false);
    }
    if !fresh {
        for (screen, shown) in BEFORE_070 {
            mark_seen(store, screen, shown)?;
        }
    }
    store.set_local_setting(STARTED, "1")?;
    Ok(true)
}

/// The widest a tip's card gets: one sentence across a wide window is
/// the wrong shape.
pub const CARD_WIDTH: f32 = 400.0;
/// The least room between the card and the window's edge.
pub const MARGIN: f32 = 24.0;
/// The room between the card and what it explains.
pub const GAP: f32 = 16.0;
/// How far the light around an element reaches past it.
pub const HALO: f32 = 6.0;
/// How round the light's corners are.
pub const HALO_RADIUS: f32 = 12.0;
/// How dark the window gets around the light.
pub const DIM: u8 = 153;
/// A card's height before it was drawn once.
const FIRST_HEIGHT: f32 = 120.0;
/// How long the keys rest before a tip of something that came up while
/// typing shows, in seconds.
pub const IDLE: f64 = 1.5;
/// Frames a screen shows before its tour starts: a dialog's first frame
/// measures it.
const SETTLE: u32 = 2;

/// Where a tip's card of `size` goes for the lit `target` in `screen`:
/// as wide as [`CARD_WIDTH`] allows, centred on the target and inside the
/// screen by [`MARGIN`], below the target in the upper half and above it
/// in the lower, else beside it; never over it while the screen has room
/// for that, and always inside the screen, its buttons with it.
pub fn card_rect(target: Rect, screen: Rect, size: Vec2) -> Rect {
    let inside = screen.shrink(MARGIN);
    let width = CARD_WIDTH.min(inside.width()).max(0.0);
    let height = size.y.min(inside.height()).max(0.0);
    let size = Vec2::new(width, height);
    let clamp_x = |x: f32| x.clamp(inside.left(), (inside.right() - width).max(inside.left()));
    let clamp_y = |y: f32| y.clamp(inside.top(), (inside.bottom() - height).max(inside.top()));
    let x = clamp_x(target.center().x - width / 2.0);
    let y = clamp_y(target.center().y - height / 2.0);
    let below = Rect::from_min_size(Pos2::new(x, target.bottom() + GAP), size);
    let above = Rect::from_min_size(Pos2::new(x, target.top() - GAP - height), size);
    let right = Rect::from_min_size(Pos2::new(target.right() + GAP, y), size);
    let left = Rect::from_min_size(Pos2::new(target.left() - GAP - width, y), size);
    let tries = if target.center().y < screen.center().y {
        [below, above, right, left]
    } else {
        [above, below, right, left]
    };
    tries
        .into_iter()
        .find(|place| inside.contains_rect(*place))
        .unwrap_or_else(|| {
            // No room off it: inside the screen, over the target.
            Rect::from_min_size(Pos2::new(clamp_x(below.left()), clamp_y(below.top())), size)
        })
}

/// What an element was drawn as this frame: its rect, and the part of
/// it its scroll area shows.
#[derive(Debug, Clone, Copy)]
struct Drawn {
    rect: Rect,
    shown: Rect,
}

/// The elements drawn this frame in a viewport, by their anchor's name.
type Anchors = HashMap<&'static str, Drawn>;

fn anchors_id(ctx: &Context) -> Id {
    Id::unique("spotlight anchors").with(ctx.viewport_id())
}

fn scroll_id(ctx: &Context) -> Id {
    Id::unique("spotlight scroll").with(ctx.viewport_id())
}

/// Says that the element `name` names was drawn at `rect` this frame,
/// for a tip pointing at it; one asked to come into view scrolls there
/// once. A first, measuring pass of a dialog says nothing.
pub fn anchor(ui: &Ui, name: &'static str, rect: Rect) {
    if ui.is_sizing_pass() {
        return;
    }
    let ctx = ui.ctx();
    let shown = rect.intersect(ui.clip_rect());
    // The ids first: a Context access inside another one deadlocks.
    let (anchors, scroll) = (anchors_id(ctx), scroll_id(ctx));
    ctx.data_mut(|d| {
        d.get_temp_mut_or_default::<Anchors>(anchors)
            .insert(name, Drawn { rect, shown });
    });
    let wanted = ctx.data(|d| d.get_temp::<&'static str>(scroll));
    if wanted == Some(name) {
        ui.scroll_to_rect(rect, Some(Align::Center));
        ctx.data_mut(|d| d.remove::<&'static str>(scroll));
    }
}

/// The elements drawn since the last call, taken.
fn take_anchors(ctx: &Context) -> Anchors {
    let id = anchors_id(ctx);
    ctx.data_mut(|d| d.remove_temp::<Anchors>(id))
        .unwrap_or_default()
}

/// A tour running: the screen's tips due as it began, whose elements
/// were drawn then, and the one showing.
struct Tour {
    screen: &'static str,
    due: Vec<&'static Tip>,
    at: usize,
    /// The card's size as drawn last.
    card: Vec2,
    /// What the light lit in the frame drawn last.
    lit: Option<Rect>,
    /// The field that had the keyboard as it began, given it back as it
    /// ends: the quick note's text goes on being typed.
    focus: Option<Id>,
}

/// The screen shown, since it came: how many frames, and the elements
/// already looked at for tips.
struct Visit {
    key: String,
    frames: u32,
    looked: bool,
    known: HashSet<&'static str>,
}

/// How a tip was answered.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Answer {
    Next,
    End,
    /// No more tips (obf-1060): "Show tips" goes off.
    Off,
}

/// The tours of one window: off until switched on.
#[derive(Default)]
pub struct Spotlights {
    on: bool,
    /// "Show tips" off (obf-1060), as this Device keeps it: no tour
    /// starts and nothing is marked, what is due stays due.
    tips_off: bool,
    tour: Option<Tour>,
    visit: Option<Visit>,
    /// When a key or text last came in, in the input's seconds.
    typed: f64,
}

impl Spotlights {
    /// Switches the tours on or off; off ends one running.
    pub fn set_on(&mut self, on: bool) {
        self.on = on;
        if !on {
            self.tour = None;
            self.visit = None;
        }
    }

    pub fn on(&self) -> bool {
        self.on
    }

    /// Follows "Show tips" (obf-1060); off ends the tour showing, its
    /// rest still due.
    pub fn set_tips(&mut self, on: bool) {
        self.tips_off = !on;
        if !on {
            self.tour = None;
        }
    }

    /// Whether a tip shows.
    pub fn touring(&self) -> bool {
        self.tour.is_some()
    }

    /// The id of the tip showing.
    pub fn showing(&self) -> Option<&'static str> {
        self.tour
            .as_ref()
            .and_then(|tour| tour.due.get(tour.at))
            .map(|tip| tip.id)
    }

    /// Where the light around the tip showing fell in the frame drawn
    /// last, its element's place in that frame.
    pub fn lit(&self) -> Option<Rect> {
        self.tour.as_ref().and_then(|tour| tour.lit)
    }

    /// Before anything else of the frame takes them: while a tip shows,
    /// Esc, Alt+Left and the mouse's back button end the tour and go no
    /// further. Whether a tip shows, so that nothing else goes back.
    pub fn keys(&mut self, ctx: &Context, store: &Store) -> bool {
        if self.tour.is_none() {
            return false;
        }
        let back = ctx.input_mut(|i| {
            let esc = i.consume_key(Modifiers::NONE, Key::Escape);
            let left = i.consume_key(Modifiers::ALT, Key::ArrowLeft);
            esc || left || i.pointer.button_pressed(PointerButton::Extra1)
        });
        if back {
            self.end(ctx, store, true);
        }
        true
    }

    /// After the window drew `screen` (its manifest id and what makes a
    /// visit of it, none while something lies over it): shows the tip
    /// showing over it, or starts the screen's tour where tips are due.
    pub fn show(
        &mut self,
        ctx: &Context,
        (store, t, tones): (&Store, &L10n, Tones),
        screen: Option<(&'static str, String)>,
    ) {
        let drawn = take_anchors(ctx);
        if !self.on {
            return;
        }
        let (now, typed) = ctx.input(|i| {
            let typed = i
                .events
                .iter()
                .any(|e| matches!(e, egui::Event::Key { .. } | egui::Event::Text(_)));
            (i.time, typed)
        });
        if typed {
            self.typed = now;
        }
        let Some((id, key)) = screen else {
            // A dialog or menu came over it: its tips wait for the next
            // visit.
            self.tour = None;
            self.visit = None;
            return;
        };
        if self.tour.as_ref().is_some_and(|tour| tour.screen != id) {
            self.tour = None;
        }
        if self.tour.is_some() {
            self.draw(ctx, (store, t, tones), &drawn);
            return;
        }
        // Another screen, or another Note or place on it, is a new visit.
        let key = format!("{id}/{key}");
        if self.visit.as_ref().is_none_or(|v| v.key != key) {
            self.visit = Some(Visit {
                key,
                frames: 0,
                looked: false,
                known: HashSet::new(),
            });
        }
        let Some(visit) = &mut self.visit else {
            return;
        };
        // Show tips off: the visit is looked at all the same, so that
        // switching them on shows nothing before the next one.
        if self.tips_off {
            visit.looked = true;
            visit.known.extend(drawn.keys().copied());
            return;
        }
        visit.frames = visit.frames.saturating_add(1);
        if visit.frames < SETTLE {
            ctx.request_repaint();
            return;
        }
        // Nothing came up since it was looked at.
        if visit.looked && drawn.keys().all(|name| visit.known.contains(name)) {
            return;
        }
        let seen = match seen(store, id) {
            Ok(seen) => seen,
            Err(e) => {
                eprintln!("tips: {e}");
                return;
            }
        };
        let present: Vec<&'static Tip> = due(&seen, tips(id))
            .into_iter()
            .filter(|tip| drawn.contains_key(tip.anchor))
            .collect();
        // On arrival every tip due whose element shows; later only one
        // whose element came up since, once the keys rest.
        let fresh: Vec<&'static Tip> = if visit.looked {
            present
                .into_iter()
                .filter(|tip| !visit.known.contains(tip.anchor))
                .collect()
        } else {
            present
        };
        let idle = now - self.typed;
        if visit.looked && !fresh.is_empty() && idle < IDLE {
            ctx.request_repaint_after(std::time::Duration::from_secs_f64(IDLE - idle));
            return;
        }
        visit.looked = true;
        visit.known.extend(drawn.keys().copied());
        if fresh.is_empty() {
            return;
        }
        self.tour = Some(Tour {
            screen: id,
            due: fresh,
            at: 0,
            card: Vec2::new(CARD_WIDTH, FIRST_HEIGHT),
            lit: None,
            focus: ctx.memory(|m| m.focused()),
        });
        if self.arrive_at(ctx, store, &drawn, 0) {
            self.draw(ctx, (store, t, tones), &drawn);
        }
    }

    /// Shows the tour's tip at `from` or the first after it whose element
    /// is drawn, marked shown before it shows; ends the tour when none is
    /// left. Whether a tip shows.
    fn arrive_at(&mut self, ctx: &Context, store: &Store, drawn: &Anchors, from: usize) -> bool {
        let Some(tour) = &mut self.tour else {
            return false;
        };
        let next = (from..tour.due.len()).find(|at| {
            tour.due
                .get(*at)
                .is_some_and(|t| drawn.contains_key(t.anchor))
        });
        let Some((at, tip)) = next.and_then(|at| tour.due.get(at).map(|tip| (at, *tip))) else {
            self.end(ctx, store, false);
            return false;
        };
        // Marked before it shows: a tour broken off never shows it again.
        if let Err(e) = mark_seen(store, tour.screen, &[tip.id]) {
            eprintln!("tips: {e}");
            self.end(ctx, store, false);
            return false;
        }
        tour.at = at;
        // Brought into view once, where it lies below the fold.
        if drawn
            .get(tip.anchor)
            .is_some_and(|d| d.shown.width() < d.rect.width() || d.shown.height() < d.rect.height())
        {
            let id = scroll_id(ctx);
            ctx.data_mut(|d| d.insert_temp(id, tip.anchor));
        }
        ctx.request_repaint();
        true
    }

    /// Ends the tour, the keyboard back where it was; `rest` counts the
    /// tips due as it began as shown, as Skip does.
    fn end(&mut self, ctx: &Context, store: &Store, rest: bool) {
        let Some(tour) = self.tour.take() else {
            return;
        };
        if let Some(field) = tour.focus {
            ctx.memory_mut(|m| m.request_focus(field));
        }
        if rest {
            let all: Vec<&str> = tour.due.iter().map(|tip| tip.id).collect();
            if let Err(e) = mark_seen(store, tour.screen, &all) {
                eprintln!("tips: {e}");
            }
        }
    }

    /// Draws the tip showing: the window dimmed with its element lit
    /// where this frame drew it, so the light and the card follow it as
    /// it moves, and the card beside it; takes the card's buttons and a
    /// click beside it. An element this frame did not draw ends the tour.
    fn draw(&mut self, ctx: &Context, (store, t, tones): (&Store, &L10n, Tones), drawn: &Anchors) {
        let Some(tour) = &self.tour else {
            return;
        };
        let Some(tip) = tour.due.get(tour.at).copied() else {
            self.end(ctx, store, false);
            return;
        };
        let Some(element) = drawn.get(tip.anchor) else {
            // Gone from the screen (obf-1214): the tip closes, lighting
            // nothing where the element was, and the rest of the tour
            // stays due for the next visit.
            self.end(ctx, store, false);
            return;
        };
        let last = tour
            .due
            .iter()
            .skip(tour.at.saturating_add(1))
            .all(|tip| !drawn.contains_key(tip.anchor));
        let card_size = tour.card;
        let screen = ctx.content_rect();
        let lit = element.shown.expand(HALO).intersect(screen);
        let dim = Color32::from_black_alpha(DIM);
        let beside = egui::Area::new(Id::unique("spotlight dim"))
            .order(Order::Tooltip)
            .fixed_pos(screen.min)
            .constrain(false)
            .show(ctx, |ui| {
                // Takes every click and drag beside the card, so none reaches the
                // window beneath.
                let beside = ui.allocate_rect(screen, Sense::click() | Sense::drag());
                ui.painter().add(dim_mesh(screen, lit, dim));
                beside
            })
            .inner;
        let mut answer = None;
        let mut card = card_size;
        // Not before its element is in view: it scrolls there first.
        if lit.is_positive() {
            let place = card_rect(lit, screen, card_size);
            let card_id = Id::unique("spotlight card");
            let shown = egui::Area::new(card_id)
                .order(Order::Tooltip)
                .fixed_pos(place.min)
                .constrain(false)
                .show(ctx, |ui| {
                    // A click on the card itself ends nothing.
                    ui.interact(place, card_id.with("card"), Sense::click());
                    Frame::NONE
                        .fill(tones.card)
                        .corner_radius(theme::CARD_RADIUS)
                        .inner_margin(Margin::same(16))
                        .show(ui, |ui| {
                            ui.set_width(place.width() - 32.0);
                            let text = ui.visuals().text_color();
                            ui.label(RichText::new((tip.text)(t)).color(text));
                            ui.add_space(8.0);
                            ui.scope_builder(
                                UiBuilder::new().layout(egui::Layout::right_to_left(Align::Center)),
                                |ui| {
                                    let (icon, next) = match last {
                                        true => (icons::CHECK, t.spot_done()),
                                        false => (icons::ARROW_FORWARD, t.spot_next()),
                                    };
                                    if theme::primary(ui, true, icon, next).clicked() {
                                        answer =
                                            Some(if last { Answer::End } else { Answer::Next });
                                    }
                                    if crate::alt_keys::button(
                                        ui,
                                        icons::CLOSE,
                                        t.spot_skip(),
                                        text,
                                    )
                                    .clicked()
                                    {
                                        answer = Some(Answer::End);
                                    }
                                    if crate::alt_keys::button(
                                        ui,
                                        icons::LIGHTBULB_OUTLINE,
                                        t.spot_no_more_tips(),
                                        text,
                                    )
                                    .clicked()
                                    {
                                        answer = Some(Answer::Off);
                                    }
                                },
                            );
                        });
                });
            card = shown.response.rect.size();
            ctx.move_to_top(LayerId::new(Order::Tooltip, card_id));
        } else {
            ctx.request_repaint();
        }
        if answer.is_none() && (beside.clicked() || beside.secondary_clicked()) {
            answer = Some(Answer::End);
        }
        if let Some(tour) = &mut self.tour {
            tour.card = card;
            tour.lit = Some(lit);
        }
        match answer {
            Some(Answer::Next) => {
                let from = self
                    .tour
                    .as_ref()
                    .map_or(0, |tour| tour.at.saturating_add(1));
                self.arrive_at(ctx, store, drawn, from);
            }
            Some(Answer::End) => self.end(ctx, store, true),
            Some(Answer::Off) => {
                // At once, the rest of the tour still due should they be
                // switched on again.
                self.end(ctx, store, false);
                if let Err(e) = DeviceSettings::new(store).set_tips_on(false) {
                    eprintln!("tips: {e}");
                }
                self.set_tips(false);
            }
            None => {}
        }
    }
}

/// The dimming over `screen` with `lit` cut out of it, its corners
/// rounded by [`HALO_RADIUS`].
fn dim_mesh(screen: Rect, lit: Rect, colour: Color32) -> Mesh {
    let mut mesh = Mesh::default();
    let mut quad = |rect: Rect| {
        if rect.is_positive() {
            mesh.add_colored_rect(rect, colour);
        }
    };
    if !lit.is_positive() {
        quad(screen);
        return mesh;
    }
    // Above, below, and left and right of the light.
    quad(Rect::from_min_max(
        screen.min,
        Pos2::new(screen.max.x, lit.top()),
    ));
    quad(Rect::from_min_max(
        Pos2::new(screen.min.x, lit.bottom()),
        screen.max,
    ));
    quad(Rect::from_min_max(
        Pos2::new(screen.min.x, lit.top()),
        Pos2::new(lit.left(), lit.bottom()),
    ));
    quad(Rect::from_min_max(
        Pos2::new(lit.right(), lit.top()),
        Pos2::new(screen.max.x, lit.bottom()),
    ));
    // Each corner of the light filled from its point to its arc.
    let radius = HALO_RADIUS.min(lit.width() / 2.0).min(lit.height() / 2.0);
    let corners = [
        (lit.left_top(), Vec2::new(1.0, 1.0)),
        (lit.right_top(), Vec2::new(-1.0, 1.0)),
        (lit.left_bottom(), Vec2::new(1.0, -1.0)),
        (lit.right_bottom(), Vec2::new(-1.0, -1.0)),
    ];
    const STEPS: usize = 8;
    for (corner, inward) in corners {
        let centre = corner + inward * radius;
        let base = mesh.vertices.len() as u32;
        mesh.vertices.push(Vertex {
            pos: corner,
            uv: WHITE_UV,
            color: colour,
        });
        for step in 0..=STEPS {
            let angle = std::f32::consts::FRAC_PI_2 * step as f32 / STEPS as f32;
            let arc = centre - Vec2::new(inward.x * angle.cos(), inward.y * angle.sin()) * radius;
            mesh.vertices.push(Vertex {
                pos: arc,
                uv: WHITE_UV,
                color: colour,
            });
        }
        for step in 0..STEPS as u32 {
            mesh.add_triangle(
                base,
                base.saturating_add(1).saturating_add(step),
                base.saturating_add(2).saturating_add(step),
            );
        }
    }
    mesh
}
