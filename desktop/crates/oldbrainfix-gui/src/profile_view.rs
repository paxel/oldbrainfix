//! The user's own Profile on the desktop's screen (ADR 0017): its
//! picture, or the initials on a circle coloured by its id; and the top
//! of the Profile dialog (#145) with the picture,
//! the name and the short code, and the square the user picks of a new
//! picture; the own Profile card as a file, the page to exchange
//! Profiles in person (obf-1331), and a person added from theirs (#107,
//! #144).

use egui::{
    Color32, ColorImage, FontId, Id, Rect, RichText, Role, Sense, Stroke, StrokeKind,
    TextureHandle, TextureOptions, Ui, WidgetInfo,
};
use oldbrainfix_core::CardTaken;
use oldbrainfix_core::profile::{self, Profile, ProfileChoice};

use crate::design;
use crate::icons;
use crate::l10n::L10n;
use crate::media::pixels;
use crate::theme;

/// What the user asked for in the Profile dialog.
#[derive(Debug, Clone, PartialEq)]
pub enum ProfileAction {
    /// Choose a picture file with the system's dialog.
    PickPicture,
    /// Drop the picture; the initials show instead.
    Initials,
    /// Keep the name typed.
    Rename(String),
    /// Take the square picked as the picture.
    UseSquare,
    /// Leave the picture as it was.
    CancelSquare,
    /// Open "Which one is you?" again.
    Ask,
    /// "Which one is you?": this Device's Profile (true) or the other's.
    Answer(bool),
    /// "Which one is you?" waits in the Profile dialog.
    Later,
    /// Save the own Profile card as a file to send (#144).
    SendCard,
    /// Open the page to exchange Profiles in person (obf-1331): the own
    /// QR, listening, over the field for the other Device's code.
    Exchange,
    /// Open the Profile card link pasted into the field.
    OpenCard,
    /// Exchange Profiles with the Device whose code was typed on the page
    /// to exchange in person (obf-1331).
    ExchangeTyped,
}

/// The Profile cards in the Profile dialog (#107): whether the own card's
/// file was saved (#144), the link of another person's being pasted, and
/// what opening the last one came to when it added nobody; while a code
/// of an exchange nearby pasted there connects (obf-1332), `exchanging`,
/// and how the last one failed.
#[derive(Debug, Default)]
pub struct CardForm {
    pub saved: bool,
    pub link: String,
    pub answer: Option<CardTaken>,
    pub exchanging: bool,
    pub failed: Option<ExchangeFailed>,
}

/// Why an exchange of Profiles nearby (obf-1332, ADR 0088) took nobody.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExchangeFailed {
    /// The text pasted is no code of a Device on the local network.
    NoCode,
    /// The code, or the Device that scanned it, is one of the user's own.
    OwnDevice,
    /// The other Device could not be reached.
    NotConnected,
    /// The connection ended before their Profile came.
    NothingCame,
    /// Their card came and added nobody, as the card reader says.
    Card(CardTaken),
}

/// The page to exchange Profiles in person (obf-1332, obf-1331): the
/// code the own QR shows and how the last exchange through it failed;
/// under it the other Device's code being typed, `exchanging` while it
/// connects, and how the last one failed.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct ExchangeShown {
    pub code: String,
    pub failed: Option<ExchangeFailed>,
    pub typed: String,
    pub exchanging: bool,
    pub typed_failed: Option<ExchangeFailed>,
}

/// Whether `text` pasted is the code of an exchange of Profiles nearby
/// (obf-1332) rather than a card link: an AXT code starts with the scheme
/// `AXT:` in either case, which no card link or card does.
pub fn is_exchange_code(text: &str) -> bool {
    text.trim()
        .get(..4)
        .is_some_and(|scheme| scheme.eq_ignore_ascii_case("AXT:"))
}

/// What a failed exchange says, in the error colour: why, then what to
/// do, when there is something to do.
fn exchange_failed(ui: &mut Ui, t: &L10n, failed: ExchangeFailed) {
    let error = ui.visuals().error_fg_color;
    let (cause, fix) = match failed {
        ExchangeFailed::NoCode => (
            t.desk_exchange_no_code(),
            Some(t.desk_exchange_no_code_fix()),
        ),
        ExchangeFailed::OwnDevice => (t.desk_exchange_own(), Some(t.desk_exchange_own_fix())),
        ExchangeFailed::NotConnected => (
            t.desk_exchange_not_connected(),
            Some(t.desk_exchange_again_fix()),
        ),
        ExchangeFailed::NothingCame => (
            t.desk_exchange_nothing_came(),
            Some(t.desk_exchange_again_fix()),
        ),
        ExchangeFailed::Card(taken) => match card_answer(t, taken) {
            Some(cause) => (cause, None),
            None => return,
        },
    };
    ui.label(RichText::new(cause).color(error));
    if let Some(fix) = fix {
        ui.label(RichText::new(fix).color(error));
    }
}

/// A new picture while the user picks its square, in pixels of the
/// picture.
pub struct Square {
    pub source: Vec<u8>,
    pub width: u32,
    pub height: u32,
    pub left: f32,
    pub top: f32,
    pub edge: f32,
    texture: Option<TextureHandle>,
}

impl Square {
    /// The square in the middle of `source` at full height or width;
    /// none when `source` is no picture.
    pub fn new(source: Vec<u8>) -> Option<Square> {
        let (width, height) = profile::picture_size(&source)?;
        let edge = width.min(height) as f32;
        Some(Square {
            left: (width as f32 - edge) / 2.0,
            top: (height as f32 - edge) / 2.0,
            edge,
            source,
            width,
            height,
            texture: None,
        })
    }

    /// The square moved and sized, kept inside the picture.
    pub fn place(&mut self, left: f32, top: f32, edge: f32) {
        let shortest = self.width.min(self.height) as f32;
        self.edge = edge.clamp(1.0_f32.min(shortest), shortest);
        self.left = left.clamp(0.0, self.width as f32 - self.edge);
        self.top = top.clamp(0.0, self.height as f32 - self.edge);
    }

    /// The Profile picture of the square.
    pub fn make(&self) -> Option<Vec<u8>> {
        profile::make_picture(
            &self.source,
            self.left.round() as i64,
            self.top.round() as i64,
            self.edge.round() as i64,
        )
    }
}

/// The own Profile's picture as a texture, made again when the Profile
/// changes, and the name being typed.
#[derive(Default)]
pub struct ProfileView {
    /// The texture of the picture of this Profile version.
    picture: Option<(String, i64, TextureHandle)>,
    /// The name field, and the Profile version it was filled from.
    pub name: String,
    pub name_of: Option<(String, i64)>,
    pub square: Option<Square>,
}

impl ProfileView {
    /// Fills the name field from `profile` once it changed elsewhere.
    pub fn follow(&mut self, profile: Option<&Profile>) {
        let of = profile.map(|p| (p.id.clone(), p.version));
        if of != self.name_of {
            self.name = profile.map(|p| p.name.clone()).unwrap_or_default();
            self.name_of = of;
        }
    }

    fn texture(&mut self, ui: &Ui, profile: &Profile) -> Option<TextureHandle> {
        if let Some((id, version, texture)) = &self.picture
            && *id == profile.id
            && *version == profile.version
        {
            return Some(texture.clone());
        }
        let texture = load(ui, profile)?;
        self.picture = Some((profile.id.clone(), profile.version, texture.clone()));
        Some(texture)
    }
}

/// `profile`'s picture as a texture; none for the placeholder.
fn load(ui: &Ui, profile: &Profile) -> Option<TextureHandle> {
    let image = pixels(profile.picture.as_ref()?, profile::PICTURE_EDGE)?;
    let size = [image.width() as usize, image.height() as usize];
    Some(ui.ctx().load_texture(
        format!("profile:{}:{}", profile.id, profile.version),
        ColorImage::from_rgba_unmultiplied(size, image.as_raw()),
        TextureOptions::LINEAR,
    ))
}

/// Other people's pictures as textures, made once each. Keyed by the
/// Profile id and version and by the picture itself: a Sent Item's
/// preview draws a Profile that is not kept, and a copied id and version
/// with another picture must not take the place of the one kept (#51).
#[derive(Default)]
pub struct Pictures {
    textures: std::collections::HashMap<PictureKey, Option<TextureHandle>>,
}

/// What a picture is cached by: the Profile id and version, and a hash of
/// the picture's bytes.
type PictureKey = (String, i64, u64);

fn picture_key(profile: &Profile) -> PictureKey {
    use std::hash::{Hash, Hasher};
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    profile.picture.hash(&mut hasher);
    (profile.id.clone(), profile.version, hasher.finish())
}

impl Pictures {
    fn texture(&mut self, ui: &Ui, profile: &Profile) -> Option<TextureHandle> {
        self.textures
            .entry(picture_key(profile))
            .or_insert_with(|| load(ui, profile))
            .clone()
    }
}

/// Another person's picture in a circle `size` wide, or their
/// placeholder, labelled `label` for screen readers and on hover; not
/// clickable.
pub fn person_picture(
    ui: &mut Ui,
    pictures: &mut Pictures,
    profile: &Profile,
    size: f32,
    label: &str,
) -> egui::Response {
    let (rect, response) = ui.allocate_exact_size(egui::vec2(size, size), Sense::hover());
    response.widget_info(|| WidgetInfo::labeled(Role::Image, true, label));
    let texture = pictures.texture(ui, profile);
    paint(ui, rect, texture, Some(profile));
    response.on_hover_text(label)
}

/// Another person's picture in a circle `size` wide, or their
/// placeholder, labelled `label`, that opens their Profile when clicked
/// (#52).
pub fn person_button(
    ui: &mut Ui,
    pictures: &mut Pictures,
    profile: &Profile,
    size: f32,
    label: &str,
) -> egui::Response {
    let (rect, response) = ui.allocate_exact_size(egui::vec2(size, size), Sense::click());
    response.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    let texture = pictures.texture(ui, profile);
    paint(ui, rect, texture, Some(profile));
    hover_ring(ui, rect, &response);
    response
        .on_hover_cursor(egui::CursorIcon::PointingHand)
        .on_hover_text(label)
}

/// A ring around the circle in `rect` while `response` is hovered.
fn hover_ring(ui: &Ui, rect: Rect, response: &egui::Response) {
    if response.hovered() {
        ui.painter_at(rect.expand(2.0)).circle_stroke(
            rect.center(),
            rect.width() / 2.0,
            Stroke::new(2.0, ui.visuals().widgets.hovered.fg_stroke.color),
        );
    }
}

/// Paints `texture` in a circle filling `rect`; without one, the
/// placeholder of `profile`, or a neutral circle without a Profile.
fn paint(ui: &Ui, rect: egui::Rect, texture: Option<TextureHandle>, profile: Option<&Profile>) {
    let size = rect.width();
    let painter = ui.painter_at(rect.expand(2.0));
    let center = rect.center();
    match texture {
        Some(texture) => {
            egui::Image::new(&texture)
                .corner_radius(size / 2.0)
                .paint_at(ui, rect);
        }
        None => {
            let fill = profile.map_or(ui.visuals().widgets.inactive.bg_fill, |p| {
                let [_, r, g, b] = profile::color(&p.id).to_be_bytes();
                Color32::from_rgb(r, g, b)
            });
            painter.circle_filled(center, size / 2.0, fill);
            let initials = profile
                .map(|p| profile::initials(&p.name))
                .unwrap_or_default();
            let colour = if profile.is_some() {
                Color32::WHITE
            } else {
                ui.visuals().weak_text_color()
            };
            if initials.is_empty() {
                icons::paint(&painter, rect.shrink(size * 0.2), icons::PERSON, colour);
            } else {
                painter.text(
                    center,
                    egui::Align2::CENTER_CENTER,
                    initials,
                    FontId::proportional(size * 0.4),
                    colour,
                );
            }
        }
    }
}

/// How `name` shows: itself, or "No name" when it is empty.
pub fn display_name<'a>(t: &'a L10n, name: &'a str) -> &'a str {
    if name.is_empty() {
        t.profile_no_name()
    } else {
        name
    }
}

/// A Profile's picture in a circle `size` wide, clickable and labelled
/// `label`; without one, its initials on the circle coloured by its id;
/// without a Profile, a neutral circle.
pub fn avatar(
    ui: &mut Ui,
    view: &mut ProfileView,
    profile: Option<&Profile>,
    size: f32,
    label: &str,
) -> egui::Response {
    let (rect, response) = ui.allocate_exact_size(egui::vec2(size, size), Sense::click());
    response.widget_info(|| WidgetInfo::labeled(Role::Button, true, label));
    let texture = profile.and_then(|p| view.texture(ui, p));
    paint(ui, rect, texture, profile);
    hover_ring(ui, rect, &response);
    response.on_hover_text(label)
}

/// The top of the Profile dialog: the picture with the buttons that change
/// it, the name field and the short code. A Profile a `newer` version of
/// the app saved shows its picture and name, saying so, and nothing to
/// change them (ADR 0034).
pub fn header(
    ui: &mut Ui,
    t: &L10n,
    view: &mut ProfileView,
    (profile, newer): (Option<&Profile>, bool),
    code: Option<&str>,
    actions: &mut Vec<ProfileAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    view.follow(profile);
    if newer {
        ui.horizontal(|ui| {
            avatar(ui, view, profile, 96.0, t.profile_picture_change());
            ui.add_space(16.0);
            let name = display_name(t, profile.map(|p| p.name.as_str()).unwrap_or_default());
            ui.label(RichText::new(name).size(18.0).color(text));
        });
        ui.label(RichText::new(t.newer_version_needed()).color(weak));
        if let Some(code) = code {
            ui.horizontal(|ui| {
                ui.label(RichText::new(t.profile_code()).color(weak));
                ui.label(RichText::new(code).monospace().size(16.0).color(text));
            });
        }
        return;
    }
    ui.horizontal(|ui| {
        avatar(ui, view, profile, 96.0, t.profile_picture_change());
        ui.add_space(16.0);
        ui.vertical(|ui| {
            if crate::alt_keys::button(ui, icons::PHOTO_LIBRARY, t.profile_picture_choose(), text)
                .clicked()
            {
                actions.push(ProfileAction::PickPicture);
            }
            if profile.is_some_and(|p| p.picture.is_some())
                && crate::alt_keys::button(
                    ui,
                    icons::PERSON_OUTLINE,
                    t.profile_picture_initials(),
                    text,
                )
                .clicked()
            {
                actions.push(ProfileAction::Initials);
            }
        });
    });
    ui.add_space(8.0);
    ui.label(RichText::new(t.profile_name()).strong());
    let field = ui.add(
        crate::theme::field(ui, &mut view.name)
            .id(Id::unique("profile name"))
            .hint_text(t.profile_no_name())
            .desired_width(320.0),
    );
    crate::text_menu::show(ui, t, &field, &view.name);
    field.widget_info(|| WidgetInfo::labeled(Role::TextInput, true, t.profile_name()));
    if profile.is_some() && field.lost_focus() {
        actions.push(ProfileAction::Rename(view.name.clone()));
    }
    if let Some(code) = code {
        ui.horizontal(|ui| {
            ui.label(RichText::new(t.profile_code()).color(weak));
            ui.label(RichText::new(code).monospace().size(16.0).color(text));
        });
    }
}

/// The own Profile card (#107): "Send my Profile", which saves it as a
/// file (#144), with what to do with it once saved, and "Exchange in
/// person" (obf-1331).
pub fn card_section(ui: &mut Ui, t: &L10n, saved: bool, actions: &mut Vec<ProfileAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.profile_card_title()).strong());
    ui.label(
        RichText::new(t.profile_card_send_detail())
            .small()
            .color(weak),
    );
    if crate::alt_keys::button(ui, icons::SEND, t.profile_card_send(), text).clicked() {
        actions.push(ProfileAction::SendCard);
    }
    if saved {
        ui.label(RichText::new(t.profile_card_saved()).small().color(weak));
    }
    exchange_button(ui, t, actions);
}

/// "Exchange in person" (obf-1331), on the Profile and in People, with
/// what it is for: it opens the page with the own QR and the field for
/// the other Device's code.
pub fn exchange_button(ui: &mut Ui, t: &L10n, actions: &mut Vec<ProfileAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(
        RichText::new(t.desk_exchange_in_person_detail())
            .small()
            .color(weak),
    );
    if crate::alt_keys::button(ui, icons::QR_CODE_2, t.desk_exchange_in_person(), text).clicked() {
        actions.push(ProfileAction::Exchange);
    }
}

/// "Add a person from a link" (#107): the field the link is pasted into,
/// as one from an earlier version or a QR's text, what opening it came
/// to under it when it added nobody, red for a link that holds no card,
/// the button, and that a card file dropped onto the window adds the
/// person too (#144). Enter in the field opens it too. The code under
/// another Device's Profile QR pasted there exchanges both Profiles
/// (obf-1332): while it connects the field and the button wait, and how
/// it failed shows under the field, red.
pub fn add_person(ui: &mut Ui, t: &L10n, form: &mut CardForm, actions: &mut Vec<ProfileAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    ui.label(RichText::new(t.person_add_link()).color(text));
    let field = ui.add_enabled(
        !form.exchanging,
        crate::theme::field(ui, &mut form.link)
            .id(Id::unique("profile card link"))
            .desired_width(320.0),
    );
    crate::text_menu::show(ui, t, &field, &form.link);
    field.widget_info(|| WidgetInfo::labeled(Role::TextInput, true, t.person_add_link()));
    if field.changed() {
        form.failed = None;
    }
    let typed = !form.link.trim().is_empty() && !form.exchanging;
    if typed && field.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter)) {
        actions.push(ProfileAction::OpenCard);
    }
    if let Some(answer) = form.answer.and_then(|taken| card_answer(t, taken)) {
        let colour = if form.answer == Some(CardTaken::Unreadable) {
            ui.visuals().error_fg_color
        } else {
            text
        };
        ui.label(RichText::new(answer).color(colour));
    }
    if let Some(failed) = form.failed {
        exchange_failed(ui, t, failed);
    }
    if form.exchanging {
        ui.horizontal(|ui| {
            ui.add(egui::Spinner::new());
            ui.label(RichText::new(t.desk_exchange_connecting()).color(weak));
        });
    }
    let words = t.person_add_from_link();
    let open = egui::Button::new(RichText::new(words).color(text));
    if crate::alt_keys::add_enabled(ui, typed, open, icons::PERSON_ADD, words, text).clicked() {
        actions.push(ProfileAction::OpenCard);
    }
    ui.label(RichText::new(t.person_add_file_hint()).small().color(weak));
    ui.label(
        RichText::new(t.desk_person_add_code_hint())
            .small()
            .color(weak),
    );
}

/// What a card that added nobody says under the field; none for one that
/// added, updated or found the person, whose Profile opens instead. Only
/// a card file is of a later format, never a pasted link.
pub fn card_answer(t: &L10n, taken: CardTaken) -> Option<&str> {
    match taken {
        CardTaken::Added | CardTaken::Updated | CardTaken::Unchanged => None,
        CardTaken::Own => Some(t.card_own()),
        CardTaken::Blocked => Some(t.card_blocked()),
        CardTaken::Refused => Some(t.card_refused()),
        CardTaken::Unreadable => Some(t.card_unreadable()),
        CardTaken::NeedsUpdate => Some(t.sent_item_needs_update()),
    }
}

/// The page to exchange Profiles in person (obf-1331): on top the own
/// Profile's QR (#107) of an exchange nearby (obf-1332, ADR 0088), the
/// small code that only starts the connection, whatever the Profile
/// holds, with what the other person does with it and that both need the
/// same network; the code as text to copy, for a computer to paste; and
/// how the last exchange through it failed, red. Under it, as the phone
/// has its camera there, the field for the other Device's code, which
/// exchanges both Profiles on the button or Enter: while it connects the
/// field and the button wait, and how it failed shows under the field,
/// red. Whichever side starts first starts the exchange.
pub fn exchange_page(
    ui: &mut Ui,
    t: &L10n,
    shown: &mut ExchangeShown,
    actions: &mut Vec<ProfileAction>,
) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    crate::design::dialog_title(ui, t.desk_exchange_in_person());
    ui.vertical_centered(|ui| {
        crate::sync_view::qr(
            ui,
            &shown.code,
            qrcode::EcLevel::M,
            320.0,
            Some(t.desk_exchange_my_qr()),
        );
    });
    ui.label(RichText::new(t.desk_exchange_hint()).color(text));
    ui.add_space(8.0);
    ui.add(egui::Label::new(RichText::new(&shown.code).monospace().color(text)).selectable(true));
    if crate::alt_keys::button(ui, icons::COPY, t.sync_copy_code(), text).clicked() {
        ui.ctx().copy_text(shown.code.clone());
    }
    if let Some(failed) = shown.failed {
        ui.add_space(8.0);
        exchange_failed(ui, t, failed);
    }
    ui.add_space(8.0);
    ui.separator();
    ui.label(RichText::new(t.desk_exchange_their_code()).strong());
    let field = ui.add_enabled(
        !shown.exchanging,
        crate::theme::field(ui, &mut shown.typed)
            .id(Id::unique("exchange their code"))
            .desired_width(320.0),
    );
    crate::text_menu::show(ui, t, &field, &shown.typed);
    field.widget_info(|| WidgetInfo::labeled(Role::TextInput, true, t.desk_exchange_their_code()));
    if field.changed() {
        shown.typed_failed = None;
    }
    let typed = !shown.typed.trim().is_empty() && !shown.exchanging;
    if typed && field.lost_focus() && ui.input(|i| i.key_pressed(egui::Key::Enter)) {
        actions.push(ProfileAction::ExchangeTyped);
    }
    ui.label(
        RichText::new(t.desk_exchange_their_code_hint())
            .small()
            .color(weak),
    );
    if let Some(failed) = shown.typed_failed {
        exchange_failed(ui, t, failed);
    }
    if shown.exchanging {
        ui.horizontal(|ui| {
            ui.add(egui::Spinner::new());
            ui.label(RichText::new(t.desk_exchange_connecting()).color(weak));
        });
    }
    let words = t.desk_exchange_start();
    let start = egui::Button::new(RichText::new(words).color(text));
    if crate::alt_keys::add_enabled(ui, typed, start, icons::PERSON_ADD, words, text).clicked() {
        actions.push(ProfileAction::ExchangeTyped);
    }
}

/// "Which one is you?" (ADR 0017): this Device's Profile and the other
/// one, each with its picture, name and short code and a button that
/// keeps it, and "Later", which leaves the question in the Profile dialog.
pub fn question_form(
    ui: &mut Ui,
    t: &L10n,
    views: (&mut ProfileView, &mut ProfileView),
    mine: (Option<&Profile>, Option<&str>),
    other: &ProfileChoice,
    actions: &mut Vec<ProfileAction>,
) {
    let text = ui.visuals().text_color();
    crate::design::dialog_title(ui, t.profile_which_title());
    ui.label(RichText::new(t.profile_which_text()).color(text));
    let (own_view, other_view) = views;
    let choices = [
        (
            own_view,
            mine.0,
            mine.1.unwrap_or_default(),
            t.profile_which_this_device(),
            true,
        ),
        (
            other_view,
            Some(&other.profile),
            other.code.as_str(),
            t.profile_which_other_device(),
            false,
        ),
    ];
    for (view, profile, code, place, keep_mine) in choices {
        ui.group(|ui| {
            ui.set_width(ui.available_width());
            ui.horizontal(|ui| {
                let name = display_name(t, profile.map_or("", |p| p.name.as_str()));
                avatar(ui, view, profile, 56.0, name);
                ui.add_space(12.0);
                ui.vertical(|ui| {
                    ui.label(RichText::new(name).strong());
                    ui.label(RichText::new(code).monospace().color(text));
                    ui.label(
                        RichText::new(place)
                            .small()
                            .color(ui.visuals().weak_text_color()),
                    );
                    if crate::alt_keys::button(
                        ui,
                        icons::PERSON_SEARCH,
                        t.profile_which_pick(),
                        text,
                    )
                    .clicked()
                    {
                        actions.push(ProfileAction::Answer(keep_mine));
                    }
                });
            });
        });
    }
    if crate::alt_keys::button(ui, icons::LATER, t.profile_which_later(), text).clicked() {
        actions.push(ProfileAction::Later);
    }
}

/// The page that picks the square of a new picture: the picture, the
/// square on it following the mouse, a slider for its size, and the
/// buttons that take it or leave.
pub fn square_page(ui: &mut Ui, t: &L10n, square: &mut Square, actions: &mut Vec<ProfileAction>) {
    let text = ui.visuals().text_color();
    let weak = ui.visuals().weak_text_color();
    crate::design::dialog_title(ui, t.profile_crop_title());
    ui.label(RichText::new(t.profile_crop_hint()).color(weak));
    ui.add_space(8.0);
    let texture = match &square.texture {
        Some(texture) => texture.clone(),
        None => {
            let Some(image) = pixels(&square.source, 1024) else {
                actions.push(ProfileAction::CancelSquare);
                return;
            };
            let size = [image.width() as usize, image.height() as usize];
            let texture = ui.ctx().load_texture(
                "profile square",
                ColorImage::from_rgba_unmultiplied(size, image.as_raw()),
                TextureOptions::LINEAR,
            );
            square.texture = Some(texture.clone());
            texture
        }
    };
    let room = ui.available_width().clamp(120.0, 480.0);
    let scale = (room / square.width as f32).min(room / square.height as f32);
    let shown = egui::vec2(square.width as f32 * scale, square.height as f32 * scale);
    let (rect, response) = ui.allocate_exact_size(shown, Sense::drag());
    egui::Image::new(&texture).paint_at(ui, rect);
    let picked = Rect::from_min_size(
        rect.min + egui::vec2(square.left * scale, square.top * scale),
        egui::vec2(square.edge * scale, square.edge * scale),
    );
    let painter = ui.painter_at(rect);
    let dim = Color32::from_black_alpha(150);
    for part in [
        Rect::from_min_max(rect.min, egui::pos2(rect.max.x, picked.min.y)),
        Rect::from_min_max(egui::pos2(rect.min.x, picked.max.y), rect.max),
        Rect::from_min_max(
            egui::pos2(rect.min.x, picked.min.y),
            egui::pos2(picked.min.x, picked.max.y),
        ),
        Rect::from_min_max(
            egui::pos2(picked.max.x, picked.min.y),
            egui::pos2(rect.max.x, picked.max.y),
        ),
    ] {
        painter.rect_filled(part, 0.0, dim);
    }
    painter.rect_stroke(
        picked,
        0.0,
        Stroke::new(2.0, ui.visuals().selection.stroke.color),
        StrokeKind::Inside,
    );
    if response.dragged() {
        let delta = response.drag_delta() / scale;
        square.place(square.left + delta.x, square.top + delta.y, square.edge);
    }
    ui.add_space(8.0);
    let shortest = square.width.min(square.height) as f32;
    let mut edge = square.edge;
    let slider = ui.add(
        egui::Slider::new(&mut edge, 64.0_f32.min(shortest)..=shortest)
            .show_value(false)
            .text(RichText::new(t.profile_crop_size()).color(text)),
    );
    if slider.changed() {
        let grow = (square.edge - edge) / 2.0;
        square.place(square.left + grow, square.top + grow, edge);
    }
    ui.add_space(8.0);
    crate::dialog_box::buttons(ui, |ui| {
        if theme::main_action(ui, true, icons::CHECK, t.profile_crop_use()) {
            actions.push(ProfileAction::UseSquare);
        }
        if design::row_button(ui, icons::CLOSE, t.cancel()).clicked() {
            actions.push(ProfileAction::CancelSquare);
        }
    });
}

#[cfg(test)]
mod tests;
