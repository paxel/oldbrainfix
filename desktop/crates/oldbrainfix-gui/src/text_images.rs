//! The images of a formatted text on the desktop (obf-1183, ADR 0060):
//! the Note's photos placed in its text, each a line
//! `![alt](photo:<hash>)`, drawn as a block of its own between two lines,
//! as wide as the column or narrower when the photo has fewer pixels,
//! never wider than they are, and no higher than [`HIGHEST`]. Only a
//! photo of the Note or Section whose text it is shows: one it does not
//! have, or whose bytes are not on this computer yet, is a placeholder
//! with the image's words, or "Photo not here yet" without any. A placed
//! photo keeps its Photo Text, shown dimmed under it where the text
//! reads, and its viewer: a click opens it full screen.
//!
//! Where the Note is edited, a ⋮ at an image's top right corner offers
//! Open, Remove from the text (the photo stays the Note's, beside the
//! text again), Move up and Move down, each an edit of the text by the
//! core and a step of the Note's Undo. In the editor's field the image's
//! line stays as written, editable, and the picture is drawn in room
//! made under it ([`make_room`], [`over_field`]). The format bar's Image
//! button places one of the photos beside the text at the cursor, or a
//! picture file added as a photo ([`entries`]).
//!
//! The pictures come from the window's photo cache, decoded once, and
//! only once their place comes into sight.

use std::collections::HashMap;

use egui::widgets::text_edit::TextEditOutput;
use egui::{Id, Popup, Rect, RichText, Role, Sense, Ui, Vec2, WidgetInfo};
use oldbrainfix_core::Store;
use oldbrainfix_core::markdown::image::{self, Image};
use oldbrainfix_core::markdown::{self, Change};

use crate::icons;
use crate::l10n::L10n;
use crate::media_view::PhotoCache;
use crate::text_marks_view::{self, SourceLine};

/// The highest an image is drawn, so a photo of extreme proportions
/// cannot stretch a text endlessly; one higher is drawn narrower.
pub const HIGHEST: f32 = 800.0;

/// How high the placeholder of an image is.
const PLACEHOLDER: f32 = 44.0;

/// The room between an image and its line in the editor's field, and
/// between it and the line after it.
pub const GAP: f32 = 6.0;

/// How large an image's ⋮ is, and how far from its corner.
const MENU: f32 = 24.0;
const MENU_INSET: f32 = 4.0;

/// The photos of the Note or Section whose formatted text is drawn, for
/// its images: the window's photo cache and the store they are read
/// from, and the photos it has, by hash.
pub struct TextPhotos<'a> {
    pub t: L10n,
    pub cache: &'a mut PhotoCache,
    pub store: &'a Store,
    pub photos: &'a [String],
}

/// The size in pixels of each photo a text places, by hash; `None` for
/// one shown as a placeholder.
pub type Sizes = HashMap<String, Option<[u32; 2]>>;

impl TextPhotos<'_> {
    /// The size in pixels of the photo `image` places, while it is one
    /// of these photos and its bytes are here; read once, never for a
    /// photo of another Note (ADR 0060).
    pub fn pixels(&mut self, image: &Image) -> Option<[u32; 2]> {
        if !image.shows(self.photos) {
            return None;
        }
        self.cache
            .size(self.store, &image.photo)
            .filter(|[w, h]| *w > 0 && *h > 0)
    }

    /// [`TextPhotos::pixels`] of every image of `text`.
    pub fn sizes(&mut self, text: &str) -> Sizes {
        let mut sizes = Sizes::new();
        for image in image::all(text) {
            if !sizes.contains_key(&image.photo) {
                let pixels = self.pixels(&image);
                sizes.insert(image.photo.clone(), pixels);
            }
        }
        sizes
    }
}

/// An image of a text as it is drawn: where its line begins in the text,
/// in bytes, the photo it places, what a screen reader calls it, where it
/// lies, whether it shows its photo (a placeholder does not open), and
/// whether there is a block of the text above it and below it to move
/// past.
#[derive(Debug, Clone, PartialEq)]
pub struct ImageSpot {
    pub at: usize,
    pub photo: String,
    pub label: String,
    pub rect: Rect,
    pub opens: bool,
    pub moves: (bool, bool),
}

/// What was asked of an image drawn: a click on it, or a pick in its ⋮.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ImageAct {
    /// Its photo full screen.
    Open,
    /// Its line out of the text, the photo staying the Note's.
    Remove,
    /// Past the block above or below it.
    Up,
    Down,
}

/// What a pick in the format bar's Image menu asks for.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ImagePick {
    /// The photo of this hash, at the cursor.
    Photo(String),
    /// A picture file picked, added as the Note's photo, at the cursor.
    Add,
}

/// The size an image of a photo `pixels` large is drawn at with `room`
/// across, `per_point` pixels to a point: as wide as the room or as its
/// own pixels, whichever is less, in its own proportions and no higher
/// than [`HIGHEST`]; `None` for a placeholder.
pub fn shown_size(pixels: Option<[u32; 2]>, room: f32, per_point: f32) -> Option<Vec2> {
    let [w, h] = pixels?;
    let (w, h) = (w as f32, h as f32);
    let own = w / per_point.max(0.1);
    let mut width = own.min(room.max(1.0));
    let mut height = width * h / w;
    if height > HIGHEST {
        height = HIGHEST;
        width = height * w / h;
    }
    Some(Vec2::new(width, height))
}

/// How high the block of an image of a photo `pixels` large is with
/// `room` across: its picture's height, or its placeholder's.
pub fn height(pixels: Option<[u32; 2]>, room: f32, per_point: f32) -> f32 {
    shown_size(pixels, room, per_point).map_or(PLACEHOLDER, |s| s.y)
}

/// What a screen reader calls the picture of `image`: its words, or
/// "Photo" without any.
fn label(t: &L10n, image: &Image) -> String {
    match image.alt.trim() {
        "" => t.photo().to_string(),
        alt => alt.to_string(),
    }
}

/// What the placeholder of `image` says: its words, or "Photo not here
/// yet" without any.
fn missing(t: &L10n, image: &Image) -> String {
    match image.alt.trim() {
        "" => t.desk_image_missing().to_string(),
        alt => alt.to_string(),
    }
}

/// Draws `image` of a text `len` bytes long where the layout goes, as a
/// block of its own: its picture, or its placeholder, and its photo's
/// Photo Text under it. Gives where it lies, for [`clicks`].
pub fn block(ui: &mut Ui, image: &Image, len: usize, photos: &mut TextPhotos<'_>) -> ImageSpot {
    let t = photos.t;
    let room = ui.available_width();
    let per_point = ui.ctx().pixels_per_point();
    let pixels = photos.pixels(image);
    let (rect, opens) = match shown_size(pixels, room, per_point) {
        Some(size) => {
            let (rect, _) = ui.allocate_exact_size(size, Sense::hover());
            paint(ui, photos, &image.photo, rect);
            (rect, true)
        }
        None => {
            let (rect, resp) = ui.allocate_exact_size(Vec2::new(room, PLACEHOLDER), Sense::hover());
            let said = missing(&t, image);
            resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, &said));
            paint_placeholder(ui, &said, rect);
            (rect, false)
        }
    };
    ImageSpot {
        at: image.start,
        photo: image.photo.clone(),
        label: label(&t, image),
        rect,
        opens,
        moves: (image.start > 0, image.end < len),
    }
}

/// Paints the photo `hash` at `rect`, decoded once it comes into sight.
fn paint(ui: &Ui, photos: &mut TextPhotos<'_>, hash: &str, rect: Rect) {
    if !ui.is_rect_visible(rect) {
        return;
    }
    match photos.cache.get(ui, photos.store, hash) {
        Some(texture) => {
            egui::Image::new(&texture)
                .corner_radius(6.0)
                .paint_at(ui, rect);
        }
        None => {
            let fill = ui.visuals().code.bg_color;
            ui.painter().rect_filled(rect, 6.0, fill);
        }
    }
}

/// Paints a placeholder saying `said` at `rect`: a frame on the tint of
/// code with the photo's icon and the words, dimmed.
fn paint_placeholder(ui: &Ui, said: &str, rect: Rect) {
    if !ui.is_rect_visible(rect) {
        return;
    }
    let weak = ui.visuals().weak_text_color();
    let painter = ui.painter().with_clip_rect(rect.intersect(ui.clip_rect()));
    painter.rect_filled(rect, 6.0, ui.visuals().code.bg_color);
    let icon = Rect::from_min_size(
        egui::pos2(rect.left() + 10.0, rect.center().y - 10.0),
        Vec2::splat(20.0),
    );
    icons::paint(&painter, icon, icons::PHOTO, weak);
    let font = egui::TextStyle::Body.resolve(ui.style());
    painter.text(
        egui::pos2(icon.right() + 8.0, rect.center().y),
        egui::Align2::LEFT_CENTER,
        said,
        font,
        weak,
    );
}

/// Where the ⋮ of an image lying at `rect` goes: at its top right corner,
/// inside it.
fn corner(rect: Rect) -> Rect {
    Rect::from_min_size(
        egui::pos2(rect.right() - MENU - MENU_INSET, rect.top() + MENU_INSET),
        Vec2::splat(MENU),
    )
}

/// The id of the menu of the image at `at` among the images of `of`.
fn menu_id(of: Id, at: usize) -> Id {
    of.with(("image menu", at))
}

/// Takes the clicks on the images `spots` of a text drawn, after the
/// text and over whatever lies over it, as a card does (`of` the root of
/// their ids): a click on a picture opens it full screen; with `edits`
/// the ⋮ at its top right corner offers Open, Remove from the text, Move
/// up and Move down. What was asked, of which image.
pub fn clicks(
    ui: &mut Ui,
    t: &L10n,
    of: Id,
    spots: &[ImageSpot],
    edits: bool,
) -> Option<(ImageSpot, ImageAct)> {
    let mut asked = None;
    for spot in spots {
        if spot.opens {
            let resp = ui.interact(spot.rect, of.with(("image", spot.at)), Sense::click());
            resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, &spot.label));
            if resp.on_hover_cursor(egui::CursorIcon::ZoomIn).clicked() {
                asked = Some((spot.clone(), ImageAct::Open));
            }
        }
        if edits && let Some(act) = menu(ui, t, menu_id(of, spot.at), spot) {
            asked = Some((spot.clone(), act));
        }
    }
    asked
}

/// The ⋮ of the image `spot`, as `id`, on a round ground that reads on
/// any picture, and its menu, opened by a click: Open while it shows its
/// photo, Remove from the text, and Move up and Move down while there is
/// a block to move past. What was picked.
fn menu(ui: &mut Ui, t: &L10n, id: Id, spot: &ImageSpot) -> Option<ImageAct> {
    let rect = corner(spot.rect);
    let resp = ui.interact(rect, id, Sense::click());
    let label = t.desk_image_more();
    resp.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    // Its Alt letter as a badge on the icon (obf-1303).
    crate::alt_keys::badged(ui, &resp, label);
    if ui.is_rect_visible(rect) {
        let visuals = ui.visuals();
        let ground = if resp.hovered() {
            visuals.widgets.hovered.weak_bg_fill
        } else {
            visuals.window_fill.gamma_multiply(0.85)
        };
        let colour = visuals.text_color();
        ui.painter()
            .circle_filled(rect.center(), MENU / 2.0, ground);
        icons::paint(ui.painter(), rect.shrink(3.0), icons::MORE_VERT, colour);
    }
    let resp = resp
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(label);
    let (up, down) = spot.moves;
    let mut picked = None;
    Popup::menu(&resp).id(id.with("popup")).show(|ui| {
        let text = ui.visuals().text_color();
        let entries = [
            (
                ImageAct::Open,
                (icons::OPEN_IN_FULL, t.desk_image_open()),
                spot.opens,
            ),
            (
                ImageAct::Remove,
                (icons::TRASH, t.desk_image_remove()),
                true,
            ),
            (ImageAct::Up, (icons::ARROW_UP, t.table_up()), up),
            (ImageAct::Down, (icons::ARROW_DOWN, t.table_down()), down),
        ];
        for (act, (icon, words), enabled) in entries {
            let entry = egui::Button::new(RichText::new(words).color(text));
            if crate::alt_keys::add_enabled(ui, enabled, entry, icon, words, text).clicked() {
                picked = Some(act);
                ui.close();
            }
        }
    });
    picked
}

/// Whether the menu of one of the images `spots` of `of` is open.
pub fn menu_open(ctx: &egui::Context, of: Id, spots: &[ImageSpot]) -> bool {
    spots
        .iter()
        .any(|s| Popup::is_id_open(ctx, menu_id(of, s.at).with("popup")))
}

/// What `act` makes of `text` for the image at `at`: none for Open, nor
/// where it changes nothing, as a move past the top.
pub fn change(text: &str, at: usize, act: ImageAct) -> Option<Change> {
    let changed = match act {
        ImageAct::Open => return None,
        ImageAct::Remove => image::remove(text, at),
        ImageAct::Up => image::move_up(text, at),
        ImageAct::Down => image::move_down(text, at),
    };
    (changed.text != text).then_some(changed)
}

/// Gives each image's line among `lines`, the source lines of `text` in
/// the editor's field, the room its picture or placeholder takes under
/// it, in a field `room` wide, the photos `sizes` large.
pub fn make_room(text: &str, lines: &mut [SourceLine], sizes: &Sizes, room: f32, per_point: f32) {
    if !lines.iter().any(|l| matches!(l, SourceLine::Image { .. })) {
        return;
    }
    // Shared with the field's other reads of the text (obf-1179).
    let blocks = markdown::parsed(text);
    for (line, kind) in lines.iter_mut().enumerate() {
        if let SourceLine::Image { below } = kind
            && let Some(image) = blocks.get(line).and_then(|b| b.image.as_ref())
        {
            let pixels = sizes.get(&image.photo).copied().flatten();
            *below = GAP * 2.0 + height(pixels, room, per_point);
        }
    }
}

/// What the images over the editor's field did in a frame.
#[derive(Debug, Default)]
pub struct FieldImages {
    /// The pointer is on one, or its menu is open: the field is still
    /// being edited, though it lost the keyboard.
    pub holds: bool,
    /// A menu of theirs closed with nothing picked.
    pub closed: bool,
    pub asked: Option<(ImageSpot, ImageAct)>,
}

/// Draws the images of `text` in the room [`make_room`] made under their
/// lines in the field `output` shows it in, the photos `sizes` large, and
/// takes their clicks and their ⋮, `of` the root of their ids.
pub fn over_field(
    ui: &mut Ui,
    (output, text): (&TextEditOutput, &str),
    photos: &mut TextPhotos<'_>,
    sizes: &Sizes,
    of: Id,
) -> FieldImages {
    let t = photos.t;
    let images = image::all(text);
    let was_open = of.with("image menu was open");
    if images.is_empty() {
        ui.data_mut(|d| d.remove_temp::<bool>(was_open));
        return FieldImages::default();
    }
    // Where each image's line ends, in characters, in one walk.
    let mut ends = Vec::with_capacity(images.len());
    let (mut byte, mut chars) = (0_usize, 0_usize);
    for image in &images {
        chars = chars.saturating_add(text.get(byte..image.end).map_or(0, |s| s.chars().count()));
        byte = image.end.max(byte);
        ends.push(chars);
    }
    let galley = &output.galley;
    let places = text_marks_view::cursor_places(galley, &ends);
    let wrap = galley.job.wrap.max_width;
    let room = if wrap.is_finite() {
        wrap
    } else {
        output.response.response.rect.width()
    };
    let per_point = ui.ctx().pixels_per_point();
    let left = output.galley_pos.x;
    let mut spots = Vec::with_capacity(images.len());
    for (image, place) in images.iter().zip(places) {
        let top = output.galley_pos.y + place.max.y + GAP;
        let pixels = sizes.get(&image.photo).copied().flatten();
        let min = egui::pos2(left, top);
        let (rect, opens) = match shown_size(pixels, room, per_point) {
            Some(size) => (Rect::from_min_size(min, size), true),
            None => (
                Rect::from_min_size(min, Vec2::new(room, PLACEHOLDER)),
                false,
            ),
        };
        if opens {
            paint(ui, photos, &image.photo, rect);
        } else {
            let said = missing(&t, image);
            paint_placeholder(ui, &said, rect);
            let id = of.with(("image placeholder", image.start));
            let resp = ui.interact(rect, id, Sense::hover());
            resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, &said));
        }
        spots.push(ImageSpot {
            at: image.start,
            photo: image.photo.clone(),
            label: label(&t, image),
            rect,
            opens,
            moves: (image.start > 0, image.end < text.len()),
        });
    }
    let asked = clicks(ui, &t, of, &spots, true);
    let open = menu_open(ui.ctx(), of, &spots);
    let pointer = ui.input(|i| i.pointer.interact_pos());
    let on = pointer.is_some_and(|p| spots.iter().any(|s| s.rect.contains(p)));
    let was = ui.data(|d| d.get_temp::<bool>(was_open)).unwrap_or(false);
    ui.data_mut(|d| d.insert_temp(was_open, open));
    FieldImages {
        holds: open || on || asked.is_some(),
        closed: was && !open && asked.is_none(),
        asked,
    }
}

/// The format bar's Image menu (obf-1183): the photos `beside`, those
/// not placed in the text, each with its thumbnail and the first line of
/// its Photo Text or its number, and, where the Note's own text is
/// edited (`adds`), "Add a photo…" after them. What was picked.
pub fn entries(
    ui: &mut Ui,
    photos: &mut TextPhotos<'_>,
    beside: &[String],
    adds: bool,
) -> Option<ImagePick> {
    let t = photos.t;
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut picked = None;
    if beside.is_empty() && !adds {
        ui.label(RichText::new(t.desk_image_none()).color(weak));
    }
    // A Note of many photos scrolls inside the menu.
    egui::ScrollArea::vertical()
        .max_height(360.0)
        .auto_shrink([false, true])
        .show(ui, |ui| {
            for (n, hash) in beside.iter().enumerate() {
                let name = t.desk_image_photo((n as i64).saturating_add(1));
                let words = RichText::new(&name).color(text);
                let entry = match photos.cache.get(ui, photos.store, hash) {
                    Some(texture) => {
                        let size = texture.resolution_vec2();
                        let width = size.x * 48.0 / size.y.max(1.0);
                        let thumb = egui::Image::new(&texture)
                            .fit_to_exact_size(Vec2::new(width.min(96.0), 48.0))
                            .corner_radius(4.0);
                        egui::Button::image_and_text(thumb, words)
                    }
                    None => egui::Button::new(words),
                };
                let entry = ui.add(entry);
                // Its Alt letter as a badge, the thumbnail before its words.
                if let Some(letter) = crate::alt_keys::name(ui, &entry, &name) {
                    crate::alt_keys::badge(ui, entry.rect, letter);
                }
                if entry.clicked() {
                    picked = Some(ImagePick::Photo(hash.clone()));
                }
            }
        });
    if adds {
        if !beside.is_empty() {
            ui.separator();
        }
        if crate::alt_keys::button(ui, icons::ADD, t.desk_image_add(), text).clicked() {
            picked = Some(ImagePick::Add);
        }
    }
    if picked.is_some() {
        ui.close();
    }
    picked
}
