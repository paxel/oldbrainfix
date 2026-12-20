//! What Ctrl+Z and Edit ▸ Undo take back on the desktop (#268, Q646
//! (c)): the last delete of what can be restored, check-off, Skip or
//! Tomorrow (#269), filing or Merge, Split to own Note (obf-1236), a
//! Section deleted or its Merge undone from its ⋮ (obf-1349), or the
//! removal of a Relation (obf-1237) or of a payee rule (obf-1246), a
//! bank statement imported (obf-1247), or a Join of two Persons
//! (obf-1281), in place of asking before it. Deleting what comes back asks
//! nothing; deleting for good still asks once. The cards selected and
//! moved to the trash or merged together come back with one (#273).
//!
//! An undo uses the restore the cores have and writes nothing more than
//! it does. Where a sync, the Trash or another step got there first and
//! nothing is left to bring back, it does nothing.

use oldbrainfix_core::account_categories::AccountCategories;
use oldbrainfix_core::account_notes::AccountNotes;
use oldbrainfix_core::account_statements::AccountStatements;
use oldbrainfix_core::person_join::{JoinDone, PersonJoin};
use oldbrainfix_core::relations::{Relations, keys as relation_keys, kinds as relation_kinds};
use oldbrainfix_core::{
    Checklists, Frogs, Notes, Occurrence, Places, Routines, ShoppingLists, Store, Tallies,
};

/// The one thing the next undo takes back.
#[derive(Debug, Clone, PartialEq)]
pub enum Undo {
    /// A Note moved to the trash, with its Routines and Reminders.
    Note(String),
    /// The Notes selected and moved to the trash together, each with its
    /// Routines and Reminders (#273).
    Notes(Vec<String>),
    /// A Routine or Reminder moved to the trash on its own.
    Routine(String),
    /// A Frog moved to the trash.
    Frog(String),
    /// A Tally entry removed.
    Entry(String),
    /// A Transaction of an Account removed (obf-1245).
    Transaction(String),
    /// The Transactions a bank statement's import added (obf-1247): its
    /// undo removes those still there.
    Statement(Vec<String>),
    /// The Line `id` of the Checklist, or with `shopping` the Shopping
    /// List, of the Note `note`, deleted.
    Line {
        note: String,
        id: String,
        shopping: bool,
    },
    /// The "From …" badge of the Note removed.
    PackFrom(String),
    /// The Note with this id merged into another.
    Merge(String),
    /// The Notes selected and merged into another together (#273).
    Merged(Vec<String>),
    /// An Amend's Section moved to the trash from its ⋮ (obf-1349).
    Section(String),
    /// The Section of the Note `note`, merged into `into`, moved to the
    /// trash from its ⋮, its Merge undone (obf-1349): its undo restores
    /// it and merges it again.
    MergedSection { note: String, into: String },
    /// The Merge of the Note `note` into `into` undone from its Section's
    /// ⋮ (obf-1349): its undo merges it again.
    Unmerged { note: String, into: String },
    /// The Occurrence of the Routine checked off, and the Note that went
    /// to the trash with it, if one did (#211, #215).
    Done {
        routine: String,
        occurrence: Occurrence,
        trashed: Option<String>,
    },
    /// The Occurrence of the Routine skipped, by Skip or by Tomorrow
    /// (#269); its undo takes the skip back, and an Occurrence Tomorrow
    /// added goes with it.
    Skip {
        routine: String,
        occurrence: Occurrence,
    },
    /// The Frog checked off.
    FrogEaten(String),
    /// Notes filed, each with the Area or Topic it was in before, or
    /// none when it was filed nowhere.
    Filed(Vec<(String, Option<String>)>),
    /// Split to own Note (obf-1236): the Note or Section `from` whose
    /// text, stored as `text` before, gave the Note `made`. Its undo puts
    /// the text back and `made` in the trash, in one batch.
    Split {
        from: String,
        text: String,
        made: String,
    },
    /// The Relation of `kind` with `note` the Note `holder` held to the
    /// Note `target`, removed (obf-1237). Its undo gives `holder` the same
    /// Relation again, under a new id.
    Relation {
        holder: String,
        target: String,
        kind: String,
        note: String,
    },
    /// The payee rule of the payee key `payee`, which gave the category
    /// `category`, removed on the Payee rules (obf-1246, obf-1283).
    PayeeRule { payee: String, category: String },
    /// Two Persons joined on the People page (obf-1281): its undo brings
    /// the other back and every value the Join wrote that is still so.
    Join(JoinDone),
}

impl Undo {
    /// Takes it back as far as it still can be.
    pub fn apply(self, store: &Store) -> oldbrainfix_core::Result<()> {
        match self {
            Undo::Note(id) => restore_note(store, &id)?,
            Undo::Join(done) => PersonJoin::new(store).undo(&done)?,
            Undo::Notes(ids) => {
                store.batch(|| ids.iter().try_for_each(|id| restore_note(store, id)))?;
            }
            Undo::Routine(id) => {
                let routines = Routines::new(store);
                if routines.by_id(&id)?.is_some_and(|r| r.is_trashed())
                    && store.may_change_routine(&id)?
                {
                    routines.restore(&id)?;
                }
            }
            Undo::Frog(id) => {
                let frogs = Frogs::new(store);
                if frogs.by_id(&id)?.is_some_and(|f| f.is_trashed())
                    && store.may_manage(store.area_of(&id)?.as_deref())?
                {
                    frogs.restore(&id)?;
                }
            }
            Undo::Entry(id) => {
                let tallies = Tallies::new(store);
                if tallies.entry_by_id(&id)?.is_some_and(|e| e.is_trashed())
                    && store.may_change(&id)?
                {
                    tallies.restore_entry(&id)?;
                }
            }
            Undo::Transaction(id) => {
                let accounts = AccountNotes::new(store);
                if accounts
                    .transaction_by_id(&id)?
                    .is_some_and(|t| t.is_trashed)
                    && store.may_change(&id)?
                {
                    accounts.restore_transaction(&id)?;
                }
            }
            Undo::Statement(added) => AccountStatements::new(store).undo_import(&added)?,
            Undo::Line { note, id, shopping } => restore_line(store, &note, &id, shopping)?,
            Undo::PackFrom(note) => {
                if store.pack_from(&note)?.is_none() && store.may_change(&note)? {
                    store.restore_pack_from(&note)?;
                }
            }
            Undo::Merge(id) => {
                let notes = Notes::new(store);
                if notes.may_undo_merge(&id)? {
                    notes.undo_merge(&id)?;
                }
            }
            // Each one a sync or another step left merged.
            Undo::Merged(ids) => drop(Notes::new(store).undo_merge_all(&ids)?),
            Undo::Section(id) => {
                let trashed = store
                    .current(&id, oldbrainfix_core::notes::keys::TRASHED)?
                    .is_some();
                if trashed && store.may_change(&id)? {
                    Notes::new(store).restore_section(&id)?;
                }
            }
            Undo::MergedSection { note, into } => {
                Routines::new(store).restore_merged_note(&note, &into)?;
            }
            Undo::Unmerged { note, into } => {
                let notes = Notes::new(store);
                if notes.may_merge_into(&note, &into)? {
                    notes.merge(&note, &into)?;
                }
            }
            Undo::Done {
                routine,
                occurrence,
                trashed,
            } => {
                let routines = Routines::new(store);
                let done = routines
                    .by_id(&routine)?
                    .is_some_and(|r| r.done_at(&occurrence).is_some());
                if done && store.may_check_off(&routine)? {
                    // The Note first: a Reminder in the trash takes no
                    // uncheck, and it came back with its Note.
                    store.batch(|| {
                        if let Some(note) = &trashed {
                            restore_note(store, note)?;
                        }
                        let back = routines.by_id(&routine)?.is_some_and(|r| !r.is_trashed());
                        if back {
                            routines.unmark_done(&routine, &occurrence)?;
                        }
                        Ok(())
                    })?;
                }
            }
            Undo::Skip {
                routine,
                occurrence,
            } => {
                // A sync or another answer may have got there first.
                let routines = Routines::new(store);
                let skipped = routines
                    .by_id(&routine)?
                    .is_some_and(|r| r.skipped_at(&occurrence).is_some());
                if skipped && store.may_check_off(&routine)? {
                    routines.unskip(&routine, &occurrence)?;
                }
            }
            Undo::FrogEaten(id) => {
                let frogs = Frogs::new(store);
                if frogs.by_id(&id)?.is_some_and(|f| f.is_done()) && store.may_check_off(&id)? {
                    frogs.unmark_done(&id)?;
                }
            }
            Undo::Split { from, text, made } => {
                let notes = Notes::new(store);
                store.batch(|| {
                    let listed = notes.by_id(&made)?.is_some_and(|n| !n.is_trashed());
                    if listed && store.may_change(&made)? {
                        Routines::new(store).trash_note(&made)?;
                    }
                    match notes.by_id(&from)? {
                        Some(note) if !note.is_merged() => {
                            if !note.is_trashed() && store.may_change(&from)? {
                                notes.edit(&from, &text)?;
                            }
                        }
                        _ => {
                            if notes.section_by_id(&from)?.is_some()
                                && notes.may_edit_section(&from)?
                            {
                                notes.edit_section(&from, &text)?;
                            }
                        }
                    }
                    Ok(())
                })?;
            }
            Undo::Relation {
                holder,
                target,
                kind,
                note,
            } => {
                // Not where a sync made it again, or where the core would
                // refuse it now.
                let relations = Relations::new(store);
                let held = relations
                    .held_by(&holder)?
                    .iter()
                    .any(|r| r.target == target && r.kind == kind);
                if !held
                    && relation_kinds::is_name(&kind)
                    && note.len() <= relation_keys::MAX_NOTE_BYTES
                    && relations.may_relate(&holder, &target)?
                {
                    relations.relate(&holder, &target, &kind, &note)?;
                }
            }
            Undo::PayeeRule { payee, category } => {
                // Not where a sync or another Save gave the payee a rule
                // again.
                let categories = AccountCategories::new(store);
                if categories.category_for_payee(&payee)?.is_none() {
                    categories.set_payee_rule(&payee, Some(&category))?;
                }
            }
            Undo::Filed(moves) => {
                let notes = Notes::new(store);
                let places = Places::new(store);
                store.batch(|| {
                    for (note, place) in &moves {
                        let listed = notes.by_id(note)?.is_some_and(|n| !n.is_trashed());
                        if !listed {
                            continue;
                        }
                        match place {
                            Some(place) => {
                                if store.may_change(note)?
                                    && places.is_place(place)?
                                    && store.may_write_in(place)?
                                {
                                    notes.file(note, place)?;
                                }
                            }
                            // Back to Unsorted, where it came from.
                            None => {
                                if notes.may_unfile(note)? {
                                    notes.unfile(note)?;
                                }
                            }
                        }
                    }
                    Ok(())
                })?;
            }
        }
        Ok(())
    }
}

/// Brings the Note `id` back from the trash with its Routines and
/// Reminders, while it is there and this Device may change it.
fn restore_note(store: &Store, id: &str) -> oldbrainfix_core::Result<()> {
    let trashed = Notes::new(store).by_id(id)?.is_some_and(|n| n.is_trashed());
    if trashed && store.may_change(id)? {
        Routines::new(store).restore_note(id)?;
    }
    Ok(())
}

/// Brings the deleted Line `id` of the list of `note` back, while its
/// "Removed Lines" lists it and this Device may change it.
fn restore_line(
    store: &Store,
    note: &str,
    id: &str,
    shopping: bool,
) -> oldbrainfix_core::Result<()> {
    if shopping {
        let lists = ShoppingLists::new(store);
        if lists.deleted_lines(note)?.iter().any(|l| l.id == id) && lists.may_edit(id)? {
            lists.restore(id)?;
        }
    } else {
        let lists = Checklists::new(store);
        if lists.deleted_lines(note)?.iter().any(|l| l.id == id) && lists.may_edit(id)? {
            lists.restore(id)?;
        }
    }
    Ok(())
}
