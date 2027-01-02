//! Alt and a letter for every button (obf-1303, UI laws "Desktop ▸
//! Menu bar and keys"): each button the shared helpers draw names itself
//! here as it is drawn; the next frame gives each button of the screen
//! on top (the dialog on top, else the window) a letter of its own, the
//! one [`EN`] or [`DE`] fixes for its words first, else the first of its
//! words still free, else any still free. While Alt alone is held, a
//! button's letter is underlined in its words, or stands as a small
//! badge on a button that shows only an icon; Alt and the letter press
//! it, as a click by the keyboard does. AltGr, which arrives as Ctrl+Alt
//! on a German keyboard, types its character; while a text field has
//! the keyboard the letters rest.

use std::collections::{HashMap, HashSet};

use egui::accesskit;
use egui::{Align2, Color32, Context, FontId, Id, Key, Modifiers, Rect, Response, Stroke, Ui};

use crate::l10n::L10n;
use crate::pictograms::{self, Symbol};

/// The letters fixed for the words of the English buttons, by their
/// string's key: one letter per key, the same on every screen, no two
/// keys that show together sharing one.
pub const EN: &[(&str, char)] = &[
    ("cancel", 'C'),
    ("close", 'L'),
    ("save", 'S'),
    ("create", 'R'),
    ("delete", 'D'),
    ("remove", 'M'),
    ("restore", 'R'),
    ("notNow", 'N'),
    ("yes", 'Y'),
    ("no", 'N'),
    ("report", 'P'),
    ("add", 'A'),
    ("skip", 'K'),
    ("statementImport", 'I'),
    ("leaveDiscard", 'D'),
    ("leaveKeepEditing", 'K'),
    ("share", 'H'),
    ("rename", 'N'),
    ("trashThem", 'T'),
    ("moveToUnsorted", 'U'),
    ("deskTrashDeleteForGood", 'D'),
    ("edit", 'E'),
    ("undo", 'O'),
    ("historyTitle", 'Y'),
    ("folderPick", 'F'),
    ("packTickAll", 'T'),
    ("packUntickAll", 'U'),
    ("deskSelectAllCards", 'A'),
    ("stopSelecting", 'S'),
    ("fileInto", 'F'),
    ("mergeInto", 'G'),
    ("moveToTrash", 'V'),
];

/// The letters fixed for the words of the German buttons, by their
/// string's key, as [`EN`].
pub const DE: &[(&str, char)] = &[
    ("cancel", 'A'),
    ("close", 'C'),
    ("save", 'S'),
    ("create", 'N'),
    ("delete", 'L'),
    ("remove", 'E'),
    ("restore", 'W'),
    ("notNow", 'J'),
    ("yes", 'J'),
    ("no", 'N'),
    ("report", 'M'),
    ("add", 'H'),
    ("skip", 'U'),
    ("statementImport", 'I'),
    ("leaveDiscard", 'V'),
    ("leaveKeepEditing", 'W'),
    ("share", 'T'),
    ("rename", 'U'),
    ("trashThem", 'P'),
    ("moveToUnsorted", 'U'),
    ("deskTrashDeleteForGood", 'E'),
    ("edit", 'B'),
    ("undo", 'R'),
    ("historyTitle", 'V'),
    ("folderPick", 'O'),
    ("packTickAll", 'W'),
    ("packUntickAll", 'B'),
    ("deskSelectAllCards", 'U'),
    ("stopSelecting", 'B'),
    ("fileInto", 'G'),
    ("mergeInto", 'Z'),
    ("moveToTrash", 'P'),
];

/// A button drawn in this frame.
#[derive(Clone, Debug)]
struct Drawn {
    id: Id,
    words: String,
    /// Whether it is on the screen on top, shown, and can be pressed.
    open: bool,
}

/// What the buttons of the frames hold.
#[derive(Clone, Default)]
struct Keys {
    frame: u64,
    locale: &'static str,
    /// The table of the locale: the words of its keys and their letters.
    table: HashMap<&'static str, char>,
    /// This frame's buttons, in the order they were drawn.
    now: Vec<Drawn>,
    /// The letters of the last frame's buttons, by their id.
    letters: HashMap<Id, char>,
    /// Whether a widget had the keyboard as the frame began.
    focused: bool,
}

/// Where a window's buttons are kept: each window of the app its own.
fn keys_id(ctx: &Context) -> Id {
    Id::unique("alt keys").with(ctx.viewport_id())
}

fn load(ctx: &Context) -> Keys {
    let id = keys_id(ctx);
    ctx.data(|d| d.get_temp::<Keys>(id)).unwrap_or_default()
}

fn keep(ctx: &Context, keys: Keys) {
    let id = keys_id(ctx);
    ctx.data_mut(|d| d.insert_temp(id, keys));
}

/// Whether the letters show and work: Alt alone (Shift aside) held, and
/// no text field has the keyboard.
pub fn held(ctx: &Context) -> bool {
    let modifiers = ctx.input(|i| i.modifiers);
    modifiers.alt
        && !modifiers.ctrl
        && !modifiers.command
        && !modifiers.mac_cmd
        && !ctx.text_edit_focused()
}

/// The table of `t`'s language: [`DE`] for German, else [`EN`], as the
/// words its keys say and their letters.
fn table(t: &L10n) -> HashMap<&'static str, char> {
    let table = if t.locale() == "de" { DE } else { EN };
    table
        .iter()
        .filter_map(|(key, letter)| Some((t.raw_by_name(key)?, *letter)))
        .collect()
}

/// The letter fixed for `words` in `t`'s language, where [`EN`] or [`DE`]
/// has one.
pub fn fixed(t: &L10n, words: &str) -> Option<char> {
    table(t).get(words).copied()
}

/// The letters of `buttons`, in the order they were drawn: each its
/// fixed one where free, then, for words the table does not name, the
/// first of its words still free, then any still free; none once all
/// 26 are given.
fn letters(table: &HashMap<&'static str, char>, buttons: &[Drawn]) -> HashMap<Id, char> {
    let mut given: HashMap<Id, char> = HashMap::new();
    let mut taken: HashSet<char> = HashSet::new();
    let open: Vec<&Drawn> = buttons.iter().filter(|b| b.open).collect();
    for button in &open {
        if let Some(letter) = table.get(button.words.as_str())
            && !given.contains_key(&button.id)
            && taken.insert(*letter)
        {
            given.insert(button.id, *letter);
        }
    }
    for button in &open {
        if given.contains_key(&button.id) {
            continue;
        }
        let own = button
            .words
            .chars()
            .map(|c| c.to_ascii_uppercase())
            .filter(char::is_ascii_uppercase);
        let any = 'A'..='Z';
        if let Some(letter) = own.chain(any).find(|c| !taken.contains(c)) {
            taken.insert(letter);
            given.insert(button.id, letter);
        }
    }
    given
}

/// The key of `letter`.
fn key_of(letter: char) -> Option<Key> {
    Key::from_name(&letter.to_string())
}

/// Starts a frame (or a pass of it again): gives the buttons of the last
/// frame their letters in `t`'s language and presses the one whose
/// letter is pressed with Alt.
pub fn begin(ctx: &Context, t: &L10n) {
    let mut keys = load(ctx);
    let frame = ctx.cumulative_frame_nr();
    if keys.locale != t.locale() {
        keys.table = table(t);
    }
    if keys.frame != frame || keys.locale != t.locale() {
        let drawn = std::mem::take(&mut keys.now);
        keys.letters = letters(&keys.table, &drawn);
        keys.frame = frame;
        keys.locale = t.locale();
        keys.focused = ctx.memory(|m| m.focused()).is_some();
    } else {
        // A pass run again: the frame's buttons name themselves anew.
        keys.now.clear();
    }
    if held(ctx) {
        let pressed = keys.letters.iter().find_map(|(id, letter)| {
            let key = key_of(*letter)?;
            ctx.input_mut(|i| i.consume_key(Modifiers::ALT, key))
                .then_some(*id)
        });
        if let Some(id) = pressed {
            // A click by the keyboard, as a screen reader's.
            let click = accesskit::ActionRequest {
                action: accesskit::Action::Click,
                target_tree: accesskit::TreeId::ROOT,
                target_node: id.accesskit_id(),
                data: None,
            };
            ctx.input_mut(|i| i.events.push(egui::Event::AccessKitActionRequest(click)));
        }
    }
    keep(ctx, keys);
}

/// Whether no widget had the keyboard as this frame began, so that
/// Enter is the dialog's main action (obf-1303); false where the frame
/// was not begun here.
pub fn nothing_focused(ctx: &Context) -> bool {
    let keys = load(ctx);
    keys.frame == ctx.cumulative_frame_nr() && !keys.focused
}

/// Names the button `resp` of `words` drawn in `ui`; its letter while
/// it shows, for it to underline or to show as a [`badge`]. In a window
/// whose frame [`begin`] did not start, nothing.
pub fn name(ui: &Ui, resp: &Response, words: &str) -> Option<char> {
    let ctx = ui.ctx();
    let open = crate::theme::on_top(ui)
        && resp.enabled()
        && ui.is_visible()
        && ui.is_rect_visible(resp.rect);
    let id = keys_id(ctx);
    let frame = ctx.cumulative_frame_nr();
    let letter = ctx.data_mut(|d| {
        let keys = d.get_temp_mut_or_default::<Keys>(id);
        if keys.frame != frame {
            return None;
        }
        keys.now.push(Drawn {
            id: resp.id,
            words: words.to_string(),
            open,
        });
        keys.letters.get(&resp.id).copied()
    });
    letter.filter(|_| open && held(ctx))
}

/// The words and letters of the buttons the screen on top shows, in the
/// order they were drawn: what Alt and a letter press there.
pub fn shown(ctx: &Context) -> Vec<(String, char)> {
    let keys = load(ctx);
    keys.now
        .iter()
        .filter(|b| b.open)
        .filter_map(|b| Some((b.words.clone(), *keys.letters.get(&b.id)?)))
        .collect()
}

/// Where in `words` `letter` stands, as a character index: its first
/// place, either case.
pub fn place(words: &str, letter: char) -> Option<usize> {
    words.chars().position(|c| c.to_ascii_uppercase() == letter)
}

/// Underlines `letter` in `galley` drawn at `at`, in `colour`, where its
/// words hold it; a button whose words lack it gets the badge instead.
pub fn underline(
    ui: &Ui,
    (at, galley): (egui::Pos2, &egui::Galley),
    letter: char,
    colour: Color32,
) {
    let Some(index) = place(galley.text(), letter) else {
        badge(ui, Rect::from_min_size(at, galley.size()), letter);
        return;
    };
    let from = galley.pos_from_cursor(egui::text::CCursor::new(index));
    let to = galley.pos_from_cursor(egui::text::CCursor::new(index.saturating_add(1)));
    let y = at.y + from.bottom() - 1.0;
    ui.painter().hline(
        (at.x + from.left())..=(at.x + to.left()),
        y,
        Stroke::new(1.0, colour),
    );
}

/// `letter` as a small badge at the top right of `rect`, over what lies
/// there.
pub fn badge(ui: &Ui, rect: Rect, letter: char) {
    let painter = ui.ctx().layer_painter(egui::LayerId::new(
        egui::Order::Tooltip,
        Id::unique("alt key badges"),
    ));
    let side = 14.0;
    let centre = egui::pos2(rect.right() - side / 4.0, rect.top() + side / 4.0);
    let back = Rect::from_center_size(centre, egui::vec2(side, side));
    let visuals = ui.visuals();
    painter.rect_filled(back, 3.0, visuals.text_color());
    painter.text(
        back.center(),
        Align2::CENTER_CENTER,
        letter,
        FontId::proportional(10.0),
        visuals.panel_fill,
    );
}

/// A button of egui's of `words` strong in `colour`, with its letter,
/// as [`button`].
pub fn strong_button(
    ui: &mut Ui,
    icon: impl Into<Symbol>,
    words: impl AsRef<str>,
    colour: Color32,
) -> Response {
    let words = words.as_ref();
    if pictograms::on(ui.ctx()) {
        return pictograms::button(ui, icon, words, colour);
    }
    let resp = ui.button(egui::RichText::new(words).strong().color(colour));
    mark(ui, &resp, words, colour);
    resp
}

/// A button of egui's of `words` in `colour`, with its letter: its words
/// laid out as egui's button would, the letter underlined while it
/// shows.
pub fn button(
    ui: &mut Ui,
    icon: impl Into<Symbol>,
    words: impl AsRef<str>,
    colour: Color32,
) -> Response {
    let words = words.as_ref();
    if pictograms::on(ui.ctx()) {
        return pictograms::button(ui, icon, words, colour);
    }
    let resp = ui.button(egui::RichText::new(words).color(colour));
    mark(ui, &resp, words, colour);
    resp
}

/// Names `resp`, a button of egui's showing `words` in `colour` centred
/// as egui centres them, and underlines its letter while it shows.
pub fn mark(ui: &Ui, resp: &Response, words: &str, colour: Color32) {
    let font = egui::TextStyle::Button.resolve(ui.style());
    mark_in(ui, resp, words, (font, colour));
}

/// As [`mark`], for words in `font` other than the buttons' own.
pub fn mark_in(ui: &Ui, resp: &Response, words: &str, (font, colour): (FontId, Color32)) {
    let inner = resp.rect.shrink2(ui.spacing().button_padding);
    // Its words stand where the layout of `ui` aligns them along a row,
    // as egui places them in a button wider than they are.
    let along = ui.layout().align2().x();
    let align = Align2([along, egui::Align::Center]);
    mark_within(ui, resp, words, (font, colour), (inner, align));
}

/// As [`mark`], for a button egui centres its words in: one added with
/// `add_sized`.
pub fn mark_centred(ui: &Ui, resp: &Response, words: &str, colour: Color32) {
    let font = egui::TextStyle::Button.resolve(ui.style());
    let inner = resp.rect.shrink2(ui.spacing().button_padding);
    mark_within(
        ui,
        resp,
        words,
        (font, colour),
        (inner, Align2::CENTER_CENTER),
    );
}

/// Names `resp`, a link of egui's showing `words` in `colour`, and
/// underlines its letter while it shows, under the link's own line.
pub fn mark_link(ui: &Ui, resp: &Response, words: &str, colour: Color32) {
    let font = egui::TextStyle::Body.resolve(ui.style());
    let inner = resp.rect;
    mark_within(
        ui,
        resp,
        words,
        (font, colour),
        (inner, Align2::LEFT_CENTER),
    );
}

/// As [`mark`], for a button whose words stand from `left` on, after an
/// icon of its own.
pub fn mark_after(ui: &Ui, resp: &Response, words: &str, colour: Color32, left: f32) {
    let font = egui::TextStyle::Button.resolve(ui.style());
    let mut inner = resp.rect.shrink2(ui.spacing().button_padding);
    inner.min.x = left;
    mark_within(
        ui,
        resp,
        words,
        (font, colour),
        (inner, Align2::LEFT_CENTER),
    );
}

/// As [`mark`], for a button as wide as its row whose words stand at its
/// left, as in a list.
pub fn mark_left(ui: &Ui, resp: &Response, words: &str, colour: Color32) {
    let font = egui::TextStyle::Button.resolve(ui.style());
    let inner = resp.rect.shrink2(ui.spacing().button_padding);
    mark_within(
        ui,
        resp,
        words,
        (font, colour),
        (inner, Align2::LEFT_CENTER),
    );
}

/// Names `resp`, a radio button of egui's showing `words` in `colour`
/// after its circle, and underlines its letter while it shows.
pub fn mark_radio(ui: &Ui, resp: &Response, words: &str, colour: Color32) {
    let font = egui::TextStyle::Body.resolve(ui.style());
    let spacing = ui.spacing();
    let mut inner = resp.rect;
    inner.min.x += spacing.icon_width + spacing.icon_spacing;
    mark_within(
        ui,
        resp,
        words,
        (font, colour),
        (inner, Align2::LEFT_CENTER),
    );
}

/// Underlines the letter of `resp` in `words` laid out in `inner` as
/// `align` places them, where it shows.
fn mark_within(
    ui: &Ui,
    resp: &Response,
    words: &str,
    (font, colour): (FontId, Color32),
    (inner, align): (Rect, Align2),
) {
    let Some(letter) = name(ui, resp, words) else {
        return;
    };
    let galley = ui.painter().layout_no_wrap(words.to_string(), font, colour);
    let at = align.align_size_within_rect(galley.size(), inner).min;
    underline(ui, (at, &galley), letter, colour);
}

/// `button`, a button of egui's showing `words` in `colour`, added to
/// `ui` with its letter, as [`mark`].
pub fn add(
    ui: &mut Ui,
    button: egui::Button<'_>,
    icon: impl Into<Symbol>,
    words: &str,
    colour: Color32,
) -> Response {
    if pictograms::on(ui.ctx()) {
        return pictograms::button(ui, icon, words, colour);
    }
    let resp = ui.add(button);
    mark(ui, &resp, words, colour);
    resp
}

/// As [`add`], the button pressable only while `enabled`.
pub fn add_enabled(
    ui: &mut Ui,
    enabled: bool,
    button: egui::Button<'_>,
    icon: impl Into<Symbol>,
    words: &str,
    colour: Color32,
) -> Response {
    if pictograms::on(ui.ctx()) {
        let draw = |ui: &mut Ui| pictograms::button(ui, icon, words, colour);
        return ui.add_enabled_ui(enabled, draw).inner;
    }
    let resp = ui.add_enabled(enabled, button);
    mark(ui, &resp, words, colour);
    resp
}

/// A radio button of egui's, `on` or not, of `words` in `colour`, with
/// its letter, as [`mark_radio`].
pub fn radio(ui: &mut Ui, on: bool, words: impl AsRef<str>, colour: Color32) -> Response {
    let words = words.as_ref();
    let resp = ui.radio(on, egui::RichText::new(words).color(colour));
    mark_radio(ui, &resp, words, colour);
    resp
}

/// A radio button of egui's setting `current` to `value`, of `words` in
/// `colour`, with its letter, as [`mark_radio`].
pub fn radio_value<V: PartialEq>(
    ui: &mut Ui,
    current: &mut V,
    value: V,
    words: impl AsRef<str>,
    colour: Color32,
) -> Response {
    let words = words.as_ref();
    let resp = ui.radio_value(current, value, egui::RichText::new(words).color(colour));
    mark_radio(ui, &resp, words, colour);
    resp
}

/// Names `resp`, a button of `words` that shows only an icon or a
/// picture, and shows its letter as a [`badge`] on it while it shows.
pub fn badged(ui: &Ui, resp: &Response, words: &str) {
    if let Some(letter) = name(ui, resp, words) {
        badge(ui, resp.rect, letter);
    }
}
