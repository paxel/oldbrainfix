//! "Import these events?" (obf-1407): what an attached calendar file
//! holds before it is imported. First the events that become Reminders,
//! each with its title, when it happens in the words a Reminder's badge
//! has ([`schedule_text`]) and, for a time in a named zone, that it is
//! taken as written; then those not imported, each with why.
//!
//! A file can hold hundreds of events: the list is lines of one height,
//! of which only those in view are laid out. One too long for the dialog
//! is cut short and shows whole while pointed at.

use egui::{Align, Label, Layout, RichText, ScrollArea, Sense, TextStyle, Ui, UiBuilder, vec2};
use oldbrainfix_core::calendar_files::{CalendarFileEvent, CalendarSkip};

use crate::l10n::L10n;
use crate::schedule_text::{day_text, schedule_text};

/// How wide the list is.
const LIST_WIDTH: f32 = 480.0;
/// How tall it grows before it scrolls.
const LIST_HEIGHT: f32 = 320.0;
/// The room between two lines.
const LINE_GAP: f32 = 2.0;

/// One line of the list.
#[derive(Debug, Clone, PartialEq, Eq)]
enum Line {
    /// An event's title, or a heading.
    Strong(String),
    /// What is said of the event above it.
    Weak(String),
    /// The room before a heading.
    Blank,
}

/// The events of a calendar file as the dialog shows them.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Preview {
    /// How many are imported.
    pub becoming: usize,
    lines: Vec<Line>,
}

impl Preview {
    pub fn of(t: &L10n, events: &[CalendarFileEvent]) -> Preview {
        let mut lines = Vec::new();
        let mut becoming: usize = 0;
        for event in events.iter().filter(|e| e.skip.is_none()) {
            becoming = becoming.saturating_add(1);
            lines.push(Line::Strong(event.title.clone()));
            if let Some(schedule) = event.schedule() {
                lines.push(Line::Weak(schedule_text(t, &schedule)));
            }
            if let Some(zone) = &event.zone {
                lines.push(Line::Weak(t.calendar_event_zone(zone)));
            }
        }
        let mut heading = false;
        for event in events {
            let Some(skip) = event.skip else {
                continue;
            };
            if !heading {
                heading = true;
                if becoming > 0 {
                    lines.push(Line::Blank);
                }
                let words = t.attachment_import_events_skipped();
                lines.push(Line::Strong(words.to_string()));
            }
            // One without a title goes by its day, without either by why.
            let day = || event.start.map(|start| day_text(t, start.day));
            let named = (!event.title.is_empty()).then(|| event.title.clone());
            lines.extend(named.or_else(day).map(Line::Strong));
            lines.push(Line::Weak(reason(t, skip).to_string()));
        }
        Preview { becoming, lines }
    }

    /// Draws the line over the events and the list of them.
    pub fn show(&self, ui: &mut Ui, t: &L10n) {
        ui.set_width(LIST_WIDTH);
        let text = ui.visuals().text_color();
        let weak = ui.visuals().weak_text_color();
        let over = if self.becoming > 0 {
            t.attachment_import_events_become()
        } else {
            t.attachment_import_no_events()
        };
        ui.label(RichText::new(over).color(text));
        if self.lines.is_empty() {
            return;
        }
        let height = ui.text_style_height(&TextStyle::Body);
        ui.scope(|ui| {
            ui.spacing_mut().item_spacing.y = LINE_GAP;
            ScrollArea::vertical()
                .id_salt("calendar events")
                .auto_shrink([false, true])
                .max_height(LIST_HEIGHT)
                .show_rows(ui, height, self.lines.len(), |ui, shown| {
                    for line in self.lines.get(shown).unwrap_or_default() {
                        // Of one height, whatever its letters need.
                        let size = vec2(ui.available_width(), height);
                        let (rect, _) = ui.allocate_exact_size(size, Sense::hover());
                        let words = match line {
                            Line::Strong(words) => RichText::new(words).strong(),
                            Line::Weak(words) => RichText::new(words).color(weak),
                            Line::Blank => continue,
                        };
                        let row = UiBuilder::new()
                            .max_rect(rect)
                            .layout(Layout::left_to_right(Align::Center));
                        ui.new_child(row).add(Label::new(words).truncate());
                    }
                });
        });
    }
}

/// Why an event is not imported, in words.
fn reason(t: &L10n, skip: CalendarSkip) -> &'static str {
    match skip {
        CalendarSkip::Cancelled => t.calendar_skip_cancelled(),
        CalendarSkip::NoStart => t.calendar_skip_no_start(),
        CalendarSkip::NoTitle => t.calendar_skip_no_title(),
        CalendarSkip::Repetition => t.calendar_skip_repetition(),
        CalendarSkip::Past => t.calendar_skip_past(),
        CalendarSkip::Already => t.calendar_skip_already(),
    }
}
