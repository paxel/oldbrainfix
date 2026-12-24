# Changelog

All notable changes to Old Brain Fix are documented in this file.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versioning: [SemVer](https://semver.org/).

## [1.3.0]

### Added

- A Date format under Settings ▸ Look writes dates as the region does or as 15.12.2026, 15/12/2026, 2026-12-15 or 12/15/2026 on all your Devices. ([obf-1328](https://github.com/paxel/oldbrainfix/issues/659), [obf-1377](https://github.com/paxel/oldbrainfix/issues/713))
- Pause and Resume on the page Running hold a sync, an Import, the reading or the speech model's download and go on where it stopped. ([obf-1325](https://github.com/paxel/oldbrainfix/issues/656))
- A home screen widget opens an Area, Topic or Note with one tap; one in a locked Area shows only "Locked". ([obf-1329](https://github.com/paxel/oldbrainfix/issues/660))
- An Ask widget opens Ask with one tap, on Android and as a Capture widget choice and control on the iPhone. ([obf-1337](https://github.com/paxel/oldbrainfix/issues/673))
- Longer Snooze choices in the Settings, up to 8 h, so a Routine put off until evening needs no snooze every hour. ([obf-1339](https://github.com/paxel/oldbrainfix/issues/675))
- Mails forwarded to your own IMAP or POP3 mailbox become Notes in the Area Mail, fetched in the background and by Fetch now. ([obf-1323](https://github.com/paxel/oldbrainfix/issues/654), [obf-1372](https://github.com/paxel/oldbrainfix/issues/708))
- A Section's ⋮ in the Note editor deletes it to the trash, restorable for 30 days; a merged Note's also offers Undo Merge. ([obf-1349](https://github.com/paxel/oldbrainfix/issues/685))
- Settings ▸ Look has First day of the week, the region's by default, for This week, Routine and Session weeks and the Month calendar. ([obf-1376](https://github.com/paxel/oldbrainfix/issues/712))
- Pause… in the Routine editor stops a repeating Routine until a chosen day or until Unpause: no alarms, Agenda or Missed meanwhile. ([obf-1378](https://github.com/paxel/oldbrainfix/issues/714))
- Add bank account… on a Person keeps IBAN, BIC and holder, found by search; switching off Mine keeps an Account out of Finances. ([obf-1363](https://github.com/paxel/oldbrainfix/issues/699))
- Add card… in Finances keeps a payment card in an Account; Android fills it into payment forms, elsewhere copy buttons. ([obf-1379](https://github.com/paxel/oldbrainfix/issues/715))

### Changed

- The capture bar widget on Android has a fourth button, Ask, beside voice, text and photo. ([obf-1338](https://github.com/paxel/oldbrainfix/issues/674))
- A Profile goes as an AXT file; in person two Devices on one network swap Profiles with pictures once one scans the other's QR. ([obf-1332](https://github.com/paxel/oldbrainfix/issues/663))
- One page, Exchange in person, shows your QR above the camera, from the Profile and from People; whoever scans first starts it. ([obf-1331](https://github.com/paxel/oldbrainfix/issues/662))
- A small ring turning at the right end of the bar replaces the moving line while something runs; a tap opens Running. ([obf-1326](https://github.com/paxel/oldbrainfix/issues/657))
- In Advanced the Frog badge under This Note makes a Note a Frog, with New Frog on one eaten; "+" offers Remind me and Session. ([obf-1327](https://github.com/paxel/oldbrainfix/issues/658))
- Abort on the page Running stops only that sync, until Sync now or the next start; Go on is gone, Resume follows Pause. ([obf-1325](https://github.com/paxel/oldbrainfix/issues/656))
- The page Running shows each sync on its own row while data moves, named after its partner, such as "Desk" or "Family: Anna, Ben". ([obf-1324](https://github.com/paxel/oldbrainfix/issues/655), [obf-1368](https://github.com/paxel/oldbrainfix/issues/704))
- The user guide's details moved into a new Compendium, one section per box with examples; each box links to its section. ([obf-1334](https://github.com/paxel/oldbrainfix/issues/670))
- The user guide, the Compendium and the install page are written in plain words for every reader, each app term linked to the glossary. ([obf-1335](https://github.com/paxel/oldbrainfix/issues/671))
- Ask reads a feature's Compendium section when the guide's box does not answer a question about the app in enough detail. ([obf-1336](https://github.com/paxel/oldbrainfix/issues/672))
- Show ticks, Hidden from AI, Favourite and the Frog badge switch with one tap, without a dialog. ([obf-1347](https://github.com/paxel/oldbrainfix/issues/683))
- Ask picks its model and turns changes to your Notes on or off with two badges above the question; the desktop gets the switch too. ([obf-1346](https://github.com/paxel/oldbrainfix/issues/682))
- The compendium shows pictures of the phone and desktop screens it describes, light and dark. ([obf-1344](https://github.com/paxel/oldbrainfix/issues/680))
- A new Shopping List Line starts as Once, so it is gone once checked; set another reappear time on its badge. ([obf-1356](https://github.com/paxel/oldbrainfix/issues/692))
- Search filters start with + to keep or - to leave out: +kind:, +area:, +topic:, +tag:; a list under the search offers them. ([obf-1360](https://github.com/paxel/oldbrainfix/issues/696), [obf-1361](https://github.com/paxel/oldbrainfix/issues/697))
- The reappear time "None" of a Shopping List Line is now called "Manual": the Line stays struck until you uncheck it. ([obf-1357](https://github.com/paxel/oldbrainfix/issues/693))
- A Shopping List has a badge "Reappear time for new Lines": the Lines added after you set it get that time. ([obf-1358](https://github.com/paxel/oldbrainfix/issues/694))
- The phone's Ask has every change tool of the desktop: it also makes Persons with their address, Tallies, lists, Frogs, Accounts and Relations. ([obf-1355](https://github.com/paxel/oldbrainfix/issues/691))
- "Select Lines" in a Shopping List's ⋮ ticks several Lines and sets their reappear time in one dialog. ([obf-1359](https://github.com/paxel/oldbrainfix/issues/695))
- Merge into… also takes a Plain Note into a Checklist or Shopping List: each line of its text becomes a Line. ([obf-1350](https://github.com/paxel/oldbrainfix/issues/686))
- The Related rows of a Note change a Relation's kind and note, open the other Note with a pencil, and add a Tally entry. ([obf-1352](https://github.com/paxel/oldbrainfix/issues/688))
- Merge into… also takes a Checklist into a Shopping List and back; groups become flat Lines, ticks checked Lines. ([obf-1351](https://github.com/paxel/oldbrainfix/issues/687))
- A Person's detailed card shows each Tally it met with that Tally's charts, latest entries and Add entry. ([obf-1353](https://github.com/paxel/oldbrainfix/issues/689))
- Paired Devices sync about once a minute, only with Devices found on the network; one reached at a typed address syncs with Sync now. ([obf-1365](https://github.com/paxel/oldbrainfix/issues/701))
- Pasting several lines into a Checklist or Shopping List makes a Line of each, also on the desktop, without list marks; "[x]" checks one. ([obf-1369](https://github.com/paxel/oldbrainfix/issues/705))
- File into… and Merge into… fold Areas on both apps with a + or − in front; Merge into… lists Notes by Area and Topic. ([obf-1371](https://github.com/paxel/oldbrainfix/issues/707))
- A list opens from its Agenda heading without the keyboard or a new Line; a tap under the Lines replaces Add a Line. ([obf-1374](https://github.com/paxel/oldbrainfix/issues/710))
- A bank statement import keeps every column as bank details, found by search, picks the payee by the amount's sign and leaves pending rows out. ([obf-1362](https://github.com/paxel/oldbrainfix/issues/698))
- A Tally's Check field shows its last three weeks as a grid with an X on each day ticked, in place of its chart. ([obf-1375](https://github.com/paxel/oldbrainfix/issues/711))

### Fixed

- Desktop: a letter typed into a very long Note shows sooner. ([obf-1385](https://github.com/paxel/oldbrainfix/issues/721))
- Desktop: "Done, review" leaves the AI port open, so the review always offers "Keep the port open for the next task". ([obf-1388](https://github.com/paxel/oldbrainfix/issues/724))
- A Tally or a Session without words is called "Tally" or "Session" in lists, alarms and Ask, no longer "Photo". ([obf-1389](https://github.com/paxel/oldbrainfix/issues/728))
- A Note without words has a name in the tree of a Pack and of a Backup: its kind, such as "Login". ([obf-1393](https://github.com/paxel/oldbrainfix/issues/732))
- Desktop: a photo or a voice recording is no longer left unread now and then until the next start. ([obf-1394](https://github.com/paxel/oldbrainfix/issues/733))
- A yearly, monthly or weekly Routine added from a Pack or a Backup keeps its day instead of moving to the day of adding. ([obf-1396](https://github.com/paxel/oldbrainfix/issues/735))
- A Note that holds nothing is called "Plain Note" in lists, alarms and Ask, not "Photo", and "Empty Note" in the phone's Grooming. ([obf-1395](https://github.com/paxel/oldbrainfix/issues/734))
- Before Ask changes a Note, it finds and reads it instead of making up a name; the desktop's AI port also takes a Note's title. ([obf-1345](https://github.com/paxel/oldbrainfix/issues/681))
- Any phone reads the Profile QR: it only starts the exchange and stays small, however long the name or many the Devices. ([obf-1330](https://github.com/paxel/oldbrainfix/issues/661))
- The install page shows Google Play and the App Store with badges and QR codes; the iPhone app is no longer called testers-only. ([obf-1333](https://github.com/paxel/oldbrainfix/issues/669))
- On Windows, the desktop app shows its icon in the taskbar, the Start menu and Explorer. ([obf-1340](https://github.com/paxel/oldbrainfix/issues/676))
- On macOS, a click on the Dock icon brings the desktop app's window back after it was closed. ([obf-1341](https://github.com/paxel/oldbrainfix/issues/677))
- A Markdown file opened from the command line shows its viewer in front; where the system keeps it behind, its taskbar entry flashes. ([obf-1342](https://github.com/paxel/oldbrainfix/issues/678), [obf-1348](https://github.com/paxel/oldbrainfix/issues/684))
- The Backups page says that a Backup brings back the locks, the paired Devices and the folders. ([obf-1343](https://github.com/paxel/oldbrainfix/issues/679))
- On the desktop, a Person's picture no longer covers the Prefix field. ([obf-1354](https://github.com/paxel/oldbrainfix/issues/690))
- Leaving the phone app only writes your changes into the shared folder; it no longer waits for paired Devices that are not there. ([obf-1366](https://github.com/paxel/oldbrainfix/issues/702))
- "Another one" under a Session's pick in the Agenda shows the new pick at once, also while the Agenda reads or a sync runs. ([obf-1367](https://github.com/paxel/oldbrainfix/issues/703))
- A saved Pack is named after what it holds, with the date and time, so two Packs of one day no longer share a name. ([obf-1370](https://github.com/paxel/oldbrainfix/issues/706))
- On the desktop, a long Note under "Linked from" shows on one line, cut with "…", and no longer pushes buttons out of the window. ([obf-1373](https://github.com/paxel/oldbrainfix/issues/709))
- Ask and the AI port title a Note read from a file by its first line, as the app does, not the scissors line. ([obf-1364](https://github.com/paxel/oldbrainfix/issues/700))

---

Historical changes have been moved to [OLDER_CHANGES.md](OLDER_CHANGES.md).
