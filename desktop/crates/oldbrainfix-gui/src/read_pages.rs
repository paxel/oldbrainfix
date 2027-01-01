//! Long Notes read in pages (obf-1240, ADR 0074), as the phone reads
//! them on a card: a Plain Note's own text, where it reads in the Note
//! dialog and in a Note window's reading view, shows a page of about
//! [`text_pages::LINES`] lines, the core's pages, with Back, "Page 2 of
//! 5" and Next under it, then Whole Note, which shows the whole text on
//! every long Note of this Device until "Read in pages" ([`WHOLE`]). The
//! page read is kept in memory by Note, so the text edited opens there
//! ([`reveal`]); the current place of the find bar turns to its page.

use std::sync::Arc;

use egui::cache::{ComputerMut, FrameCache};
use egui::{Context, Id, Ui};
use oldbrainfix_core::text_pages::{self, TextPage};
use oldbrainfix_core::{Store, text_format};

use crate::design;
use crate::find_marks;
use crate::icons;
use crate::l10n::L10n;
use crate::spotlight;

/// The local setting that shows a long Note's text whole instead of in
/// pages (ADR 0008): "true" while it does; nothing kept reads it in
/// pages, the default. The phone's key.
pub const WHOLE: &str = "readWholeNote";

/// Where whether this Device shows long Notes whole lies in the
/// context's memory, read from the store once.
fn whole_id() -> Id {
    Id::unique("read whole")
}

/// Whether `store`'s Device shows long Notes whole; in pages where it
/// cannot tell.
pub fn whole(ctx: &Context, store: &Store) -> bool {
    if let Some(on) = ctx.data(|d| d.get_temp::<bool>(whole_id())) {
        return on;
    }
    let on = store.local_setting(WHOLE).ok().flatten().as_deref() == Some("true");
    ctx.data_mut(|d| d.insert_temp(whole_id(), on));
    on
}

/// Keeps whether `store`'s Device shows long Notes whole.
pub fn set_whole(store: &Store, on: bool) -> oldbrainfix_core::Result<()> {
    match on {
        true => store.set_local_setting(WHOLE, "true"),
        false => store.remove_local_setting(WHOLE),
    }
}

/// What a button under a paged text asks.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Asked {
    /// Shows the whole text on every long Note, or in pages again.
    Whole(bool),
}

/// The page of a text shown now: its bytes, its number and how many
/// there are.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Shown {
    pub range: (usize, usize),
    pub page: usize,
    pub pages: usize,
}

/// Where the first line of the page of the Note `of` read now lies in
/// the context's memory, and whether its text is to show it once edited.
fn line_id(of: &str) -> Id {
    Id::unique(("read page", of))
}

fn reveal_id(of: &str) -> Id {
    Id::unique(("read page reveal", of))
}

/// The first line of the page of the Note `of` read now; 0 on its first.
pub fn line(ctx: &Context, of: &str) -> usize {
    ctx.data(|d| d.get_temp::<usize>(line_id(of))).unwrap_or(0)
}

fn set_line(ctx: &Context, of: &str, line: usize) {
    ctx.data_mut(|d| d.insert_temp(line_id(of), line));
}

/// Asks the text of the Note `of`, once edited, to show the page read:
/// as it opens to be edited from it.
pub fn ask_reveal(ctx: &Context, of: &str) {
    if line(ctx, of) > 0 {
        ctx.data_mut(|d| d.insert_temp(reveal_id(of), true));
    }
}

/// Where the edited `text` of the Note `of` is to show the page read,
/// in bytes, once: the start of that page's first line. None while it
/// was not asked or the first page was read.
pub fn reveal(ctx: &Context, of: &str, text: &str) -> Option<usize> {
    let asked = ctx.data_mut(|d| d.remove_temp::<bool>(reveal_id(of)))?;
    let line = line(ctx, of);
    (asked && line > 0).then(|| {
        text_pages::span(
            text,
            TextPage {
                first: line,
                last: line,
            },
        )
        .0
    })
}

/// Splits each text into its pages once while it is drawn frame after
/// frame.
#[derive(Default)]
struct Pager;

impl ComputerMut<(&str, &str), Arc<Vec<TextPage>>> for Pager {
    fn compute(&mut self, (text, format): (&str, &str)) -> Arc<Vec<TextPage>> {
        Arc::new(text_pages::of(text, format == text_format::MARKDOWN))
    }
}

/// The pages of `text` in `format`.
fn pages_of(ctx: &Context, text: &str, format: &str) -> Arc<Vec<TextPage>> {
    ctx.memory_mut(|m| {
        m.caches
            .cache::<FrameCache<Arc<Vec<TextPage>>, Pager>>()
            .get((text, format))
            .clone()
    })
}

/// The page of the text `text` in `format` of the Note `of` to show: the
/// one read, or the one of the find bar's current place while that is
/// still to come into view. None for a text of one page, or with
/// `whole`.
pub fn shown(ctx: &Context, of: &str, (text, format): (&str, &str), whole: bool) -> Option<Shown> {
    let pages = pages_of(ctx, text, format);
    if pages.len() < 2 || whole {
        return None;
    }
    if let Some((hits, marks)) = find_marks::hits(ctx, text, format)
        && marks.reveal
        && let Some(hit) = hits.current(&marks).and_then(|at| hits.found.get(at))
    {
        let page = text_pages::at(
            &pages,
            oldbrainfix_core::markdown::line_at(text, hit.source.0),
        );
        if let Some(found) = pages.get(page) {
            set_line(ctx, of, found.first);
        }
    }
    let page = text_pages::at(&pages, line(ctx, of));
    Some(Shown {
        range: text_pages::span(text, *pages.get(page)?),
        page,
        pages: pages.len(),
    })
}

/// Whether the text `text` in `format` has more than one page.
pub fn paged(ctx: &Context, text: &str, format: &str) -> bool {
    pages_of(ctx, text, format).len() > 1
}

/// The row under the page `shown` of the text `text` in `format` of the
/// Note `of`: Back and Next, greyed on the first and the last page, the
/// page number between them, then Whole Note; turning a page keeps it
/// and gives true, so what shows it comes back to its top. Under a text
/// shown whole that has pages (`shown` none), Read in pages alone.
pub fn row(
    ui: &mut Ui,
    t: &L10n,
    (of, text, format): (&str, &str, &str),
    shown: Option<Shown>,
) -> (Option<Asked>, bool) {
    let mut asked = None;
    let mut turned = false;
    let Some(shown) = shown else {
        if paged(ui.ctx(), text, format)
            && design::text_button(ui, icons::EXPAND_LESS, t.read_in_pages()).clicked()
        {
            ui.ctx().data_mut(|d| d.insert_temp(whole_id(), false));
            asked = Some(Asked::Whole(false));
        }
        return (asked, turned);
    };
    let pages = pages_of(ui.ctx(), text, format);
    let mut turn = |ui: &Ui, page: usize| {
        if let Some(to) = pages.get(page) {
            set_line(ui.ctx(), of, to.first);
            turned = true;
        }
    };
    crate::pictograms::wrapped(ui, |ui| {
        let turns = ui.horizontal(|ui| {
            let first = shown.page == 0;
            if ui
                .add_enabled_ui(!first, |ui| {
                    design::text_button(ui, icons::CHEVRON_LEFT, t.read_page_back())
                })
                .inner
                .clicked()
            {
                turn(ui, shown.page.saturating_sub(1));
            }
            let said = t.read_page_of(shown.page.saturating_add(1) as i64, shown.pages as i64);
            ui.label(said);
            let last = shown.page.saturating_add(1) >= shown.pages;
            if ui
                .add_enabled_ui(!last, |ui| {
                    design::text_button(ui, icons::CHEVRON_RIGHT, t.read_page_next())
                })
                .inner
                .clicked()
            {
                turn(ui, shown.page.saturating_add(1));
            }
        });
        // Its tip in the Note dialog (obf-1240).
        spotlight::anchor(ui, "note-read-pages", turns.response.rect);
        if design::text_button(ui, icons::EXPAND_MORE, t.read_whole_note()).clicked() {
            ui.ctx().data_mut(|d| d.insert_temp(whole_id(), true));
            asked = Some(Asked::Whole(true));
        }
    });
    (asked, turned)
}
