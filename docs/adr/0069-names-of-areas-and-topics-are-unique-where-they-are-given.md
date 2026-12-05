# Names of Areas and Topics are unique where they are given

Amends ADR 0036, 0042 and 0064. Two Areas carried exactly the same name, and the 1.0.0 What's new sat in the one the user did not look at (obf-1220, #546). No two Areas, and no two Topics in one Area, are to have the same name (Q16 a). Both cores decide it the same way (`places.dart`, `places.rs`), so the phone and the desktop refuse the same names.

## Considered Options

- Refuse a name taken where a person gives it, and leave a duplicate that arrives as it is (chosen, Q16 a).
- Refuse or rename a duplicate that arrives too: sync, a Shared Area or an Import from another Device would then change what another Device wrote, or lose it, and two Devices could rename the same Area in two ways.
- Allow duplicates and only warn: the bug stays.

## The rule

A name compares by its key (`Places.nameKey`, `places::name_key`): without the spaces at its ends (Dart's `trim`, `dart_trim` in the Rust core) and each character in lower case by the table both cores already fold search by (`Findings.lowered`, `findings::lowered`), not by the platforms' lower case, which differ on some hundred characters. Nothing else is folded: "Garden" and "garden " are the same name, "Bär" and "Bar" are not. The name is stored as given, trimmed, as before.

- **Add and Rename.** `addArea`/`add_area`, `addTopic`/`add_topic` and `rename` refuse a name another Area has, or, for a Topic, another Topic of the same Area, with a typed error both apps recognise: `NameTaken` in Dart, `Error::NameTaken` in Rust, each holding the id of the place that has the name. Nothing is written. The checks come in the same order in both cores: an empty name, not a place (or not an Area, not a Manager), then the name taken. Only places that exist count: a deleted one's name is free again. Every place this Device reads counts, whichever Device wrote it, a Shared Area's of other people included: the check only refuses a name, it never trusts or changes what another wrote. An Area and a Topic may share a name, and so may Topics of different Areas.
- **Its own name.** A Rename to the place's own name, in any case, is never refused, even when a duplicate arrived beside it, so the person can change the case or save the field unchanged.
- **Made by the app.** An Area the app makes itself on this Device takes the first free name (`Places.freeAreaName`, `Places::free_area_name`): the name, else with " (2)", " (3)" and so on after it, each compared by its key. So do an Import's Area (ADR 0036), the Area for passwords (ADR 0064) and the help Area when it is first made (ADR 0042, its id unchanged). The Starter Set is not checked: it is planted only at the first start, while there is no Area yet (the phone's `starterSetDue`) or nothing at all (the desktop's first start view), under fixed ids every Device shares, so a starter place that arrived is not planted again.
- **Arrivals.** Sync, a Shared Area, an Area offer, a Pack, a Backup and a vault rebuild write their places past these calls and are never refused or renamed. A duplicate that arrives stays as it is; Grooming offers to merge the two by the same key, when both are shared alike, or names the clash for a Rename (obf-1221, ADR 0067). The AI port's tools go through Add and Rename, so a drafted place is refused as a typed one is, and the model reads which place has the name.

## Consequences

- The screens show the refusal under the field and keep what was typed.
- A starter place is stored under its English name and shown translated; the key compares stored names, so a German "Haushalt" beside the starter Area "Household" is not refused by the cores.
