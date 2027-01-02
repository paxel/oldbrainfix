//! Pictograms (obf-1422): while this Device has them on, every action,
//! a button, a menu entry or a tab, shows a large symbol with its words
//! small under it, as the phone does. The buttons the screens use ask
//! [`on`] and draw [`button`] instead of their usual look.

use egui::containers::menu::{MenuButton, SubMenuButton, is_in_menu};
use egui::{Color32, Context, Id, Rect, Response, RichText, Role, Sense, Ui, Vec2, WidgetInfo};

use crate::{alt_keys, icons};

/// How large a symbol is, and its words.
const SYMBOL: f32 = 32.0;
const WORDS: f32 = 11.5;

/// How wide the words grow before they wrap.
const WIDEST: f32 = 112.0;
/// From how many letters a word is measured for it.
const LONG_WORD: usize = 12;

/// How many rows of words a button without a frame shows.
const BARE_ROWS: usize = 3;

/// The room between the symbol and its words.
const GAP: f32 = 2.0;

fn id() -> Id {
    Id::unique("pictograms")
}

/// Shows every action as a pictogram from now on, or not.
pub fn set(ctx: &Context, on: bool) {
    ctx.data_mut(|d| d.insert_temp(id(), on));
}

/// Whether actions show as pictograms.
pub fn on(ctx: &Context) -> bool {
    ctx.data(|d| d.get_temp(id())).unwrap_or(false)
}

/// The symbol of an action and how its button stands.
#[derive(Debug, Clone)]
pub struct Symbol {
    icon: char,
    chosen: bool,
    frame: bool,
    keys: Option<String>,
    tint: Option<Color32>,
    said: Option<String>,
}

impl From<char> for Symbol {
    fn from(icon: char) -> Self {
        Self {
            icon,
            chosen: false,
            frame: true,
            keys: None,
            tint: None,
            said: None,
        }
    }
}

impl Symbol {
    /// On the selection's ground while `chosen`: one value of several.
    pub fn chosen(icon: char, chosen: bool) -> Self {
        Self {
            chosen,
            ..icon.into()
        }
    }

    /// Without a button's fill and outline.
    pub fn bare(icon: char) -> Self {
        Self {
            frame: false,
            ..icon.into()
        }
    }

    /// With the keys that do the same under its words.
    pub fn keys(self, keys: Option<String>) -> Self {
        Self { keys, ..self }
    }

    /// Called `said` by a screen reader and in its tooltip, where its
    /// words leave out what it is of.
    pub fn said(self, said: &str) -> Self {
        Self {
            said: Some(said.to_string()),
            ..self
        }
    }

    /// The symbol alone in `tint`, where there is one.
    pub fn tint(self, tint: Option<Color32>) -> Self {
        Self { tint, ..self }
    }
}

/// The symbol over its words, laid out: how large both are with their
/// padding, and how to paint them.
pub struct Laid {
    pub size: Vec2,
    galley: std::sync::Arc<egui::Galley>,
    side: f32,
    colour: Color32,
}

/// The room around a pictogram.
const PAD: Vec2 = Vec2::new(6.0, 4.0);

/// Lays out `words`, and the `keys` under them, in `colour`, or in the
/// weak text colour while `ui` is disabled, wrapped at `widest`.
fn lay(
    ui: &Ui,
    words: &str,
    keys: Option<&str>,
    (colour, widest, rows): (Color32, f32, usize),
) -> Laid {
    let factor = crate::theme::text_factor(ui.ctx());
    let side = SYMBOL * factor;
    let colour = if ui.is_enabled() {
        colour
    } else {
        ui.visuals().weak_text_color()
    };
    let text = match keys {
        Some(keys) => format!("{words}\n{keys}"),
        None => words.to_string(),
    };
    let font = egui::FontId::proportional(WORDS * factor);
    let mut job = egui::text::LayoutJob::simple(text, font, colour, widest);
    job.halign = egui::Align::Center;
    job.wrap.max_rows = rows;
    let galley = ui.painter().layout_job(job);
    let inner = egui::vec2(side.max(galley.size().x), side + GAP + galley.size().y);
    Laid {
        size: inner + PAD * 2.0,
        galley,
        side,
        colour,
    }
}

/// The widest `words` grow before they wrap, at the text's size: a long
/// word stays whole up to twice the usual width.
fn widest(ui: &Ui, words: &str) -> f32 {
    let factor = crate::theme::text_factor(ui.ctx());
    let usual = WIDEST * factor;
    let font = egui::FontId::proportional(WORDS * factor);
    let long = |word: &str| {
        let word = word.to_string();
        let galley = ui
            .painter()
            .layout_no_wrap(word, font.clone(), Color32::BLACK);
        galley.size().x.ceil() + 1.0
    };
    words
        .split_whitespace()
        .filter(|word| word.chars().count() > LONG_WORD)
        .map(long)
        .fold(usual, f32::max)
        .min(usual * 2.0)
}

/// How a row of buttons wraps: each in the middle of its row, or with
/// Pictograms on, which are of different heights, all from its top.
pub fn wrapping(ui: &Ui) -> egui::Layout {
    let align = if on(ui.ctx()) {
        egui::Align::TOP
    } else {
        egui::Align::Center
    };
    egui::Layout::left_to_right(align).with_main_wrap(true)
}

/// Lays `add` out in a row that wraps, its buttons as [`wrapping`] says.
pub fn wrapped<R>(ui: &mut Ui, add: impl FnOnce(&mut Ui) -> R) -> egui::InnerResponse<R> {
    if !on(ui.ctx()) {
        return ui.horizontal_wrapped(add);
    }
    let size = egui::vec2(
        ui.available_size_before_wrap().x,
        ui.spacing().interact_size.y,
    );
    ui.allocate_ui_with_layout(size, wrapping(ui), add)
}

/// A pictogram of `words` in `colour`, laid out for a caller that gives
/// it its place, in at most `width` where that is given.
pub fn laid(ui: &Ui, words: &str, colour: Color32, width: Option<f32>) -> Laid {
    let widest = width.map_or_else(|| widest(ui, words), |w| (w - PAD.x * 2.0).max(1.0));
    lay(ui, words, None, (colour, widest, usize::MAX))
}

/// As [`laid`], for an icon inside a field: none while it shows alone.
pub fn inside(ui: &Ui, words: &str) -> Option<Laid> {
    on(ui.ctx()).then(|| laid(ui, words, ui.visuals().text_color(), None))
}

impl Laid {
    /// Paints it in the middle of `rect`, its symbol `icon` in `tint` or
    /// the words' colour.
    pub fn paint(self, ui: &Ui, rect: Rect, icon: char, tint: Option<Color32>) {
        let top = rect.center().y - self.size.y / 2.0 + PAD.y;
        let middle = egui::pos2(rect.center().x, top + self.side / 2.0);
        let at = Rect::from_center_size(middle, Vec2::splat(self.side));
        let tint = tint.filter(|_| ui.is_enabled()).unwrap_or(self.colour);
        icons::paint(ui.painter(), at, icon, tint);
        let under = egui::pos2(rect.center().x, at.bottom() + GAP);
        ui.painter().galley(under, self.galley, self.colour);
    }
}

/// Draws the action `words` as its symbol with the words under it, in
/// `colour`; a button to a screen reader. In a menu or another column
/// that fills its width it does so too.
pub fn button(
    ui: &mut Ui,
    symbol: impl Into<Symbol>,
    words: impl AsRef<str>,
    colour: Color32,
) -> Response {
    let (symbol, words) = (symbol.into(), words.as_ref());
    // What only an icon shows elsewhere may be named after its Note: cut
    // after three rows, the whole name in its tooltip.
    let rows = if symbol.frame { usize::MAX } else { BARE_ROWS };
    let keys = symbol.keys.as_deref();
    let laid = lay(ui, words, keys, (colour, widest(ui, words), rows));
    let mut size = laid.size;
    if ui.layout().horizontal_justify() {
        size.x = size.x.max(ui.available_width());
    }
    let (rect, resp) = ui.allocate_exact_size(size, Sense::click());
    let words = symbol.said.as_deref().unwrap_or(words);
    resp.widget_info(|| {
        if symbol.chosen {
            WidgetInfo::selected(Role::Button, ui.is_enabled(), true, words)
        } else {
            WidgetInfo::labeled(Role::Button, ui.is_enabled(), words)
        }
    });
    if ui.is_rect_visible(rect) {
        let look = *ui.style().visuals.widgets.state(resp.widget_state());
        let painter = ui.painter();
        if symbol.chosen {
            let fill = ui.visuals().selection.bg_fill;
            painter.rect_filled(rect, look.corner_radius, fill);
        } else if symbol.frame || resp.hovered() {
            painter.rect_filled(rect, look.corner_radius, look.weak_bg_fill);
        }
        if symbol.frame || resp.has_focus() {
            let inside = egui::StrokeKind::Inside;
            painter.rect_stroke(rect, look.corner_radius, look.bg_stroke, inside);
        }
        laid.paint(ui, rect, symbol.icon, symbol.tint);
    }
    // Its Alt letter as a badge on the symbol (obf-1303).
    if let Some(letter) = alt_keys::name(ui, &resp, words) {
        alt_keys::badge(ui, rect, letter);
    }
    let resp = resp.on_hover_cursor(egui::CursorIcon::PointingHand);
    match &symbol.said {
        Some(said) => resp.on_hover_text(said),
        None => resp,
    }
}

/// How much of a row's width a button `words` at its end needs, `plain`
/// while it shows as its icon alone.
pub fn beside(ui: &Ui, words: &str, plain: f32) -> f32 {
    if !on(ui.ctx()) {
        return plain;
    }
    let colour = ui.visuals().text_color();
    let laid = lay(ui, words, None, (colour, widest(ui, words), BARE_ROWS));
    laid.size.x + ui.spacing().item_spacing.x
}

/// Gives the rows `ui` lays out from the bottom up a pictogram's height
/// with Pictograms on: such a row is as high as it starts, and what is
/// higher would lie over the row under it.
pub fn high_rows(ui: &mut Ui) {
    if on(ui.ctx()) {
        let colour = ui.visuals().text_color();
        let high = lay(ui, "", None, (colour, widest(ui, ""), 1)).size.y;
        ui.spacing_mut().interact_size.y = high;
    }
}

/// A button of a grid, `width` wide, with `shown` under `icon`, in the
/// accent and the outlined kind's frame; `said` to a screen reader.
pub fn tile(ui: &mut Ui, icon: char, (shown, said): (&str, &str), width: f32) -> Response {
    let accent = ui.visuals().hyperlink_color;
    // Room for two rows of words, so the tiles of a row stand level.
    let least = lay(ui, "\n", None, (accent, widest(ui, ""), 2)).size.y;
    let laid = laid(ui, shown, accent, Some(width));
    let size = egui::vec2(width, laid.size.y.max(least));
    let (rect, resp) = ui.allocate_exact_size(size, Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), said));
    if ui.is_rect_visible(rect) {
        let look = *ui.style().visuals.widgets.state(resp.widget_state());
        let inside = egui::StrokeKind::Inside;
        ui.painter()
            .rect(rect, 8.0, look.weak_bg_fill, look.bg_stroke, inside);
        laid.paint(ui, rect, icon, None);
    }
    alt_keys::badged(ui, &resp, said);
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// A button across the whole width, 32 high, `words` in its middle; with
/// Pictograms on `icon` over them.
pub fn wide(ui: &mut Ui, icon: char, words: &str, colour: Color32) -> Response {
    let width = ui.available_width();
    if on(ui.ctx()) {
        let across = egui::Layout::top_down_justified(egui::Align::Center);
        let draw = |ui: &mut Ui| button(ui, icon, words, colour);
        return ui
            .allocate_ui_with_layout(egui::vec2(width, 0.0), across, draw)
            .inner;
    }
    let shown = egui::Button::new(RichText::new(words).color(colour));
    let resp = ui.add_sized([width, 32.0], shown);
    alt_keys::mark_centred(ui, &resp, words, colour);
    resp
}

/// The `button` of a menu as it is, or with Pictograms on an empty one
/// with the room for `words` under a symbol, which [`over`] paints.
pub fn room<'a>(ui: &Ui, words: &str, button: egui::Button<'a>) -> egui::Button<'a> {
    if !on(ui.ctx()) {
        return button;
    }
    let size = laid(ui, words, ui.visuals().text_color(), None).size;
    egui::Button::new(egui::Atom::custom(
        egui::IdSalt::new("pictogram menu"),
        (size - ui.spacing().button_padding * 2.0).max(Vec2::ZERO),
    ))
}

/// Paints `words` under `icon` over a button [`room`] made, and names it
/// so to a screen reader.
pub fn over(ui: &Ui, resp: &Response, icon: char, (words, colour): (&str, Color32)) {
    if on(ui.ctx()) {
        resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), words));
        laid(ui, words, colour, None).paint(ui, resp.rect, icon, None);
    }
}

/// The button `words` that opens the menu `add`, a submenu where it
/// stands in a menu itself; its button comes back.
pub fn menu<R>(
    ui: &mut Ui,
    icon: char,
    words: &str,
    colour: Color32,
    add: impl FnOnce(&mut Ui) -> R,
) -> Response {
    if !on(ui.ctx()) {
        return ui
            .menu_button(RichText::new(words).color(colour), add)
            .response;
    }
    let shown = room(ui, words, egui::Button::new(""));
    let inside = is_in_menu(ui);
    let resp = if inside {
        SubMenuButton::from_button(shown).ui(ui, add).0
    } else {
        MenuButton::from_button(shown).ui(ui, add).0
    };
    over(ui, &resp, icon, (words, colour));
    if inside {
        let middle = egui::pos2(resp.rect.right() - 10.0, resp.rect.center().y);
        let arrow = Rect::from_center_size(middle, Vec2::splat(ui.spacing().icon_width));
        ui.painter().add(SubMenuButton::arrow_shape(arrow, colour));
    }
    resp
}

/// Lays out the entries `add` of a long menu: one under the other, with
/// Pictograms on beside each other in rows, so that they fit the screen.
pub fn rows<R>(ui: &mut Ui, add: impl FnOnce(&mut Ui) -> R) -> R {
    if !on(ui.ctx()) {
        return add(ui);
    }
    ui.set_max_width(widest(ui, "") * 4.0);
    ui.horizontal_wrapped(add).inner
}
