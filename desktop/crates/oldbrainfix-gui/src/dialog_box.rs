//! The frame of every small dialog (obf-1302, UI laws "Desktop ▸
//! Dialogs"): as big as its content needs, in the proportions of the
//! window, at most 90 % of it either way; beyond that its content
//! scrolls inside and its row of buttons stays at its bottom.
//!
//! The width is found in a measuring pass, egui's sizing pass, as a
//! dialog opens, as what it asks changes and as the window is resized:
//! its content laid out at [`NARROWEST`], unseen, gives the room it
//! needs, and the dialog takes the width that gives that room the
//! window's proportions; content that cannot wrap there (a row that
//! does not fit, a picture) widens it further. Between those passes the
//! width stays put and only the height follows the content.

use std::hash::Hash;

use egui::{
    Align, Context, Frame, Id, LayerId, Layout, ModalResponse, Order, Rect, ScrollArea, Ui,
    UiBuilder, Vec2, vec2,
};

/// The share of the window a dialog takes at most, either way.
pub const MOST: f32 = 0.9;

/// The narrowest a dialog's content is laid out, unless the window is
/// narrower; also where the measuring pass lays it out.
pub const NARROWEST: f32 = 320.0;

/// The room between the content and the row of buttons.
const GAP: f32 = 10.0;

/// What the last frames measured of a dialog, kept by its id.
#[derive(Clone, Copy)]
struct Measure {
    /// What the dialog asked when it was measured.
    key: Id,
    /// The window's size then.
    window: Vec2,
    /// The pass it was measured in, so that a pass run again in the same
    /// frame does not measure it again.
    pass_frame: u64,
    /// The width of its content.
    width: f32,
    /// The height of its content, all of it, of the frame before.
    body: f32,
    /// The height of its row of buttons, of the frame before.
    buttons: f32,
    /// The size of the whole dialog, of the frame before.
    outer: Vec2,
}

/// Where the row of buttons of the dialog drawn now goes, while its
/// content is drawn.
#[derive(Clone, Copy)]
struct Slot {
    rect: Rect,
    clip: Rect,
    /// The row drawn there: its size, once drawn.
    drawn: Option<Vec2>,
}

fn slot_id() -> Id {
    Id::unique("dialog box buttons")
}

/// The most room a dialog's frame may take in `ctx`'s window: 90 % of it
/// either way.
pub fn most(ctx: &Context) -> Vec2 {
    ctx.content_rect().size() * MOST
}

/// Shows the modal dialog `id` in `frame` with `body` as its content,
/// sized as this module says. `key` names what it asks: a new key
/// measures it again. The body draws its row of buttons with [`buttons`].
pub fn show<R>(
    ctx: &Context,
    (id, key): (Id, impl Hash + std::fmt::Debug),
    frame: Frame,
    body: impl FnOnce(&mut Ui) -> R,
) -> ModalResponse<R> {
    let key = id.with(key);
    let window = ctx.content_rect().size();
    let room = (most(ctx) - frame.total_margin().sum()).max(Vec2::ZERO);
    let store = id.with("dialog box measure");
    let was = ctx.data(|d| d.get_temp::<Measure>(store));
    let frame_nr = ctx.cumulative_frame_nr();
    let opened = !ctx.memory(|m| {
        m.areas()
            .visible_last_frame(&LayerId::new(Order::Foreground, id))
    });
    let mut measure = was.unwrap_or(Measure {
        key,
        window,
        pass_frame: frame_nr,
        width: NARROWEST,
        body: 0.0,
        buttons: 0.0,
        outer: Vec2::ZERO,
    });
    let measuring = match was {
        None => true,
        Some(was) => {
            was.key != key || was.window != window || (opened && was.pass_frame != frame_nr)
        }
    };
    let width = if measuring {
        NARROWEST.min(room.x)
    } else {
        measure.width.min(room.x)
    };
    let modal = egui::Modal::new(id).frame(frame).show(ctx, |ui| {
        ui.set_width(width);
        // Room to grow into: its Area offers only the size it had.
        ui.set_max_height(room.y);
        ui.spacing_mut().item_spacing.y = GAP;
        let builder = if measuring {
            UiBuilder::new().sizing_pass().invisible()
        } else {
            UiBuilder::new()
        };
        ui.scope_builder(builder, |ui| {
            // The content within the room left over by the buttons; the
            // row under it where it was, drawn again where that moved.
            let gap = if measure.buttons > 0.0 { GAP } else { 0.0 };
            let high = (room.y - measure.buttons - gap).max(0.0);
            let shown = if measuring {
                high
            } else {
                measure.body.min(high)
            };
            let top = ui.cursor().top();
            let left = ui.max_rect().left();
            let row = Rect::from_min_size(
                egui::pos2(left, top + shown + gap),
                vec2(width, measure.buttons),
            );
            let clip = ui.clip_rect();
            ui.data_mut(|d| {
                d.insert_temp(
                    slot_id(),
                    Slot {
                        rect: row,
                        clip,
                        drawn: None,
                    },
                );
            });
            let scrolled = ScrollArea::vertical()
                .id_salt("dialog box")
                .auto_shrink([false, true])
                .max_height(high)
                .show(ui, body);
            let drawn = ui
                .data(|d| d.get_temp::<Slot>(slot_id()))
                .and_then(|s| s.drawn);
            ui.data_mut(|d| d.remove::<Slot>(slot_id()));
            // The row's room, the item spacing of GAP above it.
            if let Some(size) = drawn {
                ui.allocate_space(vec2(width, size.y));
            }
            let content = scrolled.content_size;
            let inner = scrolled.inner;
            let buttons = drawn.unwrap_or(Vec2::ZERO);
            let wide = content.x.max(buttons.x);
            let mut moved = false;
            if measuring {
                // The room it needs at its narrowest, in the window's
                // proportions.
                let measured = wide.max(width);
                let all = content.y + if drawn.is_some() { GAP } else { 0.0 } + buttons.y;
                let proportion = if window.y > 0.0 {
                    window.x / window.y
                } else {
                    1.0
                };
                let fitting = (measured * all * proportion).sqrt();
                measure.width = fitting.max(wide).max(NARROWEST).min(room.x);
                // As high as the same room is at that width.
                let body = content.y * measured / measure.width.max(1.0);
                measure.body = body;
                measure.key = key;
                measure.window = window;
                measure.pass_frame = frame_nr;
                moved = true;
            }
            if !measuring {
                moved |= (content.y - measure.body).abs() > 0.5;
                measure.body = content.y;
            }
            moved |= (buttons.y - measure.buttons).abs() > 0.5;
            moved |= (content.y.min(high) - shown).abs() > 0.5;
            measure.buttons = buttons.y;
            if moved {
                // Drawn again before it shows, where egui allows.
                ui.ctx().request_discard("a dialog measured (obf-1302)");
                ui.ctx().request_repaint();
            }
            inner
        })
        .inner
    });
    // Its Area centres it by the size it had before: once more where that
    // changed.
    let outer = modal.response.rect.size();
    if (outer - measure.outer).length() > 0.5 {
        ctx.request_discard("a dialog resized (obf-1302)");
        ctx.request_repaint();
    }
    measure.outer = outer;
    ctx.data_mut(|d| d.insert_temp(store, measure));
    modal
}

/// The row of buttons of a dialog: at the bottom of the dialog drawn now,
/// under its content, which scrolls when the window is too small;
/// outside one, in place. A wrapping row, left to right; what `row`
/// gives back.
pub fn buttons<R>(ui: &mut Ui, row: impl FnOnce(&mut Ui) -> R) -> R {
    let slot = ui
        .data(|d| d.get_temp::<Slot>(slot_id()))
        .filter(|s| s.drawn.is_none());
    let Some(slot) = slot else {
        return ui.horizontal_wrapped(row).inner;
    };
    let layout = Layout::left_to_right(Align::Center).with_main_wrap(true);
    let mut child = ui.new_child(
        UiBuilder::new()
            .id_salt("dialog box buttons")
            .max_rect(slot.rect)
            .layout(layout),
    );
    child.set_clip_rect(slot.clip);
    let inner = row(&mut child);
    let size = child.min_rect().size();
    ui.data_mut(|d| {
        d.insert_temp(
            slot_id(),
            Slot {
                drawn: Some(size),
                ..slot
            },
        );
    });
    inner
}
