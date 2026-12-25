# Release notes 1.3.0

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.3.0" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md) and, for 1.2.1 and 1.2.2, [OLDER_CHANGES.md](../OLDER_CHANGES.md).

## Summary

Version 1.3.0. Live: 1.2.0 on Google Play and on the App Store; 1.2.1 and 1.2.2 never reached either store. So every text here describes the `## [1.2.1]` and `## [1.2.2]` sections of `OLDER_CHANGES.md` and the `## [1.3.0]` section of the changelog against 1.2.0, 1.3.0's first. From 1.3.0: Mails forwarded to a mailbox of your own come in as Notes in the Area Mail, with Fetch now (obf-1323); a home screen widget opens an Area, Topic or Note, one in a locked Area showing only Locked (obf-1329); Profiles exchanged in person on one page, Exchange in person, and sent as AXT files (obf-1331, obf-1332), the QR read by any phone (obf-1330); Pause and Resume on Running, Abort stopping only that sync (obf-1325), each sync on its own row (obf-1324) and a turning ring in the bar (obf-1326); the Date format under Settings, Look (obf-1328); the Frog badge under This Note in Advanced (obf-1327). Later in 1.3.0: search filters with + and - and their list (obf-1360, obf-1361); Shopping Lines Once at first, the list's badge for new Lines, Select Lines and Manual (obf-1356 to obf-1359); a Plain Note merged into a list, and Checklists and Shopping Lists into each other (obf-1350, obf-1351); a Section's ⋮ with Delete and Undo Merge (obf-1349); Relations changed from the Related rows and a Met Tally on the Person's card (obf-1352, obf-1353); every change tool on the phone's Ask (obf-1355). Last in 1.3.0: Pause… in the Routine editor (obf-1378); bank accounts a Person holds, with Mine (obf-1363); payment cards in an Account, filled in by Android (obf-1379), which the App Store texts leave out as the iPhone copies instead; First day of the week and the Date format following the region (obf-1376, obf-1377); the Check field's grid (obf-1375); a list opened without the keyboard (obf-1374); every column of a bank statement kept (obf-1362). To make room in the App Store's What's New, the lines on one-tap badges, the Frog badge, and the Dashboard's bar and page titles of 1.2.1 were taken out. The listing line "a Shopping List whose items come back by themselves after a while" stays true, as a Line still gets a time to come back; no listing edit. Frames: 4, the Note editor, redrawn on every store, as its dated parts now carry the Section ⋮ (obf-1349). From 1.2.1 and 1.2.2, condensed as the 1.2.2 record wrote them: the Agenda's "+", Quiet today and folding days; the Dashboard's bar with Old Brain Fix and Profile, Running and Frogs as buttons; titles beside the back arrow; Topics above Notes; and, fixed, the empty room under the bars, the compact Login card's one-time code, the contacts import's numbers and addresses, and Join's choice of picture. Left out of every store text: the desktop-only lines of 1.2.1. Left out of the App Store texts: the contacts import's numbers and addresses, which the iPhone has no contacts import for, and the background fetch of Mail, which the iPhone does not do (it fetches when the app opens and by Fetch now). Listing: the Mailbox makes the privacy line untrue and is a capability the Capture section would name, and the place widget one the listing would name; three edits on each of the four descriptions, put to the user. The user then had all four descriptions rewritten as keyword bullets, which makes room for the corrected privacy line and both bullets. Frames: drawn anew and compared; only the App Store's frame 5 changed, on the iPhone and the iPad, where the Dashboard's bar sets the brain and Old Brain Fix a little differently (obf-1326); every other frame is reused.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 1.2.0
live_appstore: 1.2.0
head: 1.3.0
sections: 1.2.1, 1.2.2, 1.3.0
frames: 4 (phone, tablet, iPhone, iPad) and App Store 5 (iPhone, iPad) redrawn, the rest reused
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• Forwarded Mails become Notes.
• A widget opens an Area, Topic or Note.
• Ask widget; Snooze up to 8 h.
• Pause a Routine.
• Bank accounts; payment cards.
• First day of the week.
Changed
• Search filters: +kind:, -area:, +tag:.
• Shopping Lines start as Once.
• Merge a Note or list into any list.
• Ask changes more.
• Profiles by QR.
• Sync about once a minute.
Fixed
• Login cards show the one-time code.
• Contacts keep numbers and addresses.
• Another one is instant.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Weitergeleitete Mails werden Notizen.
• Ein Widget öffnet Bereich, Thema oder Notiz.
• Widget „Fragen“; Später bis 8 Std.
• Routine pausieren.
• Bankkonten; Zahlungskarten.
• Erster Tag der Woche.
Geändert
• Suchfilter mit + und -.
• Einkaufszeilen starten mit Einmal.
• Notizen in Listen zusammenführen.
• Fragen ändert mehr.
• Profile per QR.
• Abgleich etwa jede Minute.
Behoben
• Zugangskarten zeigen den Einmalcode.
• Kontakte behalten Nummern und Adressen.
• „Noch eine“ ist sofort da.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
Mails you forward to a mailbox of your own come in as Notes in the Area Mail. Set up the Mailbox once under Imports, Mail, with an app password where your provider offers one. The Mails are fetched each time the app opens, and Fetch now fetches them at once.

A home screen widget opens an Area, Topic or Note with one tap. One for something in a locked Area shows only Locked.

Ask is one tap away: pick Ask in the Capture widget, or add it as a control. On the Ask page, two badges above the question pick the model and let Ask change your Notes or only read them, with one tap.

Snooze can wait longer. Under Settings, Agenda and alarms, Snooze choices offers Lazy with 1 h, 2 h and 3 h, and Depression with 2 h, 4 h and 8 h, for a Routine you put off until later in the day.

Exchange in person is one page, from your Profile and from a Person's page: your QR above the camera, and whoever scans first starts it. Two Devices on one network swap Profiles with their pictures, and a Profile also goes to others as an AXT file.

Paired Devices sync about once a minute while the app is open, and only with a Device found on the network; on mobile data only the shared folder syncs. The page Running shows each sync on its own row while data moves, named by whom it is with. Pause holds a sync, an Import, the reading or the speech model's download, and Resume goes on where it stopped; Abort stops only that sync. While something runs, a small ring turns at the right end of the bar, and a tap on it opens Running.

A Date format under Settings, Look, writes dates in numbers as your region does or in a form you pick, on all your Devices.

The Agenda's "+" is back for a new Reminder, Routine or Session, and its days fold with a tap on their heading.

Going away? Pause… in a Routine's editor stops it until a day you pick or until Unpause: no alarms, nothing in the Agenda, nothing Missed.

Add bank account… on a Person keeps an account's IBAN, BIC and holder. Add card… on the Finances page keeps a payment card, its number and security code covered until you tap the eye. A bank statement's import keeps every column.

Settings, Look has First day of the week. A Tally's Check field shows its last three weeks as a grid.

The search is finer: type + or - to show or leave out a Kind, Area, Topic or tag, like -area:Work.

Shopping Lists: new Lines are Once, and a badge on the list changes that. Select Lines sets the time of several Lines at once. None is now called Manual. You can merge a Plain Note, a Checklist or a Shopping List into a list; its lines become Lines.

Each Section of a Note has a ⋮ to delete it or undo its Merge. Under Related you can change a Relation or open the other Note. A Person's card shows the Tallies you met with. With Changes on, Ask can now also add Persons with their address, Tallies, lists and Relations.

Fixed: any phone reads the Profile's QR, however long the name. The empty room under the bars is gone. A Login's compact card shows its one-time code with the seconds left. Joining two People asks which picture to keep. Another one in the Agenda shows the new pick at once. Leaving the app no longer waits for Devices that are not there. Before Ask changes a Note, it reads it instead of making up a name.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Mails, die du an ein eigenes Postfach weiterleitest, kommen als Notizen in den Bereich „Mail“. Das Postfach richtest du einmal unter Importe, Mail ein, mit einem App-Passwort, wo dein Anbieter eines anbietet. Die Mails werden bei jedem Öffnen der App abgeholt, und Jetzt abholen holt sie sofort.

Ein Widget auf dem Startbildschirm öffnet Bereich, Thema oder Notiz mit einem Tipp. Eines für etwas in einem gesperrten Bereich zeigt nur Gesperrt.

Fragen ist einen Tipp entfernt: Wähle Fragen im Widget „Erfassen“, oder füge es als Steuerelement hinzu. Auf der Seite Fragen wählen zwei Plaketten über der Frage das Modell und lassen Fragen deine Notizen ändern oder nur lesen, mit einem Tipp.

Später kann länger warten. Unter Einstellungen, Agenda und Alarme bieten die Später-Zeiten Faul mit 1 Std., 2 Std. und 3 Std. und Depression mit 2 Std., 4 Std. und 8 Std., für eine Routine, die du auf später am Tag verschiebst.

Persönlich austauschen ist eine Seite, aus deinem Profil und von der Seite einer Person: dein QR-Code über der Kamera, und wer zuerst scannt, beginnt. Zwei Geräte in einem Netz tauschen ihre Profile samt Bild, und ein Profil geht auch als AXT-Datei an andere.

Gekoppelte Geräte synchronisieren etwa einmal pro Minute, während die App offen ist, und nur mit einem Gerät, das das Netz findet; über mobile Daten synchronisiert nur der geteilte Ordner. Die Seite Im Hintergrund zeigt jede Synchronisierung in einer eigenen Zeile, solange Daten fließen, benannt nach dem Gegenüber. Pausieren hält eine Synchronisierung, einen Import, das Lesen oder den Download des Sprachmodells an, und Fortsetzen macht dort weiter; Abbrechen stoppt nur diese Synchronisierung. Solange etwas läuft, dreht sich ein kleiner Ring am rechten Ende der Leiste, und ein Tippen darauf öffnet Im Hintergrund.

Ein Datumsformat unter Einstellungen, Aussehen, schreibt Daten in Ziffern so, wie deine Region es tut, oder in einer gewählten Form, auf allen deinen Geräten.

Das „+“ der Agenda ist zurück für eine neue Erinnerung, Routine oder Einheit, und ihre Tage klappen mit einem Tippen auf die Überschrift ein.

Du bist weg? Pausieren… im Editor einer Routine hält sie an, bis zu einem Tag deiner Wahl oder bis Fortsetzen: kein Alarm, nichts in der Agenda, nichts Verpasst.

Bankkonto hinzufügen… bei einer Person hält IBAN, BIC und Kontoinhaber eines Kontos fest. Karte hinzufügen… auf der Seite Finanzen legt eine Zahlungskarte ab, Kartennummer und Prüfnummer verdeckt, bis du das Auge tippst. Der Import eines Kontoauszugs behält jede Spalte.

Einstellungen, Aussehen hat Erster Tag der Woche. Das Abhakfeld einer Strichliste zeigt seine letzten drei Wochen als Raster.

Die Suche ist genauer: Tippe + oder -, um eine Art, einen Bereich, ein Thema oder ein #Wort zu zeigen oder auszulassen, etwa -bereich:Arbeit.

Einkaufslisten: Neue Zeilen stehen auf Einmal, eine Plakette an der Liste ändert das. Zeilen auswählen stellt die Wiederkehr mehrerer Zeilen auf einmal ein. Keine heißt jetzt Manuell. Eine einfache Notiz, eine Checkliste oder eine Einkaufsliste lässt sich in eine Liste zusammenführen; ihre Zeilen werden Zeilen der Liste.

Jeder Abschnitt einer Notiz hat ein ⋮, um ihn zu löschen oder das Zusammenführen aufzuheben. Unter Zusammenhänge änderst du eine Beziehung oder öffnest die andere Notiz. Die Karte einer Person zeigt die Strichlisten, mit denen ihr euch getroffen habt. Mit Änderungen kann Fragen jetzt auch Personen mit Adresse, Strichlisten, Listen und Zusammenhänge anlegen.

Behoben: Jedes Handy liest den QR-Code des Profils, wie lang der Name auch ist. Der leere Raum unter den Leisten ist weg. Die kompakte Karte eines Zugangs zeigt seinen Einmalcode mit den verbleibenden Sekunden. Zwei Personen zu vereinen fragt, welches Bild bleibt. „Noch eine“ in der Agenda zeigt die neue Wahl sofort. Das Verlassen der App wartet nicht mehr auf Geräte, die nicht da sind. Bevor Fragen eine Notiz ändert, liest es sie, statt einen Namen zu erfinden.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Mail: on the Dashboard, Imports, Mail, set up the Mailbox with a real IMAP or POP3 mailbox and an app password. Forward a Mail to it and tap Fetch now: it comes in as a Note in the Area Mail. Over POP3, or IMAP with After fetching set to Delete, the Mail is gone from the mailbox afterwards. The Area Mail's menu opens Mailbox… again.
• Home screen widget: add it, pick an Area, a Topic or a Note; a tap opens it. Put one on a locked Area: it shows only "Locked".
• Ask widget: add it (Android), or pick Ask in the Capture widget or add the Ask control (iPhone); a tap opens Ask. On Android the 3×1 capture bar shows voice, text, photo and Ask.
• Snooze: Settings, Agenda and alarms, Snooze choices, Depression. When a Routine rings, tap Snooze: the choices are 2 h, 4 h and 8 h, and 8 h rings again 8 hours later.
• Profiles: on two phones on one network, open Exchange in person from the Profile on one and from a Person's page on the other; scan either QR. Both get the other's Profile with its picture.
• Running: start the speech model download, tap Pause on Running, then Resume: it goes on where it stopped. The ring at the bar's right end turns meanwhile; a tap opens Running.
• Settings, Look, Date format: pick 15.12.2026, 15/12/2026, 2026-12-15 or 12/15/2026; dates in numbers follow, on the other Devices after a sync too.
• Ask: on the Ask page, tap the model badge above the question, pick a model or type one into Other model…; tap the Changes badge: On lets Ask draft changes for review, Off only reads. The ⚙ page has no switch any more.
• In a Note, tap Favourite, Hidden from AI or Show ticks: each switches at once, without a dialog.
• Search: in All Notes type + and pick a filter from the list, then a name; -area:Work leaves that Area out.
• Shopping List: add a Line (it shows Once), set the list's "Reappear time for new Lines" badge, add another; then ⋮, Select Lines, tick two and set their time.
• A Note's Section: ⋮, Delete, then Undo; in the trash it shows under its Note with Restore. Merge a Plain Note into a Checklist: its lines become Lines.
• Related: on a Note with a Relation, change it with the tune button, open the other Note with the pencil and come back.
• Sync: with a paired Device on the same Wi-Fi, change a Note on one; it shows on the other within about a minute. Running shows the sync only while data moves. On mobile data nothing syncs but the shared folder.
• Agenda: in a Session, tap Another one under its pick: the new pick shows at once.
• Ask with Changes on: "Make a Login of my Wifi at home Note." Ask reads the Note first, then drafts the change for review.
• Routine: open a repeating Routine, tap Pause…, pick a day: it leaves the Agenda and rings no alarm until then; Unpause brings it back. All Routines shows "Back on …".
• Bank account: open a Person, tap Add bank account…, enter an IBAN: search finds it. Open the Account and switch Mine on: it shows on Finances; off, it leaves. With Transactions imported, the field under Transactions searches them, and the search finds the Account by a payee.
• Card: Finances, Add card…: the number shows masked, the eye shows it, the copy buttons copy. On Android, turn on Passwords and passkeys in the Settings and open a payment form in a browser: the card is offered to fill in.
• Settings, Look, First day of the week: pick Sunday; This week and the Month calendar start on Sunday.
• Tally with a Check field: its page shows three weeks as a grid with an X on each ticked day.
Known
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

The user first took only the privacy line (the Mailbox, obf-1323, made it untrue) and rejected the Mail and place widget (obf-1329) bullets, which did not fit within 4000. The user then asked for the descriptions as short keyword bullets instead of sentences, for readers who skim. All four descriptions are rewritten that way, every live fact kept, with the corrected privacy line and the Mail and widget bullets, which now fit. The user then adapted the German Play text (all platforms in the opening, the printer and mail as reasons, the audio staying on the device); the English Play text is translated from it. The App Store texts follow the same wording, adapted for the iPhone: no Android, no printer, no Quick Settings, no hardware button, the iPhone's own capture, alarm and sync facts kept. Then every bullet not of the user's own was rewritten for a reader who has never seen the app: what each thing is and why one would want it, the Mail bullet saying to set up an email account just for the app and forward mail to it. Before is the live text; after is the block above. Asked whether the Play listing should name payment cards, which Android now fills into payment forms (obf-1379), the user answered that there is no edit: the descriptions are within a few characters of 4000 and the cards are named in the release notes.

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
5. Store listing: replace phone screenshots 4 and replace tablet screenshots 4 for 1.3.0; where the console still shows frames older than 1.2.1, replace 1, 3, 5, 7 and 8 too, with the ones above.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames 4 and 5 (iPhone 6.9″) and Replace iPad frames 4 and 5 (iPad 13″) for 1.3.0; where App Store Connect still shows frames older than 1.2.1, replace 1, 3, 7 and 8 too, with the ones above, as `deliver` skips the screenshots.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
