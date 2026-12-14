# Settings belong to a Device and are never synced

Notes, Areas, Routines and their history sync; settings do not. Each Device decides on its own whether it alerts, its Re-nag interval, Quiet Hours, theme, locks and the sound its Occurrences ring with (the app's own sound unless one is chosen: a system sound on the phone, a sound file on the desktop; #102). Someone who lives at the desk can turn phone alerts off and keep desktop alerts on, and someone who lost the phone can keep the desktop nagging, and vice versa.

## Consequences

Two Devices with alerts on both fire the same Occurrence until a sync tells one of them it is Done (see ADR 0003 for the delay).

A Backup carries the playback speed of voice recordings (ADR 0016, #86) and, amended by obf-1098, every other setting that makes sense on a new Device, which a restored Device takes over; amended by obf-1169, a Backup from a folder brings the locks, the paired Devices and the folders back too, while Google's copy leaves them behind (ADR 0016).

## Shopping Lists on the Agenda (ADR 0030)

Amended by #123: how a Device's Agenda shows Shopping Lists today is a setting of its own, one row per list on a day when Lines came back until another way is chosen.

Amended by #186: each person chooses how each Shopping List shows on their Agenda, kept on their own Devices as an Override is (ADR 0030); the Device's setting is no longer offered and is read only for the default of a list nobody chose for.

## Units (ADR 0028)

Amended by ADR 0028 (#103): whether a Device shows the known units of Tallies in metric or imperial is a setting of its own, following the region the system reports until one is chosen.

## From when all-day items remind (#201)

Amended by #201: from when on an all-day Occurrence rings is a setting of each Device ("All-day items remind from", 15:00 unless changed), replacing the fixed 09:00 of both cores; before it the Occurrence only shows on the Agenda. A calendar file a Device exports gives an all-day event its alarm at that Device's time.

## Settings of the person (ADR 0040)

Amended by #211: "Move a Note to the Trash when its one-time Reminder is done" belongs to the person, not the Device. It lies in the log as an Override does and is the same on all of their own Devices (ADR 0040).

Amended by #197: Simple or Advanced is the second setting of the person, kept the same way and the same on all of their own Devices (ADR 0041).

## The last Shopping List (#276)

Amended by #276: the Shopping List a capture on a Device went into last is a setting of that Device (`lastShoppingList`, the list's Note id), put at the top of the lists Add to a Shopping List offers. An empty value reads as none, and it may name a list gone since, which the pick does not list. Capturing writes it; the user never sets it, so the AI port has no tool for it.

## The window's geometry (#278)

Amended by #278: on the desktop the window's size and position, whether it is maximized, the sidebar's width and the Note dialog's size are settings of that Device (`windowSize`, `windowPosition`, `windowMaximized`, `sidebarWidth`, `noteDialogSize`), written as the user leaves them and read at the next start. A position the system does not tell, as on Wayland, is not written, and one on no monitor any more opens the window centred. The user never sets them by name, so the AI port has no tool for them.

## A Note window's size (#287)

Amended by #287: on the desktop the size of a Note in a window of its own is a setting of that Device (`noteWindowSize`, `width,height` in the app's points, which "Bigger text and icons" enlarges as the window opens), written as a Note window closes and read as the next one opens; none kept, or one too small, opens it at 560 × 680. Whether a Note window is kept on top is not kept: it starts off each time. The user never sets the size by name, so the AI port has no tool for it.

## The sidebar's folds (#279)

Amended by #279: on the desktop, which Areas show their Topics folded in the sidebar is a setting of that Device (`areaTopicsFolded:<Area id>`, `true` while folded), as the folds of cards are; none kept means unfolded. The chevron writes it; the user never sets it by name, so the AI port has no tool for it.

## The editor's groups (obf-1239)

Amended by obf-1239: on both apps, which of the Note editor's groups (This Note, Add, Share, Tidy) stand open is a setting of that Device (`editorGroupOpen:<group>`, the group being `this-note`, `add`, `share` or `tidy`, `true` while open); none kept means folded. A tap on a group's fold writes it, and the phone's bar and the desktop's rail read the same keys. The user never sets it by name, so the AI port has no tool for it.

Amended by obf-1286: the groups became tabs, one chosen at a time, so the setting is one value: `editorGroupOpen`, the name of the group chosen (`this-note`, `add`, `share` or `tidy`); none kept means all folded. Where only the obf-1239 keys `editorGroupOpen:<group>` are kept, both apps choose the first of those groups in that order, and any tap writes the new key and removes the old ones. A name neither app knows leaves the tabs folded and stays kept.

## Long Notes whole or in pages (obf-1240)

Amended by obf-1240: whether a long Note's text shows whole instead of in Reading pages is a setting of each Device on both apps (`readWholeNote`, "true" while whole; nothing kept reads in pages), switched by Whole Note and Read in pages under the text (ADR 0074). It is a view switch on the screen, as a list's compact view, so the AI port has no tool for it.

## A Routine's Ring (obf-1256)

Amended by obf-1256: a Routine or Reminder may have a Ring of its own, a shipped sound by name that every Device rings its Occurrences with in place of its own sound (ADR 0086). The Ring is part of the Routine and syncs with it; the Device's settings still decide everything else. A Device with alerts off rings nothing, its Quiet Hours keep a firing silent unless the Routine escalates, and an escalated firing keeps the system's alarm sound. A Routine without a Ring, or with one of a later version, rings with the Device's own sound as before. The Device's own sound stays a setting of the Device and is never synced.

Amended by obf-1257: the Routine's own Re-nag interval and its Escalation are part of its Ring too (ADR 0086). A Routine's interval replaces the Device's `renagMinutes` for its Occurrences on every Device, as it always did; the Device's interval stays the default for Routines without one, set in Settings and never synced.

## Notifications on this phone (obf-1261)

Amended by obf-1261: the phone and the iPhone have the desktop's alerts switch, "Notifications on this phone" at the top of Settings ▸ Alarms, under the same key (`alertsOff`, `true` while off; nothing kept reads as on). It is a setting of the Device, never synced, and a Backup carries it for both apps now, as it carried the desktop's (ADR 0016); a desktop's Backup with it off therefore restores a silent phone, which the switch shows at once. Off, the phone arms nothing on the platform: no ring, Re-nag, Heads-up, Escalation, Nudge or Changes Nudge, and what was armed is cancelled, as the platform's arming replaces everything before it; the notifications of Occurrences that rang already go with them. Switched on, the plan is armed anew from then on, and nothing that came due meanwhile rings late, nor counts in a Catch-up Notification. The Agenda, its widget and every check-off stay as they are, and taps still reach the log. Unlike the desktop, whose Missed Summary is untouched, the phone leaves out of its Missed Summary what became Missed while the switch was off: it keeps the times it was off beside the switch (`alertsOffSpans`, never synced, not in a Backup, those older than the Missed Summary's reach let go). The cores plan as before; the switch lives in the phone's `AlarmSync`, as `alerts.rs` holds the desktop's.
