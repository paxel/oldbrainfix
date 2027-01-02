# Old Brain Fix

A local-first, privacy-first memory aid for anyone who forgets things. Capturing a thought takes one tap; the app then keeps nagging until every Note is sorted, and turns Notes into Routines and Reminders that fire until they are done. Phone and desktop are equal; no central server.

## Language

### Capturing

**Note**:
Anything you save in the app: typed text, a voice recording, a photo, or something shared from another app. Anything the user captured: text, a voice recording, a photo, or something shared in from another app, together with its Capture Context. The diary entry everything else hangs off. Every Note has one Kind.
_Avoid_: entry (that is a Tally's), memo, item, card (a card is only how a Note is drawn; a Profile card is a person's)

**Kind**:
What sort of thing a Note is, such as plain text, a checklist, a shopping list or a saved password. What a Note is, and with it its page: a Plain Note, a Checklist, a Shopping List, a Tally, a Session, a Login, a Person or an Account. A Plain Note is its text; every other kind shows its content first, its text only as its Name and Description above it. Capture makes a Plain Note (#352). The kind changes on the kind badge of the Note editor, the first badge, which names it: a Plain Note becomes a Checklist, a Shopping List, a Tally, a Session, a Login, a Person or an Account, a list becomes the other list, keeping its Lines, or a Plain Note again, as a Session, a Login and a Person do; a Tally stays a Tally and an Account an Account. What belonged to the old kind stays in the log and shows no more. A Frog is no kind but a mark any Note can carry. A search keeps the Notes of some Kinds by its filter, `+kind:` and the Kinds' names in one word, comma separated, such as +kind:login or +kind:checklist,shoppinglist, in German +art:zugang (obf-1299, obf-1360); `-kind:` leaves them out, and kind: without a sign is text. German: Art.
_Avoid_: type, template, mode

**Plain Note**:
A Note that is only text, without a list or anything else. A Note of the Kind that is its text alone, with no Lines and no Tally fields. German: einfache Notiz.
_Avoid_: text note, normal note

**Person**:
A Note that holds what you know about someone: name, birthday, phone numbers, addresses and your own remarks. A Note that keeps what the person knows of someone (obf-1241, ADR 0075): its Name is the name shown, its Description the notes on them, and its content the name parts (title, given, middle and family name, suffix), the birthday with or without its year, the phone numbers, email and postal addresses, each with a label such as "mobile", the company, the job title, the website and a picture, one of the Note's photos; the fields of AXT's Person. A Plain Note becomes one on the kind badge, its text kept; back to a Plain Note its fields stay unseen until it is a Person again. Search finds it by its names, company, emails and phone numbers; Ask and the AI read its fields. Its birthday reminds every year (obf-1243, ADR 0076): entered, it gives the Person a yearly all-day Routine, 29 February on 28 February; changed, it moves that Routine; taken off, it moves it to the trash; a birthday Routine deleted stays deleted until the birthday changes. A Tally that holds Met to it, as "Met with …" makes one, shows under Related on the Person with the day its Check field was last ticked and how often this week, month and year (obf-1244), and on the Person's detailed view as the Tally's own detailed view, its charts and its latest five entries (obf-1353). It never merges, but two Persons that are one are joined (Join, obf-1281), and Grooming leaves it alone. When the first Person is made, the app offers an Area "People", neither locked nor Hidden from AI; the Area for people is the first by name of the Areas with its icon that are no Shared Area. Persons come from the phone's contacts, read once, from vCard files and from a contact shared from the contacts app, filed into the Area for people, and go out as one vCard file or into the phone's contacts as new contacts; nothing stays linked (obf-1242, ADR 0077). A Pack, a Sent Item and the other exports carry only its Name and Description. German: Person.
_Avoid_: contact (a Legacy Contact is someone else), Profile (a person's own card for sharing)

**Name**:
The heading at the top of a Note, such as "Packing" above a packing list; a Note that is only text has none. The first line of the text of a Note of any Kind but a Plain Note, shown as the heading of its page and card. In the editor it is a one-line field; the text is not rewritten for it. Typed text made a Checklist or a Shopping List keeps its first line as the Name only when it looks like a heading, a Markdown heading (the Name without its "#") or a line ending in ":"; otherwise every line becomes a Line and the list has no Name until one is typed, its Kind shown where the Name would be. German: Name.
_Avoid_: title, heading, label

**Description**:
The smaller text under the heading of a list, shown as one line until you tap it. The rest of the text of a Note of any Kind but a Plain Note, after its Name: shown small right under the Name, folded to one line until a tap unfolds it. In the editor it is its own field; saved, Name and Description are one text again. German: Beschreibung.
_Avoid_: body, notes, details

**Compact view**:
The short form of a Note in a list: only enough to recognise it at a glance. How a Note's card shows it in a list for a glance, as its Kind defines it: a Plain Note its first line and the two lines after it, a Checklist its Name and how many of its Lines are open ("3 of 7 open"), a Shopping List its Name and how many are open ("4 open"), a Tally its Name and each field's total of the current bar against its target, today's for a Tally of days ("Steps 7000 / 10000 steps"), in a Shared Area of the user's own entries, a Session its Name, the next run of any of its Routines and this week's runs of all of them done and skipped. It has no Capture Context and none of the buttons at the bottom of the card; its ⋮ sits top right and offers File into…, Remind me…, in Advanced Frog and Session…, and Merge into…, named Add to Note… on an Unsorted Note's card. The list's switch shows every card compact or detailed; a tap on a card (on the desktop its view button) switches that card, and this Device keeps it so until the list's switch changes again. German: Kompaktansicht.
_Avoid_: folded card, short view, summary

**Detailed view**:
A Note shown whole inside a list of Notes: all of its text, photos and recordings, and every line if it is a list. How a Note's card shows it whole in a list, as its Kind defines it: a Plain Note its whole text, on the phone a long one in Reading pages, its Amends, photos and recordings, a Checklist all its Lines with their boxes, tickable, in their groups, a Shopping List its open Lines, tickable, the struck ones folded under them, a Tally "Add entry", its charts and its entries, the older folded under the latest five, a Session its pool, today's picks of each of its Routines, recorded there as on the Agenda, how often it was done and skipped in each of the last four weeks and its latest past runs; each part with its Capture Context as one line under its text, the buttons at the bottom of the card. The default of every list. German: Detailansicht.
_Avoid_: full card, expanded view, long view

**Reading page**:
One screenful of a long text; the app shows a long Note page by page instead of as one long strip. A part of a long Plain Note's own text shown at a time (obf-1240, ADR 0074): on the phone on its detailed card, on the desktop where the Note dialog shows its text as it reads, a formatted one not being edited or one this Device may not change, and in a Note window's reading view; the desktop's cards show it whole. About 25 lines, a line counting once per 70 characters begun, ending where a paragraph ends and never inside a code block or a table; a text of up to 30 lines is one, shown as before. Back and Next under it turn the pages, "Page 2 of 5" between them; Whole Note shows the whole text of every long Note instead, until Read in pages, a setting of each Device. Editing always shows the whole text and opens at the Reading page last read; a search and the find bar turn to the page of the place found. Both cores split a text into the same pages. German: Leseseite.
_Avoid_: page (a screen), sheet

**Capture**:
Saving a thought quickly, with one tap on the phone or one key on the computer, before you sort it. The act of creating a Note through one of the quick entry points (the Dashboard's Quick section, the lock screen's "+" button, a widget, a tile, a shortcut (which the phone's own key or gesture settings or a button-mapper app can also start; the app reads no key itself), the desktop hotkey). Capturing never asks for sorting or unlocking.
_Avoid_: quick add, record

**Quick note**:
The screen for typing a thought quickly: a text field and three buttons for when the app should remind you of the new Note. The text capture screen, and on the desktop the quick note dialog of the window (File ▸ New Note, Ctrl+N, the Dashboard's Text) and the capture popup: the text at the top, under it the three Nudge buttons (10 min, 30 min, 1 h) and under them Open in the editor, nothing else, Simple and Advanced alike (#352, obf-1080). Open in the editor saves the Note Unsorted, nudged in 1 h, and opens it in the Note editor in its place, on the desktop the Note dialog; Android's Back, the iPhone's back arrow and the desktop's Esc save it so too, and an empty text saves nothing. Photo, Voice, Gallery, Paste, File, the Kind, Add to Note… (there Merge into…), Remind me…, File into…, the Frog, the Importance and the format bar are the full editor's. An entry point that starts with a recording, a photo, pictures, the clipboard, files, a share or a list's place opens it with that shown above the text. The Nudge buttons can be switched off for a single Save, which a Note filed by a list's "+" gets too. German: Schnellnotiz.
_Avoid_: quick add

**Capture Context**:
What the app notes by itself when you save something: the time, the place and, for example, which app it came from. What was true when a Note was captured and helps make sense of it days later: time, Named Place or coordinates, source app, the calendar event running, the connected Bluetooth device. Each of them but the time can be removed on its own; the time stays.
_Avoid_: metadata (in the UI), tags (a Tag is a #word of the text)

**Named Place**:
A spot you gave a name, such as "Home" or "Work". A Note captured near it carries that name in its Capture Context.
_Avoid_: location, geofence, favourite

**Transcript**:
The text the app writes down from a voice recording. Text recognised from a Note's voice recording. As soon as it is made it goes whole into the Note's own text, a block of its own after the text under the lines `-----8<--------` and `# Extracted text`, edited as typed text is, and nothing stays beside the recording (obf-1234); a recording with no words heard adds nothing. A Note whose text starts with such a block is named on cards, the Agenda, the calendar, in notifications and in Linked from by the first line with words after the block's two header lines, never by `-----8<--------`. "Transcribe again" stays while the recording is there and adds one more block. Removing the recording touches only the recording. A Member's Device does not transcribe another person's Note: the owner's Device does.

**Photo Text**:
The text the app reads from a photo or a screenshot. Text recognised in a Note's photo or screenshot. It goes into the Note's own text as a Transcript does and nothing stays beside the photo (obf-1234); "Read the text again" stays while the photo is there. Removing the photo touches only the photo.
_Avoid_: OCR (in the UI), caption

**Attachment**:
A file attached to a Note, such as a letter as a PDF, a document or a spreadsheet. A file of any kind attached to a Note, such as a letter as a PDF, a Word document, a spreadsheet or a `.zip`, kept with its name, type and size and synced to every Device of the user and of the people in its Shared Area (ADR 0047). A Note can hold several next to its text, photos and recordings; a merged Note's travel with it. A Note made from a file alone shows the file as its card. There is no Kind for documents. The file can be removed with or without a text read out of it; removing it touches only the file (obf-1234). German: Anhang.
_Avoid_: document (any file can be one), upload, file (in the UI where a Note's file is meant)

**Attachment Text**:
The text the app takes from an attached file, such as a PDF or a Word document. The text read out of an Attachment where its format allows: a PDF's own text and the text of its scanned pages, the text of `.docx`, `.odt`, `.xlsx` and `.ods` files, plain text and Markdown; other files have none, the old `.doc` too. The text of a `.docx` or `.odt` keeps its headings, bold, italic, lists, tables and links, and a PDF's its headings, bold, italic and bulleted lists, as Formatted text (obf-1235). It goes into the Note's own text as a Transcript does and nothing stays beside the file (obf-1234); into a plain Note such a text goes as written, and the Note editor offers "Show as formatted text", which makes the Note's text formatted; the user can read the file again while it is there, which adds one more block. The Device that attaches a file reads it, unless it is a phone and the file a PDF of more than ten pages or larger than 10 MiB: then a computer reads it once it has the file, and until then the phone shows that the text follows from the computer. German: Anhangtext.
_Avoid_: OCR, extracted text, preview

**Section**:
A later addition to a Note, shown with the date it was added. A dated part of a Note, added by Amend or Merge, carrying its own Capture Context. Its text is fixed in place as the Note's is, by the same people; it keeps its date and its place, and shows when it was last modified and who edited it. Its text has its own text format and Code text language, set by its own format button beside it, which acts on its text alone, never on the Note's or another Section's (obf-1236). Its ⋮ in the Note editor deletes it (obf-1349): an Amend's Section goes to the trash on its own, restorable to its place for 30 days; a merged Note's undoes the Merge and goes to the trash as a Note of its own.
_Avoid_: comment, update, revision

**Amend**:
Adding a new dated part to a Note instead of changing its text. Adding a new Section to a Note. Fixing a Note's text in place is an edit, not an Amend.
_Avoid_: append, reply

**Merge**:
Putting one Note into another: its text and its date go into the other Note, and it no longer shows on its own. Folding one Note into another where their Kinds fit (obf-1236): the merged Note becomes a Section of the other and leaves every list. A Plain Note merges into a Plain Note, and into a Checklist or a Shopping List, where each line of its text becomes a Line, a name the Shopping List has not twice, and its own text is left empty (obf-1350). A Checklist or a Shopping List merges into a Checklist or a Shopping List, either into the other too (obf-1351), its Lines going to the other's end, when both lie in one Area or neither in a Shared Area; a Line whose name the Shopping List already has is not added twice, an open one opening the other's. Into a Shopping List a Checklist's Lines come flat with the list's reappear time for new Lines, into a Checklist a Shopping List's lose theirs; a checked Line that is gone, or would be gone at once with Once, stays behind. A Login merges into a Login only with the same username and a web address of the same host, its password, one-time code and passkeys kept with it unseen. A Tally, a Session and a Person never merge, nor do two other different Kinds. Merge into… offers only the Notes a Note may merge into, and a Note whose Kind never merges has none. Undo brings the merged Note back, a list's Lines with it, a Plain Note its text, the Lines made of it gone; so does Undo Merge in its Section's ⋮ (obf-1349). Notes merged before keep showing as they were.
_Avoid_: combine, join (two Persons join), link

**Join**:
Making one entry out of two that describe the same human being; the second goes to the trash. Making one Person of two that are the same person (obf-1281, ADR 0087), from the People page with the two selected: the first by name is kept, the other goes to the trash. Where both hold a field differently, the Name, the Description, a name part, the birthday, the company, the job title or the website, the user picks Left, the kept one's, Right, the other's, or, for the Name and the Description, Both: the other name as the first line of the Description, or both texts. A field only one holds is taken. Phone numbers, email and postal addresses of both are kept, each once, and the tags of both texts. The other's Routines and Reminders but its birthday ones, its Relations and the app links to it move to the kept one. Two Persons that differ in nothing else join without the page. Undo takes it back. Not a Merge: nothing becomes a Section. German: Vereinen.
_Avoid_: merge (a Person never merges), combine, link

**Split to own Note**:
Turning a marked part of a text into a Note of its own. Making the marked part of the text of a Plain Note or of one of its Sections a Plain Note of its own (obf-1236): in the same Area or Topic as the Note, or Unsorted with it, in the same text format, and Hidden from AI when the Note is. The marked part leaves the text it came from; a photo placed in it stays where it was. One Undo puts the text back and the new Note in the trash. German: In eigene Notiz auslagern.
_Avoid_: extract, cut out, unmerge (that is Undo of a Merge)

**Importance**:
How much a Note matters to you: unimportant, normal or important. How much a Note matters: unimportant, normal (default) or important.
_Avoid_: priority, star

**Paste**:
Saving what you last copied, text or a picture, as a new Note. Capturing what the clipboard holds: on the phone "Paste" in the Dashboard's Quick section and in the fan of the lock screen's "+", which reads the clipboard only when tapped and fills the quick note with its text and with its picture as the Note's photo, both into one Note, and "Paste" in the Note editor, which does so into the Note open; on the desktop Ctrl+V in the empty quick note and Paste in the Note dialog (#352). German: Einfügen.
_Avoid_: import, clipboard capture

**Import**:
Bringing files from another app or a folder into the app as Notes. Making Notes from files another app or a folder holds: on the phone from Imports on the Dashboard, on the desktop in the File menu, the files picked with the system's picker. Each Markdown or text file of a folder becomes one Note, formatted from Markdown, with the file's name as its first line unless its text begins with it, captured when the file was last changed; so does each AsciiDoc, Org, reStructuredText or HTML file, read into formatted text, what that cannot show kept as written, and nothing of it run or fetched (#348), a folder of all these kinds at once; they all land in a new Area named after the source, beside an Area of that name rather than in it, and none of them is Unsorted or Nudged. Other files are skipped and counted. A Google Takeout export of Google Keep, zipped or unpacked, is imported the same way into its own new Area: each note becomes a Note captured when it was made in Keep, its title as its first line, its labels as #tags on a last line, a list as a Checklist with its Lines checked as in Keep, off the Agenda until switched on, its pictures as its photos; notes in Keep's trash are skipped and counted, archived ones imported. A CSV export of passwords of Chrome or Google Password Manager, Apple Passwords, Firefox, Bitwarden, KeePassXC or KeePass, known by its first row, is imported into a new Area named after the file (obf-1199): each row becomes a Login, its name or the host of its address its Name, its notes, Bitwarden's own fields and the folder or group its Description, its username, password, addresses and one-time code its fields, never its text; a row without a password and without an address, and one of another kind such as a Bitwarden note, is skipped and counted, and the app offers to lock the new Area and hide it from AI, as for the first Login. People come in on the same page (obf-1242, ADR 0077): on the phone Import contacts reads the contacts picked of the phone's once, and a vCard file of version 2.1, 3.0 or 4.0, or a contact shared from the contacts app, makes a Person of each of its cards that names somebody; they land in the Area for people, not in a new Area. German: Import.
_Avoid_: Pack (a Pack brings copies of Old Brain Fix Notes), Paste, bundle (a bundle is a sync transport), upload

**Mail**:
An email you forwarded to your own mailbox, which the app collects and keeps as a Note. An email the user forwarded to their Mailbox, which the app fetches into a Note (obf-1323, ADR 0089): the Note's first line is its subject, "Mail" when it has none, then a line "From:" with its sender and its body, an HTML body read into formatted text as an Import reads HTML, nothing of it run or fetched; its pictures become the Note's photos and its other files are attached. It lands in the Area "Mail", made with the first one and made again when deleted, captured when the Mail was sent, and is neither Unsorted nor Nudged. Each Mail is taken once, known by its Message-ID, and after its Note is written it moves into the Mailbox's folder "Old Brain Fix"; a Mail taken before only moves. German: Mail.
_Avoid_: email Note, message, Import (an Import reads files the user picks)

**Mailbox**:
Your own email account that the app collects forwarded emails from. The user's own IMAP or POP3 mailbox (obf-1372) that Mails are forwarded to and fetched from, by "Fetch now" and in the background (obf-1323, ADR 0089): its server, port, username and password, set up once for all of the user's own Devices and read only from what they wrote, the password kept for that server and username alone. The app connects over TLS with the certificate checked, and no server of the developer's is involved. The AI port reads its server, port and username and an AI Task sets them, reviewed; neither reads nor writes its password. German: Postfach.
_Avoid_: account (an Account is a household book), inbox (the Mailbox's folder the Mails come in), email address

**Vault**:
A folder of text files that the computer app writes from your Notes, so you can take them to another program. A folder of Markdown files the desktop writes by hand with File ▸ "Export as vault…", for the day the user moves to another tool such as Obsidian, and the way back from it (ADR 0050). A folder per Area, a subfolder per Topic; each Note a file named by its first line and capture date, its text as written, its Sections as dated parts, its Lines, entries or pool drawn as Markdown, its photos, recordings and attached files in an `attachments` folder beside it, and what the Markdown does not show (capture time, Area, Topic, Importance, Routines and Reminders with their schedules and check-offs, author, files) as properties at its top. Everything this Device reads goes in, other people's Notes in Shared Areas and Notes Hidden from AI included, but no Capture Context; it is not encrypted. It is written anew into a new folder each time and is no place to work in: edits there never come back on their own. "Rebuild from a vault…" on the first start takes it into an empty Old Brain Fix only, as a Backup restores: each Note with its properties, every Note, Area and Topic new and signed by this Device, a file made in the other tool as a new Note with its text, its tags and its file's date, filed by its folders. The Backup remains the way to keep everything. German: Markdown-Ordner.
_Avoid_: Backup (a Backup is encrypted and keeps everything), sync folder (a shared folder syncs both ways), Pack, export (in the UI the action is "Export as vault…"), safe

### Text

**Formatted text**:
Text with bold, colours, headings, lists and links instead of plain letters only. A Note's or Section's text kept as Markdown of the app's own subset: bold, italic, strike-through, underline, a text colour, a font size, a highlight, Covered text, two heading levels, bulleted and numbered lists nested up to three levels (obf-1187), quotes, links, inline code, code blocks, Tables, the Note's photos placed in the text and Doodles on its words. A text colour is one of six, red, orange, green, blue, purple and grey, each drawn in a shade that reads on the cards of the light and of the dark theme; a font size is small, large or very large, a step from the size of the words around it, which follows the Device's text size, or the normal size (obf-1181). A highlight is a ground of a colour behind words, the words keeping their own: one of six, yellow, green, blue, pink, orange and purple, yellow unless another is picked, each drawn in a shade the text reads on in the light and in the dark theme (obf-1182). Covered text stays covered on the screen until it is tapped or clicked (obf-1190). A photo placed in the text stands as a block of its own between two lines, as wide as the column or narrower when the photo is; it stays one of the Note's photos, with its Photo Text, its sync and its viewer, and deleted from the text it shows beside the text again (obf-1183). One the Note does not have, not synced yet or removed, shows as a placeholder in its place. A text stays plain until it is first formatted, from the Format bar, by typing Markdown or by a Paste that uses a format, and stays formatted from then on, unless it is made a Code text. Rich text pasted from Word, Teams or a web page keeps the formats the subset holds; into a plain text the Note editor first asks "Make this a formatted text?" (obf-1174). A code block whose fence names a language the app knows, ` ```rust `, by a grammar's name or one of its names for files, is coloured by that language's syntax (obf-1036); one naming none or one not known stays in one colour. Transcripts and Photo Texts stay plain. German: Formatierter Text.
_Avoid_: rich text, styled text

**Code text**:
A Note shown exactly as typed, in a typewriter-like font, as programmers need it for code. A Plain Note's whole text kept as code: shown in the fixed-width font exactly as written, unwrapped, nothing in it read as Markdown, a box or a #tag; in the Note editor it moves sideways. It is set in the text format badge of the Note editor, which also turns it back into a plain or formatted text, and the editor offers it when a pasted text looks like a script or code. Beside "Code" the badge picks its language, which colours it by that language's syntax (obf-1036): one of the grammars the app ships, Sublime syntax definitions read as data, shell, Python, JavaScript/TypeScript, Rust, Dart, Kotlin, Java, C/C++, Go, SQL, JSON, YAML, XML/HTML, CSS and Markdown; it is stored with the Note and syncs, and when a paste is offered as code the language its first line names, such as a `#!/bin/bash`, comes picked. The person adds more languages as Grammars of their own (obf-1037). Without a language, or with one this Device does not know, it shows in one colour. Search finds its words; Share and Copy text give it as it is, without colour. A Code text is no Checklist or Shopping List and becomes no other kind. German: Code-Text.
_Avoid_: script, snippet, code block (a code block is part of a formatted text)

**Grammar**:
A file that tells the app how to show program code of one programming language in colours. The file that colours code in one language: a standard Sublime syntax definition (`.sublime-syntax`), read as data, nothing of it run, within the subset both apps read alike (ADR 0054). About fifteen ship with the app. The person adds more with "Add grammar…" on the Code languages page, opened by "Code languages…" under Language in the text format dialog (out of the Settings since obf-1285), and removes them there (obf-1037); an added one is a setting of the person, on all of their own Devices and never another person's, and colours Code texts and code blocks of its language; one of a built-in language replaces the built-in one until it is removed. A file beyond the subset is refused with what is wrong, and nothing is added. German: Grammatik.
_Avoid_: plugin, syntax, highlighter, language file

**Format bar**:
The row of buttons that makes text bold, coloured, a heading or a list. The row of buttons that formats the selection or the word at the cursor, or the lines the selection touches, and puts in a ☐ or a Table: on the phone on the keyboard in the Note editor and in Add to Note, on the desktop above the text field of the Note editor. German: Formatleiste.
_Avoid_: toolbar, formatting toolbar

**Crash copy**:
What the app on the computer keeps of text you typed but did not save yet, so that a crash loses nothing. What the desktop keeps of a Note's text and its Sections' texts typed in the Note dialog or a Note's own window and not saved yet, so that a crash loses none of it (obf-1178): a file beside the database on this computer, written once typing rests for two seconds, outside the log, so it is never synced, in the History or a step of Undo. It goes once the text is saved or the Note left. A start that finds one asks Restore, which opens the Note with it typed and not saved yet, or Discard; one of a Note that is gone, in the trash or merged is deleted without asking. German: Absturzkopie.
_Avoid_: draft (a draft is a change of Pending Changes, ADR 0022), autosave, backup (a Backup is the encrypted file of everything)

**Table**:
Rows and columns inside a text. Rows and columns in a Formatted text, written as a GitHub Markdown table: a header row, the first column as headings when it is marked so, and cells of one line of formatting each. It is edited in place in the editor, cell by cell, with rows and columns put in, moved and deleted and columns aligned there; where it is only read it keeps the text size, wraps long cells and scrolls sideways when wider than its room, a card showing its first 10 rows; from there it opens full screen, and a tap or click on a cell of its header row sorts the rows shown by that column, in the view only. German: Tabelle.
_Avoid_: spreadsheet, grid

**Box**:
A small mark in a text that shows open ☐, done ✅ or failed ❌ and that you can change. A ☐ (open), ✅ (done) or ❌ (failed) anywhere in a Note's or Section's text, in the middle of a word and in a Table's cell too, but not in inline code or a code block; it becomes a Box, with an id of its own kept invisibly in the text, when the text is saved, and the glyph it was written with is the state it starts in. A tap or click on one offers the other two states. Each change of its state is kept beside the text, the latest one winning, so the Boxes of a Section can be changed too while its text stays as it is, and in a Shared Area anyone with a role there changes any Box, while adding, moving and deleting Boxes stays an edit of the text. Copies, shares and Sent Items show each Box in its state now. A glyph in a Transcript, Photo Text or Attachment Text becomes a Box when the text goes into the Note's text, as a typed one does (obf-1234). German: Statuskästchen.
_Avoid_: status mark (its earlier name), checkbox (a Line of a Checklist has the checkbox)

**Doodle**:
An arrow between words, or a ring around words, drawn over a text. An arrow from some words to others, or a ring around some words, in a Formatted text, drawn over the words it hangs on: when the text wraps otherwise, on another screen or at another window width, it goes with its words (obf-1184). There is no free hand. It is kept in the text as a bracketed span around its words, `[Mama]{.ring}`, or `[Mama]{.from-1}` and `[Papa]{.to-1}` for an arrow, so it syncs, conflicts and travels with the text; an arrow whose other words are deleted is no longer drawn, and its marks stay around the words left. Search, previews and the AI see only the words; other Markdown apps show the marks around them. German: Kritzelei.
_Avoid_: drawing, sketch, annotation, scribble

**Covered text**:
Words hidden on the screen until you tap them, such as a password. Words of a Formatted text covered on the screen until they are tapped or clicked, such as a password, written `||secret||` (obf-1190). They are covered wherever the text shows: the Note, its card, the preview, the reading view and the editor. A tap or click uncovers them; in the editor they then stay readable and editable until the cursor leaves them. They are covered again on a second tap or click, on leaving the page or when the app goes into the background, whichever comes first. The Format bar covers a selection or the word at the cursor, and uncovers it again. Search, Copy, Share, the AI and the sync take them as plain text, so search finds them; covering is no encryption, and other Markdown apps show the marks around the words. Nothing is covered in a Table, whose cells the bars separate. German: Verdeckter Text.
_Avoid_: spoiler, hidden text, secret text

**Tag**:
A word with # in front, such as #garden, that you put in a text to find it again by that word. A word with "#" in front in a text, such as "#Garten": letters, digits, "_" and "-", at least one of them a letter. A "/" inside nests it, such as "#life/health/back", and the search for "#life" finds it. It is drawn highlighted, and a tap or click on it opens the search for it. Nothing is stored for a Tag; the tag tree lists the Tags of the Notes by their levels, read from their texts. It is no Topic and no part of the Capture Context. German: #Wort.
_Avoid_: label, keyword, hashtag

**App link**:
A link in a text that opens a place inside the app, such as another Note or a page of the settings. A link of a Formatted text whose address has the app's scheme, `oldbrainfix://`, such as `[Backups](oldbrainfix://settings/backups)`: it opens a Note, an Area or Topic, the Agenda, Unsorted, one of the app's pages or a Settings section, a page of the user guide, or a file of the shared folder (on the desktop the synced folder). It opens without asking, but a file only after one question naming it and the app that opens it, and never one outside that folder. "Link to…" in the Format bar picks its target, so nobody types an id; ids are the same on every Device, so it syncs and is shared with its text. Where its target cannot be seen it says "Not available here"; other Markdown apps show its words. German: App-Link.
_Avoid_: deep link, internal link, URL scheme, file link (a file link is one kind of App link)

**Linked from**:
The list at the end of a Note that shows which other Notes link to it. The part at a Note's end, after its Sections, that lists the Notes whose text or Sections hold an App link to it, one row per Note by its first line as it reads, a tap or click opening it (obf-1035). It shows in the detailed view, the Note editor, the Note dialog and a Note's own window, never on the compact view, and only while a Note links there. Only Notes this reader may see are listed: none from the trash, merged ones, a Shared Area they are no member of or a closed locked Area. Nothing is stored for it; it is read from the texts. Links to Areas, Topics, pages and files have none, nor have web links. German: Verlinkt von.
_Avoid_: backlink, reference, mention

**Relation**:
A connection from one Note to another that says how they belong together, such as "part of". A link with a meaning from one Note to another (obf-1237, ADR 0072): a kind and an optional note, held by the Note it was made on and shown on both. The kinds are Related to (both ways), Part of / Has part, About / Written about in, Met (both ways), Follows / Followed by and Holds / Held by, a Person holding an Account that is a bank account (obf-1363, ADR 0092), each read from the Note that holds it; a kind from another app is kept and shown by its name, as AXT's relations map onto these. "Relate to…" in the Note editor, the Note dialog and a Note's own window picks the other Note, then the kind and the note. A Note that has parts, the Notes Part of it, shows them below itself as one document, after its Sections, each part with its own Kind and buttons, in an order set by dragging and kept with the Note (obf-1238, ADR 0073); its other Relations follow under Related, before Linked from, a tap or click opening the other Note. It is made, changed (its kind and its note, obf-1352) and removed by whoever may change the Note that holds it. A Relation to a Note in the trash, merged, in a closed locked Area or one this reader may not see is not shown. German: Beziehung.
_Avoid_: link (an App link lies in the text), reference, connection, Merge (a Merge folds a Note into another)

### Sorting

**Area**:
A group you sort your Notes into, such as Household, Work or Kids. The top level the user files Notes under, e.g. Household, Work, Kids, Doctor. Has an optional colour and icon. Its name is unique among the Areas (obf-1220): a name typed in Add or Rename that another Area has is refused, whatever its case and the spaces at its ends, and an Area the app makes itself, such as an Import's or the one for passwords, takes the first free name, "Passwords (2)". A duplicate that arrives by sync, a Shared Area or an Import from another Device stays as it is. German: Bereich.
_Avoid_: domain, category (a Category is a Transaction's), folder

**Topic**:
A smaller group inside a bigger one, such as Kitchen inside Household, for sorting Notes more finely. The second and last level, inside an Area, e.g. Household/Kitchen, Kids/School. Has an optional icon from the same set as an Area's, shown in its Area's colour; it has no colour of its own (obf-1156). Its name is unique among the Topics of its Area, as an Area's among the Areas (obf-1220); Topics of different Areas, and an Area and a Topic, may share a name. German: Thema.
_Avoid_: category (a Category is a Transaction's), subcategory, tag (a Tag is a #word of the text)

**Favourite**:
A Note or a group of Notes you marked with a star, so that you find it at once on the start page. An Area, a Topic or a Note the user starred, so they find it at once in the Favourites (obf-1208), listed on the Dashboard under its Quick section (obf-1278) in the groups Areas, Topics and Notes, the Notes as compact cards; the desktop's View ▸ Go to ▸ Favourites shows them as a page too. The star is the user's own, kept on their own Devices as an Override is, so in a Shared Area each person stars for themselves and nobody else sees it. Favourites lists only what is starred: the Areas in the person's own order, the Topics by their Areas, the Notes newest capture first. A Note in the trash or merged, an Area or Topic that is gone, and the Topics and Notes of a locked Area while it is closed are left out; a starred Area that is locked stays. On the phone one row then counts those left out, such as "3 Favourites in locked Areas", naming none (obf-1295): its Unlock asks for the fingerprint, face or PIN once and opens all their Areas, which stay open while the user works from the Dashboard, opening a Favourite and coming back included, and close when another page is shown or the app goes to the background. German: Favorit.
_Avoid_: bookmark, pin, like

**Grooming**:
The page that finds Notes worth tidying up and suggests what to do with them. The place that finds Notes worth tidying and offers, group by group, what to do with them (obf-1209), on the phone and the desktop alike. It searches only while it is open, showing "Searching…", never in the background, and stops when it is left; it asks for the fingerprint or PIN first to search the locked Areas too, and searches the open Areas only when that is refused. Each group shows its Notes with their places, a proposal, Do it and Later; there is no Skip, and a group shows again each time while it exists. Exact duplicates are Notes of the same Kind and text, with the same photos, recordings and files, the same Lines and every field of a Login the same, its password too, and no Amend: Do it keeps one, a Note in a locked Area first, then the oldest, moves the others to the Trash, gives their Routines and Reminders to the one kept and points every App link to them at it. The same text in one place on different days is a diary and no duplicate. Junk is an empty Note, one without text, recording, photo, file, Routine, Reminder, Frog, Line or Amend, and a Checklist with every Line checked; its Do it moves them to the Trash, and a Shopping List whose Lines are all struck is no junk. Each Area an Import made that still holds Notes is a group, such as "From Notes: 120 Notes since 3 Nov", whose Do it opens the Area and moves nothing. Older versions (obf-1210) are Plain Notes of which one is named as a copy of another, such as "(conflicted copy …)", "sync-conflict", "(1)" or "Copy", or holds at least 80 % of the lines of another; Notes of one subject are the other Plain Notes of the same title or the same tags, a few at most and no diary, or with many rare words in common; a Login is never one (obf-1216). Their Do it merges them into one, a Note in a locked Area first, then the newest, as Merge does, so their Routines and Reminders show there, and points every App link to them at it. A Checklist, a Shopping List, a Tally, a Session and a Person take part in neither, and a Conflict is no older version. Persons that are one (obf-1282), by the rule an Import matches a contact with a Person by, the same Name and a phone number or email address in common or neither with any, are a group "Same Person", not ticked at first, a Person that is an exact copy being offered as a duplicate instead: Do it joins the second into the first as Join does, a Person in a locked Area kept first, then the oldest, and a group of three or more is joined two at a time, showing the rest after each Join until one is left. Notes of a Shared Area take no part (ADR 0067). Two Areas, or two Topics of one Area, of one name, whatever its case and the spaces at its ends, are a group too (obf-1221): when both Areas are shared with the same people in the same roles, or with nobody, neither has an Area Lock and the user manages both, Do it merges the other into the one first written, its Notes and Topics with it, a Topic of a name the kept Area has merging into that Topic, and the offer can be turned round; else the group names the clash and offers Rename. Last come the empty Areas and Topics (obf-1250, ADR 0083), a box per row: an Area or Topic in which no Note outside the trash is filed, a merged Note counting, and for an Area none of its Topics either; Do it deletes those left ticked that are still empty. The help Area, the Area for people, a locked Area, a Shared Area the user does not manage and anything in a Legacy space are never offered. German: Aufräumen.
_Avoid_: cleanup, dedupe, housekeeping, tidy

**Browser**:
The page where you find and open your Notes, sorted into the groups you put them in. Where the user finds and opens filed Notes. On the phone the page that the Dashboard's Areas button and a swipe left on the Agenda open: the Areas list with a search over every Note, All Notes, Frogs and Trash in its bar, and from it each Area and Topic. On the desktop the sidebar and the list beside it. German: Browser.
_Avoid_: search screen, library

**Unsorted**:
A new Note you have not yet put into a group or turned into a task; the app keeps reminding you of it. The state of a Note nobody has processed yet. A Note leaves Unsorted when it gets an Area or Topic, spawns a Routine, Reminder or Frog, is made a Tally, a Checklist or a Shopping List, is merged, or is deleted. It becomes Unsorted again when its Area or Topic is deleted and the user sends its Notes back to Unsorted, or when the filing that took it out of Unsorted is undone. German: Unsortiert.
_Avoid_: uncategorized, inbox

**Nudge**:
The reminder that new Notes are still waiting to be sorted. The reminder that Unsorted Notes are waiting. Its time is chosen at Capture (10 min, 30 min, 1 h), one Nudge covers all Unsorted Notes, and Nudges keep coming until none are left.
_Avoid_: reminder (that is a different thing), nag (that is Re-nag)

**Quiet Hours**:
The hours of the day you set, such as 22:00 to 07:00, in which the app makes no sound. A daily window in which Nudges and the Changes Nudge wait, and in which Routines and Reminders show without sound or vibration, their Re-nags too, unless the Routine has Escalation on, which is the only way through (obf-1045). The first ring of an all-day Occurrence waits until the window ends (#201). A Heads-up in the window shows without sound too (obf-1046).

**Starter Set**:
The ready-made groups for your Notes that the app offers on first start; you pick which ones to keep. The Areas and Topics offered on first start; the user picks which ones to keep.

**Simple and Advanced**:
One switch that decides how much the app shows: Simple offers the basics, Advanced adds the rest. One switch of the person, the same on all of their own Devices, asked with the Starter Set on first start, Simple picked, and changed in Settings (#197). Simple offers making Notes, Checklists, Shopping Lists, Reminders and Routines; Advanced adds Tallies, Sessions, Frogs, Topics, the format bar and roles in Shared Areas. What exists stays visible and usable in Simple; only making new ones is hidden, and a Ring's Re-nag and Escalation are set in Advanced only, though they ring in Simple too (obf-1257). Never chosen counts as Advanced. German: Einfach und Erweitert.
_Avoid_: mode, level, beginner, expert

**Help Note**:
A Note the app writes itself to explain something, such as what is new in a new version of the app. A Note the app makes to explain itself (#180, ADR 0042): one "What's new in X.Y.Z" per release, holding its Play notes and, under "In the guide", a link to the guide's box of each Added entry (obf-1248, ADR 0070), made for an update to that release. They are filed into their own Area "Old Brain Fix", never Unsorted and never Nudged, in the language of the Device that makes them first, each once per person. "Quick start", a Checklist of steps to try, and "What the icons mean" were made for new people up to 0.6.1; from 0.7.0 Spotlights explain the screens instead and no Device makes them, while those already made stay as the user has them (ADR 0055). The user edits, moves and deletes them like any Note; a deleted one does not come back.
_Avoid_: tutorial, onboarding, tip (that is a Spotlight), changelog Note

**Spotlight**:
A short tip that explains one thing on a screen the first time you see it. A tip that explains one thing on a screen (obf-1043, ADR 0055): the page dims around it and a card beside it says in one sentence what it does. A screen shows its Spotlights one after another on a person's first visit, Next the next one, Skip or a tap outside ending them; from then on only a new thing on the screen gets its Spotlight, once. Each Device keeps which ones it showed, a Device updated from an earlier version counting those of what it already had as shown, and "Show tips again" in the Settings brings them back on that Device. The switch "Show tips" in the Settings, on by default and kept on each Device, stops them: off, no screen shows one, a new one neither; "No more tips" on every tip's card turns it off at once, and "Show tips again" on (obf-1060). Every Added entry of the changelog has its Spotlight on the phone and the desktop and its box in the guide, each named by the entry's ticket (obf-1248, ADR 0070). German: Tipp.
_Avoid_: tutorial, coach mark, hint, Help Note

### Routines and Reminders

**Routine**:
Something you do again and again on a schedule, such as taking pills; the app reminds you each time. Something to be done on a repeating schedule (pills, homework, cleaning), always spawned from a Note and linked back to it. A Routine of a Session runs it. German: Routine.
_Avoid_: chore, task, habit, to-do

**Reminder**:
An alarm for one thing at one time, such as a dentist appointment; it comes back until you tick it off. A Routine that happens only once. A Note is given either by one entry, Remind me…, whose editor starts as a Reminder and has Once among its repeat choices (#344); cards, the Agenda and All Routines and Reminders name each Reminder or Routine by its schedule. With "Move a Note to the Trash when its one-time Reminder is done" on, a setting of the person kept on all of their own Devices, Done on a Reminder that is a Plain Note's only Routine or Reminder moves the Note with it to the trash; unchecking does not bring it back, the trash does. German: Erinnerung.
_Avoid_: alarm, appointment, event

**Frog**:
A task without a time that you do once; the app offers you one a day. A Note's job with no time, done once, offered on the Agenda to eat one a day. German: Frosch.
_Avoid_: chore, task, to-do

**Occurrence**:
One time a repeating task is due, such as Tuesday at 08:00. One due moment of a Routine, e.g. Tuesday 08:00. Each Occurrence is checked off on its own.
_Avoid_: instance, slot

**Done**:
A task you ticked off as finished. An Occurrence or Frog the user checked off. Checking off early or late never moves the schedule.
_Avoid_: completed, ticked (in the UI)

**Not today**:
The choice for a task you will not do today: skip it for today, or move it to tomorrow. The choice for an Occurrence the user won't do today, beside Snooze: Skip, or Tomorrow, which skips it and adds a one-time Occurrence of the same Routine the day after at the same time. Neither changes the schedule. German: Nicht heute.
_Avoid_: postpone, reschedule (that changes the schedule), defer

**Skip**:
Deciding not to do a task this time; it stops ringing and does not count as missed. Marking an Occurrence as not to be done, a decision rather than a lapse: it is neither Done nor Missed, its alarm and Re-nag stop, it never shows in the Missed Summary, and it leaves the Adherence, which counts the skips beside it. It can be taken back. German: Auslassen.
_Avoid_: dismiss, cancel, Missed

**Quiet day**:
A day you switched to quiet, such as a sick day: nothing rings, but your tasks still show and can be ticked off. A day the user made quiet with "Quiet today" on the Agenda (on the phone in its bar, on the desktop among its buttons), such as a sick day: everything still shows on the Agenda and can be checked off one by one, but nothing notifies that day, no ring, Re-nag, Heads-up, Escalation, Nudge or Changes Nudge. What starts on it and is still not Done at its midnight counts as a Skip, so it never shows in the Missed Summary and the Adherence counts it beside the others. It is a setting of the person, the same on all of their own Devices, and ends at midnight on each by its own clock; End ends it earlier, and then what is still to come rings again, not what passed (obf-1044, ADR 0053). German: Ruhiger Tag.
_Avoid_: Quiet Hours (that is a daily window of this Device), do not disturb, day off

**Pause**:
Stopping a repeating task for a while, such as during a holiday; it does not ring until it is back. "Pause…" in the Routine editor stops a repeating Routine for this person until a day picked, the first day it runs again ("Back on 11 Jan"), or until Unpause ("Paused"). While it is paused the Routine has no Occurrences: no alarm, Re-nag or Heads-up, nothing on the Agenda, nothing in the Missed Summary, and the Adherence leaves the time out and counts no skips; an Occurrence that began before the pause stays as it is. It is a setting of the person, the same on all of their own Devices, and ends at the back-on day's midnight on each by its own clock; others in a Shared Area keep their Occurrences. A Reminder is never paused (obf-1378, ADR 0091). German: Pause.
_Avoid_: Skip (that is one Occurrence), Quiet day (that is the whole day of the person), snooze, suspend

**Re-nag**:
Ringing again and again for a task you ignored, until you tick it off. Firing an ignored Occurrence again at a fixed interval until it is Done, snoozed, skipped, or the next Occurrence starts.
_Avoid_: repeat, reminder

**Heads-up**:
One notice ahead of time, such as "Dentist in 20 min", so that you can leave in time. One notification before an Occurrence, such as "Dentist in 20 min" at 09:40 for 10:00, so the user has time to set off: no Re-nag, nothing to check off, and the Occurrence still rings at its time. A Routine or Reminder has any number of them, each an offset before its start, such as "1 day before" and "20 min before"; an all-day one takes whole days only, rung on that day when its all-day ring would ring. Done, Skip or a snooze of the Occurrence before a Heads-up cancels it. They are the person's own, kept on their own Devices as an Override is, so in a Shared Area each person sets their own for a shared Routine, nobody else gets them, and a Member needs no right to change the Routine for it (obf-1046). German: Vorwarnung.
_Avoid_: reminder (that is a Routine that happens once), pre-alarm, Nudge

**Escalation**:
A setting: a task you ignored several times becomes a loud alarm that fills the screen. An opt-in step where an Occurrence ignored for several Re-nags turns into a full-screen alarm with sound. The full-screen alarm is phone-only; on the desktop Escalation makes the notification urgent, with the system's alarm sound.

**Ring**:
The sound a task rings with, from gentle to urgent, or a sound of your own. How a Routine or Reminder rings: the sound its Occurrences ring with on every Device in place of each Device's own, one of six that ship with Old Brain Fix, from gentle to urgent, or a sound of one's own, a file picked or a recording made in the editor, under 30 seconds, kept as AAC in `.m4a` and synced with the Routine as a photo is, the app's chime ringing where it cannot play (obf-1258), none leaving each Device its own; its own Re-nag interval in place of the Device's; and its Escalation (obf-1257). A Device with alerts off or in its Quiet Hours still stays silent, and an escalated Occurrence rings with the system's alarm sound. It is part of the Routine, the same on every Device, and set in the Ring section of its editor, Re-nag and Escalation in Advanced only (obf-1256, ADR 0086). It goes with the Routine in a Pack and a Sent Item, a sound of one's own with its file, and a part the receiver changed stays theirs through the sender's updates (obf-1259). German: Klingeln.
_Avoid_: alarm, ringtone

**Missed**:
A task that was neither ticked off nor left out on purpose before its time ran out. An Occurrence that was never Done nor skipped: a Routine's when its next Occurrence starts, a Reminder's at midnight.
_Avoid_: overdue, skipped (that is a Skip, the user's decision)

**Missed Summary**:
The card listing the tasks you missed and how many times you missed each, counted since you last marked the card as seen. The card on the Agenda listing what was Missed and how often since the user last confirmed it. On a phone it leaves out what became Missed while "Notifications on this phone" was off (obf-1261).

**Catch-up Notification**:
One notice after your phone or computer was off, saying how many tasks you missed meanwhile. The single notification after the device was off or dead, saying how much was Missed while it was down.

**Streak**:
How many times in a row you did a repeating task. The run of consecutive Occurrences of a Routine that were Done; a skipped one neither breaks it nor counts in it.

**Adherence**:
How often you really did a repeating task when it was due, such as "92 % this month". The share of a Routine's Occurrences that were Done over a period, those skipped left out and counted beside it, e.g. "92 % this month · 3 skipped".

**Dashboard**:
The start page of the app, with a button for every part of it. The start page (obf-1276), on the phone and the desktop: a button for every place of the app, Agenda, Areas, People, Finances, Logins, Tallies, Shopping Lists, Checklists, Grooming, Imports, Settings, Ask while it is on, and Profile, each with a count where one says what waits: the Occurrences due today and neither Done nor skipped, the Unsorted Notes, the Persons, the Accounts and the Notes of each of those four Kinds. Logins, Tallies, Shopping Lists and Checklists open the search with their Kind filter typed in, such as +kind:login (obf-1299, obf-1360). Under them the Quick section (obf-1277), then the Favourites (obf-1278). People opens the People page (obf-1280): a search for Persons only with All, New Person and the People imports, and every Person in the lists as a compact card, by name, selecting as Notes do. Finances opens the Finances page (obf-1283), built like it: a search for Accounts only with All, the "This month" card of every Account in the lists, In, Out, Left and the 3 Categories most spent on, per currency, then Import statement, Categories, Payee rules and New Account, and every Account as a compact card with its balance, by name. On the phone it is one swipe left of the Agenda, on the desktop the sidebar's first row. German: Startseite.
_Avoid_: home screen, start screen, overview

**Agenda**:
The page that shows what is due today and in the coming week. What time triggers: today's Occurrences, then two Frogs to eat one of, then the rest of the week dimmed (tomorrow and the five days after), with the Missed Summary and the Unsorted count on top, and a new Reminder, Routine or Session and Quiet today at hand: on the phone its "+" and its bar (obf-1304), on the desktop a row of buttons over all of it (obf-1279); one swipe right of the Dashboard.
_Avoid_: today view, home

**Calendar page**:
The page of the app on the phone where you connect it with your calendar, to show appointments and to write your tasks into it. The phone's page for its calendars: "Read from your calendar", which shows the appointments of the calendars picked on the Agenda and notes the running appointment at Capture, and "Write to your calendar", which writes the Routines and Reminders into a calendar. Phone-only: the desktop has no Calendar page and shows no appointments. German: Kalenderseite.

### Tallies

**Tally**:
A Note that counts how much you did of something, such as push-ups or pages read. A Note that records how much of something was done, such as push-ups, pages read or minutes of video: its text is its Name and Description, and its content its fields, each a number with a unit, an optional target per bar and a rule for several Sets or entries in a bar (their sum or the largest), or a Check field, and its entries, listed as rows, newest first, and shown as one chart per field, a bar per its bar length, a day, week, month or year, set up with the Tally, and its number of Sets, 1 at first: above 1 it counts in Sets, each new entry starts with that many and it is a target, shown as "×3" after its targets. A Tally that counted in Sets before the number (obf-1159), or whose field multiplied another one (#200), starts with as many as its newest entry holds, at least 2. German: Strichliste.
_Avoid_: tracker, log, workout, exercise, habit

**Entry**:
One record of something you count, such as today's 20 push-ups. One record of a Tally: a tick for some of its Check fields, a value for some of its number fields in each of its Sets (one row when the Tally counts in no Sets), a date, one line of text and its author. German: Eintrag.
_Avoid_: Section (a Section is a dated part of a Note's text), record

**Set**:
One round of an exercise, such as 10 lifts with 60 kg, when you write down several rounds. One row of an Entry across its Tally's number fields, such as 60 kg × 10 and then 65 kg × 8, in a Tally that counts in Sets: a Set repeats all of its fields, and different exercises are different Tallies. A new Entry starts with the Tally's number of Sets, each from the Set before, the first from its targets; "Add set" starts one more with the values of the Set before, and an Entry with fewer still makes a Session's pick done, showing "2/3 sets"; and each field totals the Sets of an Entry by its rule, reps by their sum, a weight by the largest. An Entry recorded while a field multiplied another, such as 3 Rounds × 20 Push-ups, reads as that many Sets. German: Satz.
_Avoid_: round, repetition, multiplier

**Check field**:
A box you tick, instead of entering a number, each time you write down what you did, such as "room cleaned". A field of a Tally that is a box in each Entry, ticked once per Entry above its Sets; a tick counts as 1, such as one Tally per room for a cleaning Session. In place of a chart it shows the last three weeks as a grid, a row per week from the First day of the week, the current one at the bottom, an X on each day ticked however often, for every bar length (obf-1375). The Tally shows the day it was last ticked, "Last: 12 days ago", and how often it was ticked this calendar week, month and year, "This week 1 · this month 2 · this year 3", the week starting on the First day of the week, a setting of the person, by default the first day of the Device's region, else of its language (obf-1376): each Entry once, by the day it counts for, so one set to an earlier day counts on that day and one after today not yet (obf-1203). "Met with …" makes a Tally named after a person with one Check field, "Met", for noting when the user met them: it picks a Person, or makes one of the name typed where the Tally goes, the first offering the Area "People", and the Tally holds the Relation Met to it (obf-1244). A "Met with" Tally made before stays unlinked until Relate to… links it. German: Abhakfeld.
_Avoid_: checkbox, Box (a Box is a ☐ in a text), Line

**Session**:
A Note that picks a few exercises or chores for you each time, from a list you made. A Note that picks a few Tallies from its pool for each Occurrence of its Routines, as many as its count says for that weekday, by its rule: Random, Rolling (through the pool in its order, continuing where it stopped) or Least selected (the fewest entries first). The Note holds the pool, the count and the rule; each of its Routines, such as Monday and Wednesday at 7:00 and Saturday at 10:00, only says when it runs, and Rolling goes on from one Routine's run to the next. The picks are the same on all of the user's own Devices and for everyone in a Shared Area, and "Another one" swaps one of them. An Occurrence of it is Done once every pick has an entry from it, by anyone, or when checked off. Its card and its page list its past runs, newest first, each pick done or not done. German: Einheit.
_Avoid_: workout, training, playlist, Set (that is an Entry's)

### Accounts

**Account**:
A list in the app of the money coming into and going out of one account, such as your bank account or your wallet. A Note that is the household book of one account, such as a current account or the cash in a wallet (obf-1245, ADR 0078): its text is its Name and Description, and its content its currency and its Transactions, newest first, the latest five with the older folded under them, its balance, and per month its income, its spending and the sum of each category. Its currency, an ISO 4217 code such as EUR, is chosen when it is made, the Device's region suggesting it, and never changes. A Plain Note becomes one on the kind badge; an Account stays an Account. With more than one Account shown, its page shows "All accounts" under its balance: the balances of the Accounts in the lists, but those of a closed locked Area, added per currency side by side, never converted. In a Shared Area everyone's Transactions count. Its page offers "Import statement" beside "Add transaction" to anyone who may add one (obf-1247, ADR 0080). It also keeps the bank account's IBAN, kept without spaces, shown in groups of four and marked when its check fails, its bank's BIC and its holder, and whether it is Mine (obf-1363, ADR 0092), and a Payment card (obf-1379, ADR 0093). A Person holds a bank account by the Relation Holds: "Add bank account…" in the Person editor makes an Account in the Person's place, not Mine and without a currency, which it may be given once later; its card names its holders, "Held by Anna Weber". Search finds an Account by its IBAN with or without spaces. It never merges and Grooming leaves it alone; a Pack, a Sent Item and the other exports carry only its Name and Description. Ask and the AI read its Transactions, sums and bank details; an AI Task may make one, one a Person holds too, and set its Import columns and bank details, reviewed, never Mine, and writes and imports no Transaction. German: Konto.
_Avoid_: ledger, budget, wallet, Login (a Login keeps a password)

**Mine**:
The switch that says a money account in the app is your own; only your own accounts are added up on the Finances page. The switch of an Account that says it is the person's own (obf-1363, ADR 0092). Only Accounts that are Mine are in the Finances page's list, its "This month" and an Account's "All accounts". An Account made in Finances or on the kind badge is Mine, and so is every Account made before the switch; one made from a Person with "Add bank account…" is not. An Account not Mine still shows on its Person, in All Notes and in Search. The user switches it on the Account; the AI never does. German: Meins.
_Avoid_: own account, private, personal (a Personal Area is another thing)

**Payment card**:
A credit or debit card saved in the app: its number, expiry month, the name on it and its security code. A credit or debit card kept on an Account (obf-1379, ADR 0093): its number, its expiry month, the name on it and its security code. "Add card…" in Finances makes a new Account of the person's own with only a card, asking for its currency; any Account's editor has a section "Card". The number shows as "•••• 4821" and the code covered, each revealed and copied with a tap; on Android the autofill service fills a card into a payment form, on the iPhone and the desktop copy buttons give each part. A number whose check fails is kept and marked, and a card past the last day of its expiry month is marked "Expired". Search and the AI see only the last four digits of the number, never the whole number or the code, and the AI never sets a card; a Pack and the other exports leave it out. In a Shared Area it follows the Login's rules: everyone there reads it, its author or a Manager changes it. German: Zahlungskarte.
_Avoid_: card alone where a Note's card could be meant, credit card (a debit card is one too), CVV or CVC (say security code)

**Transaction**:
One entry in a money account in the app: money that came in or went out, its day and who got or gave it. One record of an Account: its day, its amount in the Account's currency, money in or out (Received or Spent), its payee, its category and one line of text, and, when a Statement brought it, the bank's reference of the booking, which no form shows or changes (obf-1247, ADR 0080), and its details: every further column of the bank, each a name and its value, in their order, shown under it read-only and kept by an edit (obf-1362, ADR 0090). The AI reads the details only while the person's "AI reads the bank details" is on, off at first. The amount is kept in whole minor units, cents for EUR, none for JPY. Its author or a Manager changes or removes it, as a Tally's Entry. German: Buchung.
_Avoid_: Entry (that is a Tally's), booking, payment, record

**Transfer**:
Money moved between two of your own accounts; it counts neither as income nor as spending. The built-in category of a Transaction that moves money between two of the person's own Accounts: two ordinary Transactions, money out of one and into the other, each in "Transfer", which the sums of income and spending leave out; the balance counts them. The same category in every language. German: Umbuchung.
_Avoid_: transfer as one Transaction, rebooking

**Payee**:
Who gets or gives the money, such as a shop or your employer. German: Zahlungspartner.
_Avoid_: recipient (for money in it is the payer), counterparty

**Category**:
What money was spent on or received for, such as Food or Rent. What a Transaction's money was for, such as Food or Rent, by which an Account's months are summed (obf-1246, ADR 0079). The person keeps one list of them for all their Accounts, a setting of the person on all of their own Devices, on the Finances page's Categories (obf-1283; in Settings before): it starts with a starter set (Income, Rent, Food, Transport, Health, Insurance, Leisure, Shopping), each of which can be renamed or removed, and a name typed on a Transaction's form joins it. A Transaction keeps the category's value and the list its name, so a rename shows on every Transaction, everyone's in a Shared Area too; a removed one's Transactions keep it. "Transfer" is built in and not in the list. German: Kategorie.
_Avoid_: tag (a Tag is in a Note's text), label, budget

**Payee rule**:
The app's memory of what payments to one shop or person are for, such as Food; it fills that in on later payments to them. A payee's category, remembered when the person saves a Transaction with that payee and a category (obf-1246, ADR 0079): every later Transaction of that payee, typed or imported, gets it while its category is still empty, and the person may change it. A payee is matched trimmed and in any case. A setting of the person, listed on the Finances page's Payee rules with Remove (obf-1283; in Settings ▸ Categories before); removing a category removes its rules. Rules change no Transaction already written, and the AI never reads them. German: Zahlungspartnerregel.
_Avoid_: auto-category, filter, mapping

**Statement**:
A file from your bank listing the money that came into and left an account; the app takes all its entries in at once. A bank's export of an account's bookings, a CAMT.053 file or a CSV file, that "Import statement" adds to an Account as Transactions in one go (obf-1247, ADR 0080). Each booked entry or data row is one Transaction, its category filled by its payee's Payee rule; a row the Account already holds as a Transaction not removed, with the same day, amount, payee and reference, or with the same day and amount when that Transaction has neither a reference nor details, is skipped, so an overlapping statement adds only the new rows (obf-1362, ADR 0090). A CSV row its bank marks pending is left out. The import tells how many were added, skipped, refused and left out as pending, and offers Undo, which removes those it added. German: Kontoauszug.
_Avoid_: bank sync, upload, CSV import (a Statement may be CAMT), Backup

**Import columns**:
Which part of each line in a bank's file is the date, which the amount and which the other details. Which columns of an Account's CSV Statements hold the date, the amount and, if chosen, the payee of money out, the payee of money in, the text (one or more columns, joined), the status and the reference, by their header names (obf-1247, ADR 0080; obf-1362, ADR 0090). Every column not chosen becomes the Transaction's details. The app asks for them, suggesting names, on an Account's first CSV import, and asks again only when a file does not read with them. A setting of the person for that Account, on all of their own Devices, since each person exports from their own bank. The AI may read and set them, reviewed. German: Importspalten.
_Avoid_: mapping, column order, format

### Checklists and Shopping Lists

**Checklist**:
A Note with lines you tick off, such as a packing list. A Note whose Lines are checked off, such as a packing list: its text is its Name and Description above the Lines, every Line has its checkbox, and a Line can have a group of Lines under it, two levels at most. Checking every Line of a group checks its parent, checking the parent checks its whole group, and unchecking one Line of the group unchecks the parent. A Note is at most one of a Tally, a Checklist and a Shopping List; it turns back into a Plain Note with every Line a line of its text, or into a Shopping List of its Lines, the checked ones struck. A Routine or Reminder spawned from a Checklist starts each Occurrence with every Line unchecked, on all of the user's own Devices and for everyone in a Shared Area alike; the Occurrence is Done once every Line is checked for it, by anyone, or when checked off. Today's Agenda shows each Checklist without a Routine or Reminder that has open Lines as its name with every open Line under it, and the Lines checked today struck for the day, or as one row with the count, such as "Before the trip: 3 of 7 open", or not at all, as the user chose under "Show on the Agenda" for it: a choice of their own, kept on their own Devices as an Override is, so in a Shared Area each person decides for their own Agenda. German: Checkliste.
_Avoid_: to-do list, task list, todo

**Shopping List**:
A Note with lines to tick off that become open again after a time you set, such as milk every week. A Note whose Lines come back a while after they are checked, such as the weekly shopping: its text is its Name and Description above the Lines, and its Lines have no groups. The open Lines keep the order they were typed in or moved to by hand among the open ones, a new Line added at the end; a struck Line does not move. Each Line has its reappear time, shown on a badge at its end ("—", "4w", "3m"): none, called Manual in the apps (obf-1357), Once, or a number of days, weeks, months or years; a new Line gets the list's "Reappear time for new Lines" (obf-1358), Once until it is set (obf-1356), so it is gone once checked; changing it leaves the Lines already there as they are. Checking a Line strikes it through and moves it to the struck ones at the end, the one back soonest first and those without a reappear time last (#328), showing beside it when it comes back ("in 3 days"); at the start of that day, by the Device's wall clock, it is open again, in its place: as many days or weeks on, or the same day of the month as many months or years on, the month's last day when it is shorter. A Line without a reappear time stays struck until one is set, which then counts from its check. A Line Once is gone when checked. Adding a name the list already has, in any case and with spaces around it, adds nothing: a struck or gone Line of that name comes back at once, in its place, and an open one stays. It is made from a Note and turns back into a Plain Note as a Checklist does, the struck Lines marked "✓ ", or into a Checklist of its Lines, the struck ones checked. A Routine or Reminder spawned from it is Done only when checked off. Today's Agenda shows each Shopping List with open Lines the way the user chose with "Show on the Agenda" for it: one row with the number of its open Lines, such as "Groceries: 4 open", the default; each open Line on its own row, checkable there, a Line checked today staying struck for the day; or not at all. A list without open Lines shows only with the Lines checked today, on its own rows. The choice is the user's own, kept on their own Devices as an Override is, so in a Shared Area each person decides for their own Agenda; a list nobody chose for starts as the Device's earlier setting for all Shopping Lists showed them. A Plain Note can go into a Shopping List with "Add to a Shopping List" in the Note editor and the Note dialog (#352): each of its lines becomes a Line of the list, and the Note is not kept. A Note with a recording stays on the list as a Section, its recording there to be listened to, and the items said in its Transcript become Lines: split at commas, at "und" and "and" and at the pauses Whisper marks, added once, when the recording is transcribed, also when the speech model comes later (#311). German: Einkaufsliste.
_Avoid_: grocery list, perpetual list, to-buy list

**Line**:
One line of a list that you can tick off. One line of a Checklist or a Shopping List: a text, whether it is checked, and its place, at the top or, on a Checklist, in the group of the Line above; on a Shopping List also its reappear time. Each check and uncheck of it is an entry of its own; the Note's text is never edited by it. German: Zeile.
_Avoid_: item, task, to-do, entry (that is a Tally's)

### People and devices

**Device**:
One phone or computer that has the app installed. One installation of the app, on a phone or a desktop. Most settings belong to a Device and are never synced; the settings of the person, Simple or Advanced, "Move a Note to the Trash when its one-time Reminder is done" and the First day of the week (obf-1376), sync to the person's own Devices (ADRs 0040, 0041).

**Pairing**:
Connecting two phones or computers, or two people, so that they can exchange Notes safely. Introducing two Devices, or a person, to each other in person or by code, which hands over the keys they need.

**Address by hand**:
The name or number of one of your own devices, typed by you when the app cannot find and connect to that device itself. An address the user types for a paired Device of their own, such as its Tailscale name, where sync reaches it through a VPN when the local network does not find it. A local setting of the Device that keeps it, never synced; the pinned certificate still decides whether the Device answering there is the one paired (ADR 0003). German: Adresse von Hand.
_Avoid_: remote access, relay, server address

**Shared Area**:
A group of Notes that other people see and change with you; everything outside it stays private. An Area that other people sync with. Everything outside it stays private. It is shared in person by Pairing, or from afar with a person in People through an offer file the person accepts or declines; changes then travel by a shared folder or by bundles.

**Changes Nudge**:
The notice that people you share with have not received your latest changes yet. The notice that people synced by bundles lack changes, such as "Changes for Bob and Carol". It comes 30 minutes after the first change no bundle for them carried yet, one for everyone waiting, and repeats as the Nudge does until a bundle went to each of them. Opening it sends each person their bundle.
_Avoid_: reminder (that is a different thing), sync reminder

**Manager**:
A person who may do everything in a group of Notes shared with others. A person who may do everything in a Shared Area.

**Member**:
A person in a shared group of Notes who may add Notes and tick things off, but not change everything. A person in a Shared Area who may add and amend Notes, check off Occurrences and Frogs, add and check Lines of any Checklist or Shopping List, and change the state of any Box, but not change Routines, Reminders, Frogs, other people's Notes or the Lines of their Checklists and Shopping Lists.
_Avoid_: guest, viewer

**Sent Item**:
One Note sent as a file to another person who uses the app. A single Note with its Routines or Reminders and their Rings, sent as a file to another Old Brain Fix user outside any Shared Area. It is sent with "Send to a person". The receiver previews and accepts it; the sender may later send an update or a cancellation for it.
_Avoid_: invite, share (Share to an app hands a Note to another app), Pack (a Pack hands copies with nothing linking back), bundle (a bundle is a sync transport)

**Share to an app**:
Handing a copy of a Note to another app, such as a messenger or an email program. Handing a copy of a Note to another app, such as a messenger or mail: its text and its Sections, each under its date, with HTML beside the Markdown of a Formatted text, and its photos and recordings as files. On the phone it gives them to the share sheet; on the desktop "Copy as text" and "Save as Markdown…" put the same on the clipboard or into a file. Copying a Checklist or Shopping List, "Copy text" on the phone and "Copy as text" on the desktop, also puts its Lines after its text as a Markdown task list (#323), `- [ ] Milk` and `- [x] Eggs`, the struck Lines of a Shopping List checked. "Copy" in a table's full screen puts that table alone on the clipboard, as an HTML table beside its Markdown (#324). Nothing comes back from the other app and nothing of it syncs. German: Mit einer App teilen.
_Avoid_: Sent Item and "Send to a person" (they send a Note to another Old Brain Fix user), Pack (a Pack hands copies to another Old Brain Fix user), Shared Area, export

**Pack**:
A file with copies of Notes you picked, which someone else opens with the app and keeps. A file of copies of Notes picked from an Area, a Topic or a Note with "Export as Pack…", handed over through any messenger, which the receiver opens with the app and keeps as their own (#164, ADR 0043). Both see the same tree of what it holds and tick what goes: each Note with what it is (its text, Sections, kind, Routines and Reminders with their Rings, an open Frog), never its Tally entries, ticks, check-offs, Capture Context or history; its photos, recordings, Photo Texts and Transcripts each on its own; and under a Session the Tallies it picks from elsewhere. "Add my Profile" signs it with the sender's Profile; "Claim as mine" unticked leaves each Note a badge saying who it came from, such as "From Ann", until removed. The copies land in new Areas and Topics, never in one there already; nothing links them back, updates or cancels them. German: Paket.
_Avoid_: Sent Item (one Note, encrypted, owned by the sender), Share to an app, Import, bundle (a bundle is a sync transport), export (in the UI the action is "Export as Pack…")

**Profile**:
A person as the app shows them: a name and a picture. A person as the app shows them: a name and a picture, under an id of their own. Each person has one Profile for all of their Devices. German: Profil.
_Avoid_: account, user, avatar (the picture is only part of it)

**AXT key**:
A secret key, kept only on your devices, that marks the files they write so that other apps can check they come from you. The key that signs every AXT file the user's Devices write, one per Profile (obf-1254, ADR 0084), so other apps see the person as one sender whichever Device wrote the file. It is made with the first AXT file, goes only to the user's own Devices and into their Backups, and never to anyone else. German: AXT-Schlüssel.
_Avoid_: Device key (each Device signs its entries with a key of its own), backup key

**Remembered sender**:
Another app you allowed to send you its data without asking each time. An app whose AXT records the user accepted with "Always take from this sender" ticked, when its first file opened or its first connection nearby came (obf-1033, ADR 0085). Its later files are taken on opening, into Unsorted, without asking; only the key that sent a record may update or delete the Note taken from it. Remembered on that Device only. Every record becomes a Note: an Appointment a Note with a Reminder, a Task one with a Reminder or Routine, a Person a Person, any other type a Note described by its fields' icons and names, in Unsorted, but a numeric Measurement linked to a Note an entry of a Tally below that Note (obf-1290); links between records become Relations. German: bekannter Absender.
_Avoid_: trusted app, contact (a Person is a Note), paired Device (Pairing joins the user's own Devices)

**App nearby**:
Another app on the same Wi-Fi or home network that exchanges data with this app after one scans the other's QR code. Another app on the same local network that exchanges AXT records with Old Brain Fix over a live connection after one scans the other's QR code (obf-1033, ADR 0085): "Take from an app nearby" shows the code and takes what comes in as a Remembered sender's file is taken; "Send to an app nearby…" scans the other app's code, or takes its text pasted on the desktop, and sends the chosen Notes as an AXT file would. Nothing goes over the internet; the code is shown only while the screen is open. A Profile card is never taken from an app nearby: two Devices exchange Profile cards only through the exchange of Profiles, which takes nothing else (obf-1332, ADR 0088). German: App in der Nähe.
_Avoid_: LAN sync (sync is between the user's own Devices), relay, Pairing

**Override**:
A name or picture you give another person just for yourself, such as "Mum". A name or picture the user gives another person's Profile for themselves alone, such as "Mum". It stays on the user's own Devices.
_Avoid_: nickname, contact name

**People**:
Everyone your app knows by name and picture. Every Profile the user's Devices know, listed on the Profile page.
_Avoid_: contacts, friends

**Profile card**:
Your own name and picture, sent to someone so that their app knows you. A person's own Profile, signed by their Device. "Send my Profile" sends it with the picture as an AXT file through any messenger; in person, two phones on the same local network exchange theirs, pictures included, after one scans the other's small QR code (obf-1332, ADR 0088). Older `.obfcard` files and cards shown as a QR still open. Opening one adds the person to People, verified only on the phone that scanned the code in person; it never becomes a Note and never shares an Area. German: Profilkarte.
_Avoid_: business card, contact card, invite

**Block**:
Shutting a person out: everything they wrote is deleted from your phones and computers, and nothing new from them is shown. What the user does to a person whose writing they never want to see again: on all of the user's own Devices, everything that person wrote is deleted and nothing more of it is stored, shown or passed on, in any Shared Area and from any Device that relays it, and no Sent Item of theirs is shown; only their check-offs stay, without their name or picture. The person is not told. Blocking a Manager of a Shared Area means leaving that Area. Unblocking fetches their writing again.
_Avoid_: ban, mute, ignore

**Conflict**:
Two versions of the same thing: you changed it on two of your devices before one had received the other's change; you pick which stays. Two versions of the same user-edited field written on different Devices without either having seen the other. The newest shows meanwhile; the user picks which one stays.
_Avoid_: clash, merge conflict

**Pending Changes**:
Changes shown as a preview that only stay if you accept them. Changes the user sees as if they were kept, which are kept only once the user accepts them; declining leaves nothing behind. What the user edits in the meantime wins on Accept. Used for an AI Task, an Area offered from afar and a stranger's Sent Item until "Show". The phone shows none of its sets so: an AI Task's changes there show only to the AI and under the answer that made them until Accept (obf-1288, obf-1418).
_Avoid_: draft, staging, preview (a preview shows without keeping anything)

**AI Task**:
One job you give to an AI, such as fixing typos in your Notes. One job the user hands to an AI model of their choice through the desktop's AI port, such as fixing typos or removing everything about a topic, or what a model changes when asked to in the Ask panel, such as filing what is new, or on the phone's Ask page while May change Notes is picked (obf-1288, obf-1419). Everything it changes is a Pending Change: what the AI port's client changed is reviewed together when the user says it is done and accepted or rejected as a whole, what Ask changed is judged in its chat, under each answer or change by change (obf-1418, ADR 0095). One at a time. Sync goes on meanwhile: its changes stay on this Device until Accept, and the review marks where an edit that came in by sync touches one. On the phone its changes show nowhere, not in the lists, alarms or Autofill, nor in what it syncs or sends, until Accept; the Ask page shows them under the answer that made them.
_Avoid_: agent, assistant, chat, AI mode

**Ask panel**:
Where you ask a question about your Notes on the computer and an AI answers from them. Where the user asks the desktop about their Notes (AI ▸ Ask…): the question goes to a provider the user entered with their own API key, Anthropic or an OpenAI-compatible one such as a local Ollama, whose model searches and reads the Notes through the AI port's tools and answers with links to the Notes it came from; under them, "Also read" lists the other Notes it read in full for the question. Only what the model finds and reads is sent, never what is Hidden from AI. A change the model makes, such as filing what is new, waits under its answer with Accept, Reject and Inspect (obf-1418), while May change Notes is picked over the question field, as at first on a computer; with Read only beside it the model only reads (obf-1346, obf-1419). The questions asked stand as a thread, the oldest first, each with Edit to ask it again (#315); the thread stays on this Device, never synced, through leaving the panel, links followed from it and a restart, until Start over drops it, a Note Hidden from AI since left out of it (obf-1228); New chat keeps it among the earlier chats, at most 50, and Chats opens one of them again, each kept the same way (obf-1232, ADR 0082); an answer can be kept as a Note or added to one, and each answer can also be copied or shared (#316, ADR 0051). The phone's Ask page asks the same way, directly: each Device has its own provider, address, key and model, entered on it and never synced, and the phone's model searches and reads the phone's Notes through tools that only read (ADR 0063), unless May change Notes, picked over the Ask page's question field instead of Read only, the phone's first choice (obf-1346, obf-1419), lets it change Notes, Areas, Topics, Merges, the trash, Importance, Routines and Reminders, Logins and their values and Favourites, each change waiting under its answer until accepted (obf-1288, obf-1418). The model is picked on a badge at the question field, left of it on the desktop and above it on the phone, from those the provider lists, or typed into "Other model…" (obf-1346), and is asked for every later question on this Device until another is picked; an x takes a model off that list on this Device only (obf-1249, ADR 0081). The phone names its provider and what is sent and asks the user's permission before the first question to it. German: Fragen-Ansicht.
_Avoid_: chat, assistant, copilot, AI search

### Privacy

**App Lock**:
An optional lock on the app: reading your Notes needs unlocking, saving a new one never does. An optional lock in front of browsing the app. Capture never needs it.

**Area Lock**:
An optional lock on one group of Notes that stays closed even while the app is open. An optional lock on a single Area that stays closed even while the app is open.

**Masked**:
How a task from Notes you locked shows in alarms: only the words "Private Routine" and the time, never its own text. How an Occurrence from a locked Area appears in alarms and on the Agenda when its Area chooses so: "Private Routine, 08:00", still checkable.

**Hidden from AI**:
A setting on a Note or a group of Notes that keeps every AI you use with the app from reading it. A mark the user sets on an Area or a single Note, on the phone or the desktop, for their own Devices only: for the AI (an AI Task, the Ask panel, the phone's Ask page) the Note, every Note in the Area, and their Amends, Routines, Reminders, Frogs, Lines and tags do not exist, not even as a count. Hidden and shared exclude each other: the mark is not offered in a Shared Area, and a hidden Note or Area is not filed into a Shared Area, merged with a Note of one either way, shared, sent or put into a Pack until the user takes the mark off. The user sees and exports it as ever (ADR 0049). German: Vor KI verborgen.
_Avoid_: private, secret, excluded, locked (an Area Lock is another thing)

**Login**:
A Note that keeps a password with its username and the website it belongs to. A Note that keeps a password (obf-1195): its text is its Name and Description, and its content its addresses (web addresses, domains and apps), its username, its password, its one-time code and its passkeys, synced end to end as every Note. A Plain Note becomes one on the kind badge: its lines starting with "user:", "pass:", "otp:" or "url:" (or "username:", "password:", "login:", "email:", "pw:", "Passwort:" and the like, several on one line after a comma) and its lines that are a web address fill those, the rest stays its Name and Description; back to a Plain Note they are lines of its text again, the password covered in a formatted text. Make a Login… under This Note does the same with the web address, username and password picked among its lines or typed (obf-1287). The password, the one-time code and the passkeys never lie in its text: Search and the AI find a Login by its Name, Description, username and addresses, never by a secret, and Ask only learns whether it holds one; an AI Task may read and set its password and one-time code, each change reviewed (obf-1260). The History shows each change of the password covered until tapped. An export (Copy text, Share to an app, Send to a person, Export as Pack…, Export as AXT file…, Save as Markdown…, the vault) asks once whether the passwords and one-time codes of its Logins go along, No picked at the start: without them a Login goes with its Name, Description, username and addresses (obf-1200); a Backup holds everything. When the first Login is made, the app offers an Area for passwords with an Area Lock and Hidden from AI. An Import of a password manager's CSV export makes a Login of each of its rows. On Android the phone can be the Autofill service (obf-1197): a field of another app or a web page offers one row that holds no Login; it asks for the fingerprint, face or screen lock every time, then offers the Logins whose addresses name that app's package, or the page's domain when a known browser shows it, locked Areas included, and fills the username, password and current one-time code. A password a form of another app or a web page sends goes to Android's save prompt (obf-1263): Save asks for the fingerprint, face or screen lock, then puts it into the Login of that app or page and username, the username of the page before when the sign-in took two, or the only Login there without one, a Login this Device may change first, then the newest; else a new Login in Unsorted named after the page's host or the app; a matching Login this Device may not change keeps its password, and nothing is saved. When it made the first Login, the Area for passwords is offered the next time the app opens. From Android 14 on the phone is also a passkey provider for the browser (obf-1198, ADR 0068): a site's passkey is made into the Login of that site and username, or a new one in Unsorted, and syncs with it; every sign-in and every passkey made asks for the fingerprint, face or screen lock, and only a browser on Google's list of privileged browsers is served. The desktop only shows that a Login has a passkey. German: Zugang.
_Avoid_: password entry, account (an Account keeps Transactions), credential, item

**One-time code**:
A code of six or eight digits that changes every 30 seconds, which some websites ask for after the password. The second factor a Login keeps (obf-1196): a code of 6 or 8 digits that changes every 30 seconds, or as often as its site says, computed from a secret the site gives as a QR code or an "otpauth://" link (TOTP, with SHA1, SHA256 or SHA512). The phone takes it by scanning the QR code or from a pasted link, the desktop from a pasted link or the secret typed; the Login shows the current code with the seconds it still holds, on its detailed card too (obf-1294). A counter-based code (HOTP) is not taken. The secret never goes to the AI or Search, and an export takes it only when the person says so. German: Einmalcode.
_Avoid_: OTP, 2FA code, token, TAN

**Backup**:
A protected copy of everything in the app, saved as a file and opened with a passphrase. An encrypted file holding everything on a Device, opened with a passphrase. One from a folder restores the Device completely, its locks, folders and paired Devices with it (obf-1169); Google's copy leaves those behind.

**Successor**:
The new phone or computer that takes the place of an old one after you restored your backup on it. The Device a Backup was restored on, as the old Device's paired Devices see it: it keeps an identity of its own, and they take it in the old one's place by a statement the old Device's key signed (ADR 0016). German: Nachfolger.
_Avoid_: clone, the same Device

**Recovery Sheet**:
A page to print with a key that opens the backups of your Notes if you no longer know their password. A printable page with the recovery key for the Backups of all of a person's Devices, for a drawer or a password manager. One per Profile.

**Legacy Contact**:
A person you name to open the backup of your Notes after your death. A Device of another person the user names to open their Backups once they are gone. Whenever it meets one of the user's Devices it receives the newest Backup, sealed again for it, and keeps only the newest; it opens it only together with that contact's Legacy Sheet, every lock included. Several can be named, on the phone and the desktop; removing one makes their Sheet open nothing that comes after and tells their Device to delete the copy it holds (ADR 0066). German: Nachlasskontakt.
_Avoid_: heir, emergency contact, trusted contact, Successor (that is the user's own restored Device)

**Legacy Sheet**:
A page to print for the person who inherits your Notes, with a key they need to open them. A printable page for one Legacy Contact with a key of its own, apart from the Recovery Sheet's. Neither the Sheet nor the contact's Device opens anything alone. German: Nachlassblatt.
_Avoid_: Recovery Sheet (it opens the user's own Backups)

**Legacy space**:
What the inheriting person sees after opening your backup: your Notes, kept apart from their own. What a Legacy Contact's Device makes of a copy once its Legacy Sheet opens it, shown as "Legacy of" and the person's name: their Backup restored into a store of its own beside the contact's, with full rights and every lock open. It stays apart from the contact's own Areas; an Area of it taken over becomes a new Area of the contact's own, Logins and files with it, Routines, Reminders and Frogs left behind. Nothing of it syncs, pairs, goes out in the person's name or rings; closing it deletes it, and the copy held opens again (ADR 0066). German: Nachlass.
_Avoid_: estate, archive, inherited Areas, restore (a restore makes the contact's Device the person's)
