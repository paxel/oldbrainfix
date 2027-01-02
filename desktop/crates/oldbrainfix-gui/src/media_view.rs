//! How photos, voice recordings and the speech model show in the window
//! and the capture popup: photos as pictures, a play button per
//! recording, "Transcribing…" while one is transcribed, the buttons that
//! read a file's text again into the Note's text or remove the file
//! (obf-1234; nothing read out of a file shows beside it), the
//! right-click menu that gets a photo out (#149), the microphone's
//! button and the one big stop button (UI laws, "Capture"), and the
//! speech model's card in the Settings.

use std::collections::HashMap;
use std::time::Duration;

use egui::{ColorImage, RichText, Role, Sense, TextureHandle, TextureOptions, Ui, WidgetInfo};
use oldbrainfix_core::Store;
use oldbrainfix_core::settings::PLAYBACK_SPEEDS;
use oldbrainfix_whisper::model::{Outcome, WhisperModel};

use crate::app::icon_button;
use crate::icons;
use crate::l10n::L10n;
use crate::media::{dimensions, pixels, speed_number};
use crate::speech::{SpeechModel, Status};
use crate::theme;

/// The long edge photos are shown at, at most.
const SHOWN_EDGE: u32 = 1024;

/// How tall a photo on a full card may get, so one of extreme
/// proportions cannot stretch the card (#114), as on the phone.
pub const CARD_PHOTO_HEIGHT: f32 = 480.0;

/// How low the place of a very wide photo on a full card may get.
const CARD_PHOTO_MIN_HEIGHT: f32 = 48.0;

/// The most pixels a photo is decoded at either way full screen, as the
/// phone's `NotePhoto.largest`: a 12-megapixel photo keeps its detail for
/// the zoom, and no photo outgrows what a graphics texture holds.
pub const LARGEST_EDGE: u32 = 4096;

/// How far the full-screen photo zooms in, at least, beyond fitting the
/// window, as on the phone.
const MOST_ZOOM: f32 = 6.0;

/// Photos decoded for showing, by hash, once each; `None` for one whose
/// bytes are not on this computer (yet) or cannot be read. Their own
/// sizes in pixels too, read from their headers, once each, and the one
/// photo last shown full screen, decoded larger.
#[derive(Default)]
pub struct PhotoCache {
    shown: HashMap<String, Option<TextureHandle>>,
    sizes: HashMap<String, Option<[u32; 2]>>,
    large: Option<(String, Option<TextureHandle>)>,
}

impl PhotoCache {
    /// The photo `hash` to show full screen, decoded on first sight no
    /// larger than [`LARGEST_EDGE`] either way, nor than the graphics
    /// card takes; only the last one is kept, as it holds the most
    /// memory.
    pub fn large(&mut self, ui: &Ui, store: &Store, hash: &str) -> Option<TextureHandle> {
        if let Some((held, texture)) = &self.large
            && held == hash
        {
            return texture.clone();
        }
        // One not here yet is looked for again; one that cannot be read
        // is not decoded again.
        let bytes = store.photo(hash)?;
        let most = ui.ctx().input(|i| i.max_texture_side);
        let edge = u32::try_from(most).map_or(LARGEST_EDGE, |most| most.min(LARGEST_EDGE));
        let texture = pixels(&bytes, edge).map(|image| {
            let size = [image.width() as usize, image.height() as usize];
            let image = ColorImage::from_rgba_unmultiplied(size, image.as_raw());
            ui.ctx()
                .load_texture(format!("photo-large:{hash}"), image, TextureOptions::LINEAR)
        });
        self.large = Some((hash.to_string(), texture.clone()));
        texture
    }

    /// The width and height in pixels of the photo `hash`, read without
    /// decoding it; `None` while its bytes are not here, looked for again
    /// then, or when they cannot be read.
    pub fn size(&mut self, store: &Store, hash: &str) -> Option<[u32; 2]> {
        if let Some(size) = self.sizes.get(hash) {
            return *size;
        }
        let size = dimensions(&store.photo(hash)?);
        self.sizes.insert(hash.to_string(), size);
        size
    }

    /// The photo `hash` to show, decoded on first sight.
    pub fn get(&mut self, ui: &Ui, store: &Store, hash: &str) -> Option<TextureHandle> {
        let found = self.shown.entry(hash.to_string()).or_insert_with(|| {
            let image = pixels(&store.photo(hash)?, SHOWN_EDGE)?;
            let size = [image.width() as usize, image.height() as usize];
            let image = ColorImage::from_rgba_unmultiplied(size, image.as_raw());
            Some(
                ui.ctx()
                    .load_texture(format!("photo:{hash}"), image, TextureOptions::LINEAR),
            )
        });
        // One that is not here yet is looked for again once it may be.
        if found.is_none() {
            self.shown.remove(hash);
            return None;
        }
        found.clone()
    }
}

/// The photos `hashes` side by side, each `height` high, the first
/// `max` of them and how many more; one not here shows as such.
pub fn thumbnails(
    ui: &mut Ui,
    t: &L10n,
    cache: &mut PhotoCache,
    store: &Store,
    hashes: &[String],
    height: f32,
    max: usize,
) {
    let weak = ui.visuals().weak_text_color();
    crate::pictograms::wrapped(ui, |ui| {
        for hash in hashes.iter().take(max) {
            match cache.get(ui, store, hash) {
                Some(texture) => {
                    let size = texture.resolution_vec2();
                    let width = size.x * height / size.y.max(1.0);
                    ui.add(
                        egui::Image::new(&texture)
                            .fit_to_exact_size(egui::vec2(width, height))
                            .corner_radius(6.0)
                            .alt_text(t.photo()),
                    );
                }
                None => {
                    icons::show(ui, icons::PHOTO, height.min(32.0), weak);
                    ui.label(RichText::new(t.photo_missing()).small().color(weak));
                }
            }
        }
        if hashes.len() > max {
            let more = hashes.len().saturating_sub(max) as i64;
            ui.label(RichText::new(t.more_photos(more)).color(weak));
        }
    });
}

/// The photo `hash` on a full card (#114): as wide as the card in its
/// own proportions, no taller than [`CARD_PHOTO_HEIGHT`], decoded once it
/// first comes into sight and then no larger than [`SHOWN_EDGE`] either
/// way, so a photo of 12 × 34,000 pixels cannot break the card or fill
/// the graphics memory; one not here shows as such. Where it lies while
/// it is here, for the card to take its click above its own.
pub fn card_photo(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    hash: &str,
) -> Option<egui::Rect> {
    let weak = ui.visuals().weak_text_color();
    let Some([width, height]) = cache.size(store, hash) else {
        ui.horizontal(|ui| {
            icons::show(ui, icons::PHOTO, 18.0, weak);
            ui.label(RichText::new(t.photo_missing()).color(weak));
        });
        return None;
    };
    let room = ui.available_width();
    let ratio = height as f32 / width as f32;
    let shown = if room * ratio > CARD_PHOTO_HEIGHT {
        egui::vec2(CARD_PHOTO_HEIGHT / ratio, CARD_PHOTO_HEIGHT)
    } else {
        egui::vec2(room, room * ratio)
    };
    let place = egui::vec2(room, shown.y.max(CARD_PHOTO_MIN_HEIGHT));
    let (rect, _) = ui.allocate_exact_size(place, Sense::hover());
    // Out of sight it is not decoded yet; its place is known already.
    if ui.is_rect_visible(rect)
        && let Some(texture) = cache.get(ui, store, hash)
    {
        egui::Image::new(&texture)
            .corner_radius(6.0)
            .paint_at(ui, egui::Rect::from_center_size(rect.center(), shown));
    }
    Some(rect)
}

/// The click on a photo of a full card lying at `rect`, registered after
/// the card so it opens the photo full screen instead of folding or
/// selecting the card.
pub fn photo_click(ui: &mut Ui, t: &L10n, rect: egui::Rect, id: egui::Id) -> egui::Response {
    let resp = ui.interact(rect, id, Sense::click());
    resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, t.photo()));
    resp.on_hover_cursor(egui::CursorIcon::ZoomIn)
}

/// The photo shown full screen (#114), how far it is zoomed in, 1 fitting
/// the window, and how far it is moved from the middle.
#[derive(Debug, Clone, PartialEq)]
pub struct Viewer {
    pub hash: String,
    pub zoom: f32,
    pub offset: egui::Vec2,
}

impl Viewer {
    /// The photo `hash` fitting the window.
    pub fn new(hash: String) -> Viewer {
        Viewer {
            hash,
            zoom: 1.0,
            offset: egui::Vec2::ZERO,
        }
    }
}

/// The photo of `viewer` over the whole window, on dark, with a close
/// button: the wheel or a pinch zooms it in around the pointer, from
/// fitting the window up to [`MOST_ZOOM`] times or until its short side
/// fills the window, and a drag moves it. Decoded once, no larger than
/// [`LARGEST_EDGE`] either way, so one of 12 × 34,000 pixels shows too.
/// A right-click offers what [`out_menu`] offers. What was asked: to
/// close, by Esc or the close button, or to hand the photo out.
pub fn photo_viewer(
    ctx: &egui::Context,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    viewer: &mut Viewer,
) -> Option<Viewed> {
    let modal = egui::Modal::new(egui::Id::unique("photo viewer"))
        .frame(egui::Frame::NONE)
        .backdrop_color(egui::Color32::from_black_alpha(235))
        .show(ctx, |ui| {
            let screen = ui.ctx().content_rect();
            let (rect, resp) = ui.allocate_exact_size(screen.size(), Sense::click_and_drag());
            resp.widget_info(|| WidgetInfo::labeled(Role::Image, true, t.photo()));
            let texture = cache.large(ui, store, &viewer.hash);
            // Its own proportions, not those it was decoded at.
            let size = cache
                .size(store, &viewer.hash)
                .map(|[w, h]| egui::vec2(w as f32, h as f32))
                .or_else(|| texture.as_ref().map(TextureHandle::resolution_vec2))
                .filter(|s| s.x > 0.0 && s.y > 0.0);
            let Some(size) = size else {
                let weak = ui.visuals().weak_text_color();
                ui.put(
                    egui::Rect::from_center_size(rect.center(), egui::vec2(240.0, 24.0)),
                    egui::Label::new(RichText::new(t.photo_missing()).color(weak)),
                );
                return close_button(ui, t, rect).then_some(Viewed::Close);
            };
            let out = out_menu(&resp, t);
            let fit = (rect.width() / size.x).min(rect.height() / size.y);
            let fill = (rect.width() / size.x).max(rect.height() / size.y);
            let most = (fill / fit).max(MOST_ZOOM);
            if resp.hovered() {
                let (pinch, wheel, pointer) = ui.input(|i| {
                    (
                        i.zoom_delta(),
                        i.smooth_scroll_delta.y,
                        i.pointer.hover_pos(),
                    )
                });
                let factor = pinch * (wheel / 200.0).exp();
                if factor != 1.0 {
                    let zoom = (viewer.zoom * factor).clamp(1.0, most);
                    // What is under the pointer stays there.
                    let at = pointer.unwrap_or(rect.center()) - rect.center();
                    viewer.offset = at - (at - viewer.offset) * (zoom / viewer.zoom);
                    viewer.zoom = zoom;
                }
            }
            viewer.offset += resp.drag_delta();
            let shown = size * fit * viewer.zoom;
            // Never further than its edges.
            let slack = ((shown - rect.size()) / 2.0).max(egui::Vec2::ZERO);
            viewer.offset = viewer.offset.clamp(-slack, slack);
            if let Some(texture) = texture {
                let at = egui::Rect::from_center_size(rect.center() + viewer.offset, shown);
                egui::Image::new(&texture).paint_at(ui, at);
            }
            if close_button(ui, t, rect) {
                Some(Viewed::Close)
            } else {
                out.map(Viewed::Out)
            }
        });
    if modal.should_close() {
        return Some(Viewed::Close);
    }
    modal.inner
}

/// What was asked of the photo shown full screen.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Viewed {
    /// Esc, the close button or a click beside it.
    Close,
    /// Handing it out.
    Out(Out),
}

/// How a photo is handed out of a Note (#149).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Out {
    /// "Save photo…": its file where the user says.
    SaveAs,
    /// "Copy photo": the picture on the clipboard.
    Copy,
    /// "Open in another app": the system's program for pictures.
    Open,
}

/// The right-click menu of the photo `resp`: "Save photo…", "Copy
/// photo" and "Open in another app" (#149, obf-1014). The one picked comes
/// back; the menu closes on it, also when picked with the keyboard.
fn out_menu(resp: &egui::Response, t: &L10n) -> Option<Out> {
    let mut asked = None;
    resp.context_menu(|ui| {
        let text = ui.visuals().text_color();
        for (out, icon, label) in [
            (Out::SaveAs, icons::SAVE_FILE, t.save_image_as()),
            (Out::Copy, icons::COPY, t.copy_photo()),
            (Out::Open, icons::OPEN_IN_NEW, t.open_in_other_app()),
        ] {
            if crate::alt_keys::button(ui, icon, label, text).clicked() {
                asked = Some(out);
                ui.close();
            }
        }
    });
    asked
}

/// The full-screen photo's close button in the top right corner of
/// `rect`; whether it was clicked.
fn close_button(ui: &mut Ui, t: &L10n, rect: egui::Rect) -> bool {
    let at = egui::Rect::from_min_size(
        egui::pos2(rect.right() - 48.0, rect.top() + 16.0),
        egui::vec2(32.0, 32.0),
    );
    let (fill, fg) = (egui::Color32::from_black_alpha(160), egui::Color32::WHITE);
    ui.painter().rect_filled(at, 16.0, fill);
    let mut clicked = false;
    ui.scope_builder(egui::UiBuilder::new().max_rect(at.shrink(4.0)), |ui| {
        clicked = icon_button(ui, icons::CLOSE, t.close(), fg).clicked();
    });
    clicked
}

/// "Transcribing…" under the recording `hash` while it is the one
/// `transcribing`, dimmed and in italics; nothing otherwise. Its
/// Transcript goes into the Note's text (obf-1234), not under it. In the
/// Note dialog, `selects`, it selects to be copied (#255).
fn transcribing_line(ui: &mut Ui, t: &L10n, hash: &str, transcribing: Option<&str>, selects: bool) {
    if transcribing != Some(hash) {
        return;
    }
    let line = RichText::new(t.transcribing())
        .italics()
        .color(ui.visuals().weak_text_color());
    if selects {
        crate::read_text::shown(ui, |ui| crate::read_text::label(ui, egui::Label::new(line)));
    } else {
        ui.label(line);
    }
}

/// The photos and voice recordings of a Note or Section in full on a
/// card (#114): each photo, then each recording with "Transcribing…"
/// while the one `transcribing` is being made. What was read out of them
/// is in the text (obf-1234). Each photo shown comes back with where it
/// lies.
pub fn whole_media(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    photos: &[String],
    recordings: &[String],
    transcribing: Option<&str>,
) -> Vec<(String, egui::Rect)> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut shown = Vec::new();
    for hash in photos {
        if let Some(rect) = card_photo(ui, t, (&mut *cache, store), hash) {
            shown.push((hash.clone(), rect));
        }
    }
    for hash in recordings {
        ui.horizontal(|ui| {
            icons::show(ui, icons::MIC, 16.0, weak);
            ui.label(RichText::new(t.voice_recording()).color(text));
        });
        transcribing_line(ui, t, hash, transcribing, false);
    }
    shown
}

/// What a text read out of a file was made from: a photo's Photo Text,
/// a voice recording's Transcript or an attached file's Attachment Text.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Made {
    Photo,
    Recording,
    File,
}

/// What the editor offers under a photo, voice recording or file, by its
/// hash; nothing on a card.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Offers {
    /// "Transcribe again" or "Read the text again" while the file is
    /// here, an engine runs and the text it goes into may take it: one
    /// more block appended (obf-1234). `Some(true)` while it is being
    /// made, when the button rests.
    pub again: Option<bool>,
    /// The button that removes the file; only the file goes (obf-1234).
    pub remove_file: bool,
}

/// "Transcribe again" or, for a `photo`, "Read the text again" under
/// the file, as `offers` has it; whether it was clicked.
pub fn again_button(ui: &mut Ui, t: &L10n, offers: Offers, photo: bool) -> bool {
    let Some(busy) = offers.again else {
        return false;
    };
    let label = if photo {
        t.read_text_again()
    } else {
        t.transcribe_again()
    };
    let text = ui.visuals().text_color();
    let again = egui::Button::new(RichText::new(label).color(text));
    crate::alt_keys::add_enabled(ui, !busy, again, icons::REFRESH, label, text).clicked()
}

/// What was asked of a photo.
#[derive(Debug, Clone, PartialEq)]
pub enum Photo {
    /// Showing it full screen.
    View(String),
    /// Removing it; only the photo goes (obf-1234).
    Remove(String),
    /// Reading its text again into the Note's text (obf-1234).
    Again(String),
    /// Handing it out (#149).
    Out(String, Out),
}

/// The photos `hashes` one under the other, as wide as there is room,
/// as the phone's editor shows them, each with what it `offers`: "Read
/// the text again" and the button that removes it. A click on a photo
/// shows it full screen; a right-click offers what [`out_menu`] offers.
/// What was clicked comes back.
pub fn photos(
    ui: &mut Ui,
    t: &L10n,
    (cache, store): (&mut PhotoCache, &Store),
    hashes: &[String],
    offers: &dyn Fn(&str) -> Offers,
) -> Option<Photo> {
    let weak = ui.visuals().weak_text_color();
    let mut clicked = None;
    for hash in hashes {
        let offered = offers(hash);
        match cache.get(ui, store, hash) {
            Some(texture) => {
                let size = texture.resolution_vec2();
                let width = ui.available_width().min(size.x);
                let photo = ui.add(
                    egui::Image::new(&texture)
                        .fit_to_exact_size(egui::vec2(width, size.y * width / size.x.max(1.0)))
                        .corner_radius(6.0)
                        .alt_text(t.photo())
                        .sense(Sense::click()),
                );
                if let Some(out) = out_menu(&photo, t) {
                    clicked = Some(Photo::Out(hash.clone(), out));
                }
                if photo.on_hover_cursor(egui::CursorIcon::ZoomIn).clicked() {
                    clicked = Some(Photo::View(hash.clone()));
                }
            }
            None => {
                ui.horizontal(|ui| {
                    icons::show(ui, icons::PHOTO, 18.0, weak);
                    ui.label(RichText::new(t.photo_missing()).color(weak));
                });
            }
        }
        if again_button(ui, t, offered, true) {
            clicked = Some(Photo::Again(hash.clone()));
        }
        if offered.remove_file
            && theme::destructive(ui, true, icons::TRASH, t.remove_photo_keep_text()).clicked()
        {
            clicked = Some(Photo::Remove(hash.clone()));
        }
    }
    clicked
}

/// What was asked of a voice recording.
#[derive(Debug, Clone, PartialEq)]
pub enum Recording {
    /// Its play or stop button.
    Play(String),
    /// Removing it; only the recording goes (obf-1234).
    Remove(String),
    /// Transcribing it again into the Note's text (obf-1234).
    Again(String),
    /// Playing every recording at this speed from now on, 1 being normal
    /// speed.
    Speed(f64),
}

/// What shows of the voice recordings `hashes`: a play or stop button
/// each with the playback `speed` beside it, which opens the speeds to
/// choose from, and "Transcribing…" while it is being made; its
/// Transcript is in the text (obf-1234). Under it what it `offers`:
/// "Transcribe again" and the button that removes the recording. What
/// was clicked comes back, `None` without buttons. With `selects`, in
/// the Note dialog, "Transcribing…" selects to be copied (#255).
pub fn recordings(
    ui: &mut Ui,
    t: &L10n,
    hashes: &[String],
    (playing, transcribing, speed): (Option<&str>, Option<&str>, f64),
    (buttons, selects): (bool, bool),
    offers: &dyn Fn(&str) -> Offers,
) -> Option<Recording> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let mut clicked = None;
    for hash in hashes {
        ui.horizontal(|ui| {
            let on = playing == Some(hash.as_str());
            if buttons {
                let (icon, label) = if on {
                    (icons::STOP, t.stop_playing())
                } else {
                    (icons::PLAY, t.play_recording())
                };
                if icon_button(ui, icon, label, text).clicked() {
                    clicked = Some(Recording::Play(hash.clone()));
                }
                if let Some(chosen) = speed_button(ui, t, speed) {
                    clicked = Some(Recording::Speed(chosen));
                }
            } else {
                icons::show(ui, icons::MIC, 16.0, weak);
            }
            ui.label(RichText::new(t.voice_recording()).color(text));
        });
        transcribing_line(ui, t, hash, transcribing, selects);
        let offered = offers(hash);
        if again_button(ui, t, offered, false) {
            clicked = Some(Recording::Again(hash.clone()));
        }
        if offered.remove_file
            && theme::destructive(ui, true, icons::TRASH, t.remove_recording()).clicked()
        {
            clicked = Some(Recording::Remove(hash.clone()));
        }
    }
    clicked
}

/// The playback `speed` beside a play button ("1×"); a click opens the
/// speeds under it, the current one marked. The speed chosen comes back.
fn speed_button(ui: &mut Ui, t: &L10n, speed: f64) -> Option<f64> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let number = |speed| speed_number(t.locale(), speed);
    let mut chosen = None;
    let label = t.playback_speed_label(&number(speed));
    let menu = crate::pictograms::menu(ui, icons::SPEED, &label, text, |ui| {
        ui.label(RichText::new(t.playback_speed()).color(weak));
        for option in PLAYBACK_SPEEDS {
            let label = RichText::new(t.playback_speed_option(&number(option))).color(text);
            if ui.radio(option == speed, label).clicked() {
                chosen = Some(option);
                ui.close();
            }
        }
    });
    menu.on_hover_text(t.playback_speed_semantics(&number(speed)));
    chosen.filter(|&chosen| chosen != speed)
}

/// How long the recording has run, `elapsed`, and the one big stop
/// button, which ends it and holds it on the Note; whether it was
/// clicked. The Note dialog's Voice starts it (obf-1073).
pub fn recording_stop(ui: &mut Ui, t: &L10n, elapsed: Duration) -> bool {
    let text = ui.visuals().text_color();
    // The elapsed time moves on every second.
    ui.ctx().request_repaint_after(Duration::from_millis(500));
    let seconds = elapsed.as_secs();
    ui.horizontal(|ui| {
        icons::show(ui, icons::MIC, 22.0, ui.visuals().error_fg_color);
        ui.label(
            RichText::new(format!(
                "{} {}:{:02}",
                t.recording(),
                seconds / 60,
                seconds % 60
            ))
            .color(text),
        );
    });
    if crate::pictograms::on(ui.ctx()) {
        return crate::pictograms::wide(ui, icons::STOP, t.stop_recording(), text).clicked();
    }
    let big = egui::Button::new(RichText::new(t.stop_recording()).size(18.0).color(text))
        .min_size(egui::vec2(ui.available_width(), 44.0));
    let resp = ui.add(big);
    let font = egui::FontId::proportional(18.0);
    crate::alt_keys::mark_in(ui, &resp, t.stop_recording(), (font, text));
    resp.clicked()
}

/// What the speech model's card asked for.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Speech {
    /// The model chosen, to download in place of the one in use.
    Download(WhisperModel),
    /// A file of the user's own, chosen in the system's dialog.
    PickFile,
    Cancel,
}

/// The speech model's card in the Settings: what it is and where it
/// comes from, how it stands, then the choice of model, each with its
/// size and trade-off: choosing one downloads it, and only the chosen one
/// is kept. A file of the user's own works too. Nothing to choose while a
/// model is being fetched.
pub fn speech_card(ui: &mut Ui, t: &L10n, model: &SpeechModel) -> Option<Speech> {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    let error = ui.visuals().error_fg_color;
    let mut asked = None;
    ui.label(RichText::new(t.speech_model_title()).strong());
    ui.label(RichText::new(t.speech_model_intro()).color(weak));
    ui.label(
        RichText::new(t.speech_model_source_models())
            .small()
            .color(weak),
    );
    ui.label(
        RichText::new(t.speech_model_credit_models())
            .small()
            .color(weak),
    );
    match model.outcome() {
        Some(Outcome::Failed) => {
            ui.label(RichText::new(t.speech_model_failed()).color(error));
        }
        Some(Outcome::Mismatch) => {
            ui.label(RichText::new(t.speech_model_mismatch()).color(error));
        }
        _ => {}
    }
    let status = model.status();
    match status {
        Status::Checking => {
            ui.label(RichText::new(t.speech_model_checking()).color(text));
            return None;
        }
        Status::Ready => {
            ui.label(RichText::new(t.speech_model_ready()).color(text));
        }
        Status::Fetching {
            downloading,
            received,
            total,
        } => {
            if downloading {
                let mb = |bytes: u64| format!("{:.0}", bytes as f64 / 1_000_000.0);
                let size = model.chosen().unwrap_or(WhisperModel::Base).megabytes();
                let total = total.map_or_else(|| size.to_string(), mb);
                ui.label(
                    RichText::new(t.speech_model_downloading(&mb(received), &total)).color(text),
                );
            }
            ui.ctx().request_repaint_after(Duration::from_millis(250));
            if crate::alt_keys::button(ui, icons::CLOSE, t.cancel(), text).clicked() {
                asked = Some(Speech::Cancel);
            }
        }
        Status::Missing => {
            ui.label(RichText::new(t.speech_model_missing()).color(text));
        }
    }
    let idle = !matches!(status, Status::Fetching { .. });
    let chosen = model.chosen();
    ui.label(RichText::new(t.speech_model_choice()).strong());
    for (option, title, detail) in [
        (
            WhisperModel::Base,
            t.speech_model_base(WhisperModel::Base.megabytes()),
            t.speech_model_base_detail(),
        ),
        (
            WhisperModel::Small,
            t.speech_model_small(WhisperModel::Small.megabytes()),
            t.speech_model_small_detail(),
        ),
    ] {
        let radio =
            egui::RadioButton::new(chosen == Some(option), RichText::new(&title).color(text));
        let radio = ui.add_enabled(idle, radio);
        crate::alt_keys::mark_radio(ui, &radio, &title, text);
        if radio.clicked() && chosen != Some(option) {
            asked = Some(Speech::Download(option));
        }
        ui.label(RichText::new(detail).small().color(weak));
    }
    ui.label(
        RichText::new(t.speech_model_keeps_one())
            .small()
            .color(weak),
    );
    let pick = egui::Button::new(RichText::new(t.speech_model_pick()).color(text));
    if crate::alt_keys::add_enabled(
        ui,
        idle,
        pick,
        icons::FOLDER_OPEN,
        t.speech_model_pick(),
        text,
    )
    .clicked()
    {
        asked = Some(Speech::PickFile);
    }
    ui.label(
        RichText::new(t.speech_model_pick_either())
            .small()
            .color(weak),
    );
    asked
}
