//! The phone's icons on the desk: Material Icons, the font Flutter ships,
//! with the codepoints of the icons the phone draws (Flutter's
//! `material/icons.dart`).

use egui::{Align2, Color32, FontFamily, FontId, Painter, Rect, Ui};

static MATERIAL_ICONS: &[u8] = include_bytes!("../assets/MaterialIcons-Regular.otf");
/// Arrows, triangles, ballot boxes and other symbols egui's own fonts
/// lack (#254).
static NOTO_SYMBOLS_2: &[u8] = include_bytes!("../assets/NotoSansSymbols2-Regular.ttf");
/// Arrows, the vertical ellipsis and the math operators (#254).
static NOTO_MATH: &[u8] = include_bytes!("../assets/NotoSansMath-Regular.ttf");

/// The symbol fonts, in the order the text falls back to them.
const SYMBOL_FONTS: [&str; 2] = ["noto-sans-math", "noto-sans-symbols-2"];

/// The font family the icons live in.
pub const FAMILY: &str = "icons";

/// `gavel`, for a pictogram (obf-1422).
pub const GAVEL: char = '\u{e2d3}';
/// `check`, for a pictogram (obf-1422).
pub const CHECK: char = '\u{e156}';
/// `mail_outline`, for a pictogram (obf-1422).
pub const MAIL_OUTLINE: char = '\u{e3c4}';
/// `redeem_outlined`, for a pictogram (obf-1422).
pub const REDEEM: char = '\u{f2f4}';
/// `send_to_mobile_outlined`, for a pictogram (obf-1422).
pub const SEND_TO_MOBILE: char = '\u{f356}';
/// `open_in_full`, for a pictogram (obf-1422).
pub const OPEN_IN_FULL: char = '\u{e45b}';
/// `star_border`, for a pictogram (obf-1422).
pub const STAR_BORDER: char = '\u{e5fa}';
/// `reply_all_outlined`, for a pictogram (obf-1422).
pub const REPLY_ALL: char = '\u{f30b}';
/// `person_search_outlined`, for a pictogram (obf-1422).
pub const PERSON_SEARCH: char = '\u{f280}';
/// `lightbulb_outline`, for a pictogram (obf-1422).
pub const LIGHTBULB_OUTLINE: char = '\u{e37c}';
/// `feedback_outlined`, for a pictogram (obf-1422).
pub const FEEDBACK: char = '\u{f04f}';
/// `bug_report_outlined`, for a pictogram (obf-1422).
pub const BUG_REPORT: char = '\u{ef04}';
/// `lock_open_outlined`, for a pictogram (obf-1422).
pub const LOCK_OPEN: char = '\u{f196}';
/// `qr_code_2`, for a pictogram (obf-1422).
pub const QR_CODE_2: char = '\u{e4f6}';
/// `gpp_maybe_outlined`, for a pictogram (obf-1422).
pub const GPP_MAYBE: char = '\u{f0c8}';
/// `verified_user`, for a pictogram (obf-1422).
pub const VERIFIED_USER: char = '\u{e69a}';
/// `block`, for a pictogram (obf-1422).
pub const BLOCK: char = '\u{e0e1}';
/// `send_outlined`, for a pictogram (obf-1422).
pub const SEND: char = '\u{f355}';
/// `person_remove_outlined`, for a pictogram (obf-1422).
pub const PERSON_REMOVE: char = '\u{f27f}';
/// `hide_source`, for a pictogram (obf-1422).
pub const HIDE_SOURCE: char = '\u{e30e}';
/// `audio_file_outlined`, for a pictogram (obf-1422).
pub const AUDIO_FILE: char = '\u{f05bf}';
/// `music_note_outlined`, for a pictogram (obf-1422).
pub const MUSIC_NOTE: char = '\u{f1fb}';
/// `edit_calendar_outlined`, for a pictogram (obf-1422).
pub const EDIT_CALENDAR: char = '\u{f05ef}';
/// `done_all`, for a pictogram (obf-1422).
pub const DONE_ALL: char = '\u{e1f7}';
/// `add_comment_outlined`, for a pictogram (obf-1422).
pub const ADD_COMMENT: char = '\u{ee41}';
/// `restart_alt`, for a pictogram (obf-1422).
pub const RESTART_ALT: char = '\u{e531}';
/// `info_outline`, for a pictogram (obf-1422).
pub const INFO_OUTLINE: char = '\u{e33d}';
/// `select_all`, for a pictogram (obf-1422).
pub const SELECT_ALL: char = '\u{e56e}';
/// `deselect`, for a pictogram (obf-1422).
pub const DESELECT: char = '\u{f04ec}';
/// `restore_page_outlined`, for a pictogram (obf-1422).
pub const RESTORE_PAGE: char = '\u{f319}';
/// `backup_outlined`, for a pictogram (obf-1422).
pub const BACKUP: char = '\u{eeb6}';
/// `assignment_returned_outlined`, for a pictogram (obf-1422).
pub const ASSIGNMENT_RETURNED: char = '\u{ee9a}';
/// `reply`, for a pictogram (obf-1422).
pub const REPLY: char = '\u{e528}';
/// `photo_library_outlined`, for a pictogram (obf-1422).
pub const PHOTO_LIBRARY: char = '\u{f29d}';
/// `hub_outlined`, for a pictogram (obf-1422).
pub const HUB: char = '\u{f0616}';
/// `play_circle_outline`, for a pictogram (obf-1422).
pub const PLAY_CIRCLE_OUTLINE: char = '\u{e4ce}';
/// `delete_forever_outlined`, for a pictogram (obf-1422).
pub const DELETE_FOREVER: char = '\u{efa8}';
/// `devices_outlined`, for a pictogram (obf-1422).
pub const DEVICES: char = '\u{efbb}';
/// `sync`, for a pictogram (obf-1422).
pub const SYNC: char = '\u{e62f}';
/// `palette_outlined`, for a pictogram (obf-1422).
pub const PALETTE: char = '\u{f24f}';
/// `help_outline`, for a pictogram (obf-1422).
pub const HELP_OUTLINE: char = '\u{e30b}';
/// `open_with`, for a pictogram (obf-1422).
pub const OPEN_WITH: char = '\u{e45e}';
/// `format_align_left`, for a pictogram (obf-1422).
pub const FORMAT_ALIGN_LEFT: char = '\u{e2ad}';
/// `add_shopping_cart`, for a pictogram (obf-1422).
pub const ADD_SHOPPING_CART: char = '\u{e05a}';
/// `sort`, for a pictogram (obf-1422).
pub const SORT: char = '\u{e5d2}';
/// `speed`, for a pictogram (obf-1422).
pub const SPEED: char = '\u{e5e0}';
/// `power_settings_new`, for a pictogram (obf-1422).
pub const POWER_SETTINGS_NEW: char = '\u{e4e3}';
/// `cut`, for a pictogram (obf-1422).
pub const CONTENT_CUT: char = '\u{e191}';
/// `hourglass_top_outlined`, for a pictogram (obf-1422).
pub const HOURGLASS_TOP: char = '\u{f113}';
/// `settings_display_outlined`, for a pictogram (obf-1422).
pub const SETTINGS_BRIGHTNESS: char = '\u{f366}';
/// `light_mode_outlined`, for a pictogram (obf-1422).
pub const LIGHT_MODE: char = '\u{f162}';
/// `dark_mode_outlined`, for a pictogram (obf-1422).
pub const DARK_MODE: char = '\u{ef9f}';
/// `difference_outlined`, for a pictogram (obf-1422).
pub const DIFFERENCE: char = '\u{f05e8}';
/// `menu_book_outlined`, for a pictogram (obf-1422).
pub const MENU_BOOK: char = '\u{f1c2}';
/// `auto_stories_outlined`, for a pictogram (obf-1422).
pub const AUTO_STORIES: char = '\u{eeaf}';
/// `sticky_note_2_outlined`, for a pictogram (obf-1422).
pub const STICKY_NOTE_2: char = '\u{f3e8}';
/// `password_outlined`, for a pictogram (obf-1422).
pub const PASSWORD: char = '\u{f25e}';
/// `cloud_download_outlined`, for a pictogram (obf-1422).
pub const CLOUD_DOWNLOAD: char = '\u{ef60}';
/// `forum_outlined`, for a pictogram (obf-1422).
pub const FORUM: char = '\u{f0b0}';
/// `edit_off_outlined`, for a pictogram (obf-1422).
pub const EDIT_OFF: char = '\u{f00c}';
/// `refresh`, for a pictogram (obf-1422).
pub const REFRESH: char = '\u{e514}';
/// `call_split`, for a pictogram (obf-1422).
pub const CALL_SPLIT: char = '\u{e12d}';
/// `west`, for a pictogram (obf-1422).
pub const WEST: char = '\u{e6e2}';
/// `east`, for a pictogram (obf-1422).
pub const EAST: char = '\u{e216}';
/// `format_align_center`, for a pictogram (obf-1422).
pub const FORMAT_ALIGN_CENTER: char = '\u{e2ab}';
/// `format_align_right`, for a pictogram (obf-1422).
pub const FORMAT_ALIGN_RIGHT: char = '\u{e2ae}';
/// `first_page`, for a pictogram (obf-1422).
pub const FIRST_PAGE: char = '\u{e28b}';
/// `last_page`, for a pictogram (obf-1422).
pub const LAST_PAGE: char = '\u{e36b}';
pub const ALL_NOTES: char = '\u{f160}';
pub const UNSORTED: char = '\u{f126}';
pub const TRASH: char = '\u{e1bb}';
/// Opens the Trash: a bin with an arrow up, the plain bin deletes (#166).
pub const OPEN_TRASH: char = '\u{e535}';
pub const IMPORTANT: char = '\u{e4ec}';
pub const NO_AREA_ICON: char = '\u{f091}';
pub const ADD: char = '\u{e047}';
/// `file_download_outlined`: Import statement on an Account's page (obf-1247).
pub const UPLOAD_FILE: char = '\u{f05b}';
/// `tune`, `share_outlined` and `cleaning_services_outlined`: the groups
/// This Note, Share and Tidy on the Note's bar of tabs (obf-1239), as the phone
/// marks them.
pub const TUNE: char = '\u{e683}';
pub const SHARE: char = '\u{f378}';
pub const TIDY: char = '\u{ef56}';
/// `save_outlined`, the disk: Save at the end of the Note's row of tabs
/// (obf-1300).
pub const SAVE: char = '\u{f334}';
pub const REMOVE: char = '\u{e516}';
/// Nothing due, and Importance normal.
pub const NOTHING_SPECIAL: char = '\u{e31f}';
/// `add_box_outlined` and `indeterminate_check_box_outlined`, the + and −
/// in front of a tree's folded and open row (obf-1371), boxed, as the
/// plain + is for Add.
pub const OPEN_BRANCH: char = '\u{ee3c}';
pub const FOLD_BRANCH: char = '\u{f127}';
/// Search all Notes, from the find bar.
pub const SEARCH_ALL: char = '\u{e3c7}';
/// Sorted, the smallest and the largest first.
pub const SORTED_UP: char = '\u{e67f}';
pub const SORTED_DOWN: char = '\u{e67d}';
/// The currency of an Account, and the Finances.
pub const CURRENCY: char = '\u{f029}';
pub const FINANCES: char = '\u{f266}';
pub const AGENDA: char = '\u{f44d}';
pub const SETTINGS: char = '\u{f36e}';
pub const ADD_ALARM: char = '\u{e049}';
pub const REPEAT: char = '\u{e51f}';
pub const REMINDER: char = '\u{f237}';
pub const CHECKED: char = '\u{ef46}';
pub const UNCHECKED: char = '\u{e158}';
pub const INBOX: char = '\u{f126}';
pub const HISTORY: char = '\u{e314}';
pub const CLOSE: char = '\u{e16a}';
/// `open_in_new`: a Note in a window of its own (#287).
pub const OPEN_IN_NEW: char = '\u{e45c}';
pub const NOTE: char = '\u{e44c}';
pub const PREVIOUS: char = '\u{e15e}';
pub const NEXT: char = '\u{e15f}';
pub const MIC: char = '\u{e3e4}';
pub const STOP: char = '\u{e606}';
/// `pause_circle_outline`: a paused Routine's line on its Note's card
/// (obf-1378).
pub const PAUSE: char = '\u{e47f}';
pub const PLAY: char = '\u{e4cb}';
pub const PASTE: char = '\u{f05d0}';
pub const SEARCH: char = '\u{e567}';
pub const PHOTO: char = '\u{f120}';
/// `drive_file_move_outline`: an Attachment's Move to another Note…
/// (obf-1404), as the phone's.
pub const MOVE_FILE: char = '\u{e20a}';
pub const FOLDER_OPEN: char = '\u{f090}';
pub const PERSON: char = '\u{e497}';
pub const MAIL_UNREAD: char = '\u{f1b6}';
/// `mark_email_unread_outlined`, as the phone marks Areas shared from afar.
pub const GROUP_ADD: char = '\u{f1b6}';
/// `notifications_off_outlined`, on the Agenda's line of a quiet day (obf-1044)
/// and its Quiet today (obf-1066).
pub const NOTIFICATIONS_OFF: char = '\u{f236}';
pub const ARROW_UP: char = '\u{e0a0}';
pub const ARROW_DOWN: char = '\u{e097}';
/// `check_circle_outline` and `radio_button_unchecked`, as the phone marks
/// a Session's picks with an entry and without.
pub const PICK_DONE: char = '\u{e15a}';
pub const PICK_OPEN: char = '\u{e504}';
pub const SWAP: char = '\u{f3a0}';
/// `edit_outlined`, as Edit in a Note card's ⋮ on the phone.
pub const EDIT: char = '\u{f00d}';
/// `view_agenda_outlined` and `view_headline`, as the phone's Note lists
/// show their full/compact switch while full and while compact (#114).
pub const NOTES_FULL: char = '\u{f48f}';
pub const NOTES_COMPACT: char = '\u{e6b3}';
/// `schedule`, `place_outlined`, `apps`, `event_outlined` and
/// `bluetooth`, as the phone's `CaptureContextLines` mark when, where, the
/// app shared from, the calendar events and the Bluetooth devices; and
/// `more_horiz`, as a compact card says there is more to see.
pub const CONTEXT_WHEN: char = '\u{e556}';
pub const CONTEXT_WHERE: char = '\u{f2ac}';
pub const CONTEXT_APP: char = '\u{e08f}';
pub const CONTEXT_CALENDAR: char = '\u{f02e}';
pub const CONTEXT_BLUETOOTH: char = '\u{e0e4}';
pub const MORE: char = '\u{e402}';
/// `pending_actions_outlined`, as the phone's Agenda bar opens All Routines
/// and Reminders; `more_vert`, as an Occurrence's ⋮; and
/// `file_upload_outlined`, as that page's Export.
pub const ALL_ROUTINES: char = '\u{f268}';
pub const MORE_VERT: char = '\u{e404}';
/// Undo and Redo in the bar of the Note open (obf-1051).
pub const UNDO: char = '\u{e68c}';
pub const REDO: char = '\u{e512}';
/// `drag_handle`, as the phone's Areas list drags its rows by.
pub const DRAG_HANDLE: char = '\u{e206}';
/// `check_circle`, `cancel` and `timelapse`, as the phone's Routine
/// History marks what was Done, Missed, and a day partly both; it marks
/// what is still due with `radio_button_unchecked` ([`PICK_OPEN`]), what
/// is still to come with `schedule` ([`CONTEXT_WHEN`]) and a day with
/// nothing due with `remove` ([`REMOVE`]).
pub const STATUS_DONE: char = '\u{e159}';
pub const STATUS_MISSED: char = '\u{e139}';
pub const DAY_PARTLY: char = '\u{e660}';
/// `remove_circle_outline`, as the phone's Routine History marks a day
/// whose Occurrences were all skipped (#269).
pub const DAY_SKIPPED: char = '\u{e518}';
pub const EXPORT: char = '\u{f05d}';
/// `shopping_cart_outlined`, as the phone marks a Shopping List's row on
/// the Agenda (#123).
pub const SHOPPING_CART: char = '\u{f37f}';
/// `checklist`, as the phone marks a Checklist's row on the Agenda
/// (#143).
pub const CHECKLIST: char = '\u{e15b}';
/// `report_outlined`, Report answer under an answer of Ask (obf-1193).
pub const REPORT: char = '\u{f30f}';
/// The format bar's, as the phone's (#127): `format_bold`,
/// `format_italic`, `format_strikethrough`, `format_list_bulleted`,
/// `format_list_numbered`, `format_quote`, `link`, `code`,
/// `format_indent_increase` and `format_indent_decrease`.
pub const FORMAT_BOLD: char = '\u{e2af}';
pub const FORMAT_ITALIC: char = '\u{e2b6}';
pub const FORMAT_STRIKE: char = '\u{e2bf}';
/// `format_underlined`, `format_color_text`, `format_color_reset` and
/// `format_size` (obf-1181).
pub const FORMAT_UNDERLINE: char = '\u{e2c2}';
pub const FORMAT_COLOUR: char = '\u{e2b3}';
pub const FORMAT_NO_COLOUR: char = '\u{e2b2}';
pub const FORMAT_SIZE: char = '\u{e2be}';
/// `border_color`, a pen over a line, the phone's highlight (obf-1182).
pub const FORMAT_HIGHLIGHT: char = '\u{e0fa}';
/// Cover in the format bar (obf-1190), `visibility_off_outlined`, as
/// [`TALLY_HIDDEN`].
pub const FORMAT_COVER: char = TALLY_HIDDEN;
/// `circle_outlined` and `arrow_right_alt`, the format bar's Ring and Arrow,
/// a doodle on the words (obf-1184).
pub const DOODLE_RING: char = '\u{ef53}';
pub const DOODLE_ARROW: char = '\u{e09f}';
pub const FORMAT_BULLETS: char = '\u{e2b8}';
pub const FORMAT_NUMBERS: char = '\u{e2b9}';
pub const FORMAT_QUOTE: char = '\u{e2bc}';
pub const LINK: char = '\u{e380}';
/// A part taken out of its document (obf-1238), as the phone's
/// `Icons.link_off`.
pub const LINK_OFF: char = '\u{e381}';
/// The format bar's "Link to…" (#261), as the phone's `Icons.add_link`.
pub const ADD_LINK: char = '\u{e053}';
pub const CODE: char = '\u{e176}';
/// The format bar's code block (#212), as the phone's: `data_object`.
pub const CODE_BLOCK: char = '\u{f04e6}';
/// The text format badge (#213), as the phone's: `text_format` for the
/// setting, `short_text` for a plain text; [`FORMAT_BOLD`] and [`CODE`]
/// for the others.
pub const TEXT_FORMAT: char = '\u{e64a}';
pub const SHORT_TEXT: char = '\u{e59d}';
pub const INDENT: char = '\u{e2b5}';
pub const OUTDENT: char = '\u{e2b4}';
/// The format bar's table and the table view's, as the phone's (#128):
/// `table_chart_outlined`, and `arrow_back` to leave it.
pub const TABLE: char = '\u{f41d}';
pub const ARROW_BACK: char = '\u{e092}';
/// Forward through the places the list showed (#145), beside `arrow_back`.
pub const ARROW_FORWARD: char = '\u{e09b}';
/// The month before and after, on the month calendar.
pub const CHEVRON_LEFT: char = '\u{e15e}';
pub const CHEVRON_RIGHT: char = '\u{e15f}';
/// The month calendar, in the sidebar, as the phone's Agenda bar shows
/// it.
pub const MONTH: char = '\u{f051f}';
/// The frog that marks Frogs, from the emoji font, as there is none
/// among the Material icons ([`crate::frogs_view::FROG`]).
pub const FROG: char = '\u{1F438}';
/// The badges of a Note's settings (#160), as the phone's editor draws
/// them: `flag_outlined` for the Importance, `today_outlined`
/// for Show on the Agenda and `history_toggle_off` for Show ticks; for
/// a field of the New Tally page (#161) `functions` for its rule,
/// `straighten` for its unit and `track_changes` for its target; for the
/// New Session page the numbers for its count, `shuffle` for its rule and
/// `fitness_center` for a Session itself; and
/// `bar_chart` for a Tally and `edit_note` for a Note in the menu of
/// "+".
pub const IMPORTANCE: char = '\u{f07b}';
pub const ON_AGENDA: char = '\u{f44d}';
pub const SHOW_TICKS: char = '\u{e316}';
/// A Shopping List Line's reappear time, `autorenew` (#195).
pub const REAPPEAR: char = '\u{e0c1}';
pub const TALLY_RULE: char = '\u{e2cd}';
pub const TALLY_UNIT: char = '\u{e60e}';
pub const TALLY_TARGET: char = '\u{e673}';
/// A Tally field hidden (#190), `visibility_off_outlined`.
pub const TALLY_HIDDEN: char = '\u{f4a0}';
/// A Tally's bar length (#264), `stacked_bar_chart`.
pub const TALLY_BAR: char = '\u{e5f6}';
/// Whether a Tally counts in sets (#264), `filter_3_outlined`.
pub const TALLY_SETS: char = '\u{f060}';
/// A Tally's Check field (#264), a checked box, as [`CHECKED`].
pub const TALLY_CHECK: char = CHECKED;
pub const SESSION_COUNT: char = '\u{f04b5}';
pub const SESSION_RULE: char = '\u{e5a1}';
pub const SESSION: char = '\u{e28d}';
/// A Login (obf-1195), `account_circle_outlined`.
pub const LOGIN: char = '\u{ee35}';
/// An Account (obf-1245), `account_balance_wallet_outlined`, as the phone marks
/// it.
pub const ACCOUNT: char = '\u{ee33}';
/// A Login's password shown and covered again (obf-1195),
/// `visibility_outlined` and `visibility_off_outlined`.
pub const SHOW_SECRET: char = '\u{f4a1}';
pub const HIDE_SECRET: char = TALLY_HIDDEN;
/// The password generator beside a Login's password (obf-1195),
/// `casino_outlined`.
pub const GENERATE_PASSWORD: char = '\u{ef32}';
/// A Session's weekdays' own counts (#191), `date_range_outlined`.
pub const SESSION_WEEKDAYS: char = '\u{efa5}';
pub const TALLY: char = '\u{e0cc}';
pub const NEW_NOTE: char = '\u{f04f6}';
/// The badges' own icons and their values' (#192): `category_outlined`
/// for the kind; `priority_high`, `horizontal_rule` and `low_priority` for
/// important, normal and unimportant; `toggle_on` and `toggle_off` for an
/// on-or-off setting; `numbers` for a Shopping List's count on the
/// Agenda, its Lines `format_list_bulleted` ([`FORMAT_BULLETS`]);
/// `add_circle_outline` and `vertical_align_top` for a Tally field's Sum
/// and Max; `alt_route` for a Session's rule, its Random `shuffle`
/// ([`SESSION_RULE`]), its Rolling `format_list_numbered`
/// ([`FORMAT_NUMBERS`]) and its Least `equalizer_outlined`; and `folder_outlined`
/// for Area and Topic ([`NO_AREA_ICON`]).
pub const KIND: char = '\u{ef37}';
pub const IMPORTANCE_HIGH: char = '\u{e4ec}';
pub const IMPORTANCE_NORMAL: char = '\u{e31f}';
pub const IMPORTANCE_LOW: char = '\u{e3bd}';
pub const TOGGLE_ON: char = '\u{e66c}';
pub const TOGGLE_OFF: char = '\u{e66b}';
pub const COUNT: char = '\u{f04b5}';
pub const TALLY_SUM: char = '\u{e050}';
pub const TALLY_MAX: char = '\u{e69d}';
pub const SESSION_RULE_BADGE: char = '\u{e080}';
pub const SESSION_LEAST: char = '\u{f024}';
/// A folded description of a Note of a kind (#188), `expand_more`, and
/// one unfolded, `expand_less`.
pub const EXPAND_MORE: char = '\u{e246}';
/// `arrow_drop_down`, the ▾ after a badge's value in words whose click
/// picks among values, such as the kind (#310): Flutter's codepoint, as
/// the bundled font has it, not the older font's `e5c5`, which here is
/// `smart_toy` (obf-1116).
pub const ARROW_DROP_DOWN: char = '\u{e098}';
/// The kinds of an Attachment (#267), as on the phone: a PDF, a text
/// document, a table, plain text or Markdown, any other file.
pub const FILE_PDF: char = '\u{f2a4}';
pub const FILE_DOCUMENT: char = '\u{efae}';
pub const FILE_TABLE: char = '\u{f0d6}';
pub const FILE_TEXT: char = '\u{ee93}';
pub const FILE_OTHER: char = '\u{f12d}';
/// `attach_file`: "Attach a file…".
pub const ATTACH_FILE: char = '\u{e0b1}';
/// `shield_outlined`: Hidden from AI (#267).
pub const HIDDEN_FROM_AI: char = '\u{f379}';
/// The Ask panel's model badge, `psychology`, the brain the help Notes'
/// Area wears too (obf-1346).
pub const ASK_MODEL: char = '\u{e4ef}';
/// `star`: Favourites in the sidebar and a starred card (obf-1208).
pub const STAR: char = '\u{e5f9}';
/// `tag`: the sidebar's Tags (#267).
pub const TAG: char = '\u{e640}';
pub const EXPAND_LESS: char = '\u{e245}';
/// The lesser actions of an Ask answer, as the phone draws them (#316,
/// obf-1103): `content_copy_outlined` Copy text, `note_add_outlined` Keep as
/// Note, `playlist_add` Add to Note…, and `save_outlined` Save
/// as Markdown…, the desktop's alone.
pub const COPY: char = '\u{ef7f}';
pub const NOTE_ADD: char = '\u{f22e}';
pub const ADD_TO_NOTE: char = '\u{e4d2}';
pub const SAVE_FILE: char = '\u{f334}';
/// `short_text` and `grid_on`: a table grid's switch to its lines and back,
/// as the phone's (obf-1111).
pub const SHOW_LINES: char = '\u{e59d}';
pub const SHOW_GRID: char = '\u{e2e9}';
/// `swap_horizontal_circle_outlined`: the find bar's replace row (obf-1180).
pub const FIND_REPLACE: char = '\u{f409}';
/// `toc`: the Outline of a Note's headings (obf-1180).
pub const OUTLINE: char = '\u{e669}';
/// `cleaning_services_outlined`: the place Grooming (obf-1209), as the
/// phone's row; `schedule`: its Later.
pub const GROOMING: char = '\u{ef56}';
/// The Dashboard (obf-1276): `widgets_outlined`.
pub const DASHBOARD: char = '\u{f4c7}';
/// The Dashboard's People: `people_outline`.
pub const PEOPLE: char = '\u{e488}';
/// The Dashboard's Finances: `account_balance_wallet_outlined`.
pub const WALLET: char = '\u{ee33}';
/// `credit_card`: Add card… on the Finances page and an Account's page
/// (obf-1379).
pub const CREDIT_CARD: char = '\u{e19f}';
/// The Finances page's Categories (obf-1283): `pie_chart_outline`.
pub const CATEGORY: char = '\u{e4c5}';
/// The Finances page's Payee rules (obf-1283): `storefront_outlined`.
pub const RULE: char = '\u{f3ef}';
/// The Dashboard's Imports: `file_download_outlined`.
pub const DOWNLOAD: char = '\u{f05b}';
/// The Dashboard's Ask: `question_answer_outlined`.
pub const QUESTION_ANSWER: char = '\u{f2dd}';
/// The Dashboard's Profile: `person_outline`.
pub const PERSON_OUTLINE: char = '\u{e497}';
/// The People page's New Person (obf-1280): `person_add_alt_1_outlined`.
pub const PERSON_ADD: char = '\u{f275}';
/// The People page's Import a vCard file (obf-1280):
/// `contact_page_outlined`.
pub const CONTACT_PAGE: char = '\u{ef7a}';
/// The People page's Join two Persons (obf-1281): `join_full_outlined`.
pub const JOIN: char = '\u{f061e}';
pub const LATER: char = '\u{e5cc}';
/// `swap_vertical_circle_outlined`: Grooming's Turn round on places of one name (obf-1221),
/// as the phone's.
pub const TURN_ROUND: char = '\u{f40b}';

/// How the phone draws each of the core's Area and Topic icons: the
/// codepoints of the Material icons named, as Flutter's `icons.dart`
/// has them (obf-1156).
pub fn area_icon(key: Option<&str>) -> Option<char> {
    Some(match key? {
        "home" => '\u{e318}',       // home
        "kitchen" => '\u{e35e}',    // kitchen
        "garden" => '\u{e6fb}',     // yard
        "kids" => '\u{e160}',       // child_care
        "pets" => '\u{e4a1}',       // pets
        "cleaning" => '\u{e167}',   // cleaning_services
        "laundry" => '\u{e398}',    // local_laundry_service
        "bed" => '\u{e0d7}',        // bed
        "repairs" => '\u{e116}',    // build
        "plants" => '\u{e393}',     // local_florist
        "family" => '\u{e257}',     // family_restroom
        "work" => '\u{e6f2}',       // work
        "school" => '\u{e559}',     // school
        "computer" => '\u{e185}',   // computer
        "meetings" => '\u{e2ee}',   // groups
        "mail" => '\u{e3c3}',       // mail
        "book" => '\u{e3dd}',       // menu_book
        "science" => '\u{e55a}',    // science
        "idea" => '\u{e37b}',       // lightbulb
        "code" => '\u{e176}',       // code
        "health" => '\u{e25b}',     // favorite
        "sport" => '\u{e28d}',      // fitness_center
        "doctor" => '\u{e396}',     // local_hospital
        "medication" => '\u{e3d9}', // medication
        "food" => '\u{e532}',       // restaurant
        "running" => '\u{e1dc}',    // directions_run
        "cycling" => '\u{e1d2}',    // directions_bike
        "relax" => '\u{e5d8}',      // spa
        "music" => '\u{e415}',      // music_note
        "photo" => '\u{e4b6}',      // photo_camera
        "movie" => '\u{e40d}',      // movie
        "games" => '\u{e5e8}',      // sports_esports
        "art" => '\u{e46b}',        // palette
        "crafts" => '\u{e113}',     // brush
        "hiking" => '\u{e313}',     // hiking
        "football" => '\u{e5f2}',   // sports_soccer
        "car" => '\u{e1d7}',        // directions_car
        "travel" => '\u{e297}',     // flight
        "bus" => '\u{e1d5}',        // directions_bus
        "train" => '\u{e675}',      // train
        "boat" => '\u{e1d3}',       // directions_boat
        "beach" => '\u{e0d6}',      // beach_access
        "map" => '\u{e3c8}',        // map
        "hotel" => '\u{e322}',      // hotel
        "shopping" => '\u{e59c}',   // shopping_cart
        "money" => '\u{e553}',      // savings
        "gift" => '\u{e13e}',       // card_giftcard
        "phone" => '\u{e5c6}',      // smartphone
        "key" => '\u{e6c7}',        // vpn_key
        "bank" => '\u{e040}',       // account_balance
        "receipt" => '\u{e50c}',    // receipt
        "document" => '\u{e1bf}',   // description
        "star" => '\u{e5f9}',       // star
        // `psychology`, the phone's brain for the help Notes' Area (#180).
        "brain" => '\u{e4ef}',  // psychology
        "flag" => '\u{e28e}',   // flag
        "event" => '\u{e23e}',  // event
        "party" => '\u{e149}',  // celebration
        "coffee" => '\u{e38d}', // local_cafe
        "bolt" => '\u{e0ee}',   // bolt
        "sun" => '\u{e6d9}',    // wb_sunny
        _ => return None,
    })
}

/// The fonts: egui's own, the symbol fonts as the text's fallbacks right
/// after egui's text font, Hack last for box drawing, and the icon font
/// in a family of its own.
pub fn fonts() -> egui::FontDefinitions {
    let mut fonts = egui::FontDefinitions::default();
    for (name, bytes) in [
        (SYMBOL_FONTS[0], NOTO_MATH),
        (SYMBOL_FONTS[1], NOTO_SYMBOLS_2),
    ] {
        fonts.font_data.insert(
            name.into(),
            std::sync::Arc::new(egui::FontData::from_static(bytes)),
        );
    }
    for family in [FontFamily::Proportional, FontFamily::Monospace] {
        let chain = fonts.families.entry(family).or_default();
        // After Ubuntu Light, the proportional text font and the
        // monospace one's own fallback, before the emoji fonts.
        let at = chain
            .iter()
            .position(|f| f == "Ubuntu-Light")
            .map_or(chain.len(), |i| i.saturating_add(1));
        chain.splice(at..at, SYMBOL_FONTS.iter().map(|f| f.to_string()));
    }
    // Hack, already bundled as the monospace font, last: box drawing,
    // which neither the text font nor the symbol fonts have.
    if let Some(chain) = fonts.families.get_mut(&FontFamily::Proportional) {
        chain.push("Hack".into());
    }
    fonts.font_data.insert(
        "material-icons".into(),
        std::sync::Arc::new(egui::FontData::from_static(MATERIAL_ICONS)),
    );
    fonts.families.insert(
        FontFamily::Name(FAMILY.into()),
        vec!["material-icons".into()],
    );
    fonts
}

/// Paints `icon` centred in `rect`: a Material icon, nothing before the
/// fonts are bound (the very first pass), or one of the text's fonts,
/// as the frog, when it lies outside the Private Use Area.
pub fn paint(painter: &Painter, rect: Rect, icon: char, color: Color32) {
    // The Private Use Areas, the second one's for Material's newer
    // icons, such as `content_paste_go_outlined`.
    let private =
        ('\u{e000}'..='\u{f8ff}').contains(&icon) || ('\u{f0000}'..='\u{ffffd}').contains(&icon);
    if !private {
        let size = rect.height() * 0.9;
        painter.text(
            rect.center(),
            Align2::CENTER_CENTER,
            icon,
            FontId::proportional(size),
            color,
        );
        return;
    }
    let bound = painter
        .ctx()
        .fonts(|f| f.families().contains(&FontFamily::Name(FAMILY.into())));
    if bound {
        painter.text(
            rect.center(),
            Align2::CENTER_CENTER,
            icon,
            FontId::new(rect.height(), FontFamily::Name(FAMILY.into())),
            color,
        );
    }
}

/// Takes a square of `size` in `ui` and paints `icon` in it.
pub fn show(ui: &mut Ui, icon: char, size: f32, color: Color32) {
    let (rect, _) = ui.allocate_exact_size(egui::vec2(size, size), egui::Sense::hover());
    paint(ui.painter(), rect, icon, color);
}

#[cfg(test)]
mod tests;
