//! The building blocks of the design system the screens use (UI laws,
//! "Design system", obf-1081) beside those of [`crate::theme`]: the chip
//! and the text button with an icon. The filled buttons are
//! [`crate::theme::primary`], [`crate::theme::main_action`] and
//! [`crate::theme::destructive`]; every other button egui draws wears the
//! outlined one's tonal fill and outline, but Cancel and Close in a
//! dialog's action row, which are [`row_button`]s, and the
//! [`framed_icon_button`] takes that frame for an icon alone.

use egui::{Color32, CornerRadius, Id, Response, Role, Sense, Ui, WidgetInfo};

use crate::icons;
use crate::pictograms;
use crate::theme;

/// How high a chip is outside a list's band, before the text size: the
/// phone's 32; in the band it takes the band's row.
pub const CHIP_HEIGHT: f32 = 32.0;

/// The room left and right of a chip's words.
const CHIP_PAD: f32 = 12.0;

/// The room between a chip's words and its ✕.
const CHIP_GAP: f32 = 6.0;

/// How strongly a picked chip is tinted with the accent, and one under
/// the pointer.
const PICKED_TINT: f32 = 0.3;
const PICKED_HOVER_TINT: f32 = 0.45;

/// A chip (UI laws, "Chips", obf-1081): a short word in a full pill, its
/// ends round at half its height, a 1 px outline and, while picked, a
/// fill tinted with the accent; its words in the button's text style.
/// Self-painted, so its words read in every state.
#[derive(Debug, Clone, Copy)]
pub struct Chip<'a> {
    words: &'a str,
    /// Whether it is picked, for a chip that is picked or not; `None`
    /// for one that acts, such as a tag's.
    on: Option<bool>,
    typ: Role,
    said: Option<&'a str>,
    closes: bool,
    height: Option<f32>,
}

impl<'a> Chip<'a> {
    /// A chip of `words` that acts when clicked, a button to a screen
    /// reader.
    pub fn new(words: &'a str) -> Self {
        Self {
            words,
            on: None,
            typ: Role::Button,
            said: None,
            closes: false,
            height: None,
        }
    }

    /// A chip that is picked or not, picked while `on`, as a screen
    /// reader hears it too.
    pub fn on(self, on: bool) -> Self {
        Self {
            on: Some(on),
            ..self
        }
    }

    /// A radio button to a screen reader: one of a choice chip row.
    pub fn radio(self) -> Self {
        Self {
            typ: Role::RadioButton,
            ..self
        }
    }

    /// Heard as `said` by a screen reader instead of its words.
    pub fn said(self, said: &'a str) -> Self {
        Self {
            said: Some(said),
            ..self
        }
    }

    /// With ✕ after its words: a filter chip whose click takes it out.
    pub fn closing(self) -> Self {
        Self {
            closes: true,
            ..self
        }
    }

    /// `height` high, as a band's row is, instead of [`CHIP_HEIGHT`].
    pub fn height(self, height: f32) -> Self {
        Self {
            height: Some(height),
            ..self
        }
    }

    fn font(ui: &Ui) -> egui::FontId {
        egui::TextStyle::Button.resolve(ui.style())
    }

    fn tall(&self, ui: &Ui) -> f32 {
        self.height
            .unwrap_or_else(|| CHIP_HEIGHT * theme::text_factor(ui.ctx()))
    }

    /// How wide the chip is drawn in `ui`.
    pub fn width(&self, ui: &Ui) -> f32 {
        let font = Self::font(ui);
        let cross = if self.closes {
            CHIP_GAP + font.size
        } else {
            0.0
        };
        let colour = ui.visuals().text_color();
        let words = ui
            .painter()
            .layout_no_wrap(self.words.to_string(), font, colour);
        CHIP_PAD + words.size().x + cross + CHIP_PAD
    }

    /// Draws the chip; a click on it in its response.
    pub fn show(self, ui: &mut Ui) -> Response {
        let tones = theme::tones(ui.visuals());
        let text = ui.visuals().text_color();
        let font = Self::font(ui);
        let size = egui::vec2(self.width(ui), self.tall(ui));
        let (rect, resp) = ui.allocate_exact_size(size, Sense::click());
        let said = self.said.unwrap_or(self.words);
        let enabled = ui.is_enabled();
        resp.widget_info(|| match self.on {
            Some(on) => WidgetInfo::selected(self.typ, enabled, on, said),
            None => WidgetInfo::labeled(self.typ, enabled, said),
        });
        let on = self.on.unwrap_or(false);
        if ui.is_rect_visible(rect) {
            let radius = CornerRadius::from(rect.height() / 2.0);
            let fill = match (on, resp.hovered()) {
                (true, false) => tones.accent.gamma_multiply(PICKED_TINT),
                (true, true) => tones.accent.gamma_multiply(PICKED_HOVER_TINT),
                (false, true) => ui.visuals().widgets.hovered.weak_bg_fill,
                (false, false) => Color32::TRANSPARENT,
            };
            let outline = if on {
                tones.accent
            } else {
                ui.visuals().weak_text_color()
            };
            let painter = ui.painter();
            painter.rect(
                rect,
                radius,
                fill,
                egui::Stroke::new(1.0, outline),
                egui::StrokeKind::Inside,
            );
            let cross = font.size;
            let galley = painter.layout_no_wrap(self.words.to_string(), font, text);
            let at = egui::pos2(
                rect.left() + CHIP_PAD,
                rect.center().y - galley.size().y / 2.0,
            );
            // Its Alt letter (obf-1303).
            if let Some(letter) = crate::alt_keys::name(ui, &resp, self.words) {
                crate::alt_keys::underline(ui, (at, &galley), letter, text);
            }
            painter.galley(at, galley, text);
            if self.closes {
                let x = egui::Rect::from_center_size(
                    egui::pos2(rect.right() - CHIP_PAD - cross / 2.0, rect.center().y),
                    egui::vec2(cross, cross),
                );
                icons::paint(painter, x, icons::CLOSE, text);
            }
            if resp.has_focus() {
                let ring = ui.visuals().widgets.active.bg_stroke;
                let around = rect.expand(2.0);
                let round = CornerRadius::from(around.height() / 2.0);
                painter.rect_stroke(around, round, ring, egui::StrokeKind::Outside);
            }
        }
        resp.on_hover_cursor(egui::CursorIcon::PointingHand)
    }
}

/// A chip of `words`, picked while `on`: [`Chip`] as most rows want it.
pub fn chip(ui: &mut Ui, on: bool, words: &str) -> Response {
    Chip::new(words).on(on).show(ui)
}

/// How strongly the ground under a text button is tinted with the
/// accent while the pointer is on it.
const TEXT_BUTTON_TINT: f32 = 0.15;

/// A lesser action inside a card or a row (UI laws, "Buttons",
/// obf-1081): `icon` and `words`, both in the accent's text colour,
/// without a frame, a rounded tint of the accent under the pointer and
/// the ring while it has the keyboard; greyed while `ui` is disabled.
pub fn text_button(ui: &mut Ui, icon: char, words: &str) -> Response {
    plain_button(ui, (icon, true), words)
}

/// A dialog's heading (UI laws, "Text sizes", obf-1125): `words` 18
/// strong, in the strong text colour; the one style every dialog's
/// heading has.
pub fn dialog_title(ui: &mut Ui, words: &str) -> Response {
    ui.label(egui::RichText::new(words).size(DIALOG_TITLE).strong())
}

/// The size of a dialog's heading.
pub const DIALOG_TITLE: f32 = 18.0;

/// Cancel or Close in a dialog's action row (UI laws, "Buttons",
/// obf-1102): a [`text_button`] without its `icon`, the one place it goes
/// without one, as the row shows these are its buttons; Pictograms show
/// it too (obf-1422).
pub fn row_button(ui: &mut Ui, icon: char, words: &str) -> Response {
    plain_button(ui, (icon, false), words)
}

/// A [`text_button`], with `icon` before its words where it is shown.
fn plain_button(ui: &mut Ui, icon: (char, bool), words: &str) -> Response {
    let (placed, resp) = lay(ui, icon, words, Placing::Laid(Sense::click()));
    placed.answer(ui, &resp);
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// How strongly the ground under a chosen tab is tinted with the accent,
/// as the phone's tabs are.
const TAB_TINT: f32 = 0.12;

/// A tab of a row of tabs (obf-1286, obf-1300), `width` wide, as the
/// phone's: `icon` over `words`, both in the accent's text colour, the
/// words cut short with "…" where the tab is narrow; on the accent's tint
/// while `chosen`, a tint under the pointer and the ring while it has
/// the keyboard. A screen reader hears its whole words.
pub fn tab_button(ui: &mut Ui, icon: char, words: &str, chosen: bool, width: f32) -> Response {
    let colour = ui.visuals().hyperlink_color;
    let (placed, resp) = stacked(ui, (icon, words), colour, width);
    placed.tint(ui, &resp, chosen);
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// The filled button at the end of a row of [`tab_button`]s (obf-1300),
/// `width` wide: `icon` over `words` on the accent, as a dialog's main
/// action, so it does not read as a tab; lighter under the pointer, the
/// ring while it has the keyboard.
pub fn filled_tab_button(ui: &mut Ui, icon: char, words: &str, width: f32) -> Response {
    let tones = theme::button_tones(ui.visuals().dark_mode, theme::ButtonKind::Primary);
    let (placed, resp) = stacked(ui, (icon, words), tones.text, width);
    let radius = CornerRadius::same(theme::BUTTON_RADIUS);
    let fill = if resp.is_pointer_button_down_on() || resp.has_focus() {
        tones.pressed
    } else if resp.hovered() {
        tones.hovered
    } else {
        tones.idle
    };
    let mut ground = vec![egui::Shape::rect_filled(placed.rect, radius, fill)];
    if resp.has_focus() {
        let ring = egui::Stroke::new(2.0, tones.ring);
        ground.push(egui::Shape::rect_stroke(
            placed.rect,
            radius,
            ring,
            egui::StrokeKind::Inside,
        ));
    }
    placed.painter.set(placed.ground, egui::Shape::Vec(ground));
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// How far a stacked button's icon and its words lie apart.
const STACK_GAP: f32 = 2.0;

/// Lays out and draws `icon` over `words` in `colour`, centred in a
/// button `width` wide, the words cut short where they do not fit; room
/// kept under them for the ground.
fn stacked(
    ui: &mut Ui,
    (icon, words): (char, &str),
    colour: Color32,
    width: f32,
) -> (UnderClick, Response) {
    if pictograms::on(ui.ctx()) {
        let laid = pictograms::laid(ui, words, colour, Some(width));
        let ground = ui.painter().add(egui::Shape::Noop);
        let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, laid.size.y), Sense::click());
        resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), words));
        laid.paint(ui, rect, icon, None);
        crate::alt_keys::badged(ui, &resp, words);
        let painter = ui.painter().clone();
        let under = UnderClick {
            rect,
            ground,
            painter,
        };
        return (under, resp);
    }
    let font = egui::TextStyle::Button.resolve(ui.style());
    let pad = ui.spacing().button_padding;
    let glyph = font.size * 1.5;
    let mut job = egui::text::LayoutJob::simple_singleline(words.to_string(), font, colour);
    job.wrap = egui::text::TextWrapping::truncate_at_width((width - pad.x * 2.0).max(0.0));
    let galley = ui.painter().layout_job(job);
    let height = pad.y * 2.0 + glyph + STACK_GAP + galley.size().y;
    let ground = ui.painter().add(egui::Shape::Noop);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(width, height), Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), words));
    if ui.is_rect_visible(rect) {
        let painter = ui.painter();
        let at = egui::Rect::from_center_size(
            egui::pos2(rect.center().x, rect.top() + pad.y + glyph / 2.0),
            egui::vec2(glyph, glyph),
        );
        icons::paint(painter, at, icon, colour);
        let left = rect.center().x - galley.size().x / 2.0;
        let top = at.bottom() + STACK_GAP;
        // Its Alt letter (obf-1303).
        if let Some(letter) = crate::alt_keys::name(ui, &resp, words) {
            crate::alt_keys::underline(ui, (egui::pos2(left, top), &galley), letter, colour);
        }
        painter.galley(egui::pos2(left, top), galley, colour);
    }
    let painter = ui.painter().clone();
    (
        UnderClick {
            rect,
            ground,
            painter,
        },
        resp,
    )
}

/// A [`text_button`] drawn under a click laid over it afterwards, as a
/// card's fold whose click the card's own would cover (obf-1110): its
/// icon and words now, without taking a click; its tint and ring once
/// [`UnderClick::answer`] has the click's response.
pub fn text_button_under(ui: &mut Ui, icon: char, words: &str) -> UnderClick {
    lay(ui, (icon, true), words, Placing::Laid(Sense::hover())).0
}

/// Where a text button lies and the room kept under its words for its
/// tint and ring.
#[derive(Clone)]
pub struct UnderClick {
    pub rect: egui::Rect,
    ground: egui::layers::ShapeIdx,
    /// The painter it was drawn with: its layer and clip.
    painter: egui::Painter,
}

impl UnderClick {
    /// Tints the ground under the pointer and rings it while `resp` has
    /// the keyboard.
    pub fn answer(&self, ui: &Ui, resp: &Response) {
        self.tint(ui, resp, false);
    }

    /// As [`UnderClick::answer`], the ground on the accent's tint while
    /// `chosen` too.
    fn tint(&self, ui: &Ui, resp: &Response, chosen: bool) {
        let radius = CornerRadius::same(theme::BUTTON_RADIUS);
        let mut ground = Vec::new();
        if chosen {
            let tint = theme::tones(ui.visuals()).accent.gamma_multiply(TAB_TINT);
            ground.push(egui::Shape::rect_filled(self.rect, radius, tint));
        }
        if resp.hovered() {
            let tint = theme::tones(ui.visuals())
                .accent
                .gamma_multiply(TEXT_BUTTON_TINT);
            ground.push(egui::Shape::rect_filled(self.rect, radius, tint));
        }
        if resp.has_focus() {
            let ring = ui.visuals().widgets.active.bg_stroke;
            ground.push(egui::Shape::rect_stroke(
                self.rect,
                radius,
                ring,
                egui::StrokeKind::Inside,
            ));
        }
        self.painter.set(self.ground, egui::Shape::Vec(ground));
    }
}

/// A [`text_button`] at `rect`, which [`text_button_size`] measured,
/// clicked by `id`: for a place a layout does not reach, as a table
/// grid's switch to its lines (obf-1111).
pub fn text_button_at(
    ui: &mut Ui,
    (rect, id): (egui::Rect, Id),
    icon: char,
    words: &str,
) -> Response {
    let (placed, resp) = lay(ui, (icon, true), words, Placing::At(rect, id));
    placed.answer(ui, &resp);
    resp.on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// An icon-only button in the outlined button's frame (UI laws,
/// "Buttons", obf-1112), as the count stepper's − and +: a square as
/// high as a button with words, `icon` in its middle in the text's
/// colour, the tonal fill and the outline of its state, the ring while
/// it has the keyboard; `label` to a screen reader and in its tooltip.
pub fn framed_icon_button(ui: &mut Ui, icon: char, label: &str) -> Response {
    if pictograms::on(ui.ctx()) {
        let text = ui.visuals().text_color();
        return pictograms::button(ui, icon, label, text);
    }
    let glyph = egui::TextStyle::Button.resolve(ui.style()).size * 1.25;
    let side = glyph + ui.spacing().button_padding.y * 2.0;
    let side = side.max(ui.spacing().interact_size.y);
    let (rect, resp) = ui.allocate_exact_size(egui::vec2(side, side), Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), label));
    if ui.is_rect_visible(rect) {
        // The frame egui's button paints, for this state.
        let look = *ui.style().visuals.widgets.state(resp.widget_state());
        let frame = rect.expand(look.expansion);
        let painter = ui.painter();
        painter.rect(
            frame,
            look.corner_radius,
            look.weak_bg_fill,
            look.bg_stroke,
            egui::StrokeKind::Inside,
        );
        let at = egui::Rect::from_center_size(rect.center(), egui::vec2(glyph, glyph));
        let colour = if ui.is_enabled() {
            ui.visuals().text_color()
        } else {
            ui.visuals().weak_text_color()
        };
        icons::paint(painter, at, icon, colour);
    }
    // Its Alt letter as a badge on the icon (obf-1303).
    if let Some(letter) = crate::alt_keys::name(ui, &resp, label) {
        crate::alt_keys::badge(ui, rect, letter);
    }
    resp.on_hover_text(label)
        .on_hover_cursor(egui::CursorIcon::PointingHand)
}

/// How much room the [`text_button`] of `words` takes.
pub fn text_button_size(ui: &Ui, words: &str) -> egui::Vec2 {
    measure(ui, true, words).size
}

/// Where a text button goes: laid out with its own sense, or at a
/// place, clicked by an id.
enum Placing {
    Laid(Sense),
    At(egui::Rect, Id),
}

/// A text button's words laid out, its room and the parts of it.
struct Measured {
    galley: std::sync::Arc<egui::Galley>,
    colour: Color32,
    size: egui::Vec2,
    glyph: f32,
    before: f32,
}

/// Lays out a text button's words, with room for an icon where it has
/// one.
fn measure(ui: &Ui, icon: bool, words: &str) -> Measured {
    let font = egui::TextStyle::Button.resolve(ui.style());
    let colour = if ui.is_enabled() {
        ui.visuals().hyperlink_color
    } else {
        ui.visuals().weak_text_color()
    };
    let galley = ui
        .painter()
        .layout_no_wrap(words.to_string(), font.clone(), colour);
    let pad = ui.spacing().button_padding;
    let gap = ui.spacing().icon_spacing;
    let glyph = font.size * 1.25;
    let before = if icon { glyph + gap } else { 0.0 };
    let inner = egui::vec2(before + galley.size().x, glyph.max(galley.size().y));
    let size = (inner + pad * 2.0).max(egui::vec2(0.0, ui.spacing().interact_size.y));
    let size = if pictograms::on(ui.ctx()) {
        pictograms::laid(ui, words, colour, None).size
    } else {
        size
    };
    Measured {
        galley,
        colour,
        size,
        glyph,
        before,
    }
}

/// Lays out and draws a text button's icon and words, placed as `placing`
/// says.
fn lay(
    ui: &mut Ui,
    (icon, shown): (char, bool),
    words: &str,
    placing: Placing,
) -> (UnderClick, Response) {
    let large = pictograms::on(ui.ctx());
    let Measured {
        galley,
        colour,
        size,
        glyph,
        before,
    } = measure(ui, shown, words);
    let ground = ui.painter().add(egui::Shape::Noop);
    let (rect, resp) = match placing {
        Placing::Laid(sense) => ui.allocate_exact_size(size, sense),
        Placing::At(rect, id) => (rect, ui.interact(rect, id, Sense::click())),
    };
    if resp.sense.senses_click() {
        resp.widget_info(|| WidgetInfo::labeled(Role::Button, ui.is_enabled(), words));
    }
    if large {
        pictograms::laid(ui, words, colour, None).paint(ui, rect, icon, None);
        // Its Alt letter as a badge on the symbol (obf-1303).
        if resp.sense.senses_click() {
            crate::alt_keys::badged(ui, &resp, words);
        }
    } else if ui.is_rect_visible(rect) {
        let painter = ui.painter();
        let pad = ui.spacing().button_padding;
        let at = egui::Rect::from_min_size(
            egui::pos2(rect.left() + pad.x, rect.center().y - glyph / 2.0),
            egui::vec2(glyph, glyph),
        );
        if shown {
            icons::paint(painter, at, icon, colour);
        }
        let left = at.left() + before;
        let top = rect.center().y - galley.size().y / 2.0;
        // Its Alt letter (obf-1303).
        if resp.sense.senses_click()
            && let Some(letter) = crate::alt_keys::name(ui, &resp, words)
        {
            crate::alt_keys::underline(ui, (egui::pos2(left, top), &galley), letter, colour);
        }
        painter.galley(egui::pos2(left, top), galley, colour);
    }
    let painter = ui.painter().clone();
    (
        UnderClick {
            rect,
            ground,
            painter,
        },
        resp,
    )
}

/// The room between two headed groups of fields in a dialog's one card
/// (UI laws, "Cards", obf-1118).
pub const GROUP_GAP: f32 = 24.0;

/// Puts [`GROUP_GAP`] before the next group of a card, the room egui
/// puts between two items in it counted in.
pub fn group_gap(ui: &mut Ui) {
    ui.add_space((GROUP_GAP - ui.spacing().item_spacing.y).max(0.0));
}

/// The local setting that holds "Show button taps" off (obf-1143),
/// "true" then, under the phone's key; nothing kept is on, the default.
pub const TAP_MARKS_OFF: &str = "tapMarksOff";

/// How long a click's mark shows (obf-1143), in seconds.
pub const TAP_MARK_SHOWS: f64 = 0.9;

/// How high a click's mark is (obf-1143), as the phone's: 56.
pub const TAP_MARK_SIZE: f32 = 56.0;

/// The green of a click's mark (obf-1143), the phone's
/// `Colors.green.shade600`.
pub const TAP_MARK_GREEN: Color32 = Color32::from_rgb(0x43, 0xA0, 0x47);

/// How long an action a click started runs before its end shows a
/// second mark (obf-1204), in seconds: half a second.
pub const SLOW_ACTION: f64 = 0.5;

/// How often a mark is drawn anew while it shows: about 30 a second.
const TAP_MARK_FRAME: f32 = 1.0 / 30.0;

/// One mark showing: where its click was, when it was born, in egui
/// time, and whether it is green; a red one says a slow action failed
/// (obf-1204).
#[derive(Debug, Clone, Copy)]
struct TapMark {
    at: egui::Pos2,
    born: f64,
    went: bool,
}

/// The marks still showing in one viewport.
#[derive(Debug, Clone, Default)]
struct TapMarks(Vec<TapMark>);

/// The key of the marks of the viewport `ctx` draws.
fn tap_marks_key(ctx: &egui::Context) -> Id {
    Id::unique(("tap marks", ctx.viewport_id()))
}

/// Whether clicks show their mark (obf-1143), for every
/// viewport: the window keeps it as this Device's setting says.
pub fn set_tap_marks_on(ctx: &egui::Context, on: bool) {
    ctx.data_mut(|d| d.insert_temp(Id::unique("tap marks off"), !on));
}

/// Whether a click of a widget of `role` does something and shows the
/// mark (obf-1204): a button of any kind, a card and a row included, a
/// menu's entry, a chip, a switch, a box, a choice, a link and a picture
/// that opens; not the text of a field or a label, which a click only
/// puts the cursor in or selects.
fn marked(role: Role) -> bool {
    matches!(
        role,
        Role::Button
            | Role::DefaultButton
            | Role::CheckBox
            | Role::Switch
            | Role::RadioButton
            | Role::ComboBox
            | Role::MenuItem
            | Role::MenuItemCheckBox
            | Role::MenuItemRadio
            | Role::Tab
            | Role::DisclosureTriangle
            | Role::Link
            | Role::Image
    )
}

/// The id of the Note dialog's layer, which lies over the window as a
/// menu does but is a dialog (obf-1143).
pub const NOTE_DIALOG: &str = "note dialog";

/// Where the pointer clicked in this pass of `ctx`'s viewport, if it did
/// (obf-1204): where a slow action it started shows its second mark.
pub fn click_now(ctx: &egui::Context) -> Option<egui::Pos2> {
    ctx.input(|i| i.pointer.any_click().then(|| i.pointer.interact_pos()))
        .flatten()
}

/// The actions a click started that run on beside the window, each
/// under its key `K`, where its click was and when (obf-1204). One that
/// ends more than [`SLOW_ACTION`] after its click shows a second mark
/// there once [`SlowActions::show`] runs: green when it went, red when
/// it failed. One started by the keyboard, a dropped file or another
/// window has no click and shows none.
#[derive(Debug, Clone)]
pub struct SlowActions<K> {
    waiting: Vec<(K, egui::Pos2, f64)>,
    ended: Vec<(egui::Pos2, bool)>,
}

impl<K> Default for SlowActions<K> {
    fn default() -> Self {
        SlowActions {
            waiting: Vec::new(),
            ended: Vec::new(),
        }
    }
}

impl<K: PartialEq> SlowActions<K> {
    /// Keeps `action` as started at `now` by the click at `click`, from
    /// [`click_now`]; without a click, nothing.
    pub fn started(&mut self, action: K, click: Option<egui::Pos2>, now: f64) {
        if let Some(at) = click {
            self.waiting.push((action, at, now));
        }
    }

    /// Ends the first `action` started, at `now`; `went` says whether it
    /// did what it was asked. Later than [`SLOW_ACTION`] after its
    /// click, its second mark waits for [`SlowActions::show`].
    pub fn ended(&mut self, action: &K, went: bool, now: f64) {
        if let Some(at) = self.waiting.iter().position(|(k, ..)| k == action) {
            let (_, click, began) = self.waiting.remove(at);
            if now - began > SLOW_ACTION {
                self.ended.push((click, went));
            }
        }
    }

    /// Ends the first `action` started without a mark: it was stopped,
    /// by Abort or Stop, whose own click was marked.
    pub fn forget(&mut self, action: &K) {
        if let Some(at) = self.waiting.iter().position(|(k, ..)| k == action) {
            self.waiting.remove(at);
        }
    }

    /// The actions waiting for their end, the first started first.
    pub fn waiting(&self) -> impl Iterator<Item = &K> {
        self.waiting.iter().map(|(k, ..)| k)
    }

    /// Hands the second marks of the actions ended to the marks of
    /// `ctx`'s viewport, born now; [`tap_marks`] draws them, or drops
    /// them while switched off.
    pub fn show(&mut self, ctx: &egui::Context) {
        if self.ended.is_empty() {
            return;
        }
        let key = tap_marks_key(ctx);
        let born = ctx.input(|i| i.time);
        let mut marks: TapMarks = ctx.data(|d| d.get_temp(key)).unwrap_or_default();
        marks.0.extend(
            self.ended
                .drain(..)
                .map(|(at, went)| TapMark { at, born, went }),
        );
        ctx.data_mut(|d| d.insert_temp(key, marks));
    }
}

/// Whether this Device's setting has the marks on (obf-1143).
pub fn tap_marks_on(store: &oldbrainfix_core::Store) -> bool {
    store.local_setting(TAP_MARKS_OFF).ok().flatten().as_deref() != Some("true")
}

/// Keeps `on` as this Device's setting (obf-1143), as the phone keeps it.
pub fn set_tap_marks_setting(
    store: &oldbrainfix_core::Store,
    on: bool,
) -> oldbrainfix_core::Result<()> {
    if on {
        store.remove_local_setting(TAP_MARKS_OFF)
    } else {
        store.set_local_setting(TAP_MARKS_OFF, "true")
    }
}

/// The green "!" that says a click did something (obf-1143,
/// obf-1204), as cat(a)log's paw and the phone's mark: for each click
/// with the pointer in this pass of `ui`'s viewport on a button of any
/// kind, a card, a row, a menu's entry, a chip, a switch, a box or a
/// choice, a mark 56 high above the pointer, growing and fading out over
/// 0.9 s, silent, over every dialog and menu; the second marks of slow
/// actions [`SlowActions::show`] handed over, green or red, the same
/// way. None for a click into a field or a text, on a greyed widget, nor
/// for a drag or a screen reader's or the keyboard's click; nothing
/// while switched off. Called once a viewport's widgets are all drawn.
/// The desktop reads no "remove animations" setting, so it always grows
/// and fades.
pub fn tap_marks(ui: &Ui) {
    let ctx = ui.ctx();
    let key = tap_marks_key(ctx);
    let now = ctx.input(|i| i.time);
    let mut marks: TapMarks = ctx.data(|d| d.get_temp(key)).unwrap_or_default();
    marks.0.retain(|m| now - m.born < TAP_MARK_SHOWS);
    let off = ctx
        .data(|d| d.get_temp::<bool>(Id::unique("tap marks off")))
        .unwrap_or(false);
    if off {
        marks.0.clear();
    } else if let Some(at) = click_now(ctx) {
        // A greyed widget takes no click and says none.
        let clicked = ctx.output(|o| {
            o.events.iter().any(|e| match e {
                egui::output::OutputEvent::Clicked(info) => marked(info.role),
                _ => false,
            })
        });
        if clicked {
            marks.0.push(TapMark {
                at,
                born: now,
                went: true,
            });
        }
    }
    if !marks.0.is_empty() {
        let screen = ctx.content_rect();
        let painter = ctx.layer_painter(egui::LayerId::new(
            egui::Order::Tooltip,
            Id::unique("tap marks"),
        ));
        let failed = ui.visuals().error_fg_color;
        for &TapMark { at, born, went } in &marks.0 {
            let t = (((now - born) / TAP_MARK_SHOWS) as f32).clamp(0.0, 1.0);
            // Growing as Flutter's easeOut, fading as its easeIn.
            let grow = 1.0 - (1.0 - t).powi(3);
            let size = TAP_MARK_SIZE * (0.6 + 0.8 * grow);
            let alpha = 1.0 - t * t;
            // Above the pointer, as the phone's above the finger, kept
            // inside the window.
            let half = TAP_MARK_SIZE * 0.7;
            let centre = egui::pos2(
                at.x.clamp(screen.left() + half, screen.right() - half),
                (at.y - TAP_MARK_SIZE * 1.1).max(screen.top() + half),
            );
            // Material's priority_high, the phone's glyph.
            let rect = egui::Rect::from_center_size(centre, egui::vec2(size, size));
            icons::paint(
                &painter,
                rect,
                icons::IMPORTANCE_HIGH,
                if went { TAP_MARK_GREEN } else { failed }.gamma_multiply(alpha),
            );
        }
        // A frame from now: egui takes a frame's time off what is asked,
        // and less than that is at once, which would keep a window that
        // draws slowly drawing without a pause.
        let frame = ctx.input(|i| i.predicted_dt);
        ctx.request_repaint_after_secs(TAP_MARK_FRAME + frame);
    }
    ctx.data_mut(|d| d.insert_temp(key, marks));
}
