# Older changes

Changes of versions before the current one, moved here from [CHANGELOG.md](CHANGELOG.md) on each version bump.

## [1.3.2] - 2026-12-28

### Changed

- The Getting started guide and the start of each section of its manual explain app names such as Area in plain words. ([obf-1411](https://github.com/paxel/oldbrainfix/issues/753))
- The site's start pages say what the app is for before they name its parts. ([obf-1410](https://github.com/paxel/oldbrainfix/issues/752))

### Security

- Nothing changes on the phone; on a computer with Linux, another program can no longer stop the app's icon and notifications (RUSTSEC-2026-0724). ([obf-1414](https://github.com/paxel/oldbrainfix/issues/757))

## [1.3.1] - 2026-12-27

### Added
- You can hand one attached file to another app, or save it to a folder on the computer, without sharing the whole Note. ([obf-1401](https://github.com/paxel/oldbrainfix/issues/743))
- An attached file can move to another Note or become a Note of its own. ([obf-1404](https://github.com/paxel/oldbrainfix/issues/746))
- A contact file attached to a Note, as from an email, can become Persons, the people you keep in the app. ([obf-1405](https://github.com/paxel/oldbrainfix/issues/747))
- A calendar file attached to a Note, such as an invitation, can become Reminders; you see its events first. ([obf-1407](https://github.com/paxel/oldbrainfix/issues/749))

### Changed
- When the app cannot collect your emails, it shows what the email provider answered, so you see what is wrong. ([obf-1399](https://github.com/paxel/oldbrainfix/issues/740))
- Wherever you type a password or a PIN, you can show what you typed and check it. ([obf-1398](https://github.com/paxel/oldbrainfix/issues/739))
- The phone reads the text of an email's PDF of up to ten pages, so you can search it without a computer. ([obf-1400](https://github.com/paxel/oldbrainfix/issues/742))
- A Note you share takes its attached files along, on the phone and on the computer. ([obf-1402](https://github.com/paxel/oldbrainfix/issues/744))
- The phone reads the text of a big attached file when you ask it to; before, only a computer could. ([obf-1403](https://github.com/paxel/oldbrainfix/issues/745))

### Fixed
- On the phone, a hint that the AI for questions about your Notes is not set up now opens the page to set it up. ([obf-1397](https://github.com/paxel/oldbrainfix/issues/738))
- On the phone you can zoom into a PDF with two fingers or a double-tap. ([obf-1406](https://github.com/paxel/oldbrainfix/issues/748))
- A text file that came with an email, such as an invitation, is now exactly the same on all your phones and computers. ([obf-1408](https://github.com/paxel/oldbrainfix/issues/750))

## [1.3.0] - 2026-12-25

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

## [1.2.2] - 2026-12-16

### Fixed

- Join asks which of two People's pictures to keep, the other staying a photo; importing contacts again gives a Person without a picture the contact's. ([obf-1319](https://github.com/paxel/oldbrainfix/issues/650))
- People imported from the phone's contacts keep their postal addresses as stored, field by field; importing again fixes those already in. ([obf-1321](https://github.com/paxel/oldbrainfix/issues/652))
- People imported from the phone's contacts keep their numbers as stored, not grouped the American way; importing again fixes those already in. ([obf-1320](https://github.com/paxel/oldbrainfix/issues/651))
- A Login's compact card, as under the Dashboard's Favourites, shows its one-time code with the seconds left; a tap copies it. ([obf-1322](https://github.com/paxel/oldbrainfix/issues/653))

## [1.2.1] - 2026-12-15

### Added

- The Agenda's days fold with a tap or click on their heading, showing how many entries they hold; days after tomorrow start folded. ([obf-1305](https://github.com/paxel/oldbrainfix/issues/635))

### Changed

- On the phone a page's title stands in the top row beside back and buttons, and below them only when it does not fit. ([obf-1310](https://github.com/paxel/oldbrainfix/issues/640))
- On the phone the brain picture and "Old Brain Fix" moved from the Agenda's top bar to the Dashboard's; the Agenda's bar says "Agenda". ([obf-1308](https://github.com/paxel/oldbrainfix/issues/638))
- On the phone Profile, with your picture, moved from the Dashboard's buttons to the right end of its top bar. ([obf-1307](https://github.com/paxel/oldbrainfix/issues/637))
- On the phone the Agenda has a back arrow left of its title, which leads to the Dashboard. ([obf-1311](https://github.com/paxel/oldbrainfix/issues/641))
- On the phone the Areas list's top bar has back arrow, title and buttons in one row, like the Agenda's; Running left its ⋮. ([obf-1312](https://github.com/paxel/oldbrainfix/issues/642))
- On the phone Import… left the Areas list's ⋮; the Imports open from the Dashboard's Imports, and a search for them in Settings opens them. ([obf-1314](https://github.com/paxel/oldbrainfix/issues/644))
- On the phone Rearrange is a button in the Areas list's top bar, shown with two Areas or more; the list's ⋮ is gone. ([obf-1315](https://github.com/paxel/oldbrainfix/issues/645))
- On the phone Running, which lists what runs in the background, moved from the Agenda's top bar to a button of the Dashboard. ([obf-1306](https://github.com/paxel/oldbrainfix/issues/636))
- On the phone the Agenda's "+" is back for a new Reminder, Routine or Session, replacing its buttons; Quiet today moved into its bar. ([obf-1304](https://github.com/paxel/oldbrainfix/issues/634))
- On the phone the Dashboard has a Frogs button, which opens the Frogs as the frog in the Areas list's top bar does. ([obf-1313](https://github.com/paxel/oldbrainfix/issues/643))
- On the phone "All tags…" is the first chip in the row of tags under the Areas list's search, visible without scrolling the row. ([obf-1316](https://github.com/paxel/oldbrainfix/issues/646))
- An Area's page lists its Topics first under "Topics", then its Notes under "Notes"; on the desktop the page now shows Topics too. ([obf-1317](https://github.com/paxel/oldbrainfix/issues/647))
- On the desktop every button works from the keyboard: Tab and Enter or Space, Enter and Esc in dialogs, and Alt with the underlined letter. ([obf-1303](https://github.com/paxel/oldbrainfix/issues/633))

### Fixed

- On the phone the empty room between the Dashboard's top bar and its "Quick" heading is gone. ([obf-1309](https://github.com/paxel/oldbrainfix/issues/639))
- On the phone the empty band under the top bar of the Agenda, Settings and Settings' pages is gone. ([obf-1318](https://github.com/paxel/oldbrainfix/issues/649))
- On the desktop dialogs size to their content, up to nine tenths of the window, so the statement import's Cancel and Import stay on screen. ([obf-1302](https://github.com/paxel/oldbrainfix/issues/632))

## [1.2.0] - 2026-12-14

### Added

- The app opens on a Dashboard: a button for every place, with counts of what waits; Ask and Profile moved there from the Agenda's bar. ([obf-1276](https://github.com/paxel/oldbrainfix/issues/604))
- Make a Login… under This Note makes a Login of a Note's lines, each field picked from them or typed. ([obf-1287](https://github.com/paxel/oldbrainfix/issues/615))
- A People page from the Dashboard: search Persons, list All, make or import them, and select their compact cards as Notes. ([obf-1280](https://github.com/paxel/oldbrainfix/issues/608))
- A Finances page from the Dashboard: This month's In, Out and Left, your Accounts, Import statement, and Categories and Payee rules from Settings. ([obf-1283](https://github.com/paxel/oldbrainfix/issues/611))
- Join two Persons on the People page: pick Left, Right or Both where they differ; phones and addresses combine, the other goes to the trash. ([obf-1281](https://github.com/paxel/oldbrainfix/issues/609))
- Grooming's Same Person finds Persons of one name sharing a phone number or email address, as an import matches them; Do it joins them. ([obf-1282](https://github.com/paxel/oldbrainfix/issues/610))
- The phone's Ask may change your Notes once allowed under its ⚙; each change waits on the Ask page for your review. ([obf-1288](https://github.com/paxel/oldbrainfix/issues/616))
- Each paired Device in Sync says whether it is Reachable or Not found and when it last synced, and has its own Sync now. ([obf-1298](https://github.com/paxel/oldbrainfix/issues/628))
- The search filters by Kind: "kind:login bank" finds the Logins holding "bank"; the Dashboard's Logins, Tallies, Shopping Lists and Checklists open it filtered. ([obf-1299](https://github.com/paxel/oldbrainfix/issues/629))

### Changed

- Capture moved from the Agenda's "+" to the Dashboard's Quick section: one tap for Text, Voice, Photo, Gallery, Paste, File, Editor or a new Reminder. ([obf-1277](https://github.com/paxel/oldbrainfix/issues/605))
- Favourites moved to the Dashboard, listed under Quick; the Areas list and the sidebar no longer have rows for Favourites and Grooming. ([obf-1278](https://github.com/paxel/oldbrainfix/issues/606))
- On the phone, the Dashboard's Favourites count those in closed locked Areas in one row, whose Unlock shows them all after one fingerprint or PIN. ([obf-1295](https://github.com/paxel/oldbrainfix/issues/624))
- The Note editor's groups are tabs: one shows its buttons, a tap on it folds it, and each Device keeps the last one. ([obf-1286](https://github.com/paxel/oldbrainfix/issues/614))
- On the desktop the Note's groups are tabs along the bottom; Save sits at their end while something typed is unsaved, and Ctrl+S saves. ([obf-1300](https://github.com/paxel/oldbrainfix/issues/630))
- Settings open on a short page: the search and one row per group, each with its own page; a search hit opens that page. ([obf-1284](https://github.com/paxel/oldbrainfix/issues/612))
- The Agenda starts with buttons: New Reminder, New Routine, New Session, Quiet today; its bar keeps only All Routines, Month calendar and Running. ([obf-1279](https://github.com/paxel/oldbrainfix/issues/607))
- Feature settings moved to their features: Ask's provider behind Ask's ⚙, Code languages under Text format's Language, the Calendar page under Month calendar. ([obf-1285](https://github.com/paxel/oldbrainfix/issues/613))
- Linked records of an AXT file, such as a cat's weights and vet visits, become parts of the cat's Note, below it as one document. ([obf-1289](https://github.com/paxel/oldbrainfix/issues/617))
- AXT records of other types become Notes described with their app's icons and texts; a pet's weights become a Tally below its Note. ([obf-1290](https://github.com/paxel/oldbrainfix/issues/618))
- A Login's one-time code has no Copy button any more: a tap or click on the code copies it, also on its detailed card. ([obf-1296](https://github.com/paxel/oldbrainfix/issues/625))
- The website uses the window's width; text keeps a readable line length, and a wide table scrolls sideways instead of squeezing its rows. ([obf-1293](https://github.com/paxel/oldbrainfix/issues/622))

### Fixed

- A Login's detailed card shows its one-time code with the seconds left, not only the opened Login. ([obf-1294](https://github.com/paxel/oldbrainfix/issues/623))
- Two paired desktops now keep each other up to date on their own, not only after a sync with a typed code. ([obf-1297](https://github.com/paxel/oldbrainfix/issues/627))

## [1.1.1] - 2026-12-11

### Changed

- Importing a contact that is already a Person adds its new numbers, addresses and details to that Person instead of making it again ([obf-1270](https://github.com/paxel/oldbrainfix/issues/598)).
- Grooming looks only for the kinds ticked at its top, kept on each Device; at first only Same content is ticked ([obf-1271](https://github.com/paxel/oldbrainfix/issues/599)).

### Fixed

- Importing many contacts with pictures on Android no longer stalls the app: the cards are read beside it ([obf-1266](https://github.com/paxel/oldbrainfix/issues/593)).
- One import no longer makes a Person of a contact more than once, and a second tap on Import contacts while one runs starts none ([obf-1268](https://github.com/paxel/oldbrainfix/issues/596)).
- Imported People go into the Area "People", no longer into any Area of yours that has the people icon ([obf-1269](https://github.com/paxel/oldbrainfix/issues/597)).
- Grooming offers Persons with every field the same, to keep one and delete the others ([obf-1274](https://github.com/paxel/oldbrainfix/issues/602)).
- Grooming no longer joins hundreds of Notes into one subject: rare words in common join none, and a group holds at most 10 Notes ([obf-1272](https://github.com/paxel/oldbrainfix/issues/600)).
- After Do it or Later, Grooming shows the next group at the top instead of jumping to a random spot ([obf-1273](https://github.com/paxel/oldbrainfix/issues/601)).
- A locked Area that locks again while its page or one of its Notes is open covers it with Unlock, keeping the typed text ([obf-1275](https://github.com/paxel/oldbrainfix/issues/603)).

## [1.1.0] - 2026-12-10

### Added

- The phone's Calendar page and the desktop's Export explain themselves with a tip, and What's new links each new feature to its guide section ([obf-1248](https://github.com/paxel/oldbrainfix/issues/560)).
- Text read out of Word, OpenDocument and PDF files keeps its headings, bold, italic and lists, Word and OpenDocument tables and links too ([obf-1235](https://github.com/paxel/oldbrainfix/issues/569)).
- Text pasted from Word, Teams or a web page keeps its headings, bold, italic, lists, tables, links and code ([obf-1174](https://github.com/paxel/oldbrainfix/issues/497)).
- Split to own Note makes the marked text of a Note or Section a Note of its own, in the same Area or Topic ([obf-1236](https://github.com/paxel/oldbrainfix/issues/566)).
- Relate to… links a Note to another as related, part of, about, met or follows, with a note; both Notes show it ([obf-1237](https://github.com/paxel/oldbrainfix/issues/570)).
- A Note shows the Notes that are part of it below itself as one document, each with its own buttons, in an order you drag ([obf-1238](https://github.com/paxel/oldbrainfix/issues/571)).
- A long Note reads in pages of about 25 lines with Back and Next, or whole with one switch ([obf-1240](https://github.com/paxel/oldbrainfix/issues/573)).
- A Note can be a Person with names, birthday, phone numbers, emails and addresses; Search finds it, and the first offers an Area People ([obf-1241](https://github.com/paxel/oldbrainfix/issues/561)).
- A Person's birthday reminds you every year by an all-day Routine on the Person, moved with the birthday and deletable ([obf-1243](https://github.com/paxel/oldbrainfix/issues/575)).
- People come in from the phone's contacts, a shared contact or a vCard file, and go out as vCard or into the phone's contacts ([obf-1242](https://github.com/paxel/oldbrainfix/issues/574)).
- A Note can be an Account in one currency that keeps transactions and shows its balance and sums per category and month ([obf-1245](https://github.com/paxel/oldbrainfix/issues/562)).
- Your own list of categories, starting with Food, Rent and more, can be renamed, and a payee's category fills in its next transactions ([obf-1246](https://github.com/paxel/oldbrainfix/issues/577)).
- An Account imports bank statements from CAMT or CSV files, remembers a CSV file's columns and skips transactions already there ([obf-1247](https://github.com/paxel/oldbrainfix/issues/578)).
- Ask picks the model for each question from the models your provider offers, and the model picked stays until you pick another ([obf-1249](https://github.com/paxel/oldbrainfix/issues/563)).
- Ask keeps several chats: New chat starts an empty one, and Chats opens an earlier one again, on this Device only ([obf-1232](https://github.com/paxel/oldbrainfix/issues/559)).
- Grooming offers to delete empty Areas and Topics, never the Area Old Brain Fix or a Shared Area you do not manage ([obf-1250](https://github.com/paxel/oldbrainfix/issues/565)).
- Every record of an AXT file becomes a Note: a Person a Person, another type a Note of its fields, links Relations ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- An app you accept with Always take from this sender has its later AXT files taken on opening, without asking again ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- Take from an app nearby and Send to an app nearby… exchange records with another app on your local network through a QR code ([obf-1033](https://github.com/paxel/oldbrainfix/issues/340)).
- A Routine or Reminder can ring with a sound of its own from six that ship with the app, on Android phones and the desktop ([obf-1256](https://github.com/paxel/oldbrainfix/issues/302)).
- A Routine can also ring with a sound file you pick or a recording you make, under 30 seconds, on Android phones and the desktop ([obf-1258](https://github.com/paxel/oldbrainfix/issues/304)).
- On Android, Save after a sign-in in another app or the browser puts the password into its Login or a new one ([obf-1263](https://github.com/paxel/oldbrainfix/issues/586)).

### Changed

- The editor's button groups sit folded on a bar at the bottom, on the desktop a rail at the right, each opening in place ([obf-1239](https://github.com/paxel/oldbrainfix/issues/572)).
- Met with someone… picks a Person or makes one and links its Tally to it; the Person shows when you last met and how often ([obf-1244](https://github.com/paxel/oldbrainfix/issues/576)).
- AXT files from all your Devices carry one key, so other apps see you as one sender, whichever Device wrote them ([obf-1254](https://github.com/paxel/oldbrainfix/issues/370)).
- In Advanced, a Routine's Ring also holds its Re-nag and Escalation; Simple shows only its sound and keeps both ringing as set ([obf-1257](https://github.com/paxel/oldbrainfix/issues/303)).
- Packs and sent Notes carry each Routine's Ring, a sound of your own with its file; an update keeps the Ring parts you changed ([obf-1259](https://github.com/paxel/oldbrainfix/issues/305)).
- On the phone, File into… shows the Areas folded, the Note's own Area open; an Area's arrow shows its Topics ([obf-1262](https://github.com/paxel/oldbrainfix/issues/582)).
- Transcripts use whisper.cpp v1.9.6 ([obf-1253](https://github.com/paxel/oldbrainfix/issues/568)).

### Fixed

- Text read out of a PDF, photo or recording goes straight into the Note, also an empty one, and removing the file keeps it ([obf-1234](https://github.com/paxel/oldbrainfix/issues/567)).
- The desktop's AI port makes Logins with username, password, addresses and one-time code, changes them and stars Favourites, each waiting for review ([obf-1260](https://github.com/paxel/oldbrainfix/issues/580)).
- Each Section has its own format button; Merge into… joins only Plain Notes, lists of one kind, or Logins of the same username and address ([obf-1236](https://github.com/paxel/oldbrainfix/issues/566)).
- On Linux, closing the desktop window while a Note window or the capture popup is open no longer leaves it frozen as "Not Responding" ([obf-1251](https://github.com/paxel/oldbrainfix/issues/481)).
- The phone and the iPhone can stay silent while your other Devices ring, with Notifications on this phone in Settings, as on the desktop ([obf-1261](https://github.com/paxel/oldbrainfix/issues/581)).

### Security

- The desktop ships serde_json 1.0.157, which fixes RUSTSEC-2026-0649, RUSTSEC-2026-0650 and RUSTSEC-2026-0659 in the serde_json of earlier versions.

## [1.0.1] - 2026-12-06

### Added
- Ask keeps the last 100 questions on the Device: Up and Down in the field step through them, and the phone lists them ([obf-1231](https://github.com/paxel/oldbrainfix/issues/558)).
- On the desktop a watchdog writes down where the window stood still for more than 10 seconds, and Send feedback offers the latest such hang ([obf-1218](https://github.com/paxel/oldbrainfix/issues/544)).
- Tips explain what 1.0.0 added on both apps, such as Favourites, Grooming, Select all, the Format bar and one-time codes ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- The desktop's AI Task review offers "Keep the port open for the next task", so the next task starts on the same port and token ([obf-1212](https://github.com/paxel/oldbrainfix/issues/538)).
- Grooming offers to merge two Areas, or two Topics of one Area, that carry the same name, when both are shared with the same people ([obf-1221](https://github.com/paxel/oldbrainfix/issues/547)).
- Ask can list Notes by title, kind, place and time, without their text, for an Area or Topic, Unsorted or all ([obf-1224](https://github.com/paxel/oldbrainfix/issues/551)).
- Ask can read a Tally's entries, at most the latest 200, newest first, within a range of days when asked ([obf-1225](https://github.com/paxel/oldbrainfix/issues/552)).

### Changed
- The desktop's Ask panel shows its answers and its question field at the size of a Note's text, growing with Text size ([obf-1229](https://github.com/paxel/oldbrainfix/issues/556)).
- Ask shows each question at the right in a tinted bubble with its answer below at the left, as in a chat app ([obf-1230](https://github.com/paxel/oldbrainfix/issues/557)).
- Grooming no longer offers to merge Logins; only an exact copy, every field the same, is offered to delete ([obf-1216](https://github.com/paxel/oldbrainfix/issues/542)).
- The phone's Settings have one row, Passwords and passkeys, that says what is on and opens Android's list of providers ([obf-1215](https://github.com/paxel/oldbrainfix/issues/541)).
- Two Areas, or two Topics in one Area, can no longer get the same name; a name taken is refused, whatever its case ([obf-1220](https://github.com/paxel/oldbrainfix/issues/546)).

### Fixed
- On the desktop, each Note in Merge into… and Add to Note… shows on one line, cut with "…", instead of overlapping the others ([obf-1233](https://github.com/paxel/oldbrainfix/issues/564)).
- Ask keeps its questions and answers on the Device until Start over, through links, leaving and restarts, never synced and without Notes Hidden from AI ([obf-1228](https://github.com/paxel/oldbrainfix/issues/555)).
- The phone's Tally editor, which a link to a Tally opens, shows the Tally's chart per field shown and its latest entries above its setup ([obf-1226](https://github.com/paxel/oldbrainfix/issues/553)).
- Asked about the app itself, Ask answers from the bundled user guide with a link to its section instead of searching the Notes ([obf-1223](https://github.com/paxel/oldbrainfix/issues/550)).
- A Note an AI Task captures through the desktop's AI port is formatted text unless asked otherwise, so its links work ([obf-1227](https://github.com/paxel/oldbrainfix/issues/554)).
- After pairing two Devices with their own Profiles, the help Area "Old Brain Fix" shows once and a doubled What's new goes to the trash ([obf-1222](https://github.com/paxel/oldbrainfix/issues/548)).
- A version's What's new now also comes on a Device that ran a test build of it before its text was there ([obf-1213](https://github.com/paxel/oldbrainfix/issues/539)).
- "Another one" in a Session goes round the whole pool again instead of switching between two Tallies once every one was offered ([obf-1219](https://github.com/paxel/oldbrainfix/issues/545)).
- On the desktop a drag over a card's text selects the words instead of moving the card, which moves by a drag from beside them ([obf-1217](https://github.com/paxel/oldbrainfix/issues/543)).
- A tip follows its element and closes when it goes, and the Agenda's tips wait for its rows, so no tip lands on the calendar ([obf-1214](https://github.com/paxel/oldbrainfix/issues/540)).
- The desktop's AI port is back, with AI Tasks, their review and the changes the Ask panel's model drafts; the phone's Ask still only reads ([obf-1211](https://github.com/paxel/oldbrainfix/issues/537)).

## [1.0.0] - 2026-12-05

### Added
- On Android 14 and later, websites in the browser save passkeys in Logins and sign you in with them after the fingerprint or screen lock ([obf-1198](https://github.com/paxel/oldbrainfix/issues/522)).
- On Android, the phone fills Logins into other apps and the browser after the fingerprint or screen lock, as the Autofill service ([obf-1197](https://github.com/paxel/oldbrainfix/issues/521)).
- Grooming also offers to merge older versions, conflict copies and Notes about one subject into one Note ([obf-1210](https://github.com/paxel/oldbrainfix/issues/534)).
- Grooming finds exact duplicates, empty Notes, done Checklists and Notes left in an import Area, and tidies each group on request ([obf-1209](https://github.com/paxel/oldbrainfix/issues/533)).
- Favourites: star Areas, Topics and Notes; a Favourites place at the top lists them, each person's own ([obf-1208](https://github.com/paxel/oldbrainfix/issues/532)).
- On the phone, Select all in the selection bar ticks every card the list shows after filter and search ([obf-1206](https://github.com/paxel/oldbrainfix/issues/530)).
- Desktop: two or more selected cards show a bar with Select all and what can be done to all of them ([obf-1205](https://github.com/paxel/oldbrainfix/issues/529)).
- A Tally with a Check field shows when it was last ticked and counts per week, month and year; Met with makes one ([obf-1203](https://github.com/paxel/oldbrainfix/issues/527)).
- Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet ([obf-1201](https://github.com/paxel/oldbrainfix/issues/525)).
- A legacy contact opens a held legacy with its Sheet into a space of its own and takes Areas over into their Notes ([obf-1202](https://github.com/paxel/oldbrainfix/issues/526)).
- Exports of Logins ask whether their passwords and one-time codes go along; No is picked ([obf-1200](https://github.com/paxel/oldbrainfix/issues/524)).
- Import takes the password CSV exports of Chrome, Google, Apple, Firefox, Bitwarden and KeePass, each row a Login in a new Area ([obf-1199](https://github.com/paxel/oldbrainfix/issues/523)).
- One-time codes in a Login: scan or paste the otpauth link, the code shows with its time left, on the phone and the desktop ([obf-1196](https://github.com/paxel/oldbrainfix/issues/520)).
- Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop ([obf-1195](https://github.com/paxel/oldbrainfix/issues/519)).
- Report answer under each answer of Ask opens a mail with the question, answer, provider and model, on the phone and the desktop ([obf-1193](https://github.com/paxel/oldbrainfix/issues/517)).
- Covered text, hidden on the screen until tapped or clicked, as `||secret||`, on the phone and the desktop ([obf-1190](https://github.com/paxel/oldbrainfix/issues/514)).
- Enter in a list item starts the next item; Enter in an empty item ends the list ([obf-1186](https://github.com/paxel/oldbrainfix/issues/510)).
- Doodles: rings around words and arrows from word to word, which move with their words, on the phone and the desktop ([obf-1184](https://github.com/paxel/oldbrainfix/issues/508)).
- Photos placed in the text as images between paragraphs, on the phone and the desktop ([obf-1183](https://github.com/paxel/oldbrainfix/issues/507)).
- Coloured highlights in formatted text, on the phone and the desktop ([obf-1182](https://github.com/paxel/oldbrainfix/issues/506)).
- Underline, six text colours and four sizes in formatted text, on the phone and the desktop ([obf-1181](https://github.com/paxel/oldbrainfix/issues/505)).
- Desktop: a Note's text selects with the mouse, and Copy keeps its bold, lists and links when pasted into a word processor, chat or mail ([obf-1175](https://github.com/paxel/oldbrainfix/issues/499)).
- Desktop: text typed but not saved yet is kept on this computer, and after a crash the next start offers to restore it ([obf-1178](https://github.com/paxel/oldbrainfix/issues/502)).
- Desktop: the editor replaces words (Ctrl+H), counts words and characters, and lists a text's headings under Outline to jump to one ([obf-1180](https://github.com/paxel/oldbrainfix/issues/504)).

### Changed
- A recording and its Transcript are removed each on its own; removing the recording keeps the Transcript ([obf-1207](https://github.com/paxel/oldbrainfix/issues/531)).
- The green ! shows on every tap that does something, and a second green or red ! when a slow action ends ([obf-1204](https://github.com/paxel/oldbrainfix/issues/528)).
- The privacy policy and the store texts say what Ask sends to the provider you enter ([obf-1194](https://github.com/paxel/oldbrainfix/issues/518)).
- The phone's Ask asks the provider you enter on the phone, no longer through the desktop ([obf-1192](https://github.com/paxel/oldbrainfix/issues/516)).
- One picker for a line's kind in the Format bar replaces five buttons, on the phone and the desktop ([obf-1189](https://github.com/paxel/oldbrainfix/issues/513)).
- Desktop: Ctrl+K in a Note's text makes or edits a link, and Ask… moved to Ctrl+J ([obf-1188](https://github.com/paxel/oldbrainfix/issues/512)).
- Lists behave as in usual editors and nest three levels: Backspace takes the mark off, Tab and Shift+Tab indent on the desktop ([obf-1187](https://github.com/paxel/oldbrainfix/issues/511)).
- The Agenda's bar fits a narrow phone without ⋮, as New Routine and New Session moved to All Routines and Reminders ([obf-1185](https://github.com/paxel/oldbrainfix/issues/509)).
- Desktop: the reading view of a Note's own window lies on a card as wide as the window ([obf-1176](https://github.com/paxel/oldbrainfix/issues/500)).
- Desktop: on a long text the format bar and Save stay in view while the text scrolls under them ([obf-1177](https://github.com/paxel/oldbrainfix/issues/501)).
- Desktop: typing stays immediate in Notes of up to 500,000 characters, also while an Import writes ([obf-1179](https://github.com/paxel/oldbrainfix/issues/503)).

### Removed
- Desktop: the AI port and AI Tasks are gone, Ask only reads your Notes, and an AI Task still waiting is rejected ([obf-1191](https://github.com/paxel/oldbrainfix/issues/515)).

## [0.11.0] - 2026-12-01

### Added
- A month calendar on the phone and the desktop: days with something planned are marked, a day shows its list, and "+" plans on it ([obf-1167](https://github.com/paxel/oldbrainfix/issues/489)).

### Changed
- A folder Backup restores the App Lock, Area Locks, folders and paired Devices, which take the new Device as the old one ([obf-1169](https://github.com/paxel/oldbrainfix/issues/491)).
- The phone's Agenda bar has no ⋮ any more: Running and Quiet today are icons of their own, the Profile picture is last ([obf-1172](https://github.com/paxel/oldbrainfix/issues/494)).
- Desktop: the AI review shows a text's changes as a line diff, removed lines red, added green, changed words marked ([obf-1166](https://github.com/paxel/oldbrainfix/issues/488)).

### Fixed
- Desktop: the AI review offers Accept all and Reject all while the port is still open; both close it first ([obf-1168](https://github.com/paxel/oldbrainfix/issues/490)).
- A pairing sync that breaks off tries again twice, then says "The sync stopped before it finished" and what to do ([obf-1170](https://github.com/paxel/oldbrainfix/issues/492)).
- Desktop: "Do you trust …?" and an invite's Profile check come as a dialog over everything; the joining Device waits for the answer ([obf-1171](https://github.com/paxel/oldbrainfix/issues/493)).
- With many Notes linking to others, a change no longer holds the app up for seconds, on the desktop at every Enter in a Line ([obf-1173](https://github.com/paxel/oldbrainfix/issues/495)).
- Desktop: going to All Notes while an Area is being deleted no longer holds the window up for seconds ([obf-1093](https://github.com/paxel/oldbrainfix/issues/406)).

## [0.10.0] - 2026-11-29

### Fixed
- Opening a list after an edit or a sync no longer freezes the phone; a card's "Linked from" rows follow a moment later ([obf-1161](https://github.com/paxel/oldbrainfix/issues/482)).
- Opening an Area, a search and the Note editor are faster on the phone ([obf-1162](https://github.com/paxel/oldbrainfix/issues/483)).
- The first sync after pairing two Devices no longer makes the phone stop answering ("wait or close the app") ([obf-1163](https://github.com/paxel/oldbrainfix/issues/484)).
- Every page opens faster after an edit or a sync, on the phone and the desktop ([obf-1165](https://github.com/paxel/oldbrainfix/issues/486)).

### Internal
- Flutter 3.47.9 → 3.50.1 with material_ui 1.11.1 and cupertino_ui 1.1.7 in the tests, and the newest compatible packages ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Desktop: egui and eframe 0.37, rusqlite 0.43, ed25519-dalek 3, zbus 6, rusto-rs 0.4, rten 0.28 and every other crate at its newest release ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Android OCR library: rusto-rs 0.3.2 → 0.4.1, rten 0.27 → 0.28.0, jni 0.21 → 0.22.4 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).
- Workflow actions: actions/checkout v5.1.0 → v7.0.1, github/codeql-action v4.39.3 → v4.39.5, sonarqube-scan-action v8.4.1 → v8.5.1 ([obf-1164](https://github.com/paxel/oldbrainfix/issues/485)).

## [0.9.0] - 2026-11-28

### Added

- On tablets and iPads from 700 dp wide, the app shows the desktop's layout: a sidebar beside the list, a Note as a dialog. ([obf-1148](https://github.com/paxel/oldbrainfix/issues/464))
- The app runs on the iPad as an iPad app, not at iPhone size. ([obf-1149](https://github.com/paxel/oldbrainfix/issues/465))
- Export as AXT file… hands Notes, a selection, a Topic or an Area to other apps that speak AXT. ([obf-1145](https://github.com/paxel/oldbrainfix/issues/461))
- An AXT file from another app opens in Old Brain Fix, and its ticked records become Notes in the place picked. ([obf-1146](https://github.com/paxel/oldbrainfix/issues/462))
- A later AXT file from the same app updates or removes the Notes it made, unless you changed them since. ([obf-1147](https://github.com/paxel/oldbrainfix/issues/463))
- Fedora and openSUSE get an .rpm of the desktop app, beside the .deb, the AppImage and the tarball. ([obf-1152](https://github.com/paxel/oldbrainfix/issues/470))
- Debian and Ubuntu can install the desktop app from an apt repository and get each new version with their updates. ([obf-1153](https://github.com/paxel/oldbrainfix/issues/471))
- Return on a line starting with a box (☐, ✅ or ❌) puts an open ☐ on the next line; twice ends the boxes. ([obf-1154](https://github.com/paxel/oldbrainfix/issues/474))
- Topics get an icon in their Area's colour, picked from about 60 icons; Areas pick from 18 colours, each readable in light and dark. ([obf-1156](https://github.com/paxel/oldbrainfix/issues/476))
- While a recording plays, a bar at the top of every screen names its Note, opens it with a tap, and stops it. ([obf-1155](https://github.com/paxel/oldbrainfix/issues/475))

### Changed

- In the desktop sidebar an Area's name is bold, and its Topics stand indented under it in smaller text. ([obf-1157](https://github.com/paxel/oldbrainfix/issues/477))
- A Tally sets a number of sets instead of Counts in sets; new entries start with that many, and ×3 shows by its targets. ([obf-1159](https://github.com/paxel/oldbrainfix/issues/479))
- A Session's pick shows only its Tally's name, without its tags and description, then its targets. ([obf-1158](https://github.com/paxel/oldbrainfix/issues/478))

### Removed

- The Flatpak is no longer offered; Linux users take the tarball, the .deb, the AppImage or Homebrew. ([obf-1151](https://github.com/paxel/oldbrainfix/issues/469))

### Fixed

- On the desktop Agenda, a Session's picks wrap onto more lines instead of being cut off. ([obf-1160](https://github.com/paxel/oldbrainfix/issues/480))

## [0.8.0] - 2026-11-25

### Added

- On the phone and the desktop, a search lists where each Note matches, and a find bar highlights every match inside a Note. ([obf-1047](https://github.com/paxel/oldbrainfix/issues/358))
- On the phone a toolbar with Copy, Paste and Search floats above a selection; on the desktop the right-click menu gains Search. ([obf-1055](https://github.com/paxel/oldbrainfix/issues/366))
- On the desktop, a Markdown file opens in a viewer with Obsidian links, and can be imported with the files it links to. ([obf-1056](https://github.com/paxel/oldbrainfix/issues/367))
- On the phone and the desktop, the Note editor has Undo and Redo, step by step, and Revert all changes in its ⋮. ([obf-1051](https://github.com/paxel/oldbrainfix/issues/362))
- On the phone and the desktop, a table's ⋮ copies it, and in the editor moves it up or down or deletes it. ([obf-1050](https://github.com/paxel/oldbrainfix/issues/361))
- On the phone and the desktop, a tap on a table's header sorts it while reading; the editor sorts its rows by a column. ([obf-1052](https://github.com/paxel/oldbrainfix/issues/363))
- On the phone and the desktop, a long press or drag on a table cell selects a rectangle of cells, which copies as a table. ([obf-1054](https://github.com/paxel/oldbrainfix/issues/365))
- On the phone and the desktop, a Heads-up can have a custom length: a number of minutes, hours, days or weeks. ([obf-1087](https://github.com/paxel/oldbrainfix/issues/400))
- On the phone and the desktop, a Show tips switch in the Settings and No more tips on every tip turn the tips off. ([obf-1060](https://github.com/paxel/oldbrainfix/issues/373))
- On the phone and the desktop, a voice recording can end on its own after a pause of 2, 3, 5 or 10 seconds. ([obf-1053](https://github.com/paxel/oldbrainfix/issues/364))
- On the desktop, a Running page lists the background jobs, how far each is, and Abort; an aborted Import keeps its Notes. ([obf-1078](https://github.com/paxel/oldbrainfix/issues/391))
- On the phone, a Running page lists the background jobs with Abort, opened from the moving line or ⋮. ([obf-1078](https://github.com/paxel/oldbrainfix/issues/391))
- "Empty the trash now" on the Trash page deletes everything in it for good at once, after one question naming the counts. ([obf-1095](https://github.com/paxel/oldbrainfix/issues/408))
- The Agenda's "+" offers Editor beside the quick note, for an empty Note in the full editor. ([obf-1141](https://github.com/paxel/oldbrainfix/issues/457))
- A button tap shows a green "!" above the finger or pointer for a moment; a switch in the Settings turns it off. ([obf-1143](https://github.com/paxel/oldbrainfix/issues/459))
- Importing the same folder, Google Keep export or Markdown file again offers to fill in only what is missing, on Android and the desktop. ([obf-1078](https://github.com/paxel/oldbrainfix/issues/391))

### Changed

- On the phone and the desktop, a table keeps the text size, wraps long cells and scrolls sideways; a card shows its first 10 rows. ([obf-1048](https://github.com/paxel/oldbrainfix/issues/359))
- On the phone and the desktop, search ignores accents and umlauts, so "muller" finds "Müller" and "strasse" finds "Straße". ([obf-1047](https://github.com/paxel/oldbrainfix/issues/358))
- On the phone, Code sits early in the bar of formats and also makes a code block of several lines or an empty line. ([obf-1097](https://github.com/paxel/oldbrainfix/issues/410))
- On the phone, the Areas list shows move handles only after Rearrange in its ⋮, so scrolling and swiping no longer catch them. ([obf-1089](https://github.com/paxel/oldbrainfix/issues/402))
- On the phone, the quick note's buttons sit right under the text and no longer jump when the keyboard opens. ([obf-1083](https://github.com/paxel/oldbrainfix/issues/396))
- On the phone and the desktop, the Settings section for Simple and Advanced is called Complexity. ([obf-1086](https://github.com/paxel/oldbrainfix/issues/399))
- On the phone, every section of the Settings is a card with its title on top, Look, Units and Complexity included. ([obf-1085](https://github.com/paxel/oldbrainfix/issues/398))
- On the phone and the desktop, the quick note's More is a full-width "Open in the editor" button under the Nudge buttons. ([obf-1080](https://github.com/paxel/oldbrainfix/issues/393))
- On the desktop, every Note list starts with one header band of two rows that grows with Text size. ([obf-1064](https://github.com/paxel/oldbrainfix/issues/377))
- On the desktop, the list's search field is as tall as a button, its text a card's size, with the magnifier and ✕ inside. ([obf-1063](https://github.com/paxel/oldbrainfix/issues/376))
- On the desktop, View and New Note are framed buttons with icon and word, like Show Notes by…. ([obf-1067](https://github.com/paxel/oldbrainfix/issues/380))
- On the phone and the desktop, a Note without text is named by its Transcript or Photo Text on cards, Agenda, calendar and notifications. ([obf-1049](https://github.com/paxel/oldbrainfix/issues/360))
- On the desktop, the Area and Note menus leave the menu bar; their actions sit in the ⋮ of the Area, Topic and Note. ([obf-1065](https://github.com/paxel/oldbrainfix/issues/378))
- On the desktop, Quiet today is a button in the Agenda's top row that reads End quiet day while the day is quiet. ([obf-1066](https://github.com/paxel/oldbrainfix/issues/379))
- On the phone, the quick note shows "Transcribing…" after a recording and puts the Transcript into its text when done. ([obf-1082](https://github.com/paxel/oldbrainfix/issues/395))
- On the phone and the desktop, the Amend box shows only after "Add a part", and a Note being made has none. ([obf-1072](https://github.com/paxel/oldbrainfix/issues/385))
- On the phone and the desktop, a Checklist, Shopping List or Tally is one card with Add a Line; a description waits for its button. ([obf-1071](https://github.com/paxel/oldbrainfix/issues/384))
- On the desktop, sync goes on while the AI port is open; the AI's changes stay on this computer until you accept them. ([obf-1076](https://github.com/paxel/oldbrainfix/issues/389))
- On the desktop, the AI port's line offers Review with the number of changes, or Close the port while nothing has changed. ([obf-1075](https://github.com/paxel/oldbrainfix/issues/388))
- On the phone and the desktop, a Backup brings back the Device's settings and offers the speech model chosen before. ([obf-1098](https://github.com/paxel/oldbrainfix/issues/411))
- On the phone and the desktop, the Note's buttons stand in four named groups: This Note, Add, Share and Tidy. ([obf-1073](https://github.com/paxel/oldbrainfix/issues/386))
- On the phone and the desktop, removing a recording or photo but keeping its words puts them into the Note's text, to edit or delete. ([obf-1084](https://github.com/paxel/oldbrainfix/issues/397))
- On the phone and the desktop, the most used tags sit as chips under the search, ending in All tags… for the whole tree. ([obf-1074](https://github.com/paxel/oldbrainfix/issues/387))
- On the phone and the desktop, buttons, chips and header bands follow one design: outlined buttons are tonal, deleting is red, chips are pills. ([obf-1081](https://github.com/paxel/oldbrainfix/issues/394))
- Actions have one name in both apps; the menus of a card, an Area, a table column, File and View are grouped into short submenus. ([obf-1014](https://github.com/paxel/oldbrainfix/issues/321))
- On the phone, the Imports moved from the Settings to Import… in the Areas list's ⋮. ([obf-1096](https://github.com/paxel/oldbrainfix/issues/409))
- In an Area or a Topic, "+" ▸ Note opens the full editor on a Note filed there, not the quick note. ([obf-1140](https://github.com/paxel/oldbrainfix/issues/456))
- A Reminder's or Routine's notification opens the Agenda at its Occurrence, marked, on the phone and the desktop; Send feedback can include the last taps. ([obf-1039](https://github.com/paxel/oldbrainfix/issues/349))

### Fixed

- A Pack made with "Add my Profile" and a Profile picture opens again, for its maker and its receivers. ([obf-1142](https://github.com/paxel/oldbrainfix/issues/458))
- On the phone, Hidden from AI in a card's ⋮ and an Area's menu is one line, its switch at the end. ([obf-1135](https://github.com/paxel/oldbrainfix/issues/451))
- On the desktop, the mark after a Note setting's value is a drop-down arrow, not a robot face. ([obf-1116](https://github.com/paxel/oldbrainfix/issues/432))
- On the phone, the line under a list's bar stays once its search band has scrolled away. ([obf-1129](https://github.com/paxel/oldbrainfix/issues/445))
- On the phone, a Conflict is a card like the others, also in dark mode, and each version is a row to pick. ([obf-1119](https://github.com/paxel/oldbrainfix/issues/435))
- On the phone, New Tally, Their Notes, Send changes and Conflicts no longer look like plain text but like something to tap. ([obf-1108](https://github.com/paxel/oldbrainfix/issues/424))
- On the phone and the desktop, no search bar cuts off what scrolls under it; each sits on a band with a line under it. ([obf-1088](https://github.com/paxel/oldbrainfix/issues/401))
- On the desktop, New Note stays when a filter is on; on both apps a Note the filter hides is announced with Show. ([obf-1070](https://github.com/paxel/oldbrainfix/issues/383))
- On the desktop, Review the AI Task is never greyed out; with nothing to review it says "No changes yet". ([obf-1077](https://github.com/paxel/oldbrainfix/issues/390))

## [0.7.2] - 2026-11-23

### Changed

- On the phone and the desktop, moving an Area to the trash and importing from Google Keep are faster when you use a Shared Area. ([obf-1092](https://github.com/paxel/oldbrainfix/issues/405))
- On the phone and the desktop, the app answers faster when you keep many Notes. ([obf-1069](https://github.com/paxel/oldbrainfix/issues/382))
- On the phone and the desktop, typing in a search field no longer waits; the results follow shortly after you stop typing. ([obf-1068](https://github.com/paxel/oldbrainfix/issues/381))
- On the desktop, pages open faster while the alarms are planned in the background. ([obf-1091](https://github.com/paxel/oldbrainfix/issues/404))
- On the phone and the desktop, the app stays responsive after importing photos or voice recordings while their text is read. ([obf-1094](https://github.com/paxel/oldbrainfix/issues/407))
- On the phone and the desktop, the app opens faster; the desktop shows its window while the Agenda is still read. ([obf-1090](https://github.com/paxel/oldbrainfix/issues/403))

### Fixed

- On the phone, More on the quick note opens the Note editor even while a tip shows, instead of crashing the app. ([obf-1058](https://github.com/paxel/oldbrainfix/issues/371))
- On the phone, restarting the app after a crash no longer makes it crash again shortly after. ([obf-1059](https://github.com/paxel/oldbrainfix/issues/372))
- On the phone and the desktop, an Import no longer freezes the app: it runs beside it, counting its Notes where you can leave it. ([obf-1061](https://github.com/paxel/oldbrainfix/issues/374))
- On the phone and the desktop, moving an Area to the trash no longer freezes the app; its row counts the Notes moved. ([obf-1093](https://github.com/paxel/oldbrainfix/issues/406))

## [0.7.1] - 2026-11-21

### Changed

- On Android, locking the phone or leaving the app ends a voice recording and keeps it; the screen still stays on while recording. ([obf-1057](https://github.com/paxel/oldbrainfix/issues/368))

## [0.7.0] - 2026-11-21

### Added

- A Routine or Reminder can give heads-ups before it is due, such as "Dentist in 20 min", silent in Quiet Hours and each person's own. ([obf-1046](https://github.com/paxel/oldbrainfix/issues/356))
- "Quiet today" in the Agenda's menu keeps today quiet on your Devices: everything still shows, nothing rings, and what is left undone counts as skipped. ([obf-1044](https://github.com/paxel/oldbrainfix/issues/354))
- A Note shows "Linked from" at its end, listing the Notes whose app links lead to it. ([obf-1035](https://github.com/paxel/oldbrainfix/issues/345))
- Import also takes AsciiDoc, Org, reStructuredText and HTML files, each as a formatted Note, without running anything in them. ([obf-1038](https://github.com/paxel/oldbrainfix/issues/348))
- Code is coloured by its language: a Code text by the one picked beside "Code", a code block by the one its first line names. ([obf-1036](https://github.com/paxel/oldbrainfix/issues/346))
- "Add grammar…" in Settings colours code in more languages from a Sublime syntax file, on all your Devices and only for you. ([obf-1037](https://github.com/paxel/oldbrainfix/issues/347))
- Tips explain each screen on a first visit and each new thing once; new people get them instead of the Quick start Help Notes. ([obf-1043](https://github.com/paxel/oldbrainfix/issues/353))

### Changed

- On the phone the search field of the Areas list, an Area and a Topic sits on a band set off from the page. ([obf-1041](https://github.com/paxel/oldbrainfix/issues/351))
- One "Remind me…" sets up a Routine or a Reminder wherever "Routine…" and "Reminder…" were offered apart. ([obf-1034](https://github.com/paxel/oldbrainfix/issues/344))
- The quick note shows only the text, three Nudge buttons and More, with everything else in the Note editor and the Note dialog. ([obf-1042](https://github.com/paxel/oldbrainfix/issues/352))
- In Quiet Hours a Routine or Reminder shows without sound or vibration, unless its Escalation is on. ([obf-1045](https://github.com/paxel/oldbrainfix/issues/355))

### Fixed

- On macOS a click on a notification brings up the window on what it is about. ([obf-1039](https://github.com/paxel/oldbrainfix/issues/349))
- On Android a tap on the Catch-up Notification shows the Agenda from any page. ([obf-1039](https://github.com/paxel/oldbrainfix/issues/349))
- A voice recording no longer stops when the phone locks, and the screen stays on while it records. ([obf-1040](https://github.com/paxel/oldbrainfix/issues/350))

## [0.6.1] - 2026-11-19

### Added

- Capture offers "Add to Note…", which adds the text, recording, photos or files to a chosen Note at once. ([obf-1001](https://github.com/paxel/oldbrainfix/issues/308))
- Capture offers Text, Checklist and Shopping List above the field, and a list keeps each typed line as a Line. ([obf-1003](https://github.com/paxel/oldbrainfix/issues/310))
- A spoken shopping list goes into a Shopping List as Lines, its recording kept, also without the speech model. ([obf-1004](https://github.com/paxel/oldbrainfix/issues/311))
- An Ask answer can also be copied, added to an existing Note and shared, on the desktop saved as Markdown. ([obf-1009](https://github.com/paxel/oldbrainfix/issues/316))
- On the desktop, Ask asks an OpenAI-compatible model not to think unless "Let the model think" is ticked, and the AI settings name models tried. ([obf-1011](https://github.com/paxel/oldbrainfix/issues/318))
- Copying a Checklist or Shopping List puts its Lines on the clipboard as a Markdown task list, which pastes back as boxes. ([obf-1016](https://github.com/paxel/oldbrainfix/issues/323))
- A table opened full screen offers Copy, which pastes as a table into formatted text and as Markdown elsewhere. ([obf-1017](https://github.com/paxel/oldbrainfix/issues/324))
- Text size makes the text of Notes, Lines, the Agenda and Ask's answers larger in steps; on the desktop Ctrl+Plus and Ctrl+Minus change it. ([obf-1019](https://github.com/paxel/oldbrainfix/issues/326))
- On the desktop, a Note's own window has a Reading view, also F9, showing only its content in a calm column. ([obf-1015](https://github.com/paxel/oldbrainfix/issues/322))

### Changed

- The Kind badge comes first and names the Kind in words, such as "Plain Note ▾". ([obf-1003](https://github.com/paxel/oldbrainfix/issues/310))
- Text made a list keeps its first line as a Line unless that line is a heading. ([obf-1002](https://github.com/paxel/oldbrainfix/issues/309))
- A Note's added parts continue its text under a dashed tear line instead of sitting in boxes of their own. ([obf-1000](https://github.com/paxel/oldbrainfix/issues/307))
- Once a Note from Unsorted is sorted, the next Unsorted Note opens, and the Agenda when none is left. ([obf-1006](https://github.com/paxel/oldbrainfix/issues/313))
- On the desktop, asking is experimental and off until "AI (experimental)" is ticked; the AI port works either way. ([obf-1027](https://github.com/paxel/oldbrainfix/issues/334))
- On the desktop, AI ▸ AI settings… opens one page with every AI setting. ([obf-1028](https://github.com/paxel/oldbrainfix/issues/335))
- On the phone, asking is experimental and off until "Ask (experimental)" is switched on in the Settings. ([obf-1026](https://github.com/paxel/oldbrainfix/issues/333))
- Under each Ask answer, "Also read" lists the other Notes the model read, and a small local model now searches and reads before answering. ([obf-1007](https://github.com/paxel/oldbrainfix/issues/314))
- Ask shows its questions as a thread, the oldest first, each with "Edit" to ask it again; on the desktop Up fetches the last. ([obf-1008](https://github.com/paxel/oldbrainfix/issues/315))
- On the desktop, the Note menu says "Move to trash" instead of "Delete", as the phone and the card's right-click do. ([obf-1022](https://github.com/paxel/oldbrainfix/issues/329))
- A card starts with its text: the place sits beside the buttons without a divider, and an Area's or Topic's list leaves it out. ([obf-1023](https://github.com/paxel/oldbrainfix/issues/330))
- On the phone, the search bar of the Areas list, an Area and a Topic scrolls away with the list and returns once scrolled up. ([obf-1029](https://github.com/paxel/oldbrainfix/issues/336))
- Formatted text reads calmer, with more room between lines and paragraphs, lighter headings, and code on a light tint instead of a grey box. ([obf-1020](https://github.com/paxel/oldbrainfix/issues/327))
- About Old Brain Fix has left the Settings: on the phone it is behind the Profile picture, on the desktop under Help. ([obf-1018](https://github.com/paxel/oldbrainfix/issues/325))
- A Shopping List's struck Lines show the one coming back soonest first, each with when it comes back beside it, such as "in 3 days". ([obf-1021](https://github.com/paxel/oldbrainfix/issues/328))

### Fixed

- On the desktop, Cut, Copy and Paste in the right-click and Edit menus reach the clipboard. ([obf-1012](https://github.com/paxel/oldbrainfix/issues/319))
- On the desktop, a Session's Tally opens only its entry form, not its Note as well. ([obf-1013](https://github.com/paxel/oldbrainfix/issues/320))
- On the phone, a tap in the Note editor puts the cursor where the finger is. ([obf-1005](https://github.com/paxel/oldbrainfix/issues/312))
- The Linux .deb, AppImage and Homebrew build start on older systems with glibc 2.35, such as Ubuntu 22.04 or Debian 12. ([obf-1025](https://github.com/paxel/oldbrainfix/issues/332))
- A tapped box ticks and its Line strikes through at once, the save following; a failed save shows it as before with a message. ([obf-1031](https://github.com/paxel/oldbrainfix/issues/338))
- A phone's question no longer goes missing, and Ask on the phone and desktop says what it is doing and why it failed. ([obf-1010](https://github.com/paxel/oldbrainfix/issues/317))
- On the phone, the app stays quick while a recording is transcribed; a Transcript may take about twice as long. ([obf-1030](https://github.com/paxel/oldbrainfix/issues/337))
- A Reminder's notification opens its Note at once, ticking, Capture and lists are quicker, and the phone stays responsive while syncing with the computer. ([obf-1032](https://github.com/paxel/oldbrainfix/issues/339))

## [0.6.0] - 2026-11-14

### Added

- On the desktop, `oldbrainfix --version` and `oldbrainfix -V` print the installed version, such as "Old Brain Fix 0.6.0", without starting the app.
- On the phone and the desktop, Snooze (10 min, 30 min, 1 h) is also in the Agenda row's ⋮ (on the desktop also its right-click) and beside Done at the top of the Note editor or Note dialog, so an Occurrence can still be snoozed once its notification is gone.
- On the phone and the desktop, Not today in the notification, the Agenda row's ⋮ and the Note editor or Note dialog offers Skip, which leaves an Occurrence neither Done nor Missed and stops its alarm, and Tomorrow, which skips it and adds a one-time Occurrence the day after at the same time, without changing the schedule; on the desktop Ctrl+Z takes either back, and its notification shows Snooze's and Not today's choices in place.
- A skipped Occurrence shows struck through as skipped on the Agenda for the day, never shows in the Missed Summary, and leaves the Adherence, which counts it beside the share, such as "92 % this month · 3 skipped"; a Session's "skipped" now counts these skips instead of its Missed runs.
- On the phone and the desktop, the When line of the Routine editor also reads a one-time Reminder in words relative to now, such as "tomorrow 7 pm", "tonight", "in 2 hours" or "in 3 days" (in German "morgen 19 Uhr", "heute Abend", "in 2 Stunden"), and times such as "7 pm" (in German "19 Uhr"). "Tomorrow" without a time is when this Device's Quiet Hours end, or 09:00 while they are off, and "tonight" is 19:00. On the phone and the desktop a new Reminder also offers the buttons In 1 h, Tonight, Tomorrow and In a week under the When line, each with its time, which set the Reminder with one tap or click.
- On the phone, every Note list (Unsorted, an Area, a Topic, All Notes, the search's hits and the Trash) has Select in its bar, which puts a box on each card, and the Notes ticked are filed with File into…, merged into one Note with Merge into…, given an Importance or moved to the Trash at once, with one undo at the top for all of them, or restored together in the Trash. On the desktop the cards selected with Ctrl-click or Shift-click offer the same in a card's right-click menu and in the Note menu, and Ctrl+Z takes back the trash or the Merge of all of them at once.
- On the desktop, the card lists work with keys: Up and Down move the selection, Shift+Up and Shift+Down extend it, Ctrl+A selects all cards, Enter opens the Note, Delete moves the cards selected to the Trash for Ctrl+Z to bring back, 1, 2 and 3 make them Important, Normal or Unimportant, Ctrl+Shift+M merges them, and Down in the search field goes to the first card found; Unsorted and the Trash have a search field too, which Ctrl+F there reaches instead of going to All Notes, and the Trash's also finds its Routines, Reminders and Frogs by their Note.
- On the desktop, Ctrl+Enter runs the main action of every dialog, such as Save, Create or Send, also in the Routine editor, a Tally entry and the New Tally and Session pages, the first field of a dialog such as a name, the Routine editor or a Tally entry has the cursor as it opens, Ctrl+1, Ctrl+2 and Ctrl+3 in the quick note and the capture popup save with a Nudge in 10 min, 30 min or 1 h, and Shift+Enter in the popup starts a new line while Enter still saves.
- On the desktop, the window opens as large and where it was closed, maximized if it was, with the sidebar as wide and the Note dialog as large as they were left, each kept on this computer only; a window whose monitor is gone opens centred, and the Note dialog is resized by dragging its edges and corners.
- On the desktop, the menu bar has an Area menu with Rename (F2), Colour and icon, Share…, People, Export as Pack… and Delete for the Area or Topic shown, and an AI menu that opens the AI port's card in the Settings and the review of an AI Task that waits, and the sidebar shows how many Notes Unsorted holds, such as "Unsorted 7", and folds an Area's Topics with the chevron at the end of its row, kept on this computer.
- On the phone and the desktop, the Areas list and the sidebar keep your own order of the Areas, which a drag on the handle of an Area's row on the phone, a drag of the Area's row in the sidebar, Move up and Move down in the desktop's Area menu and right-click, and Alt+Up and Alt+Down change, the same on all of your Devices and in File into…, Area Locks, Link to… and Notes for the feedback; the others in a Shared Area keep their own order, and once an Area has been moved, a new Area goes to the end.
- On the phone, a long press on the "+" of the Agenda or the lock screen opens the capture screen for text at once, without the fan, and a screen reader announces it with the button.
- On the phone and the desktop, Settings has a search field at the top that shows only the settings whose name or detail line holds the words typed, under their section's heading, and says so when none does; on the desktop Ctrl+F puts the cursor into it while the Settings are open.
- On the desktop, Alt+Up and Alt+Down move the Checklist or Shopping List Line the cursor is in one place within its group or the top level, as Move up and Move down in its ⋮ do, and a Line is dragged up or down by the handle beside its ⋮, a line showing where it goes; a Shopping List's open Lines move among the open ones, on the phone too by Move up and Move down in their ⋮, and the struck ones stay where they are.
- On the desktop, Record keys beside the Settings' hotkey field takes the next keys pressed together as the hotkey, none of the app's own keys working meanwhile and Esc stopping it, while the field still takes the keys typed out.
- On the phone, Add to home screen in a Tally card's ⋮ puts a shortcut on the home screen that opens the Tally's entry page directly, after the unlock behind the App Lock, and goes back to the home screen once the entry is saved; on the iPhone, Add to the app icon puts the Tally among the actions of the app icon's long press instead.
- On the phone and the desktop, Open a Backup… on the Backups page, on the desktop also in the File menu, opens a Backup file with the passphrase or the recovery key and shows its Notes as a Pack's tree under its date, those from its Trash marked and on the phone those of a closed locked Area only once unlocked, and Add brings the ticked ones back as copies in new Areas without restoring the Backup or changing anything else.
- On the desktop, "Open in its own window" in the Note dialog and a card's menu opens the Note in a window of its own beside the main window, one window per Note, for reading and editing, with "Keep on top" to keep it above all other windows (greyed on Wayland, which does not allow it).
- On the phone and the desktop, a tag may hold a "/" to nest it, such as "#life/health/back", which is drawn as one tag and opens the search for it, and the search for "#life" finds it; Tags below the Areas, in the phone's Areas list and the desktop's sidebar, lists every tag by its levels with its count of Notes, a tap or click on one searching for it, typing "#" in the search offers the tags as buttons under the field, and a Session's tag filter on "#sport" also shows the Tallies tagged "#sport/run".
- On the phone and the desktop, any file can be attached to a Note, on the phone with File in Capture and in the fan of "+", Attach a file in the Note editor or by sharing it from another app, on the desktop by dropping it onto the window or the Note dialog or with Attach a file… in the File menu and the Note dialog, shown on the card and in the editor with its name and size, alone as the Note's card, a Note of files without words titled by the first file's name in lists and alarms, opened on a tap or click, a PDF on the phone full screen in the app with its pages swiped and zoomed and its Attachment Text one tap away, any other file with the system's app for it, a file that could run a program on the computer or install an app on the phone asking first, and its text read out of a PDF (its scanned pages by the text recognition), a Word, Excel or OpenDocument file, plain text or Markdown, shown dimmed as its Attachment Text, the phone leaving a longer PDF or a larger file to the computer, which reads every file waiting, and removed as a photo's file or text is.
- On the phone and the desktop, a Note or an Area can be marked Hidden from AI in the card's ⋮, the Area's menu, on the desktop also its right-click in the sidebar, or the badge of the Note editor or Note dialog, so that no AI on the computer reads it, shown by a shield, not offered in a Shared Area, and filing it into a Shared Area, merging it with a Note of a Shared Area either way, sharing it, sending it or putting it into a Pack asks to show it to the AI first.
- On the desktop, File ▸ Export as vault… writes every Note, other people's in Shared Areas and those Hidden from AI included, as Markdown files into a new folder, a folder per Area and Topic, with their Sections, Lines, Tally entries and files and, as properties at the top of each file, their capture time, Area, Topic, Importance and Routines and Reminders with their check-offs, for another app such as Obsidian; Rebuild from a vault on the first start brings such a folder, or one of Markdown files made elsewhere, back into the empty app as new Notes.
- On the desktop, AI ▸ Ask… (Ctrl+K) asks an AI provider you enter in the Settings with your own API key, Anthropic or an OpenAI-compatible one such as DeepSeek or a local Ollama, about your Notes and answers only from the Notes its model read for the question, each statement linked to its Note, or says "That's not in your Notes", with Keep as Note; a link to a Note the model did not read is removed and the answer then says "A source could not be checked", only what its model finds and reads is sent, never what is Hidden from AI, the key stays on this computer, a change the model makes waits as an AI Task for review, and the AI port gains the same tools to find Notes and list what is new and tells the AI apps that connect to it the same rule for answers.
- On the phone, Ask in the Agenda's bar, shown once a computer of yours is paired, sends a question to that computer, which asks its provider and answers as the Ask panel does, with links to the Notes, which open on the phone, the line "A source could not be checked" where a link was removed, and Keep as Note; before the first question, and again when the computer asks another provider or model, the phone names the provider, its model and address and what is sent and asks your permission, and on the Sync page a paired computer can be given an address by hand, such as its Tailscale name, so that the phone asks and syncs through a VPN away from home.
- On Android, Print in any app can print to Old Brain Fix, which opens Capture with the pages as a PDF named after the document, as for a shared PDF, and Settings ▸ Print to Old Brain Fix says whether this printer is on and opens Android's print settings to turn it on.

### Changed

- On the phone and the desktop, Sync picks a sync bundle's Device or Everything with radio buttons instead of a dropdown.
- On the phone and the desktop, deleting what can be restored no longer asks first: a Note moved to the Trash, a Routine or Reminder, a Frog, a Tally entry, a Line, the "From …" label, a Transcript or a Photo Text goes at once. On the phone the announcement at the top undoes it with a tap for 10 seconds; on the desktop Ctrl+Z and Edit ▸ Undo undo the last delete, check-off, filing or Merge. A Checklist and a Shopping List show their deleted Lines under the folded "Removed Lines" in the Note editor and the desktop's Note dialog, each with Restore.
- On the phone and the desktop, a tap or click on an Occurrence on the Agenda or on its notification opens its Note in the editor or the desktop's Note dialog, with Done, Snooze and Not today at the top once it is due, instead of the Routine editor or the app as it was; Edit schedule in the row's ⋮ (on the desktop also its right-click menu) and the Routine's badge open the schedule.
- On the phone and the desktop, File into… starts with a filter over the Areas and Topics, shows the last three Areas or Topics this Device filed into at the top, and offers New Area… at the end and New Topic… under each Area (in Advanced, for who may set up a Topic there), which make the Area or Topic and file the Note into it at once.
- On the phone and the desktop, leaving the Routine editor, a Tally entry or the New Tally and New Session pages, by Back on the phone, by Esc, a click beside the dialog or back on the desktop, saves a change that can be saved and asks "Discard changes?" only about one that can't, instead of dropping it.
- On the phone and the desktop, a Line of a Shopping List or Checklist checked on the Agenda stays there struck through for the day, on the phone also in the Agenda widget, and its box unchecks it, while "Hide what's checked on the Agenda" still removes it at once.
- On the phone and the desktop, a tap or click on a Shopping List's or Checklist's heading on the Agenda opens the list with the cursor in a new empty Line after the open ones, on the phone with the keyboard up; left unused, that Line is dropped.
- On the phone and the desktop, Add to a Shopping List on the capture screen or in the quick note's More menu names the list and picks it at once while there is only one, such as "Add to Weekly", and otherwise lists the list used last at the top.
- On the phone and the desktop, a new Tally entry starts each field without a target with its value in your latest entry, selected so that typing replaces it.
- On the phone and the desktop, a compact card's ⋮ on the phone and a card's ⋮ and right-click on the desktop offer Routine… and Reminder…, in Advanced also Frog and Session…, beside File into… and Merge into…; on the phone a card's ⋮ puts Send to a person, Share to an app, Copy text and Export as Pack… under one Share…, and a detailed card's pencil opens the Note editor in one tap.
- On the desktop, back and forward show each place with the search, person filter and scroll position it was left with, instead of clearing them; a place shown anew starts with none and at the top.
- Sync over the local network carries a photo or voice recording of up to 256 MiB, as bundles and Backups do, instead of 64 MiB.
- On the phone and the desktop, search reads a full-text index instead of every Note, so it finds the same Notes faster in a large collection.

### Fixed

- Sending a Note to a person, on the phone and the desktop, no longer picks the first person in the list: nobody is picked until you choose, and an update starts at the person this Device last sent the Note to, so a private Note does not go to the wrong person.
- On the desktop, the app no longer keeps a processor core busy while it waits in the tray or idles: the line under the menu bar moves at a steady pace and stops after two minutes if a sync hangs, nothing is drawn while the window is hidden, and the AI port answers a tool call when it comes instead of checking ten times a second.
- On the desktop, a start of an updated app ends an older version still running in the tray and runs in its place, instead of opening the older version's window until it was quit.
- On a narrow phone, the days and times in the Missed Summary and the share beside each Adherence figure in a Routine's history wrap onto a second line instead of running off the screen.

### Security

- The phone and the desktop ship SQLite 3.54.1, which fixes CVE-2026-119375 in the SQLite of earlier versions.

## [0.5.1] - 2026-11-08

### Fixed

- On the iPhone, the app shows the Old Brain Fix icon, the question and exclamation mark over a box, on the home screen and in the App Store instead of a stand-in logo.

## [0.5.0] - 2026-11-07

### Added

- An iPhone version of Old Brain Fix, for iOS 26 and newer, which goes to testers through TestFlight once the Apple account is connected; it is not in the App Store yet. The user guide and the privacy policy say where the iPhone differs from Android.
- On the desktop, a right-click in a text field opens a menu at the pointer with Cut, Copy, Paste and Select all, Cut and Copy greyed while nothing is selected. With words selected in a formatted text, and in the quick note and Add to Note while their format bar shows, it also offers the format bar's Bold, Italic, Code, Link and Code block for them. A right-click on the selection keeps it selected.
- On the desktop, every text the Note dialog only shows can be selected and copied: another person's text, a Note's in the Trash, Sections, Transcripts, Photo Texts and the History. Dragging the mouse selects, also over formatted lines, and Ctrl+C copies; a right-click opens Copy and Select all. Links, boxes and tags in them still work with a click.
- On the desktop, a selection being dragged scrolls: while the mouse button is held, the wheel scrolls and the selection follows, and dragging past the top or bottom edge scrolls by itself, faster the further out the pointer is. This works in every text field and in the texts the Note dialog only shows.
- In a formatted text, a Markdown task list item such as `- [ ] milk` or `- [x] bread` becomes a box, ☐ or ✅, on the phone and the desktop: as the space after `]` is typed, when it is pasted and when a Markdown file is imported. It can then be ticked like any box. In code, a code block, a Code text or a plain text it stays as written. Copy as text, Share and Save as Markdown write such a box back as `- [ ]` or `- [x]`, a failed one as `- [x]` with its words struck through, so other Markdown apps show a checkbox.
- A Note with a Frog shows it as a Frog badge in the Note editor, on the phone and the desktop: Open, then Eaten today or Eaten yesterday. A tap offers Eat now while it is open, and Remove the Frog, which asks once and moves it to the Trash. The "+" no longer offers a Frog while the Note has an open one.
- Links to places in the app, on the phone and the desktop: a Markdown link such as `[Backups](oldbrainfix://settings/backups)` opens a Note, an Area or Topic, the Agenda, Unsorted, the Settings or one of their sections, All Routines and Reminders, Backups, Sync, the Profile, the Frogs, New Session or a page of the user guide. "Link to…" in the format bar picks the target from a list with a search, so nobody types an address. A link works on every Device of a Shared Area; where its target cannot be seen, it says "Not available here", and other Markdown apps show its words. A link can also open a file of the shared folder, on the desktop the synced folder, with the system's app, after one question that names the file and the app; files elsewhere never open. The help Notes use these links: the Quick start's description links each step to its place, and "What the icons mean" links to the user guide.

### Changed

- On the phone and the desktop, a table in a formatted text, a pasted one too, is edited right in the Note editor, cell by cell, instead of as its `|` lines or full screen. A tap or click on a cell edits it in place; Tab, Shift+Tab, Enter and the arrow keys move between the cells and into and out of the table. "+" adds a row or a column, and a row's number or a column's letter opens a menu to insert, move and delete it and to align a column left, centred or right. On the desktop the columns' widths can be dragged; they are not stored. Every change is written back as the table's Markdown lines, and "Show as lines" shows them for editing as text until "Show as table".
- The help Checklist "Quick start" says where and how for every step: each Line names the place on the phone and what to tap, such as "Tap the round + at the bottom right of the Agenda, then Text, type a thought and tap 1 h." Its description, under its name, gives the desktop's way for each step: the menus, keys, drag and right-click. A Quick start made by 0.4.0 keeps its words.
- Deleting a Note always moves its Routines and Reminders into the Trash with it, and restoring the Note brings them back, on the phone and the desktop, also when an Area or Topic sends its Notes to the Trash. The question names them, such as "Delete this Note and its 1 Routine?", and offers only Cancel and Delete; "Delete only the Note" is gone. A Routine left without its Note before shows "The Note is in the trash" or "The Note was deleted" in All Routines and Reminders.
- Tallies count in sets instead of multipliers, on the phone and the desktop. "Counts in sets" in a Tally's setup gives its entry form "Add set", which adds a set that starts with the values of the set before, such as 60 kg × 10 and then 65 kg × 8; each field totals the sets by its rule, reps by their sum, a weight by the largest. A Tally with a multiplier counts in sets, so 3 Rounds × 20 Push-ups shows as three sets of 20. A new kind of field, the Check field, is a box in each entry whose ticks the chart counts, such as one Tally per room for cleaning.
- A Tally's bar length, a day, a week, a month or a year, is set in its setup and synced with the Note instead of picked on its card, and its targets count per bar. The charts show slim bars with gaps, the newest on the right, as many as fit; a single bar no longer fills the chart. On the desktop the AI port reads sets and Check fields and sets them up.
- A Session's card and its page list its past runs, newest first: the date and each picked Tally, done or not done, on the phone and the desktop.

### Fixed

- On the phone, the swipe between the Agenda and the Areas list reacts at once to a quick short flick and no longer stutters: the two pages lie side by side and the Areas list is ready before the swipe starts. Back and the folder go between them as before. Tapping the version under About Old Brain Fix seven times shows how long the last frames took, at the bottom left, for reporting from the phone; seven more taps hide it.
- The desktop draws arrows, ticks and other symbols that showed as empty squares, such as the → in Notes, with the fonts Noto Sans Symbols 2 and Noto Sans Math.

## [0.4.0] - 2026-11-04

### Added

- On the phone and the desktop, a field of a Tally can multiply another field of the same Tally, such as Rounds of Push-ups: its page has "Multiplies" with Nothing and the other fields, and the setup shows it as a badge. In each entry the other field counts as the two values multiplied, so 3 rounds of 10 push-ups count as 30 in the totals, targets and charts, and the entry shows "Push-ups 3 × 10 times"; an entry without a value for the multiplier counts as it is. The multiplier has no total, chart or target of its own. It is read from the entries as they are, so older entries count the same; hiding the field it multiplies makes it a field of its own again. On the desktop the AI port sets it up and reads entries with the product.
- On the phone and the desktop, Settings has an Agenda section with "Hide what's checked on the Agenda", off by default and kept for each Device. Switched on, a Done Occurrence, a Checklist Routine's checked Line and a Session's pick with its entry leave the Agenda at once instead of staying struck through, and a group with nothing left goes with them, "Eat a frog" too once today's Frog is eaten; the phone's widget follows. On the desktop the AI port reads the setting.
- On the phone and the desktop, a Routine or Reminder is checked off from its Note: the Note editor shows at the top the Occurrence that is due, such as "Due 15:00", or else the latest Missed one with its day, with Done, and for a one-time Reminder, the Note's only one, also "Done and move to trash", which moves the Note with the Reminder to the trash and closes the editor. A Note's card, compact or detailed, has a box for today's Occurrence of each of its Routines and Reminders, which checks it off and unchecks it as the Agenda's box does; a long press on the card still opens the editor. Snooze stays in the notification.
- On the phone and the desktop, the pool of a Session, on its Note's page, the New Session page and the Routine editor, shows the #tags found in its Tallies' texts above the list, such as #sport and #cleaning, those most Tallies carry first. Picking one or more shows only the Tallies carrying any of them; ticked Tallies the filter hides stay ticked, and a line says how many. New Tally from a filtered list starts the new Tally's name with the picked tags. The filter is not saved and lasts while the page is open; Rolling's order is changed only in the whole list.
- On the phone and the desktop, Settings ▸ Agenda has "Move a Note to the Trash when its one-time Reminder is done", off by default. It is a setting of the person, the same on all of their own Devices, and never reaches anyone else. Switched on, Done on a one-time Reminder that is a plain Note's only Routine or Reminder moves the Note with it to the trash, wherever it is checked off: the Agenda, the phone's widget and full-screen alarm, a notification, the Note editor or dialog, which closes, and the card. Checklists, Shopping Lists, Tallies, Sessions and Notes with a Routine or a second Reminder stay. Unchecking does not bring the Note back; it comes back from the trash, still Done. On the desktop the AI port reads the setting.
- On the phone and the desktop, a formatted text holds code blocks: lines between two fences of three backticks or tildes show in a fixed-width font on a grey background, exactly as written, with no format, table, #tag or box read inside. A word after the opening fence, such as "```bash", names the language and is kept without showing. As in CommonMark, a block ends only at a fence of the same character at least as long as the opening one, so a block opened with four backticks keeps a line of three, and a block without a closing fence runs to the end of the text. "Code block" in the format bar puts the lines of the selection into a block, or takes a block's fences off. Before, fenced code showed as written.
- On the phone and the desktop, a plain Note's whole text can be Code: it shows exactly as written in a fixed-width font on a grey background, without line wrapping, and nothing in it is read as a format, a #tag or a box. In the Note editor it scrolls sideways; on a card it is cut off at the edge. The editor's new "Text format" badge switches between Plain text, Formatted text and Code; a formatted text can become Code but still never plain again. When a pasted text looks like a script or code, such as one starting with "#!/" or lines ending in ";" or "{", the editor offers "Keep as code" under the text, and the paste does not format the text. Search finds the words of a Code text, and sharing and copying give it as written. A Note with a Code text can't be made a Checklist, Shopping List, Tally or Session until its text format is changed back. Older versions of the app show a Code text read-only. On the desktop the AI port reads the format of a Note's text and sets it.
- On the phone and the desktop, every Note has a History, on the Note editor's bar on the phone and under Note ▸ History on the desktop. It lists every change, the newest first, with who made it and when: the text before and after, Amends added and changed, Lines added, renamed, checked, unchecked, deleted and restored, the Importance, the Area and Topic, the kind, the text format, the trash, and photos and recordings. "Use this version" brings an older text of the Note or of an Amend back as a new change; nothing is deleted. On the desktop the AI port reads it.
- On the phone and the desktop, a web address written into a text, starting with "http://" or "https://", is a link: a tap or click on it opens it in the browser, in plain and formatted texts, on cards, in Sections and in the read views of the Note editor and dialog. A tap beside it still switches the card, and a long press still opens the editor. Punctuation right after the address, such as a full stop or a closing bracket, is not part of it. An address inside code, a code block, a Code text or a link stays as it is, and a #tag or a box inside an address is none. The text itself is not changed.
- One switch, Simple or Advanced, on the phone and the desktop. The first start asks it on the Starter Set page, Simple picked; Settings changes it any time. It is a setting of the person, the same on all of their own Devices. Simple offers making Notes, Checklists, Shopping Lists, Reminders and Routines; Advanced adds Tallies, Sessions, Frogs, Topics, the format bar and roles in Shared Areas. What was made before stays visible and usable in Simple. Someone who never chose, as everyone updating from 0.3.1, has Advanced. On the desktop the AI port reads the choice.
- On the phone, Settings ▸ Look has "Fat fingers", off by default and kept for each Device. Switched on, text shows 1.3 times its size on top of the system's font size, and icons, buttons and tap targets 1.3 times theirs; the Agenda's rows grow with them, and so does the text of the home-screen widget. Actions that no longer fit on a page's bar, such as some of the Note editor's, go into ⋮ at its end. On the desktop, Settings ▸ This computer has "Bigger text and icons", off by default, which zooms the window to 1.3 times. The AI port reads the setting.
- On the phone and the desktop, the app explains itself with its own Notes, in their own Area "Old Brain Fix" with a brain icon: "Quick start", a Checklist of steps to try that shows on the Agenda as one row with its count, and "What the icons mean", with pictures of the icons and their names and meanings in its text. An update also brings a "What's new in X.Y.Z" Note with that release's notes, one for each version passed. Each Note is made once per person, in the language of the Device that makes it first; the user's other Devices get it by sync and make none, and a deleted one does not come back. The Area icon "brain" can be picked for any Area.
- On the phone, "Export as Pack…" in the menu of an Area, a Topic and a Note, on a card's ⋮ and on the Note editor's bar, makes a Pack: a file of copies of Notes for another Old Brain Fix user, shared through any messenger, mail or files. A tree shows what it holds, every Note ticked with its Routines, Photo Texts and Transcripts, while Reminders, photos and recordings start unticked; "Tick all", "Untick all" and the size update as you tick. A Note brings what it is, its text, Amends, kind, Lines unticked, Tally fields, Session pool, Routines and an open Frog, never Tally entries, ticks, check-offs, its Capture Context or its history; ticking a Session ticks the Tallies it picks from, and a Session without one stays out. "Add my Profile" signs the Pack with your Profile. Opened with the app, a Pack shows the same tree, all ticked, and "Add" puts the copies into new Areas and Topics, "Health (Pack)" where a Health exists, Routines starting that day and Reminders already past left out. With a Profile it says who it is from, offers to add them to People, and "Claim as mine" unticked leaves each Note a "From Ann" badge until you remove it; a changed Pack and one from a person you blocked are refused. On the desktop, "Export as Pack…" is in the right-click menu of an Area, a Topic and a card, on the card's ⋮, in the Note menu and in the Note dialog; the tree opens as a dialog and "Save…" saves the file where you choose. "File ▸ Open Pack…" and a Pack dropped onto the window open it in the same tree, "From Ann" shows on the card and as a badge in the Note dialog, and the AI port reads who a Note came from.
- On the phone and the desktop, the schedule in the Routine editor starts with a line, "When", that shows it as a sentence in the app's language, such as "Weekdays Mon, Thu at 08:00, 15:00, until 12/31". Typing in it sets the repeat, the times, the start and the end as you type, with the next word, weekday names and times offered under it; words it does not understand are marked and change nothing. It covers everything the Simple schedule can do; on an Advanced schedule it shows a summary and "Switch to Simple to type". Only the schedule is saved, not the sentence.
- The guide has a page on syncing through Syncthing or Autosync.
- The guide has a page on calendar apps such as FamilyWall: their appointments on the phone's Agenda through the phone's calendar, and Routines and Reminders exported into them as a calendar file.
- On the phone and the desktop, Settings ▸ Send feedback writes to the developer: a field for what happened or what could be better, ticks for the version, the system and the device and the install method, ticked at first, and for the last crash report (phone) and Notes as a Pack picked in the Pack's tree, not ticked. A preview shows exactly what is sent; Mail opens the mail app with it, and Share hands it with the Pack to any app on the phone, while the desktop saves it as a file and the Pack to attach.
- On the phone and the desktop, the Agenda's bar has New Session, after New Routine or Reminder, in Advanced. It makes a Session as New Session on All Routines and Reminders does. On a narrow phone, and with Fat fingers, the bar's last buttons move into ⋮.

### Changed

- On the phone and the desktop, a place captured within a Named Place shows only the Named Place's name, such as "Home", on the cards, in the Captured badge and its dialog and with each Section, where it also showed the coordinates; a place without a Named Place still shows its coordinates.
- On the phone and the desktop, the Capture Context of a Note and of each Section shows as one line under its text, smaller and in a lighter colour, so the text reads first: its time, place, calendar events, Bluetooth devices and the app it was shared from, joined by " · ", such as "12:40 · Home · Dentist", the Note's on its full card and each Section's on the full card and in the Note editor, where it showed above the text on full cards, with a line of its own for each detail. A Section captured the same day as the part before it shows only its time, and in the Note editor a Section's line opens its Captured details, each with Remove.
- On the phone and the desktop, a Checklist, a Shopping List or a Tally starts with its name, the first line of its text, as a heading, and its description, the rest of the text, small under it and folded to one line until a tap unfolds it; its Lines or its Tally follow right after, then the badges, and the Amends at the end. In the Note editor the name and the description are two fields, saved back as one text; no Note is rewritten for it.
- On the phone and the desktop, the Note editor's kind badge shows on every Note, "Plain Note" too, and changes the kind: a Plain Note becomes a Checklist, a Shopping List or a Tally, a Checklist becomes a Shopping List and a Shopping List a Checklist with their Lines kept, and a list becomes a Plain Note again. The editor's own "Make it a Checklist" and "Make it a Shopping List" buttons are gone.
- On the phone and the desktop, every card in a Note list has a compact view and a detailed view, where a compact card showed the first line and the media and a tap only unfolded it. The compact view shows a Plain Note's first line and the two lines after it, a Checklist's name and "3 of 7 open", a Shopping List's name and "4 open", a Tally's name and each field's total today against its target, and for a Note that runs a Session its next run and "done 4 / skipped 1 this week"; it has no Capture Context and none of the buttons at the bottom, its ⋮ sits top right and offers File into… and Merge into… on the phone. The list's switch shows every card compact or detailed; a tap on a card, on the desktop its view button beside ⋮, switches only that card, and the Device keeps it so until the list's switch changes. A Shopping List's detailed view folds its struck Lines under the open ones until a tap shows them; that fold and a card's unfolded description stay as left on the Device. The Agenda's just-captured card starts detailed.
- On the phone and the desktop, a Tally is read on its card: its detailed view shows "Add entry", "One bar per" Day, Week, Month or Year, one chart per field and its entries, newest first, where they showed only in the Note editor. The latest five entries show and the older ones fold under how many they are until a tap shows them; the length of a bar and that fold are kept per Tally on the Device. In a Shared Area "Show entries" picks whose, your own at first, and the compact view's totals count your own entries too, where they counted everyone's. The Note editor holds only the setup: each field's rule, unit and target as badges, a tap opening the field's page, and Add field.
- On the phone and the desktop, a Session is a kind of Note: the Note holds the pool, how many it picks, the counts of single weekdays and the rule, and any number of its Routines run it, such as Monday and Wednesday at 7:00 and Saturday at 10:00. Before, each Session was one Routine with its own pool. The Note editor's kind badge makes a Plain Note a Session and back. Its page shows the pool with New Tally, the count with − and +, and the rule and the weekdays' counts as badges; "+" adds a Routine that runs it, and a Routine's editor holds only its schedule. Rolling goes on from one Routine's run to the next. The detailed card shows the pool, today's picks to record and how often it was done and skipped in each of the last four weeks; the compact card shows the next run of any of its Routines and this week's runs of all of them. A Session made with an earlier version keeps its pool and its picks and reads as a Session Note; nothing is rewritten for it.
- On the desktop the AI port reads a Session's setup on its Note with the Routines that run it, and sets up a Note as a Session or changes its setup, as a change that waits for the review.
- On the desktop the AI port reads the name and description of a Note of a kind, and can turn a Checklist into a Shopping List or back as a change that waits for the review.
- On the phone and the desktop, an all-day Routine or Reminder rings from 15:00, where it rang from 09:00 and then Re-nagged all day; before that time it only shows on the Agenda. The time is set for each Device in Settings under Alarms, "All-day items remind from". When the Quiet Hours hold that time, its first ring waits until they end. A calendar file from Export or Share gives an all-day event its alarm at the same time, and the AI port's read_settings lists it.
- On the phone and the desktop, each badge of the Note editor, the Tally setup and the New Tally and New Session pages starts with one icon for its setting, the same whatever the value, such as one for the kind. A setting with a few fixed values shows its value as an icon, such as the kind, the Importance, Show on the Agenda, Show ticks and the rule of a Tally field or a Session; any other value shows as short text, such as "Household". A badge no longer shows an icon next to the same word, the dialog of a badge still names everything in words, and a screen reader still reads each badge as its setting and its value.
- On the phone and the desktop, the Agenda shows a Shopping List, a Checklist without a Routine, a Checklist Routine and a Session as a heading with its entries indented under it, each with its box. A Shopping List showing its open Lines is its name with those Lines under it, where each Line was a row of its own; a Checklist is its name with its open Lines, checkable there, where it was one row "Before the trip: 3 of 7 open"; a Session's picks have boxes, where they were bullets. A Session's own box only shows Done: it checks itself once every pick has an entry, and a tap on it does nothing. The Agenda's rows are tighter, with boxes and buttons still 40 dp on the phone. The home-screen Agenda widget shows the same groups: a Shopping List's and a Checklist's name with their open Lines indented under it, each with its box, which checks it there, a Session with its picks under it, each with its box, and a tap on a pick opens its entry form.
- On the desktop, buttons look like buttons: rounded rectangles with a fill and an outline in light and dark, darker or lighter under the pointer and while pressed, with a ring while they have the keyboard focus. The main action of a dialog or page, such as Save, Done or Create, is on the teal accent; Delete, Remove and Move to Trash are on the error colour. Links stay links, and icon-only buttons such as ⋮ and Edit get the same rounded background under the pointer.
- On the phone and the desktop, a Checklist without a Routine has the same three choices as a Shopping List under "Show on the Agenda" in its card's ⋮ and its editor's badge, where it had an on/off switch: Off, one row with the number of its open Lines, such as "Before the trip: 3 of 7 open", or each open Line under its name. A Checklist switched off stays off and one switched on shows each open Line; the home-screen widget shows it the same way. On the desktop the AI port reads the choice with the Checklist and sets it as a change that waits for the review.
- On the phone, a folder first in the Agenda's top bar, "Search and browse", opens the Areas list, where the small floating magnifier above "+" opened it. Only "+" floats on the Agenda; the search by text and by #tag stays in the notes browser.
- On the phone, the home-screen Agenda widget shows the same days as the Agenda: today, then tomorrow and the five days after it, each under its heading with its Occurrences and appointments, where it showed only today. It scrolls through them. Only today's rows and the Missed Occurrences are checked off on the widget; a tap on a later day's row opens the app.
- On the phone and the desktop, each Line of a Shopping List ends in a badge with its reappear time in the Note editor: "—" for none, "Once", or a number with a unit, such as "4w" or "3m". A tap opens None, Once or After with a number from 1 to 99 and day, week, month or year, where it was Once or one to four weeks in the Line's ⋮. Months and years go by the calendar, to the last day of a shorter month. A new Line starts without a reappear time and, once checked, stays struck through until one is set. Lines keep the weeks they had. Older versions of the app read a time they do not know as one week. On the desktop the AI port reads and sets the number and the unit.
- The user guide on the website starts each section with a short box: what it is for in one line, at most five steps, Phone and Desktop tabs, each with its picture in the light or dark theme, and the rest folded under "More details". The last tab picked is remembered in the browser. The guide's start page lists every box as an everyday task, such as "Import notes from Google Keep", linked to it. Getting started is the first page in this form, describing the first start with Simple or Advanced; the other pages follow.
- On the phone and the desktop, the quick note always has an alarm clock beside "To full editor", in Simple too, where it showed only once Settings ▸ Quick note switched it on: its menu offers Routine and Reminder, as the Note editor's "+" does. The Routine or Reminder editor opens over the quick note, and what is set up there is saved together with the Note; a quick note left with nothing typed saves neither. The switch in Settings ▸ Quick note is now "Frog, Session or Tally", only in Advanced: it adds Frog and Session to the clock's menu and "Make it a Tally" to ⋮, on the desktop to More.
- On the phone and the desktop, a short choice of one value is a row of choice chips with one selected, styled like the Routine editor's weekdays, where it was a column of radio buttons. This covers the Routine editor's choices, the reappear time of a Shopping List's Line, the Importance, kind and text format badges, a Tally's rule and "One bar per", and on the phone the theme and the minutes in Settings. A choice with long options or a detail under each, such as Show on the Agenda or a Session's rule, stays radio buttons. A screen reader reads the chips as one group and the chosen one as selected; on the desktop Tab and the arrow keys move between them and Space picks one.

### Fixed

- On the phone and the desktop the automatic sync with the other Devices and through the shared folder runs beside the app, on a connection of its own to the data, so the app stays usable while it merges what came in, where the phone did not answer for seconds after it started. While a sync of this Device runs, a thin line in the accent moves back and forth under the top bar, on the desktop under the menu bar; with "remove animations" on the phone it stands still, and a screen reader hears "Syncing…" once each time the app comes into view.
- On the phone and the desktop, a Line just typed into a Checklist or a Shopping List in the Note editor shows its ⋮ as soon as it holds text, where it showed only after Return and Backspace. An entry of its ⋮ stores the Line first, then acts; an empty new Line has no ⋮.
- On the phone the Agenda reads its rows once per change, so it opens and updates faster: a check-off, a sync, a calendar read or coming back to the app read them once, where each read them two or three times.
- On the phone and the desktop the Agenda reads its rows beside the app, on a connection of its own to the data, so the app stays usable while it reads them after a start, a sync, a change or coming back to the app, where it did not answer for a moment each time. The Agenda shows its rows read last until the new ones are in, and a box tapped on the phone shows checked at once. On the phone the alarms are planned beside the app too, and each Routine is read once per plan, where it was read again for every alarm.
- On the phone and the desktop, a Session's picks and entries are read once per change, so the Agenda loads faster: they were read again for every run so far, several times per load. On the phone the home-screen Agenda widget takes the Agenda's rows instead of reading them a second time. Whether a Note is a Tally, and which kind each Note is, are read without going through every Tally entry.
- On the phone the announcement after an unexpected stop opens a dialog that says what happened, with Close and Report, where its tap opened the mail at once. Closed, it does not come back before the next unexpected stop. A freeze while the app was in the background, which the phone's energy management ends, no longer counts as an unexpected stop.
- On the phone a quick, short swipe between the Agenda and the levels of the browser switches as soon as the finger lets go, where a flick that passed the touch threshold only with its last move did nothing, and the pages start where the finger is. The browser comes in without the Agenda under it being built again, so the change no longer stutters as it starts.
- On the phone and the desktop the Sync page says that Simple or Advanced and the Trash setting sync to your own Devices and other settings stay on each Device, where it said that no settings are synced.

## [0.3.1] - 2026-11-01

### Changed

- The Note card's ⋮ no longer holds the Importance, which is changed through its badge in the Note editor.

### Fixed

- A Tally that "Another one" swapped into a Session's pick and that then got its entry stays in the pick, done, in its place, even when another Device wrote the day's first pick later, and an Occurrence that lost such a Tally shows it again, so that it is Done once every pick has its entry.
- The Agenda widget draws every row of today, the Missed, Occurrence, Line, Frog, Shopping List and Checklist rows with their boxes included, where it showed "Couldn't add widget." for all but the text rows.
- The text of a Note's Sections, its Amends and the Notes merged into it, can be edited on the phone and the desktop in the Note editor as the Note's own text can, by the Section's author and in a Shared Area by its Managers, and an edited Section keeps its place and its capture time and shows when it was created, when it was last modified and an "edited by" tag with the name of who edited it, the AI port on the desktop edits one as a Pending Change, and the text of a Note and of each of its Sections can be copied with "Copy text" in the ⋮ of its card on the phone and "Copy as text" on the desktop and selected and copied where the editor only shows it.
- On the phone and the desktop, a Checklist and a Shopping List are edited in the Note editor the same way, as one block of text whose Lines each start with an empty box, where a new list starts with one empty Line, Return adds a Line below or moves the rest of a Line into it, Backspace at the start of a Line joins it with the Line above, the Shopping List has no field and no "Add" button at the top and the Checklist no "Add Line" button, and the frame around a group of Lines holds the group's own Line, and the open Lines of a Shopping List keep the order they were typed in, a new Line coming in at the end and a Line that comes back in its place, where the latest showed at the top.
- On the phone and the desktop, each Shopping List has "Show on the Agenda" in the ⋮ of its card and as a badge in the Note editor, as a Checklist has, with Off, one row with the number of its open Lines, the default, or each open Line on a row of its own, chosen by each person for their own Agenda and the Agenda widget and kept on their own Devices, where one setting of each Device in Settings decided for every list; a list without open Lines never shows, and a Device whose setting was "Not at all" or "Each Line that came back today" starts its lists off or with each open Line.

## [0.3.0] - 2026-11-01

### Added

- On the phone and the desktop, today's Agenda shows each Checklist without a Routine or Reminder that has open Lines as one row after the Shopping Lists, such as "Before the trip: 3 of 7 open", which opens the list. "Show on the Agenda" in the ⋮ of its card and in its editor, on for every Checklist, takes it off the Agenda for this person alone, kept on their own Devices, so in a Shared Area each person decides for their own Agenda.

- On the phone, the ⋮ of a photo shown full screen offers Save, which puts it into the phone's Pictures in the album "Old Brain Fix" from Android 10 on, Copy, which puts the picture on the clipboard, and Share, which hands it to the app picked on the share sheet. On the desktop, a right-click on a photo in the Note editor or shown full screen offers "Save image as…", which saves its file where the user says, "Copy image", which puts the picture on the clipboard, and "Open in another program", which opens it in the computer's program for pictures.
- On the phone under Settings ▸ Import and on the desktop with File ▸ Import… ▸ "A folder…", a folder of Markdown and text files becomes Notes, each dated when its file was last changed, in a new Area named after the folder, none of them Nudged.
- On the phone with "Import from Google Keep" under Settings ▸ Import and on the desktop with File ▸ Import… ▸ "Google Keep…", a Google Takeout export of Keep, as its zip file or unpacked folder, makes each of its notes a Note in a new Area "From Google Keep", dated when it was made in Keep. Each keeps its labels as #tags, a list becomes a Checklist with its checked Lines that stays off the Agenda until switched on, and its photos stay photos. None of them is Nudged, and none comes from Keep's trash.
- On the phone, the "+" of an Area, a Topic and All Notes fans out Note, Checklist, Shopping List, Tally, Session and Frog, in an Area also Topic, each filed into the Area or Topic shown, or into none from All Notes: a Checklist or a Shopping List takes its name and opens with the cursor in its Lines, a Frog takes its name only, a Tally takes one page with its name and its fields, each field's rule, unit and target as badges, and a Session takes one page with its name, its pool, where "New Tally" makes a Tally without leaving the page, and its count, rule and schedule, every day all day at first, as badges; on the desktop the "+" at the end of the list's heading offers the same kinds in a menu, its pages as dialogs over the window.
- On the desktop, View ▸ Theme offers System, which shows the window light or dark as the computer is set and follows its changes, on Linux through the desktop portal, Light and Dark, kept on this Device, and the text in both themes has at least the contrast WCAG AA asks for.
- On the desktop, a click selects a card, Ctrl-click (Cmd-click on macOS) adds a card to the selection or takes it away and Shift-click selects every card from the one clicked last. The selected cards, marked with a check, move together into an Area or Topic when one of them is dragged onto it in the sidebar or with File into… from a card's right-click, the Note menu or Ctrl+M, whose dialog says how many go. A card this Device may not move stays where it is, and the announcement's details say how many moved and how many stayed.
- The place, the calendar event, the Bluetooth device and the source app captured with a Note or a Section can each be removed on its own, on every Device and for the people of a Shared Area, where the Note's author and the Area's Managers may remove them. The time it was captured stays. They are removed on the phone and the desktop with "Remove" beside each in the Captured badge's dialog and under each Section, and on the desktop the AI port can remove them as a change that waits for the review.
- On the desktop, the AI port's card in the Settings offers "Who may connect", kept on this Device: "This computer only", as before, or "Docker containers on this computer". With it, the port listens on Linux only on the Docker bridge and on macOS and Windows on 127.0.0.1, accepts only the bridge's address and host.docker.internal as the request's host, copies its configs and command with http://host.docker.internal:<port>/mcp and, without a Docker bridge, says so and does not open. In both, a request naming any other host is refused.
- On the desktop, the AI port names what kind each Note is and its parts, sets up Tallies, Sessions, Checklists, Shopping Lists and Frogs as changes that wait for the review, where they show under Tallies, Checklists and Shopping Lists, Frogs and Sessions changed, and reads a Tally's entries, the ticks of Lines and Boxes, check-offs, eaten Frogs and a Session's picks with their dates and by a range of days, while it never writes any of these.

### Changed

- The quick note, the phone's text capture screen and on the desktop a dialog over the window, which File ▸ New Note, Ctrl+N and "+" open in place of the capture field above the lists, and the capture popup, shows only the text, the buttons that add a recording, a picture or a file, the Nudge buttons and "To full editor", which saves the Note Unsorted with a Nudge in 1 h and opens it in the Note editor, and Settings under "Quick note" switch File into…, Routine, Reminder, Frog, Session or Tally, which adds "Make it a Tally", Add to a Shopping List, the Importance and the format bar on for it, and the Nudge buttons off for a single Save.
- On the phone and the desktop, a Session's editor sets how many it picks each time, 1 to 99, with − and + instead of a typed number, and each weekday shows "As every day" until its switch, on the desktop its checkbox, gives it a count of its own, set the same way.
- On the phone and the desktop, a new Routine or Session starts every day, all day, instead of at 08:00, a new Reminder still at the next full hour, and "Add a time" starts from the current time, on the phone in its picker instead of at 08:00 and on the desktop in the time field, which it adds as is or which is typed over.
- "Send my Profile" and "Send yours back" send the Profile card as a small file with the picture, such as `Ann.obfcard`, instead of a link, on the phone through the app picked and on the desktop saved where the user says in place of "Copy my Profile link". A card file tapped in a messenger, the Files app or a download on the phone, or dropped onto the desktop's window, picked under "Import bundle…" or given to `oldbrainfix open`, opens in the app and adds the person by the same rules. Card links no longer open the app, and the QR and pasted links work as before.
- On the phone and the desktop, the Lines of a Checklist are typed in place in the Note editor, where Return splits a Line or starts a new one, Backspace at the start of a Line joins it with the Line above, and two buttons above the phone's keyboard, or Tab and Shift+Tab on the desktop, move it into a group and out. A Shopping List's field adds a Line on Return while its Lines are renamed in place. Everything typed is kept on leaving, and Lines left empty are dropped.
- On the phone, the field of the Note editor, of Add to Note and of the quick note with the format bar shows a table as the same bordered grid as the card instead of its Markdown, opens it full screen with a tap, and treats it as one block. The cursor passes it whole, text typed right before or after it goes on a line of its own, and deleting it removes the whole table, asking first while its cells hold words.
- On the phone, the home-screen Agenda widget shows everything the Agenda shows for today, in its order: the Missed Summary, the Unsorted count, calendar appointments, Routines and Reminders with a Checklist Routine's Lines and a Session's picks, Shopping List and Checklist rows and "Eat a frog", Masked as on the Agenda. It scrolls when taller than the widget and checks off each row the Agenda can check off, Occurrences, Lines, Frogs, Missed Occurrences and Shopping List Lines, with the same result.
- On the phone, every page with a title and buttons in its top bar shows the back button and the other buttons on the top row and the title on its own line under them, wrapped onto a second line instead of cut off, while a wide screen, such as a tablet, keeps the title beside the buttons.
- On the phone and the desktop, a Tally field's unit is typed into one field, under which the known units whose symbol or English or German name starts with what is typed show as suggestions in the Device's unit system, such as kg, km and km/h for "k", on the desktop as small buttons that name their kind on hover. A tap or click on one picks that known unit, and anything else typed stays a unit of the user's own. This replaces a list of every known unit and "Another unit".
- On the phone and the desktop, the Note editor shows the Note's settings as one wrapping row of badges under its text, each an icon with its value, for the Importance, the Area and Topic, when and where it was captured, each Routine and Reminder with its schedule, the kind of a Checklist, Shopping List or Tally, Show on the Agenda and Show ticks. A tap or click on a badge opens a small editor that changes the setting, and the "+" at the end of the row offers Routine, Reminder, Frog and Session.
- On the desktop, the window has a menu bar with File, Edit, View, Note, Sync and Help, a sidebar on the left with the Agenda, Unsorted, All Notes, Frogs and the Areas and Topics that marks the place shown, and above the list back and forward buttons that, like Alt+Left, Alt+Right and the mouse's side buttons, go through the places shown as a browser does instead of one level up, beside a clickable path such as "Areas › Household › Repairs", a Note opens as a dialog over the list, one at a time, instead of in a pane on the right, keeping what was typed when it closes, while the Settings, Sync, Pair a Device, People, Profile, Backups and About open from the menu bar as dialogs over the window instead of as views in it reached through the Profile picture.
- On the phone and the desktop, the button that opens the Trash shows a bin with an arrow pointing up instead of the plain bin, which deletes.

### Fixed

- In the phone's two-row editor, the row above the keyboard shows the cursor's line from its start with the cursor right after the text before it, and scrolls sideways only when the line is wider than the row, to keep the cursor in view.
- On the phone, the Note editor's table button opens the full-screen view on the table it just put in, its first cell being edited, also in a plain Note holding a box typed since the last save, where the view stayed empty.
- On the phone, the Note editor offers Frog and Session beside Routine and Reminder, opening what the card's menu opens, and on the phone and the desktop All Routines and Reminders has "New Session", which makes a Session whose Note is the text typed in its editor.
- On the phone, every page with a floating button, the Agenda, the Areas list and its search results, an Area, a Topic, Named Places and the screen of the App Lock, scrolls its last row fully above the button, so its ⋮, checkbox and text can be reached.
- On the desktop, an Unsorted card can be moved into an Area or Topic by dragging it onto the sidebar, with File into… in its right-click menu or with Ctrl+M, where it could not be moved before.

## [0.2.0] - 2026-10-31

### Added
- On the phone and the desktop, 30 minutes after the first change that people synced by files have not been sent yet, a notification "Changes for Bob and Carol" comes, repeats like the Nudge and waits out the Quiet Hours until each of them was sent their file, and tapping or clicking it offers each person their file in turn, while a file counts as sent, there and with "Send changes to …", only once an app was picked on the phone's share sheet or the file was saved on the desktop.
- On the phone and the desktop, the first start asks whether the user is new to Old Brain Fix, adds a Device of their own or restores a Backup, and "Add a Device of mine" shows this Device's pair code or takes the other Device's, then syncs before any setup, bringing the Profile, Areas and everything else, so that the phone skips the Starter Set and only offers the speech model and the alarm setup, while a failed or cancelled Pairing returns to the first screen.
- On the phone, text Capture has a Gallery button next to Photo and Voice that picks one or more pictures from the phone into the Note as its photos, each with its Photo Text.
- On the phone, an audio file shared in from another app, such as a WhatsApp voice message, becomes a voice Note with its Transcript, several shared at once one Note with a recording each, and a file the phone cannot decode is kept in the Note with an announcement that it could not be transcribed, whose tap shows the reason.
- On the desktop, "From file…" in the capture field and files dropped onto the window make pictures and sound files, such as a WhatsApp voice message in Ogg Opus, m4a, mp3 or WAV, into one Note with their photos and voice recordings, which wait in the capture until it is saved with what is typed, each with its Photo Text or Transcript, a sound file the desktop cannot decode kept in the Note with an announcement, once the Note is saved, whose click shows the reason; voice Notes in Ogg Opus or MP3 from the phone also play and are transcribed on the desktop.
- On the phone and the desktop, a person can be blocked on their Profile page or with "Decline and block" in the preview of a Sent Item from them, which deletes everything they wrote but their check-offs from all of the user's Devices, keeps and shows nothing more of theirs, refuses their Sent Items, leaves the Shared Areas they manage and lists them in a folded "Blocked" section of People, from where Unblock fetches their writing again.
- On the phone, Sync shows the phone's own pair code as a QR with the typed code under it for another phone, a tablet or the desktop to join, Share shows an invite to a Shared Area the same way, and the phone hosts automatic sync for its paired Devices while the app is open and during its background sync, so phones and tablets pair and sync with each other without a computer, and the desktop's Sync view takes such a code typed or pasted in to join a phone or tablet.
- On the phone and the desktop, a person can be added from their Profile card: on the phone "Send my Profile" on the Profile page sends a link through any messenger and "Show my QR" shows it as a QR, "Add a person" in People takes a link pasted, a QR scanned with the camera, which marks the person verified at once, or a QR in a picture, and a card link tapped in another app opens in the app; on the desktop "Copy my Profile link" and "Show my QR" on the Profile page do the same and "Add a person from a link" in People takes a pasted link; a person new to the user is offered "Send yours back" on their Profile page.
- On the phone and the desktop, "Share with…" on the Share page of an Area shares it with a person in People who is not nearby, as Manager or Member, asks once whether changes travel with them through a shared folder or as files, and sends the offer as a file through any messenger, which the desktop saves where the user says; the other phone or desktop, given the file opened or dropped onto the window, shows "Ann shares Household with you as Member" with Accept, Compare codes, Decline and "Decline and block", keeps nothing before Accept, lists undecided offers on the Agenda, and the person's Profile page offers "Send changes to Ann" when changes travel as files.
- On the phone and the desktop, "Replace Note text" and "Append to Note text" under each Transcript and Photo Text in the Note editor, also in a merged Note's Section, take the generated text over into the Note's text, "Remove generated text" removes it after asking once while the recording or photo stays, and "Transcribe again" and "Read the text again" make it anew, also after it was removed.
- On the phone and the desktop, Routines and Reminders ring with a chime of Old Brain Fix's own instead of the notification sound, and "Alarm sound" in Settings picks another sound of the phone or, on the desktop, a sound file that the app plays itself while its notifications stay silent, with the own chime ringing in place of a file that is gone or cannot be played, while Escalation still rings with the system's alarm sound.
- On the desktop, "Open the AI port" in the Settings lets an AI model of the user's choice, local or in the cloud, work on their Notes, Areas, Topics, Routines and Reminders for one task through an MCP server reachable only from this computer and only with its token, with the client config copied for Claude Code, Claude Desktop or another client, while sync pauses and every change waits until "Done, review" lists them by kind with before and after for "Accept all" or "Reject all", a review left open waiting for the next start.
- On the phone and the desktop, "Routine, Reminder, Frog or Session" on a Note's card, or "Frog" in the desktop's Note editor, makes a Frog, a job with no time done once, and the Agenda offers two Frogs a day in an "Eat a frog" section under today's Occurrences, the same on all of the user's own Devices, where "Another one" swaps a Frog, checking one off hides the other for the day, and the heading, on the phone "Frogs" on the Areas list's bar and on the desktop "Frogs" on the left beside Agenda, All Notes and Unsorted, open the Frog view with the open Frogs and a folded "Done" section, while a long press, or a right-click on the desktop, deletes a Frog made by mistake and the trash restores it.
- On the phone and the desktop, "Make it a Tally", in a Note's ⋮ on the phone and in its editor on the desktop, gives the Note fields, each a number with a unit from a known list, shown in metric or imperial as set in Settings or by the region, or typed freely, an optional target and whether a day counts the sum or the largest, and "Add entry" records the fields prefilled with their targets, a date and a line of text, which the Note shows as a list of entries with their authors, by default only the user's own in a Shared Area, and as one chart per field by day, week, month or year, while a removed entry or a hidden field can be restored.
- On the phone and the desktop, "Session" in "Routine, Reminder, Frog or Session" on a Note's card, or "Session" in the desktop's Note editor, makes a Routine that picks Tallies from a pool for each Occurrence, as many as its count or a weekday's own count says, by Random, Rolling or Least selected, and the Agenda lists today's picks with their targets under it, the same on all of the user's own Devices and for everyone in a Shared Area, where tapping or clicking a pick records an entry prefilled with its targets, "Another one" swaps a pick, and the Occurrence is Done once every pick has an entry.
- On the phone and the desktop, Share in the ⋮ of an Occurrence on the Agenda, on the desktop also after a right-click, shares its Routine as the whole series with its end, or its Reminder, as a calendar file, which the desktop saves where the user chooses, as it does with Export.
- On the desktop, the All Routines and Reminders page lists every Routine and Reminder alphabetically by name, opens one's editor with a click and writes one calendar file of all of them with Export.
- On the desktop, a Routine's History, with its Streak now and longest, the last 7 days, its Adherence this week, this month and over the last 30 days and the log of every Occurrence, Done early, on time or late, Missed, due or still to come, with the snoozes this computer recorded, opens from the menu of its Occurrence on the Agenda and from the History button of its editor, and "Show Streaks on this computer" in Settings hides the Streaks there.
- On the phone, "Show my calendar's appointments on the Agenda" under "Read from your calendar" on the Calendar page asks for calendar access and opens the list of the phone's calendars, none picked at first, and the Agenda then shows the appointments of the calendars picked beside the Occurrences of every day, read only, marked with their calendar's icon, colour and name, without the calendar mirror's own entries and without copying or syncing anything, while a tap shows an appointment's place and description and "Copy into a Note" in its ⋮ or after a long press makes a new Note of its title, time, place and description.
- On the phone, the Note editor and "Add to Note" type in two rows: the whole text on top, where a tap puts the cursor at the nearest word boundary, and above the keyboard one line of the text around the cursor whose ◀ and ▶ buttons move it one character, repeating faster while held, and whose long press starts selecting with those buttons; Settings of this Device can switch it off.
- On the phone and the desktop, "Make it a Checklist" on a Note's card and in its editor turns every line of the Note but the first into a Line with a checkbox, in formatted text without the mark of a bulleted or numbered item or a quote, a line starting with a space or a tab going under the line above into a group drawn as one frame under it, where a checked Line stays in place struck through, checking every Line of a group checks its parent and checking the parent checks the group, the editor adds, renames, moves, indents and deletes Lines, full cards are checkable and compact ones show "4 of 9 checked", "Uncheck all" readies the list for the next use and "Back to a plain Note" writes every Line back into the text with "✓ " before the checked ones, while in a Shared Area every Member checks and adds Lines and only the author and the Managers change the rest, two renames of one Line made apart become a Conflict, Sent Items, Bundles and Backups carry Checklists, and a Routine or Reminder spawned from a Checklist starts each Occurrence with every Line unchecked, on all Devices and for everyone in a Shared Area, and counts the Occurrence Done once every Line is checked, by anyone, while checking it off by hand still works.
- On the phone and the desktop, "Make it a Shopping List" on a Note's card and in its editor turns every line of the Note but the first into a Line with a checkbox and no groups, where checking a Line strikes it through and moves it to the end with the day it comes back, such as "back Thu, Nov 12", which is the same weekday one to four weeks on as chosen under "Reappear time" in the Line's ⋮ beside "Delete", one week for a new Line, and from the start of that day the Line is open again at the top, while a Line set to Once is gone once checked, adding a name the list already has brings its struck or gone Line back at the top instead of adding it twice, making it, "Back to a plain Note", the cards, Shared Areas and Conflicts work as for a Checklist, a Sent Item carries its Lines with their reappear times, all of them open on arrival and its preview showing each Line's reappear time, an update that makes a Shopping List of a Note says so, and its updates add, rename and remove the sender's Lines as for a Checklist, and Settings of this Device choose how Shopping Lists show under today on the Agenda: each Line that came back today on its own row to check off there, one row per list on a day when Lines came back such as "Groceries: 3 back" (the default), one row per list on every day it has open Lines, or not at all, and "Add to a Shopping List" in the ⋮ of every capture screen makes each line typed, and each line of a voice recording's Transcript once it is there, a Line of the list picked and keeps no Note, while a photo held in the capture keeps it a Note, drops a list picked and offers none, and a capture kept as a Note instead is announced at the top as done.
- On the phone and the desktop, a ☐, ✅ or ❌ anywhere in the text of a Note or of a Section, also in the middle of a word or in a table's cell but not in inline code, becomes a box when the text is saved, a tap or click on it opens a small menu with Check, Fail and Open, the current state left out, each change is kept beside the text with who made it and when, so the boxes of a Section can be changed too and in a Shared Area everyone with a role there changes any box while adding and removing boxes stays with the Note's author and the Managers, copies, shares and sent Notes show each box in its state now, Transcripts and Photo Texts stay as they are, the editor puts ☐ in at the cursor, also in the middle of a word, "Show ticks" in the ⋮ of a Note's card and of its editor shows after each box who changed it last and when, kept for that Note on that Device, and a box's menu has "History" with every change, who made it and when.
- On the phone and the desktop, a word with "#" in front, such as "#Garten", is highlighted in the text of a Note and of its Sections, on cards and in the editor, and tapping or clicking it on a card or in a Section opens the search for it, which finds every Note holding it in any case and not the word without "#", while a number such as "#126", a heading "# Title", "C#" and the "#" in a web address are not highlighted, and nothing new is stored.
- On the phone and the desktop, the text of a Note and of its Sections can be formatted with bold, italic, strike-through, two heading levels, bulleted and numbered lists with one level of indent, quotes, links and inline code, from a format bar, also over "Add to Note", there without ☐, that formats the selection or the word at the cursor, by typing Markdown such as "# ", "- ", "1. ", "> ", "**bold**" or "`code`", or by pasting Markdown, while a text stays plain until it is first formatted and is kept as Markdown from then on, cards, Sections, Sent Items and Backups show it formatted, search finds its words and not its marks, a Transcript or Photo Text put into it stays plain text, and a link opens only when it is a web or e-mail address.
- Formatted text can hold tables, drawn to fit the screen and opened full screen with the first row, and the first column when it is marked as headings, kept in view, on the phone moved sideways by a one-finger drag on the cells or by the bar above them, each cell holding one line of formatting and boxes that can be changed, rows and columns put in, moved and deleted from their headings, and Markdown tables that are pasted in or imported become tables.
- On the phone and the desktop, a Note's ⋮ and its editor offer "Send to a person" for a Sent Item and, to hand the Note to another app such as a messenger or mail, "Share to an app" on the phone, which gives the share sheet the Note's text and its Sections, each under its date, with HTML beside the Markdown of formatted text, and its photos and recordings as files, and "Copy as text" and "Save as Markdown…" on the desktop, which put the same text with its HTML on the clipboard or write the Markdown file, its plain text and dates escaped so they read as written, with its photos and recordings in a folder of its own beside it, named as the file and linked from it, while Transcripts and Photo Texts go along only for a Note or Section without words of its own.
- On the phone, "Paste" on the text capture screen beside Photo, Voice and Gallery, and as a fifth way in the fan of "+", reads the clipboard only when tapped and fills the capture with its text and with its picture as the Note's photo, both into one Note, and says on the screen when the clipboard holds neither, while on the desktop the capture's Paste button and Ctrl+V in the empty capture window take text and pictures alike.
- On the phone and the desktop, a Routine's or Reminder's schedule, a person's role in a Shared Area, a Profile or an Override that a newer version of Old Brain Fix saved in a form this version does not know is kept as it is, changed by nothing on this Device and shown with "Saved by a newer version of Old Brain Fix. Update the app to change it." in the list of all Routines and Reminders and under its Note, among the people of the Area, on the Profile page and under People.
- On the phone and the desktop, a database that a newer version of Old Brain Fix saved, as after going back to an earlier version, is not opened, and in place of the app only "This Device's data was saved by a newer Old Brain Fix; install that version again." shows, with nothing on the Device changed, on the phone without Capture and on the desktop for the tray, the capture popup and the command line too.
- On the phone and the desktop, a pair code, Sent Item or Backup of a newer version of Old Brain Fix is announced as coming from a newer Old Brain Fix, with "Update Old Brain Fix on this Device" as the fix, instead of as no code, unreadable or no Backup, and the shared folder's keys and Profiles files and this Device's settings that a newer version saved are kept as they are rather than read as missing, with an announcement that an update is needed.

- On the desktop, the simple mode of a Routine's schedule offers "Monthly on a day", "Monthly on a weekday" and "Ends", never, on a day or after a number of times, as on the phone, instead of leaving them to the advanced mode's RRULE.
### Changed
- On the phone and the desktop, every capture screen, on the desktop the small capture window and the main window's capture too, shows the Note card's buttons for File into…, Routine, Reminder, Frog, Session, Importance and Make it a Tally above the save buttons, whose choices show on the screen and are saved together with the Note when the screen is left or saved, nothing of them for an empty Note, while a Note filed or set up this way gets one Save instead of the three Nudge buttons and no Nudge, and Stop ends a voice recording and returns to the capture screen with the recording and room to type instead of saving at once.
- On the phone, "+" on the Agenda, also while the app is locked, fans out Text, Voice, Photo, Gallery and Paste instead of opening text Capture at once, and closes again on a second tap, a tap outside or Back.
- On the phone and the desktop, the unit of a Routine's "every N", its Re-nag and Escalation, the Device's Re-nag and Nudge repeat in Settings, and on the phone the App Lock's "Lock again after" are columns of radio buttons instead of dropdowns, with a value set elsewhere kept as an extra option.
- On the phone and the desktop, the app starts faster with a speech model: its checksum is computed once when it is downloaded or picked, and again only when the file's size or modification time changes.
- On the phone and the desktop, restoring a Backup brings back the playback speed of voice recordings chosen on the Device it was made on.
- On the phone and the desktop, the preview of a Sent Item from a person not among the user's People shows only the sender's name and that they are unknown until "Show", while Accept, Decline and "Decline and block" work before "Show" too, and such an item left undecided waits, also through a restart, until it is decided, behind an "x Sent Items waiting" line on the Agenda.
- On the phone and the desktop, the Note lists, that is each Area, each Topic, Unsorted, the search results and a person's Notes, show every Note in full, with all its Sections oldest first, each under its date and its Capture Context, its photos at the card's width with a capped height, opening full screen with zoom on a tap or click, its recordings and its Transcripts and Photo Texts dimmed and labelled under them, while a switch on each list's bar, remembered per list on the Device, shows the Notes compact by their first line, a tap or click unfolds a compact Note, and the editor opens with a long press or Edit in the card's ⋮ on the phone and with a double-click or Edit on the desktop instead of a tap.
- On the phone, the Agenda's bar opens All Routines and Reminders in place of the calendar export, which lists every Routine and Reminder alphabetically by name, also those beyond the Agenda's week, opens one's editor with a tap and writes one calendar file of all of them with Export instead of selecting them to share, and a Calendar page with the sections "Read from your calendar", the running appointment noted at Capture, and "Write to your calendar", the calendar mirror, to which a row in Settings leads too.
- On the phone and the desktop, an empty tomorrow on the Agenda says "Nothing planned", as the later days do, instead of "Nothing due tomorrow.", while an empty today still says how to capture a thought.
- On the phone, a swipe between the Agenda and the browser levels turns the page when let go past a third of the screen instead of half, while a quick flick turns it as before.
- On the phone and the desktop, announcements no longer carry names, counts or error texts but say only that a job finished, failed or waits, with the details behind a tap or click, a failure's tap or click opens a dialog with the cause, what to do and the full text with Close and Report, a code that is no pair code or recovery key is said in red under its field, and a Backup written is shown only by its date on the phone's Backups page and the desktop's Backups card.
- On the phone and the desktop, Photo Text reads German letters (ä, ö, ü, ß) and €, and reads most photos more accurately.
- On the desktop, the launcher entry and the descriptions of the Linux packages, Homebrew and Scoop say "Capture a thought in seconds" instead of "in one tap".

### Fixed
- On the phone and the desktop, the Note editor's trash button asks once before deleting the Note, with the same dialog as the Note card's Delete, including the choice to keep or delete its Routines and Reminders.
- On the phone and the desktop, a voice Note without words is titled "Voice recording" instead of "Photo" wherever only its words fit, such as the Agenda, the home-screen widget, the Missed Summary and alarms.
- On the phone and the desktop, a new Transcript in which Whisper only repeats the words it was given, the German lead-in or the list of Area and Topic names, shows "No words heard." instead, and such a repeat before or after real speech is left out of the Transcript.
- On the phone and the desktop, the German texts call the People list "Menschen", a bundle "Bündel" and a verified sender "Bestätigt", as the German glossary does, instead of "Personen", "Sync-Paket" or "Paket" and "Geprüft", and on the desktop the text under "Start at login" no longer says that the app starts into the tray on Linux without a tray.
- On the phone, the notices before the location, calendar, Nearby devices and microphone permissions no longer say that what they note stays on the user's devices and is never sent anywhere, but that it goes only where its Note goes: to the user's own Devices and to the people of a Shared Area the Note is filed in.
- On the phone, the Photo, Voice, Gallery and Paste buttons of the text capture screen are filled in the full teal accent, in the light and the dark theme, instead of a pale tone that hardly stood out from the background.
- On the desktop, voice recordings played faster or slower keep the pitch of the voice, as on the phone.
- On the desktop, an Area lists only its Notes without a Topic, as on the phone; a search in the Area still finds the Notes of its Topics.
- On the desktop, the Agenda shows the whole week, as on the phone: after tomorrow come the five following days, each under its weekday and date, an empty day as "Nothing planned".
- On the desktop, the Note editor shows a photo's Photo Text under the photo, as on the phone, not only after the photo is removed.
- On the desktop, "New to Old Brain Fix" on the first start offers the Starter Set, as on the phone, to pick which Areas and Topics to start with, instead of starting without any.
- On the desktop, a click on the Nudge's notification opens the window on Unsorted instead of only bringing the window up, on Windows and macOS a click on a notification opens the window too, and on Windows the notifications offer Done, the snoozes and "Open Old Brain Fix", as on Linux.
- On the desktop, a picture pasted into the window's capture or dropped onto the window waits in the capture as a "Photo" line and is saved with what is typed on Save or on leaving, as in the capture popup, instead of becoming a Note at once.
- On the desktop, "File into…" without Areas, today on the Agenda with nothing due, the "About Old Brain Fix" page and the Conflicts in Sync say to click and name the desktop's own way instead of telling to tap +.
- On the desktop, a Sent Item that cannot be taken is announced at the top only as not taken, without the error text, and a click on the announcement opens why, what to do and the full text with Close and Report.
- On the desktop, a screen reader names the capture field, in the window and in the capture popup, "Capture" and the Note editor's text field "Note text" also once they hold text, and the right-click menus of Areas and Topics, "File into…" and the Shopping List choice in "More" close when an entry is picked with the keyboard or a screen reader, as they do after a click.
- On Windows and macOS, the desktop app keeps running in the tray after its window is closed, in the notification area on Windows and in the menu bar on macOS, with "Open Old Brain Fix", "Capture a Note" and "Quit", so notifications, the hotkey, sync and the weekly Backup go on, and the login start goes there without a window, instead of the app ending with its window.

## [0.1.1] - 2026-10-27

### Added
- On the phone, the speech model download is offered once after the Starter Set.
- The phone's Routine editor builds a day of the month, the first to fourth or last weekday of the month, and an end (never, on a day or after a number of times) without typing a repeat rule.
- A big red button on the phone's About page.
- On the phone, a swipe left on the Agenda opens the Areas list and a swipe right from the Areas list returns to the Agenda, and every swipe between Agenda, Areas list, Area and Topic moves the pages with the finger, completing past the middle or with a fling and springing back otherwise.
- A voice recording with a Transcript or a photo with a Photo Text can be removed in the Note editor (on the phone also in the card's ⋮ menu), from every Device and the Shared Area, while the text stays on the Note and in search.
- On the phone and the desktop, a label beside every play button shows the playback speed of voice recordings and opens a menu with 0.5, 0.75, 1, 1.5 and 2 times normal speed; the choice applies at once and stays on this Device.
- On the phone and the desktop, the speech model settings offer Whisper's small model (488 MB) beside the base model (148 MB), better with English words in German speech but slower; choosing one downloads it, and only the chosen model is kept.

### Changed
- The phone's Agenda shows the whole week: after tomorrow come the five following days, each under its weekday and date, an empty day as "Nothing planned".
- On the phone, an Area lists only its Notes without a Topic; a search in the Area still finds the Notes of its Topics.
- The phone's Capture page has large Photo and Voice buttons above the reminder choices instead of icons in the top bar.
- On the phone, every single choice is a column of radio buttons, and every switch, button or list sits on its own line below its text.
- A Note card on the phone shows, top to bottom, the Profile of another person who wrote it, the date with the location, its Area and Topic or Unsorted where the screen does not already name them, the Note, and one row of icons for File into, Routine or Reminder, Merge and ⋮, which holds Importance, Send to a person, the calendar, Add to Note and Delete.
- On the phone and the desktop, Whisper is given the Area and Topic names, and for German speech the app's own words and common English words such as Meeting or Update, so Transcripts spell them as they are written.

### Fixed
- With three-button navigation, the end of the phone's pages no longer lies under the navigation bar.
- On the phone, the Unsorted list, the Nudge screen, the Areas list, an Area, a Topic, All Notes and the trash no longer show Notes as they were before a page opened on top of them, such as the Nudge screen from its notification, changed them.

## [0.1.0] - 2026-10-26

### Added
- Capture a thought as a text Note with one tap on +; leaving by Back or switching apps keeps it.
- Take a photo as a Note, optionally with a few words; kept photos carry no location data.
- Record a voice Note that starts at once and ends with one big stop button; the recording is kept to play back.
- Transcripts of voice Notes, written on the phone by Whisper in English or German, after a one-time speech model download on request or from a file of your own.
- Text in photos and screenshots is recognised on the phone by ocrs, offline, and kept with the photo.
- Share images, text and links from other apps into a new Unsorted Note.
- App shortcuts, Quick Settings tiles and home-screen widgets that open voice, text or photo capture directly, also for hardware buttons.
- An Agenda home-screen widget that lists today's Routines and Reminders to check off, with the Unsorted count.
- English and German.
- Light teal and anthracite dark themes that follow the system or a choice of your own.
- Notes as embossed cards over a background of hand-drawn question marks that drift slowly while scrolling.
- Areas and Topics of your own, two levels deep, with an optional colour and icon per Area.
- A Starter Set of Areas and Topics (Household, Work, Car, Health) to pick from on first start.
- Unsorted: a Note that is not filed, turned into a Routine or Reminder, merged or deleted.
- Deleting an Area or Topic asks whether its Notes go back to Unsorted, into the Area, or into the trash.
- A notes browser with search across Note text, Transcripts and text in photos, swipe navigation through Areas and Topics, and a diary of cards per Area and Topic.
- A Note editor to fix text in place, add dated parts, set Importance and file the Note.
- Importance: important cards stand out, unimportant ones are dimmed and can be hidden.
- A trash that keeps deleted Notes, Routines and Reminders for 30 days.
- Merge a Note into another; it becomes a dated part of that Note.
- Typed text in the editor survives the app being closed or killed.
- Every Note and every added part records when and where it was captured, the calendar event and Bluetooth device at the time, and for shares the app they came from.
- Named Places that show "Home" or "Work" instead of coordinates, matched offline.
- The Agenda as home screen: today's Routines and Reminders, then tomorrow's, dimmed.
- Routines and Reminders made from any Note, each linking back to it.
- Schedules from once to iCalendar repeat rules, with several times per day, fixed across early or late ticks and daylight-saving changes.
- Alarms on the minute with Done and Snooze (10 min, 30 min, 1 h), even from the lock screen and after a restart.
- A step-by-step permission setup and a red Agenda banner while a needed permission is missing.
- Re-nag: an ignored alarm rings again at an interval, per phone or per Routine, until Done, snoozed or Missed.
- A Missed card on the Agenda that lists what was Missed until you tap "Seen".
- One catch-up notification instead of a burst of old alarms after the phone was off.
- Escalation: an ignored Routine can turn into a full-screen alarm with sound.
- A history per Routine with each Done, Missed and snoozed time, its Streak and its Adherence, with Streaks that can be hidden.
- Nudges that keep reminding you of Unsorted Notes, with a nudge time picked at capture.
- An "x Unsorted" banner on the Agenda.
- Quiet Hours that hold Nudges back at night while Routines still ring.
- Deleting a Note with Routines or Reminders asks whether they go to the trash too.
- Add any Note, Routine or Reminder to your calendar app, filled in, without a calendar permission.
- Export all or picked Routines and Reminders as a shareable calendar file with their repeat rules and alarms.
- Optionally keep all Routines and Reminders in a device calendar of your choice, updated as they change and removed when turned off.
- Settings that belong to each phone and are never synced.
- Sync the phone with the desktop over the home network by scanning or typing the code the desktop shows; the two stay paired.
- Paired phone and desktop find each other on the home network and sync on their own, at once while the app is open and about every 15 minutes in the background.
- Things changed on two Devices before a sync show up as conflicts on phone and desktop, and the version you pick stays on every Device.
- Phone and desktop also sync through a shared folder such as Syncthing, Nextcloud or a USB stick, on their own and in the background, with everything in it end-to-end encrypted per Area.
- Send what is new as an encrypted sync bundle file through any messenger and import it on the other paired Device.
- Share a single Area with another person as Manager or Member after confirming their Profile, with their picture on the Notes they write there; every other Area stays private.
- Send a Note with its Routines and Reminders as a signed file carrying your Profile to another Old Brain Fix user, encrypted when you know them, who previews it with your name, picture and short code, can compare that code with you in person, and accepts it into Unsorted with its alarms on; later updates or cancellations from the same sender change it or move it to the trash.
- Encrypted Backups of all Areas, Notes, photos, voice recordings, Routines and their history, by hand or weekly into a folder you choose, restored on a new install with your passphrase or the recovery key on a printable Recovery Sheet.
- One passphrase and one Recovery Sheet open the Backups of all your Devices, a restored Backup brings your Profile back, and an opt-in Google backup keeps only the newest encrypted Backup, offered with the passphrase or recovery key on a new phone.
- An optional App Lock with a PIN, fingerprint or screen lock that guards your Notes while capturing and alarms stay open.
- Optional Area Locks that keep single Areas and their Notes hidden until unlocked, with their alarms, Agenda rows, widget and calendar entries shown as "Private Routine" or in full, still checkable.
- An About page with the version, documentation, source, a way to report problems or write to the developer, and a donation link; it and the desktop's About list every third-party component and its licence.
- A documentation site in English and German with a glossary, what's new and a privacy policy, linked from About on the phone and the desktop.
- A desktop app for Linux, Windows and macOS in the phone's look that captures, edits and sorts Notes, manages Areas, Topics, Routines and Reminders, shows the Agenda like the phone, records and plays voice Notes, keeps pasted pictures as photo Notes, writes Transcripts with Whisper and Photo Texts with ocrs, and finds Notes by their text, Transcripts and Photo Texts, with drag-and-drop filing, keys in place of swipes, notifications with Re-nag from a tray icon that starts at login unless switched off, and a small capture popup that a global hotkey, the tray or the `oldbrainfix capture` command opens, the command also keeping a given text as a Note without opening anything; it comes as .deb, AppImage and Flatpak, from Homebrew and Scoop, and sits in the application menu with its own icon.
- A Profile with your name, picture and short code, taken from the phone's name or the computer login without asking and shared by all of your Devices, where pairing two Devices that each have a named Profile asks once which one is you; its page gathers Backups, your Devices, the People you know and the settings, and every other person's Profile shows their short code, a way to compare it, a name and picture of your own for them that only your Devices see, and opens their Notes; the notes browser can show only the Notes of the people you pick, yourself included.
- On the phone, a crash shows what happened with buttons to restart the app and to mail a report to the developer, and an unexpected end is offered as a report at the next start.
