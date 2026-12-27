# Release notes 1.3.1

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.3.1" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md) and, for 1.3.0, [OLDER_CHANGES.md](../OLDER_CHANGES.md).

## Summary

Version 1.3.1. Live: 1.2.2 on Google Play and on the App Store; 1.3.0 was tagged but is live on neither. So every text here describes the `## [1.3.0]` section of `OLDER_CHANGES.md` and the `## [1.3.1]` section of the changelog against 1.2.2, 1.3.1's first. From 1.3.1: every attached file has a menu of its own, with Share to an app (obf-1401), Move to another Note… and Make a Note of it (obf-1404), Import… for a contact file (obf-1405) and for a calendar file, whose events become Reminders after a preview (obf-1407), and Read text now for a big file (obf-1403); a shared Note takes its attached files along (obf-1402); a Mail's PDF of up to ten pages is read on the phone (obf-1400); every field that hides what is typed has an eye (obf-1398); the Mailbox page shows the mail server's own answer (obf-1399); fixed, the PDF viewer's zoom (obf-1406), the Ask messages that named a Settings page that is gone (obf-1397) and the last line break of a Mail's text file (obf-1408). From 1.3.0, as its record wrote it: Mails as Notes, the place widget, the Ask widget, longer Snooze, Exchange in person, Running with Pause and Resume, the Date format, Pause… for a Routine, bank accounts and payment cards, First day of the week, the Check field's grid, the search filters, the Shopping List changes, merging into lists, the Section's ⋮, Relations and Ask's change tools. Taken out against the 1.3.0 record, because 1.2.2 is live and has them: the Agenda's "+" and folding days, the empty room under the bars, the compact Login card's one-time code, the contacts import's numbers and addresses, and Join's choice of picture. Left out of every store text: the desktop's Save as… and Save as Markdown, and the desktop's API key eye. Left out of the App Store texts, as in 1.3.0: Android filling payment cards and the background fetch of Mail. Listing: the blocks are the text in `fastlane/metadata/`, which 1.3.0 rewrote and which goes live with this release; the edits of 1.3.0 are kept below as they are still the difference to the live text. For 1.3.1 the user was asked whether the listing should name the file menu and the import of contact and calendar files; the answer is recorded under Edits. To stay within the limits, these lines of the 1.3.0 record were taken out of the App Store's What's New: the model and Changes badges on the Ask page, the Lazy and Depression choices by name, Profiles with pictures and as AXT files, where a sync runs and Abort, the bank statement's columns, Select Lines and Manual, Relations and the Met Tally, Ask's new change tools and its reading before a change. The tester notes lost the 1.3.0 steps for Snooze, the Date format, the Ask badges, one-tap badges, search, Shopping Lists, Sections, Related, sync, Another one, First day of the week and the Check grid. Frames: all twelve sets were drawn anew at 1.3.1 and compared with the ones on disk; none changed, as no screen on a store frame shows an attached file's row or a field with an eye. Frame 4 on every store and the App Store's frame 5 are those drawn for 1.3.0, which the consoles do not have yet. After the release the Play notes and the App Store's What's New were written anew for someone who never saw the app's settings and tested on such readers (obf-1412): they say what a person can now do and leave out control and menu names; every other block is unchanged. Taken out of the App Store's What's New on the way, as no reader could tell what changed for them: the last line break of a Mail's text file, the new pick in the Agenda, deleting a Section, and the search filters for Kind, Topic and tag by name.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 1.2.2
live_appstore: 1.2.2
head: 1.3.1
sections: 1.3.0, 1.3.1
frames: drawn anew for 1.3.1 and compared, none changed; all reused (4 on every store and App Store 5 are still those drawn for 1.3.0, not yet in the consoles)
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• Hand one attached file to another app.
• Move an attached file to another Note.
• Contacts and events from files become people and Reminders in the app.
• Emails you forward become Notes.
• Open a Note from the home screen.
• Pause a repeating Reminder while you are away.
• Keep bank accounts and payment cards.
Changed
• Show a password as you type.
• On request the phone pulls text out of big files for search.
Fixed
• Zoom into a PDF with two fingers.
• Email errors say what is wrong.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Angehängte Datei an andere App geben.
• Anhänge in andere Notizen verschieben.
• Kontakte und Termine aus Dateien werden Personen und Erinnerungen.
• Weitergeleitete E-Mails werden Notizen.
• Vom Startbildschirm eine Notiz öffnen.
• Wiederkehrende Erinnerungen pausieren.
• Bankkonten und Karten speichern.
Geändert
• Passwort beim Tippen anzeigen.
• Auf Wunsch holt das Handy Text aus großen Dateien für die Suche.
Behoben
• PDFs mit zwei Fingern vergrößern.
• E-Mail-Fehler nennen den Grund.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
You can do more with the files attached to a Note. Hand a single file to another app, move it to another Note, or give it a Note of its own. A Note you share takes its attached files along.

A contact file attached to a Note, such as one that came by email, can become Persons, the people you keep in the app: the app tells you how many contacts the file holds and asks once. A calendar file, such as an invitation, can become Reminders: you see its events before anything is added.

The phone now reads the text inside a PDF of up to ten pages that arrives by email, so the search finds it. For a bigger attached file you can ask the phone to read the text, without a computer.

Wherever you type a password or a PIN, you can show what you typed. And when the app cannot collect your emails, it shows what your email provider answered, so you see what is missing.

Emails can become Notes. Forward an email to an address that is only for the app, and it arrives as a Note in an Area called Mail. You set the address up once; the app collects new emails each time you open it.

You can put a button on the phone's home screen that opens an Area or a Note with one tap. Another one opens Ask, the page where you put questions to your Notes.

Snooze can wait longer: up to 8 hours, for something you put off until later in the day.

Going away? Pause a Routine, something you do again and again such as taking pills, until a day you pick: it does not ring, and nothing counts as missed.

Swapping contact details in person is simpler: one page shows your QR code above the camera, and as soon as one of you scans the other's code, the swap begins.

Your phones and computers that share your Notes now sync about once a minute while the app is open. You can watch each sync and pause it.

A Person can hold a bank account with its IBAN, BIC and holder. You can also keep a payment card; its number and security code stay covered until you ask to see them.

You choose how dates are written and which day starts the week. Something you tick off every day, such as taking a pill, shows its last three weeks as a grid of days.

Search is finer: put - before an Area to leave it out, like -area:Work, or + to show only that Area.

Shopping Lists: a new line is gone once you check it off, unless you set it to come back. You can add a whole Note or another list to a Shopping List; its lines become lines of that list, and you can undo it.

Fixed: you can zoom into a PDF with two fingers and with a double-tap. When the AI that answers questions about your Notes is not set up yet, the hint leads to the page where you set it up. Any phone reads your QR code, however long your name is. Closing the app no longer waits for your other phones and computers when they cannot be reached.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Mit den Dateien an einer Notiz geht jetzt mehr. Gib eine einzelne Datei an eine andere App, verschiebe sie in eine andere Notiz oder mach eine eigene Notiz daraus. Eine Notiz, die du teilst, nimmt ihre angehängten Dateien mit.

Aus einer Kontaktdatei an einer Notiz, etwa aus einer E-Mail, werden Personen, also die Leute, die du in der App speicherst: Die App sagt, wie viele Kontakte die Datei enthält, und fragt einmal. Aus einer Kalenderdatei, etwa einer Einladung, werden Erinnerungen: Du siehst ihre Termine, bevor etwas dazukommt.

Das Handy liest jetzt den Text in einem PDF mit bis zu zehn Seiten, das per E-Mail kommt, sodass die Suche ihn findet. Bei einer größeren angehängten Datei kannst du das Handy bitten, den Text zu lesen, ganz ohne Computer.

Überall, wo du ein Passwort oder eine PIN eingibst, kannst du dir die Eingabe zeigen lassen. Und kann die App deine E-Mails nicht abholen, zeigt sie, was dein E-Mail-Anbieter geantwortet hat, damit du siehst, was fehlt.

Aus E-Mails werden Notizen. Leite eine E-Mail an eine Adresse weiter, die nur für die App da ist, und sie kommt als Notiz in einem Bereich namens „Mail“ an. Die Adresse richtest du einmal ein; die App holt neue E-Mails bei jedem Öffnen ab.

Auf den Startbildschirm des Handys kannst du einen Knopf legen, der einen Bereich oder eine Notiz mit einem Tipp öffnet. Ein weiterer öffnet Fragen, die Seite, auf der du deinen Notizen Fragen stellst.

Später kann länger warten: bis zu 8 Stunden, für etwas, das du auf später am Tag verschiebst.

Du bist weg? Pausiere eine Routine, also etwas, das du immer wieder tust, etwa Tabletten nehmen, bis zu einem Tag deiner Wahl: Sie klingelt nicht, und nichts zählt als verpasst.

Kontaktdaten persönlich auszutauschen ist einfacher: Eine Seite zeigt deinen QR-Code über der Kamera, und sobald einer von euch den Code des anderen scannt, beginnt der Austausch.

Deine Handys und Computer, die deine Notizen teilen, gleichen sich jetzt etwa einmal pro Minute ab, solange die App offen ist. Du kannst jeden Abgleich sehen und anhalten.

Eine Person kann ein Bankkonto mit IBAN, BIC und Kontoinhaber haben. Auch eine Zahlungskarte kannst du ablegen; Kartennummer und die Prüfnummer von der Rückseite bleiben verdeckt, bis du sie sehen willst.

Du wählst, wie ein Datum geschrieben wird und mit welchem Tag die Woche beginnt. Etwas, das du täglich abhakst, etwa eine Tablette, zeigt seine letzten drei Wochen als Raster aus Tagen.

Die Suche ist genauer: Setze - vor einen Bereich, um ihn auszulassen, etwa -bereich:Arbeit, oder +, um nur diesen Bereich zu zeigen.

Einkaufslisten: Eine neue Zeile verschwindet, sobald du sie abhakst, wenn du nicht einstellst, dass sie wiederkommt. Eine Notiz oder eine andere Liste lässt sich in eine Einkaufsliste übernehmen; ihre Zeilen werden Zeilen dieser Liste, und du kannst es rückgängig machen.

Behoben: Ein PDF vergrößerst du mit zwei Fingern und mit einem Doppeltipp. Ist die KI für Fragen zu deinen Notizen noch nicht eingerichtet, führt der Hinweis zu der Seite, auf der du sie einrichtest. Jedes Handy liest deinen QR-Code, wie lang dein Name auch ist. Das Schließen der App wartet nicht mehr auf deine anderen Handys und Computer, wenn sie nicht erreichbar sind.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Attached file: open a Note with a file, tap ⋮ on the file's row: Share to an app hands that file to another app. Move to another Note… and pick a Note: the file is there, and gone here. Make a Note of it: a new Note in the same Area holds the file.
• A Mail's files: forward a Mail with a PDF and with an invitation to the Mailbox, tap Fetch now. The PDF's text shows in the Note after a while if it has up to ten pages. On the invitation's row, ⋮, Import…: the preview lists the events; Import makes a Reminder for each.
• Contact file: attach a .vcf file to a Note, ⋮, Import…: it asks with the number of contacts, then each is a Person.
• Big file: attach a PDF of more than ten pages. Its row says the text follows from the computer; ⋮, Read text now reads it on the phone.
• Share a Note with a file by Share to an app: the file goes along.
• PDF: open a PDF and pinch to zoom, pan, double-tap to zoom in and back; swipe turns the page only when not zoomed.
• Eye: the Mailbox password, the Backup passphrase and the lock PIN each have an eye that shows what is typed.
• Mailbox with a wrong password: the page shows the mail server's own answer.
• Mail: on the Dashboard, Imports, Mail, set up the Mailbox with a real IMAP or POP3 mailbox and an app password. Forward a Mail to it and tap Fetch now: it comes in as a Note in the Area Mail. Over POP3, or IMAP with After fetching set to Delete, the Mail is gone from the mailbox afterwards. The Area Mail's menu opens Mailbox… again.
• Home screen widget: add it, pick an Area, a Topic or a Note; a tap opens it. Put one on a locked Area: it shows only "Locked".
• Ask widget: add it (Android), or pick Ask in the Capture widget or add the Ask control (iPhone); a tap opens Ask. On Android the 3×1 capture bar shows voice, text, photo and Ask.
• Profiles: on two phones on one network, open Exchange in person from the Profile on one and from a Person's page on the other; scan either QR. Both get the other's Profile with its picture.
• Running: start the speech model download, tap Pause on Running, then Resume: it goes on where it stopped. The ring at the bar's right end turns meanwhile; a tap opens Running.
• Ask with Changes on: "Make a Login of my Wifi at home Note." Ask reads the Note first, then drafts the change for review.
• Routine: open a repeating Routine, tap Pause…, pick a day: it leaves the Agenda and rings no alarm until then; Unpause brings it back. All Routines shows "Back on …".
• Bank account: open a Person, tap Add bank account…, enter an IBAN: search finds it. Open the Account and switch Mine on: it shows on Finances; off, it leaves. With Transactions imported, the field under Transactions searches them, and the search finds the Account by a payee.
• Card: Finances, Add card…: the number shows masked, the eye shows it, the copy buttons copy. On Android, turn on Passwords and passkeys in the Settings and open a payment form in a browser: the card is offered to fill in.
Known
• A calendar event's time given for a named time zone is taken as written, not converted; the preview says so.
• A repeating event with single dates left out is not imported; the preview says why.
• The iPhone has no background fetch of Mail: it fetches when the app opens and by Fetch now.
• On Android the background fetch runs on Wi-Fi only, unless a sync folder is set.
• A Mail over 25 MB stays in the mailbox.
• At most 50 Mails come in per fetch.
```

## Play: listing

The text in `fastlane/metadata/android/`, verbatim. Changed only through an accepted edit below.

<!-- block id=play_title limit=30 lang=en title="Title" where="Main store listing" -->
```
Old Brain Fix
```

<!-- block id=play_short_en limit=80 lang=en title="Short description, en-US" where="Main store listing" -->
```
Notes, reminders and routines with exact alarms. No account, no server.
```

<!-- block id=play_short_de limit=80 lang=de title="Kurzbeschreibung, de-DE" where="Main store listing" -->
```
Notizen, Erinnerungen und Routinen mit exakten Alarmen. Ohne Konto, ohne Server.
```

<!-- block id=play_full_en limit=4000 lang=en title="Full description, en-US" where="Main store listing · b i u br count" -->
```
Old Brain Fix: notes, reminders and routines for Android, iPhone, Linux, Windows and macOS. Your data, the same everywhere. No account. Everything stays on your devices.

<b>Capture</b>
• Text, photo and voice Notes, kept in seconds
• Always at hand: from the Dashboard, widgets, Quick Settings tiles, app shortcuts or a hardware button
• Can be added as a printer, to free data from apps that will not share it
• Mail as Notes: set up an email account just for the app, enter it in the app and forward important mail to it. The app fetches it and turns each mail into a Note.
• Stores meta information with each Note: date, source, place and connected Bluetooth devices
• Speech to text on the device: downloads the Whisper speech model from a trusted source onto your device. Your audio stays on the device.
• Text in photos is recognised automatically with RustO
• All text is searchable
• Supports many file formats for text recognition

<b>Organising</b>
• Everything lands in Unsorted first and speaks up at intervals until it is filed. Nothing gets forgotten.
• Sort your Notes into Areas and Topics. Mark them with tags.
• Notes can be edited, merged, deleted and moved
• A Note can be more: a Checklist, a Shopping List whose items come back by themselves after a while, a Tally for counting, with charts, a Person with contact details, or an Account as a household book
• Sessions for training: each time, the app picks a few exercises from your list
• Format text as in a document: headings, lists, tables, boxes to tick and links that open other Notes
• A home-screen widget opens an Area, a Topic or a Note with one tap

<b>Routines and Reminders</b>
• Reminders for once, Routines for everything that comes back: daily, weekly or several times a day. With a heads-up beforehand if you like.
• Alarms to the minute, also on the lock screen and after a restart
• Persistent: an alarm comes back every 10 minutes until you tap Done or Snooze; optionally as a full-screen alarm with sound
• The Agenda shows what is due today, what you missed and what is still unsorted. It is also a widget.
• Each Routine shows how often you did it and how long your streak runs
• Put Routines and Reminders into your calendar, or export them as an ICS file

<b>Sync and sharing</b>
• Phone and computer sync directly over your own Wi-Fi, encrypted and without a cloud. You pair them once by QR code.
• Or end-to-end encrypted through a folder such as Syncthing or Nextcloud, or as a file sent with any app
• Share a single Area, such as "Family", with another person. All other Areas stay private.
• Your Profile: your name and picture on what you share
• Send someone a Note with its Reminders. They decide whether to accept it.
• Hand on copies of Notes or whole Areas as a Pack; AXT files, an open format, for other apps

<b>Privacy and security</b>
• No account, no server, no analytics, no advertising
• Online only for sync, the speech model, your mailbox and Ask, questions to an AI; your question and the Notes it reads go to the provider you enter
• App Lock (PIN, fingerprint) and Area Locks; capture and alarms still work
• Logins: the app keeps passwords, one-time codes and, from Android 14, passkeys, and fills them in apps and the browser.
• Encrypted Backups into a folder of your choice, weekly if you like, with a Recovery Sheet to print for emergencies. Android's backup to Google can store only the encrypted file.
• Legacy Contacts: people you trust open your Backups with their printed Legacy Sheet, should something happen to you
• Free and open source (Apache-2.0 or MIT): anyone can check what the app does

<b>Other</b>
• English and German; light and dark theme; text in three sizes
```

<!-- block id=play_full_de limit=4000 lang=de title="Vollständige Beschreibung, de-DE" where="Main store listing · b i u br count" -->
```
Old Brain Fix: Notizen, Erinnerungen und Routinen für Android, iPhone, Linux, Windows und macOS. Deine Daten überall gleich. Ohne Konto. Alles bleibt auf deinen Geräten.

<b>Erfassen</b>
• Text-, Foto- und Sprachnotizen, in Sekunden festgehalten
• Schnell zur Hand: über die Startseite, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste
• Kann als Drucker registriert werden, um Daten aus Apps zu befreien, die nichts teilen wollen
• Mails als Notizen: Lege ein E-Mail-Konto nur für die App an, trage es in der App ein und leite wichtige Mails dorthin weiter. Die App holt sie ab und macht aus jeder Mail eine Notiz.
• Speichert Metainformationen zur Notiz: Datum, Quelle, Ort und verbundene Bluetooth-Geräte
• Sprache zu Text auf dem Gerät: Lädt das Whisper-Sprachmodell aus einer verlässlichen Quelle auf dein Gerät. Dein Audio bleibt auf dem Gerät.
• Text aus Fotos wird mit RustO automatisch erkannt
• Alle Texte sind durchsuchbar
• Unterstützt viele Dateiformate für die Texterkennung

<b>Ordnen</b>
• Alles landet zuerst in „Unsortiert“ und meldet sich regelmäßig, bis es eingeordnet ist. Nichts wird vergessen.
• Sortiere deine Notizen in Bereiche und Themen. Markiere sie mit #Wörtern.
• Notizen lassen sich bearbeiten, zusammenführen, löschen und verschieben
• Eine Notiz kann mehr sein: Checkliste, Einkaufsliste mit wiederkehrenden Einträgen, Strichliste zum Zählen mit Diagrammen, Person mit Kontaktdaten oder Konto als Haushaltsbuch
• Einheiten fürs Training: Jedes Mal wählt die App ein paar Übungen aus deiner Liste aus
• Formatiere wie in einem Dokument: Überschriften, Listen, Tabellen, Kästchen zum Abhaken und Links auf andere Notizen
• Ein Widget auf dem Startbildschirm öffnet einen Bereich, ein Thema oder eine Notiz mit einem Tipp

<b>Routinen und Erinnerungen</b>
• Erinnerungen für einmal, Routinen für alles, was wiederkehrt: täglich, wöchentlich oder mehrmals am Tag. Auf Wunsch mit einer Vorwarnung.
• Minutengenaue Alarme, auch auf dem Sperrbildschirm und nach einem Neustart
• Hartnäckig: Ein Alarm kommt alle 10 Minuten wieder, bis du Erledigt oder Später tippst; auf Wunsch als Vollbild-Alarm mit Ton
• Die Agenda zeigt, was heute ansteht, was du verpasst hast und was noch unsortiert ist, auch als Widget
• Jede Routine zeigt, wie oft du sie geschafft hast und wie lange deine Serie läuft
• Routinen und Erinnerungen in deinen Kalender oder als ICS-Datei

<b>Abgleich und Teilen</b>
• Telefon und Computer gleichen sich direkt im eigenen WLAN ab, verschlüsselt und ohne Cloud. Gekoppelt wird einmal per QR-Code.
• Oder Ende-zu-Ende-verschlüsselt über einen Ordner wie Syncthing oder Nextcloud, oder als Datei über jede App
• Teile einen einzelnen Bereich, etwa „Familie“, mit einer anderen Person. Alle anderen Bereiche bleiben privat.
• Dein Profil: Name und Bild an dem, was du teilst
• Schick einer Person eine Notiz samt ihren Erinnerungen. Sie entscheidet, ob sie sie annimmt.
• Kopien von Notizen oder ganzen Bereichen als Paket weitergeben; AXT-Dateien, ein offenes Format, für andere Apps

<b>Datenschutz und Sicherheit</b>
• Kein Konto, kein Server, keine Analyse, keine Werbung
• Online nur für Abgleich, Sprachmodell, dein Mail-Postfach und Fragen an eine KI; dabei gehen Frage und gelesene Notizen an den Anbieter, den du einträgst
• App-Sperre (PIN, Fingerabdruck) und Bereichssperren; Notieren und Alarme gehen trotzdem
• Zugänge: Passwörter, Einmalcodes und ab Android 14 Passkeys, mit Autofill in Apps und Browser
• Verschlüsselte Sicherungen in einen Ordner deiner Wahl, auf Wunsch wöchentlich, mit Wiederherstellungsblatt zum Ausdrucken; bei Google auf Wunsch nur die verschlüsselte Datei
• Nachlasskontakte öffnen deine Sicherungen mit ihrem gedruckten Nachlassblatt, falls dir etwas zustößt
• Kostenlos und quelloffen (Apache-2.0 oder MIT): Jeder kann nachprüfen, was die App tut

<b>Sonstiges</b>
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen
```

<!-- block id=play_privacy_url limit=255 lang=en title="Privacy policy URL" where="Policy and programs · App content · Privacy policy" -->
```
https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
```

## App Store: listing

The text in `fastlane/metadata/ios/`, verbatim; the submitting dispatch's `fastlane deliver` uploads the files. Changed only through an accepted edit below.

<!-- block id=appstore_name limit=30 lang=en title="Name" where="App information" -->
```
Old Brain Fix
```

<!-- block id=appstore_subtitle_en limit=30 lang=en title="Subtitle, English" where="App information" -->
```
Notes, reminders and routines
```

<!-- block id=appstore_subtitle_de limit=30 lang=de title="Untertitel, Deutsch" where="App information" -->
```
Notizen und Erinnerungen
```

<!-- block id=appstore_promo_en limit=170 lang=en title="Promotional text, English" where="Changeable without a build" -->
```
Text, photo and voice Notes, with Routines and Reminders that come back until they are Done. No account and no server: the data stays on your own Devices.
```

<!-- block id=appstore_promo_de limit=170 lang=de title="Werbetext, Deutsch" where="Changeable without a build" -->
```
Text-, Foto- und Sprachnotizen mit Routinen und Erinnerungen, die wiederkommen, bis sie erledigt sind. Ohne Konto, ohne Server: Die Daten bleiben auf deinen Geräten.
```

<!-- block id=appstore_keywords_en limit=100 lang=en title="Keywords, English" where="Comma separated, no spaces" -->
```
notes,reminder,routine,alarm,habit,checklist,shopping list,voice note,transcribe,offline,sync,todo
```

<!-- block id=appstore_keywords_de limit=100 lang=de title="Schlüsselwörter, Deutsch" where="Comma separated, no spaces" -->
```
notizen,erinnerung,routine,alarm,wecker,gewohnheit,checkliste,einkaufsliste,sprachnotiz,offline,todo
```

<!-- block id=appstore_desc_en limit=4000 lang=en title="Description, English" where="Plain text" -->
```
Old Brain Fix: notes, reminders and routines for iPhone, iPad, Linux, Windows and macOS. Your data, the same everywhere. No account. Everything stays on your devices.

Capture
• Text, photo and voice Notes, kept in seconds
• Always at hand: from the Dashboard, the Capture widget on the home screen and the lock screen, or the Control Center controls
• Text, links and pictures shared from other apps open in Capture the next time the app opens
• Mail as Notes: set up an email account just for the app, enter it in the app and forward important mail to it. When you open the app, it fetches the mail and turns each one into a Note.
• Stores meta information with each Note: date, source, place and the car or headphones the sound plays through
• Speech to text on the device: downloads the Whisper speech model from a trusted source onto your device. Your audio stays on the device.
• Text in photos is recognised automatically with RustO
• All text is searchable
• Supports many file formats for text recognition

Organising
• Everything lands in Unsorted first and speaks up at intervals until it is filed. Nothing gets forgotten.
• Sort your Notes into Areas and Topics. Mark them with tags.
• Notes can be edited, merged, deleted and moved
• A Note can be more: a Checklist, a Shopping List whose items come back by themselves after a while, a Tally for counting, a Person with contact details, or an Account as a household book
• Sessions for training: each time, the app picks a few exercises from your list
• Format text as in a document: headings, lists, tables, boxes to tick and links that open other Notes
• A home-screen widget opens an Area, a Topic or a Note with one tap

Routines and Reminders
• Reminders for once, Routines for everything that comes back: daily, weekly or several times a day. With a heads-up beforehand if you like.
• They come as time-sensitive notifications with Done and Snooze
• Persistent: a reminder comes back every 10 minutes until you tap Done or Snooze; optionally as an iPhone alarm, through silent mode
• The Agenda shows what is due today, what you missed and what is still unsorted. As a widget, you tick things off there without opening the app.
• Each Routine shows how often you did it and how long your streak runs
• The Agenda can show the appointments of your calendars. Put Routines and Reminders into a calendar, or export them as an ICS file.

Sync and sharing
• Your Devices sync directly over your own Wi-Fi while the app is open, encrypted and without a cloud. You pair them once by QR code.
• Or end-to-end encrypted through a folder in iCloud Drive or Möbius Sync, or as a file sent with any app
• Share a single Area, such as "Family", with another person. All other Areas stay private.
• Send someone a Note with its Reminders. They decide whether to accept it.
• Hand on copies of Notes or whole Areas as a Pack; AXT files, an open format, for other apps

Privacy and security
• No account, no server, no analytics, no advertising
• Online only for sync, the speech model, your mailbox and Ask, questions to an AI; your question and the Notes it reads go to the provider you enter
• App Lock (PIN, Face ID, Touch ID) and Area Locks; capture and alarms still work
• Logins: the app keeps passwords and one-time codes and takes in the password exports of other apps.
• Encrypted Backups into a folder of your choice, weekly if you like, with a Recovery Sheet to print for emergencies. The iPhone's own backup leaves the app's data out.
• Legacy Contacts: people you trust open your Backups with their printed Legacy Sheet, should something happen to you
• Free and open source (Apache-2.0 or MIT): anyone can check what the app does

Other
• English and German; light and dark theme; text in three sizes; iOS 26 or newer
```

<!-- block id=appstore_desc_de limit=4000 lang=de title="Beschreibung, Deutsch" where="Plain text" -->
```
Old Brain Fix: Notizen, Erinnerungen und Routinen für iPhone, iPad, Linux, Windows und macOS. Deine Daten überall gleich. Ohne Konto. Alles bleibt auf deinen Geräten.

Erfassen
• Text-, Foto- und Sprachnotizen, in Sekunden festgehalten
• Schnell zur Hand: Startseite, Widget „Erfassen“ auf Start- und Sperrbildschirm, Kontrollzentrum
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten App-Start im Erfassen
• Mails als Notizen: Lege ein E-Mail-Konto nur für die App an, trage es in der App ein und leite wichtige Mails dorthin weiter. Beim Öffnen holt die App sie ab und macht aus jeder Mail eine Notiz.
• Speichert Metainformationen zur Notiz: Datum, Quelle, Ort und das Auto oder die Kopfhörer, über die der Ton läuft
• Sprache zu Text auf dem Gerät: Lädt das Whisper-Sprachmodell aus einer verlässlichen Quelle auf dein Gerät. Dein Audio bleibt auf dem Gerät.
• Text aus Fotos wird mit RustO automatisch erkannt
• Alle Texte sind durchsuchbar
• Unterstützt viele Dateiformate für die Texterkennung

Ordnen
• Alles landet zuerst in „Unsortiert“ und meldet sich regelmäßig, bis es eingeordnet ist. Nichts wird vergessen.
• Sortiere deine Notizen in Bereiche und Themen. Markiere sie mit #Wörtern.
• Notizen lassen sich bearbeiten, zusammenführen, löschen und verschieben
• Eine Notiz kann mehr sein: Checkliste, Einkaufsliste mit wiederkehrenden Einträgen, Strichliste zum Zählen, Person mit Kontaktdaten oder Konto als Haushaltsbuch
• Einheiten fürs Training: Jedes Mal wählt die App ein paar Übungen aus deiner Liste aus
• Formatiere wie in einem Dokument: Überschriften, Listen, Tabellen, Kästchen zum Abhaken und Links auf andere Notizen
• Ein Widget auf dem Startbildschirm öffnet einen Bereich, ein Thema oder eine Notiz mit einem Tipp

Routinen und Erinnerungen
• Erinnerungen für einmal, Routinen für alles, was wiederkehrt: täglich, wöchentlich oder mehrmals am Tag. Auf Wunsch mit einer Vorwarnung.
• Sie kommen als zeitkritische Benachrichtigungen mit Erledigt und Später
• Hartnäckig: Eine Erinnerung kommt alle 10 Minuten wieder, bis du Erledigt oder Später tippst; auf Wunsch als iPhone-Alarm, auch im Stummmodus
• Die Agenda zeigt, was heute ansteht, was du verpasst hast und was noch unsortiert ist. Als Widget hakst du dort ab, ohne die App zu öffnen.
• Jede Routine zeigt, wie oft du sie geschafft hast und wie lange deine Serie läuft
• Termine deiner Kalender in der Agenda; Routinen und Erinnerungen in einen Kalender oder als ICS-Datei

Abgleich und Teilen
• Deine Geräte gleichen sich direkt im eigenen WLAN ab, solange die App offen ist, verschlüsselt und ohne Cloud. Gekoppelt wird einmal per QR-Code.
• Oder Ende-zu-Ende-verschlüsselt über einen Ordner in iCloud Drive oder Möbius Sync, oder als Datei über jede App
• Teile einen einzelnen Bereich, etwa „Familie“, mit einer anderen Person. Alle anderen Bereiche bleiben privat.
• Schick einer Person eine Notiz samt ihren Erinnerungen. Sie entscheidet, ob sie sie annimmt.
• Kopien von Notizen oder ganzen Bereichen als Paket weitergeben; AXT-Dateien, ein offenes Format, für andere Apps

Datenschutz und Sicherheit
• Kein Konto, kein Server, keine Analyse, keine Werbung
• Online nur für Abgleich, Sprachmodell, dein Mail-Postfach und Fragen an eine KI; dabei gehen Frage und gelesene Notizen an den Anbieter, den du einträgst
• App-Sperre (PIN, Face ID, Touch ID) und Bereichssperren; Notieren und Alarme gehen trotzdem
• Zugänge: Passwörter und Einmalcodes, auch aus Passwort-Exporten anderer Apps
• Verschlüsselte Sicherungen in einen Ordner deiner Wahl, auf Wunsch wöchentlich, mit Wiederherstellungsblatt zum Ausdrucken; die iPhone-Datensicherung lässt die Daten der App aus
• Nachlasskontakte öffnen deine Sicherungen mit ihrem gedruckten Nachlassblatt, falls dir etwas zustößt
• Kostenlos und quelloffen (Apache-2.0 oder MIT): Jeder kann nachprüfen, was die App tut

Sonstiges
• Deutsch und Englisch; helles und dunkles Design; Text in drei Größen; ab iOS 26
```

<!-- block id=appstore_privacy_url_en limit=255 lang=en title="Privacy Policy URL, English" where="App Privacy · per localization" -->
```
https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
```

<!-- block id=appstore_privacy_url_de limit=255 lang=de title="Datenschutz-URL, Deutsch" where="App Privacy · German localization" -->
```
https://paxel.github.io/oldbrainfix/de/reference/privacy-policy.html
```

## Edits

The user first took only the privacy line (the Mailbox, obf-1323, made it untrue) and rejected the Mail and place widget (obf-1329) bullets, which did not fit within 4000. The user then asked for the descriptions as short keyword bullets instead of sentences, for readers who skim. All four descriptions are rewritten that way, every live fact kept, with the corrected privacy line and the Mail and widget bullets, which now fit. The user then adapted the German Play text (all platforms in the opening, the printer and mail as reasons, the audio staying on the device); the English Play text is translated from it. The App Store texts follow the same wording, adapted for the iPhone: no Android, no printer, no Quick Settings, no hardware button, the iPhone's own capture, alarm and sync facts kept. Then every bullet not of the user's own was rewritten for a reader who has never seen the app: what each thing is and why one would want it, the Mail bullet saying to set up an email account just for the app and forward mail to it. Before is the live text; after is the block above. Asked whether the Play listing should name payment cards, which Android now fills into payment forms (obf-1379), the user answered that there is no edit: the descriptions are within a few characters of 4000 and the cards are named in the release notes. For 1.3.1, asked whether the listings should name the menu of an attached file (obf-1401, obf-1404) and the import of contact and calendar files (obf-1405, obf-1407), the user answered that there is no edit: no line became untrue, and the features are named in the release notes.

<!-- edit block=play_full_en status=accepted -->
Changelog 1.3.0, Added: Mails forwarded to a mailbox of your own come in as Notes (obf-1323); a home screen widget opens an Area, Topic or Note (obf-1329). The user asked for keyword bullets instead of sentences.
```
Old Brain Fix is a note and reminder app for Android. A desktop app for Linux, Windows and macOS uses the same data. All data is stored on the user's own devices.

<b>Capture</b>
• Text, photo and voice Notes, opened from the Dashboard, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows one.
• Content shared from other apps is saved as a Note.
• Print to Old Brain Fix from any app; the page comes in as a PDF.
• Each Note records the time of capture. Optional: the location (as a Named Place such as "Home"), the current calendar event and the connected Bluetooth device.
• Voice Notes are transcribed on the device with Whisper (English and German). The speech model (148 MB) is downloaded once, on request.
• Text in photos and screenshots is recognised on the device with RustO.
• Transcripts and recognised text are included in search.
• Any file can be attached to a Note; a PDF opens full screen, and its text is searched.

<b>Organising</b>
• New Notes are kept in Unsorted. A notification (Nudge) reports Unsorted Notes at a set interval; Quiet Hours suppress it at night.
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health.
• Notes can be edited, amended and merged. Deleted items stay in the trash for 30 days.
• A Note can become a Checklist, a Shopping List whose items come back after a set time, a Tally with charts, a Session, a Person or an Account. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.

<b>Routines and Reminders</b>
• Any Note can have Reminders (one time) and Routines (repeating by a recurrence rule, several times a day if needed). Heads-ups can warn ahead of time.
• Alarms ring at the exact minute, also on the lock screen, and survive a restart. This requires the "Alarms & reminders" permission.
• An alarm that is neither marked Done nor snoozed rings again at a set interval (Re-nag, default 10 minutes). Optionally, after a set number of repeats it is shown as a full-screen alarm with sound.
• The Agenda lists today's Routines and Reminders, missed ones and the number of Unsorted Notes. It is also a home-screen widget.
• Each Routine has a history with streak and adherence.
• Routines and Reminders can be written to a device calendar or exported as an ICS file.

<b>Sync and sharing</b>
• Phone and desktop sync directly over the local network (TLS, paired by QR code or typed code), through a shared folder such as Syncthing or Nextcloud (end-to-end encrypted), or through an encrypted file sent with any app.
• A single Area can be shared with another person. Other Areas are not shared.
• Your Profile unites all of your Devices. Your name, a unique code and an optional picture show on the Notes you share with others.
• A Note can be sent to another person as a file, with its Routines and Reminders, to accept or decline.
• Notes, Topics or whole Areas go to people as a Pack of copies, and to other apps as AXT files.

<b>Privacy and security</b>
• No account, no server, no analytics, no advertising.
• The app uses the network only for sync, the speech model, your mailbox and Ask: your question and the Notes the AI model reads go to your provider.
• Optional App Lock (PIN, fingerprint) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill and save them in apps and the browser (Autofill).
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. Optionally, Android's backup to Google stores the encrypted Backup file and nothing else.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.

<b>Other</b>
• English and German. Light and dark theme. Text in three sizes.
• Free and open source, licensed under Apache-2.0 or MIT.
```
```
The whole block above, in keyword bullets.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.3.0, Added: Mails forwarded to a mailbox of your own come in as Notes (obf-1323); a home screen widget opens an Area, Topic or Note (obf-1329). The user asked for keyword bullets instead of sentences.
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für Android. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Alle Daten liegen auf den eigenen Geräten.

<b>Erfassen</b>
• Text-, Foto- und Sprachnotizen, geöffnet über die Startseite, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste, wo möglich.
• Aus anderen Apps Geteiltes wird als Notiz gespeichert.
• Aus jeder App an Old Brain Fix drucken; die Seite kommt als PDF an.
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“), den laufenden Kalendertermin und das verbundene Bluetooth-Gerät.
• Sprachnotizen werden auf dem Gerät mit Whisper transkribiert (Deutsch und Englisch). Das Sprachmodell (148 MB) wird einmalig auf Wunsch geladen.
• Text in Fotos und Screenshots wird auf dem Gerät mit RustO erkannt.
• Die Suche findet auch Transkripte und erkannten Text.
• Jede Datei lässt sich anhängen; ein PDF öffnet im Vollbild, sein Text wird durchsucht.

<b>Ordnen</b>
• Neue Notizen liegen in „Unsortiert“. Eine Benachrichtigung (Stupser) meldet sie in einstellbarem Abstand; Ruhezeiten unterdrücken sie nachts.
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln.
• Notizen lassen sich bearbeiten, ergänzen und zusammenführen. Gelöschtes bleibt 30 Tage im Papierkorb.
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste, Einheit, Person oder Konto werden. Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.

<b>Routinen und Erinnerungen</b>
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Regel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
• Alarme klingeln minutengenau, auch auf dem Sperrbildschirm, und überstehen einen Neustart. Dafür ist die Berechtigung „Wecker und Erinnerungen“ nötig.
• Ein Alarm ohne Erledigt oder Später klingelt in festem Abstand erneut (Erneut erinnern, Standard 10 Min.), optional nach einstellbar vielen Wiederholungen als Vollbild-Alarm mit Ton.
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl unsortierter Notizen. Sie gibt es auch als Widget.
• Jede Routine hat einen Verlauf mit Serie und Einhaltung.
• Routinen und Erinnerungen lassen sich in einen Gerätekalender schreiben oder als ICS-Datei exportieren.

<b>Abgleich und Teilen</b>
• Telefon und Desktop gleichen sich direkt im lokalen Netz ab (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner wie Syncthing oder Nextcloud (Ende-zu-Ende-verschlüsselt) oder per verschlüsselter Datei über jede App.
• Ein einzelner Bereich lässt sich mit einer anderen Person teilen, andere nicht.
• Dein Profil vereint alle deine Geräte. Name, eindeutiger Code und optionales Bild stehen an den Notizen, die du teilst.
• Eine Notiz geht samt Routinen und Erinnerungen an eine Person, die sie annimmt oder ablehnt, oder als AXT-Datei an andere Apps.

<b>Datenschutz und Sicherheit</b>
• Kein Konto, kein Server, keine Analyse, keine Werbung.
• Die App nutzt das Netzwerk nur für den Abgleich, das Sprachmodell, dein Postfach und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
• Optionale App-Sperre (PIN, Fingerabdruck) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter, Einmalcodes, ab Android 14 Passkeys; Autofill, Speichern in Apps und Browser.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die Android-Sicherung bei Google speichert optional nur die verschlüsselte Datei.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.

<b>Sonstiges</b>
• Deutsch und Englisch. Helles und dunkles Design. Text in drei Größen.
• Kostenlos und quelloffen (Apache-2.0 oder MIT).
```
```
The whole block above, in keyword bullets.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.3.0, Added: Mails forwarded to a mailbox of your own come in as Notes (obf-1323); a home screen widget opens an Area, Topic or Note (obf-1329). The user asked for keyword bullets instead of sentences.
```
Old Brain Fix is a note and reminder app for the iPhone and the iPad. A desktop app for Linux, Windows and macOS uses the same data. There is no account and no server; all data is stored on the user's own devices.

Capture
• Text, photo and voice Notes, opened from the Dashboard, the Capture widget on the home screen and the lock screen, or the Control Center controls for voice, text and photo.
• Text, links and pictures shared from other apps are kept and open in Capture the next time the app opens.
• Each Note records the time of capture. Optional: the location (shown as a Named Place such as "Home" when one matches), the current calendar event and the car or headphones the sound plays through.
• Voice Notes are transcribed on the device with Whisper (English and German). The speech model (148 MB) is downloaded once, on request.
• Text in photos and screenshots is recognised on the device with RustO.
• Transcripts and recognised text are included in search.
• Any file can be attached to a Note; a PDF opens full screen, and its text is searched.

Organising
• New Notes are kept in Unsorted. A notification (Nudge) reports Unsorted Notes at a set interval; Quiet Hours suppress it at night.
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health.
• Notes can be edited, amended and merged. Deleted items stay in the trash for 30 days.
• A Note can become a Checklist, a Shopping List whose items come back, a Tally, a Session, a Person or an Account. Its text can be formatted with headings, lists, tables, boxes to tick and links that open other Notes and places in the app.

Routines and Reminders
• Any Note can have Reminders (one time) and Routines (repeating by a recurrence rule, several times a day if needed). Heads-ups can warn ahead of time.
• They come as time-sensitive notifications with Done and Snooze.
• A notification that is neither Done nor snoozed comes again at a set interval (Re-nag, default 10 minutes). Optionally, after a set number of Re-nags it rings as an iPhone alarm, through silent mode and Focus.
• The Agenda lists today's Routines and Reminders, missed ones and the number of Unsorted Notes. It is also a home-screen widget, whose boxes tick without opening the app.
• Each Routine has a history with streak and adherence.
• The Agenda can show the appointments of the calendars you pick. Routines and Reminders can be written to a calendar or exported as an ICS file.

Sync and sharing
• Your Devices sync directly over the local network while the app is open (TLS, paired by QR code or typed code), through a shared folder in iCloud Drive or Möbius Sync (end-to-end encrypted), or through an encrypted file sent with any app.
• A single Area can be shared with another person. Other Areas are not shared.
• A Note can be sent to another person as a file, with its Routines and Reminders, to accept or decline.
• Notes, Topics or whole Areas can be handed to others as a Pack of copies, which they keep as their own.
• Notes, Reminders and Routines go to other apps, and come from them, as AXT files, an open format for small apps.

Privacy and security
• No account, no server, no analytics, no advertising.
• The app uses the network only for sync, the speech model, your mailbox and Ask: your question and the Notes the AI model reads go to your provider.
• Optional App Lock (PIN, Face ID or Touch ID) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords and one-time codes and take in the password exports of other apps.
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. The iPhone's own backup leaves the app's data out.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.

Other
• English and German. Light and dark theme. Text in three sizes. iOS 26 or newer.
• Free and open source, licensed under Apache-2.0 or MIT.
```
```
The whole block above, in keyword bullets.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.3.0, Added: Mails forwarded to a mailbox of your own come in as Notes (obf-1323); a home screen widget opens an Area, Topic or Note (obf-1329). The user asked for keyword bullets instead of sentences.
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für iPhone und iPad. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Alle Daten liegen auf den eigenen Geräten.

Erfassen
• Text-, Foto- und Sprachnotizen, geöffnet über die Startseite, das Widget „Erfassen“ auf Start- und Sperrbildschirm oder die Steuerelemente im Kontrollzentrum für Sprache, Text und Foto.
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten App-Start im Erfassen.
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“), den laufenden Kalendertermin und das Auto oder die Kopfhörer, über die der Ton läuft.
• Sprachnotizen werden auf dem Gerät mit Whisper transkribiert (Deutsch und Englisch). Das Sprachmodell (148 MB) wird einmalig auf Wunsch geladen.
• Text in Fotos und Screenshots wird auf dem Gerät mit RustO erkannt.
• Die Suche findet auch Transkripte und erkannten Text.
• Jede Datei lässt sich anhängen; ein PDF öffnet im Vollbild, sein Text wird durchsucht.

Ordnen
• Neue Notizen liegen in „Unsortiert“. Eine Benachrichtigung (Stupser) meldet sie in einstellbarem Abstand; die Ruhezeit unterdrückt sie nachts.
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln.
• Notizen lassen sich bearbeiten, ergänzen und zusammenführen. Gelöschtes bleibt 30 Tage im Papierkorb.
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste, Einheit, Person oder Konto werden. Ihr Text kennt Überschriften, Listen und Tabellen.

Routinen und Erinnerungen
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Regel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
• Sie kommen als zeitkritische Benachrichtigungen mit Erledigt und Später.
• Eine Benachrichtigung ohne Erledigt oder Später kommt in festem Abstand wieder (Erneut erinnern, Standard 10 Min.), optional klingelt sie nach einstellbar vielen Wiederholungen als iPhone-Alarm, auch im Stummmodus und im Fokus.
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl unsortierter Notizen. Sie ist auch ein Widget, dessen Kästchen sich ohne die App abhaken lassen.
• Jede Routine hat einen Verlauf mit Serie und Einhaltung.
• Die Agenda kann die Termine gewählter Kalender zeigen. Routinen und Erinnerungen können in einen Kalender geschrieben oder als ICS-Datei exportiert werden.

Abgleich und Teilen
• Deine Geräte gleichen sich direkt im lokalen Netz ab, solange die App offen ist (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner in iCloud Drive oder Möbius Sync (Ende-zu-Ende-verschlüsselt) oder per verschlüsselter Datei über jede App.
• Ein einzelner Bereich lässt sich mit einer anderen Person teilen, andere nicht.
• Eine Notiz geht samt Routinen und Erinnerungen als Datei an eine Person, die sie annimmt oder ablehnt.
• Notizen, Themen oder ganze Bereiche gehen als Paket mit Kopien an Menschen und als AXT-Dateien an andere Apps.

Datenschutz und Sicherheit
• Kein Konto, kein Server, keine Analyse, keine Werbung.
• Die App nutzt das Netzwerk nur für den Abgleich, das Sprachmodell, dein Postfach und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
• Optionale App-Sperre (PIN, Face ID oder Touch ID) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter und Einmalcodes, auch aus Passwort-Exporten anderer Apps.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die iPhone-Datensicherung lässt die Daten der App aus.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.

Sonstiges
• Deutsch und Englisch. Helles und dunkles Design. Text in drei Größen. Ab iOS 26.
• Kostenlos und quelloffen (Apache-2.0 oder MIT).
```
```
The whole block above, in keyword bullets.
```

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale. Frame 4, the Note editor, is drawn anew for 1.3.0 on the phone and the tablet: each dated part now has its ⋮ beside its Text format button. Every other frame is the one drawn for 1.2.1. Feature graphic 1024 × 500, unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/phoneScreenshots/1-agenda.png · play/de-DE/images/phoneScreenshots/1-agenda.png` | 1080 × 1920 | Agenda: its back arrow and title, the bar's icons All Routines, Month calendar, Quiet today, the Unsorted banner, today's Routines, two Frogs, the folding day headings, the "+" |
| 2 | `play/en-US/images/phoneScreenshots/2-capture.png · play/de-DE/images/phoneScreenshots/2-capture.png` | 1080 × 1920 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `play/en-US/images/phoneScreenshots/3-diary.png · play/de-DE/images/phoneScreenshots/3-diary.png` | 1080 × 1920 | An Area's diary: its Topics under Topics, then its Note cards in full under Notes, the search field on its own band, added parts under tear lines |
| 4 | `play/en-US/images/phoneScreenshots/4-editor.png · play/de-DE/images/phoneScreenshots/4-editor.png` | 1080 × 1920 | Note editor: its title beside the back arrow, Undo, Redo and Find in the top bar, dated parts under tear lines, the groups at the bottom |
| 5 | `play/en-US/images/phoneScreenshots/5-fan.png · play/de-DE/images/phoneScreenshots/5-fan.png` | 1080 × 1920 | The Dashboard: the brain and Old Brain Fix in its bar, Profile at its right end, Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `play/en-US/images/phoneScreenshots/6-alarm.png · play/de-DE/images/phoneScreenshots/6-alarm.png` | 1080 × 1920 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/phoneScreenshots/7-history.png · play/de-DE/images/phoneScreenshots/7-history.png` | 1080 × 1920 | Routine history with Streak and Adherence, its title beside the back arrow |
| 8 | `play/en-US/images/phoneScreenshots/8-dark.png · play/de-DE/images/phoneScreenshots/8-dark.png` | 1080 × 1920 | Agenda in the dark theme, scrolled to tomorrow, the days after it folded with their counts |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/tenInchScreenshots/1-agenda.png · play/de-DE/images/tenInchScreenshots/1-agenda.png` | 1440 × 2560 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its days after tomorrow folded, and the "+" |
| 2 | `play/en-US/images/tenInchScreenshots/2-capture.png · play/de-DE/images/tenInchScreenshots/2-capture.png` | 1440 × 2560 | The quick note over the sidebar layout |
| 3 | `play/en-US/images/tenInchScreenshots/3-diary.png · play/de-DE/images/tenInchScreenshots/3-diary.png` | 1440 × 2560 | An Area's diary, its Topics above its Notes, beside the sidebar |
| 4 | `play/en-US/images/tenInchScreenshots/4-editor.png · play/de-DE/images/tenInchScreenshots/4-editor.png` | 1440 × 2560 | The Note editor as a dialog over the list, its groups as tabs at the bottom |
| 5 | `play/en-US/images/tenInchScreenshots/5-fan.png · play/de-DE/images/tenInchScreenshots/5-fan.png` | 1440 × 2560 | The Dashboard, Old Brain Fix and Profile in its bar, Quick first, beside the sidebar |
| 6 | `play/en-US/images/tenInchScreenshots/6-alarm.png · play/de-DE/images/tenInchScreenshots/6-alarm.png` | 1440 × 2560 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/tenInchScreenshots/7-history.png · play/de-DE/images/tenInchScreenshots/7-history.png` | 1440 × 2560 | Routine history beside the sidebar |
| 8 | `play/en-US/images/tenInchScreenshots/8-dark.png · play/de-DE/images/tenInchScreenshots/8-dark.png` | 1440 × 2560 | The sidebar layout in the dark theme, the Agenda's later days folded |

## Screenshots: App Store

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale. Frames 4 and 5 are drawn anew for 1.3.0 on the iPhone and the iPad: in the Note editor each dated part now has its ⋮ beside its Text format button, and the Dashboard's bar sets the brain and Old Brain Fix a little differently. Every other frame is the one drawn for 1.2.1.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/1-agenda.png` | 1320 × 2868 | Agenda: its back arrow and title, the bar's icons All Routines, Month calendar, Quiet today, the Unsorted banner, today's Routines, two Frogs, the folding day headings, the "+" |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/2-capture.png` | 1320 × 2868 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/3-diary.png` | 1320 × 2868 | An Area's diary: its Topics under Topics, then its Note cards in full under Notes, the search field on its own band, added parts under tear lines |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/4-editor.png` | 1320 × 2868 | Note editor: its title beside the back arrow, Undo, Redo and Find in the top bar, dated parts under tear lines, the groups folded on the bar at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/5-fan.png` | 1320 × 2868 | The Dashboard: the brain and Old Brain Fix in its bar, Profile at its right end, Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/6-routines.png` | 1320 × 2868 | All Routines and Reminders with New Routine or Reminder and New Session in the bar, the Cupertino back arrow |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/7-history.png` | 1320 × 2868 | Routine history with Streak and Adherence, its title beside the back arrow |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/8-dark.png` | 1320 × 2868 | Agenda in the dark theme, scrolled to tomorrow, the days after it folded with their counts |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/1-agenda.png` | 2064 × 2752 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its days after tomorrow folded, and the "+" |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/2-capture.png` | 2064 × 2752 | The quick note over the sidebar layout |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/3-diary.png` | 2064 × 2752 | An Area's diary, its Topics above its Notes, beside the sidebar |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/4-editor.png` | 2064 × 2752 | The Note editor as a dialog over the list, its groups This Note, Add, Share, Tidy as tabs at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/5-fan.png` | 2064 × 2752 | The Dashboard, Old Brain Fix and Profile in its bar, Quick first, beside the sidebar |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/6-routines.png` | 2064 × 2752 | All Routines and Reminders beside the sidebar |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/7-history.png` | 2064 × 2752 | Routine history beside the sidebar |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/8-dark.png` | 2064 × 2752 | The sidebar layout in the dark theme, the Agenda's later days folded |

## Play Console, in order

1. Testing, Internal testing: the tag pipeline uploads the AAB; open the new release.
2. Release notes: en-US and de-DE from above, inside the language tags the console shows.
3. Next, then review, then Start rollout to Internal testing, then promote.
4. Store listing: paste the full descriptions en-US and de-DE from above where the console still shows an older text, with the accepted edits; nothing uploads them.
5. Store listing: replace phone screenshots none and replace tablet screenshots none for 1.3.1. Where the console still shows the frames of before 1.3.0, put in frame 4 on the phone and the tablet; where it shows frames older than 1.2.1, also 1, 3, 5, 7 and 8, with the ones above.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames none (iPhone 6.9″) and Replace iPad frames none (iPad 13″) for 1.3.1. Where App Store Connect still shows the frames of before 1.3.0, put in frames 4 and 5 on the iPhone and the iPad; where it shows frames older than 1.2.1, also 1, 3, 7 and 8, with the ones above, as `deliver` skips the screenshots.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
