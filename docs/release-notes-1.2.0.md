# Release notes 1.2.0

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.2.0" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md).

## Summary

Version 1.2.0. Live: 1.1.1 on Google Play and on the App Store. So every text here describes the `## [1.2.0]` section of the changelog against 1.1.1: the Dashboard the app opens on: the Quick section first, which took over capture from the Agenda's "+", then the Favourites, those in closed locked Areas in one row with Unlock, then "Go to" with a button for every place, its counts, Ask and Profile, and Logins, Tallies, Shopping Lists and Checklists opening the search filtered by kind; the People and Finances pages; joining two Persons and Grooming's Same Person; Make a Login… and the one-time code copied by a tap; the phone's Ask changing Notes for review; the Agenda's row of buttons and its shorter bar; the Note editor's groups as tabs; Settings as a short page of groups, with feature settings moved to their features; AXT records as a Note's parts, described Notes and a Tally; each paired Device's reach, last sync and own Sync now; and, fixed, a Login's detailed card showing its one-time code. Left out of every store text: the website's width (obf-1293), which is not in the app, and the desktop-only lines: two paired desktops syncing on their own (obf-1297) and the desktop Note view's tabs at the bottom (obf-1300). No 1.2.0 change is Android only. The Play notes leave out the Favourites of locked Areas (obf-1295), the feature settings that moved (obf-1285), the described AXT records of other types (obf-1290), Grooming's Same Person (obf-1282) and the Agenda's buttons (obf-1279) to fit 500 characters; the App Store What's New names them all. Listing: obf-1277 makes one line untrue in every description, "opened from the + button", as the "+" left the Agenda for the Dashboard's Quick section; four edits below, one per description, all accepted. The Play German one also shortens the line, as the description is at 3999 characters. Frames, regenerated for Play: phone 1 and 8 (the Agenda's row of buttons and bar of three, obf-1279, obf-1276) and 5 (the Dashboard, Quick first, in place of the fan, obf-1277); tablet 1, 3, 4, 5 and 8, with the sidebar's Dashboard row (obf-1276). For the App Store, the same scenes: iPhone 1, 5 and 8, iPad 1, 3, 4, 5 and 8.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 1.1.1
live_appstore: 1.1.1
head: 1.2.0
sections: 1.2.0
frames: phone and iPhone 1, 5, 8; tablet and iPad 1, 3, 4, 5, 8; the rest reused
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• A Dashboard: Quick capture, Favourites, places with counts.
• People and Finances pages.
• Make a Login… from a Note's lines.
• Join two Persons.
• Ask may change Notes, each for your review.
• Search by kind, as "kind:login bank".
• Each paired Device shows its reach and last sync.
Changed
• The editor's groups are tabs.
• Settings open on a short page.
• AXT records become parts of a Note.
• A tap on a one-time code copies it.
Fixed
• A Login's card shows its one-time code.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Startseite: Erfassen, Favoriten, Orte mit Zahlen.
• Seiten Personen und Finanzen.
• Zugang anlegen… aus Zeilen einer Notiz.
• Zwei Personen vereinen.
• Fragen darf Notizen ändern; du prüfst sie.
• Suche nach Art: „art:zugang bank“.
• Geräte zeigen Erreichbarkeit und letzten Abgleich.
Geändert
• Editorgruppen sind Reiter.
• Einstellungen in Gruppen.
• AXT-Einträge werden Teile einer Notiz.
• Tippen auf den Einmalcode kopiert ihn.
Behoben
• Detailansicht eines Zugangs zeigt den Einmalcode.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
The app opens on a Dashboard. Its Quick section comes first and captures with one tap, in place of the Agenda's "+": Text, Voice, Photo, Gallery, Paste, File, Editor or a new Reminder. Your Favourites follow, then Go to: a button for every place, with counts of what waits, and Ask and Profile, which left the Agenda's bar. The Areas list and the sidebar no longer have rows for Favourites and Grooming. Favourites in closed locked Areas count in one row, whose Unlock shows them all after one Face ID, Touch ID or PIN.

People, on the Dashboard, searches your Persons, lists All, makes or imports them, and selects their compact cards as Notes. There you can join two Persons: where they differ you pick Left, Right or Both, phone numbers and addresses combine, and the other goes to the trash. Grooming's Same Person finds Persons of one name sharing a phone number or email address, as an import matches them, and Do it joins them.

Finances, on the Dashboard, shows This month's In, Out and Left, your Accounts and Import statement, with Categories and Payee rules from Settings.

The search filters by kind: "kind:login bank" finds the Logins holding "bank", and the Dashboard's Logins, Tallies, Shopping Lists and Checklists open it filtered.

Make a Login… under This Note makes a Login of a Note's lines, each field picked from them or typed. A Login's one-time code has no Copy button any more: a tap on the code copies it, also on its detailed card.

Ask may change your Notes once you allow it under its ⚙; each change waits on the Ask page for your review. Ask's provider is set behind the same ⚙.

Each paired Device in Sync says whether it is Reachable or Not found and when it last synced, and has its own Sync now.

The Agenda starts with buttons: New Reminder, New Routine, New Session and Quiet today; its bar keeps only All Routines, Month calendar and Running. The Note editor's groups are tabs: one shows its buttons, a tap on it folds it, and each Device keeps the last one. Settings open on a short page with the search and one row per group, each with its own page; a search hit opens that page. Code languages are under Text format's Language, and the Calendar page under Month calendar.

Linked records of an AXT file, such as a cat's weights and vet visits, become parts of the cat's Note, below it as one document. Records of other types become Notes described with their app's icons and texts, and a pet's weights become a Tally below its Note.

A Login's detailed card shows its one-time code with the seconds left, not only the opened Login.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Die App öffnet auf einer Startseite. Ihr Abschnitt „Schnell“ steht zuerst und erfasst mit einem Tippen, statt des „+“ der Agenda: Text, Sprache, Foto, Galerie, Einfügen, Datei, Editor oder eine neue Erinnerung. Darunter folgen deine Favoriten, dann „Gehe zu“: ein Knopf je Ort, mit Zahlen dessen, was wartet, dazu Fragen und Profil, die aus der Leiste der Agenda dorthin zogen. Die Bereichsliste und die Seitenleiste haben keine Zeilen mehr für Favoriten und Aufräumen. Favoriten in geschlossenen gesperrten Bereichen zählen in einer Zeile, deren Entsperren sie nach einmal Face ID, Touch ID oder PIN alle zeigt.

Personen, auf der Startseite, sucht deine Personen, zeigt Alle, legt sie an oder importiert sie und wählt ihre kompakten Karten wie Notizen aus. Dort lassen sich zwei Personen vereinen: Wo sie abweichen, wählst du Links, Rechts oder Beide, Nummern und Anschriften kommen zusammen, und die andere kommt in den Papierkorb. „Dieselbe Person“ in Aufräumen findet Personen eines Namens mit gemeinsamer Telefonnummer oder E-Mail-Adresse, wie ein Import sie zuordnet, und „Erledigen“ vereint sie.

Finanzen, auf der Startseite, zeigt Rein, Raus und Übrig dieses Monats, deine Konten und Kontoauszug importieren, dazu Kategorien und Zahlungspartnerregeln aus den Einstellungen.

Die Suche filtert nach Art: „art:zugang bank“ findet die Zugänge mit „bank“, und Zugänge, Strichlisten, Einkaufslisten und Checklisten auf der Startseite öffnen sie gefiltert.

Zugang anlegen… unter Diese Notiz macht aus den Zeilen einer Notiz einen Zugang, jedes Feld aus ihnen gewählt oder getippt. Der Einmalcode eines Zugangs hat keinen Knopf Kopieren mehr: Ein Tippen auf den Code kopiert ihn, auch in seiner Detailansicht.

Fragen darf deine Notizen ändern, wenn du es unter seinem ⚙ erlaubst; jede Änderung wartet auf der Fragen-Seite auf deine Prüfung. Der Anbieter von Fragen steht hinter demselben ⚙.

Jedes gekoppelte Gerät in Synchronisieren zeigt, ob es erreichbar oder nicht gefunden ist und wann es zuletzt synchronisiert wurde, und hat ein eigenes Jetzt synchronisieren.

Die Agenda beginnt mit Schaltflächen: Neue Erinnerung, Neue Routine, Neue Einheit und Heute ruhig; ihre Leiste behält nur Alle Routinen, Monatskalender und Im Hintergrund. Die Gruppen im Notiz-Editor sind Reiter: Einer zeigt seine Knöpfe, ein Tippen auf ihn klappt ihn ein, und jedes Gerät behält den letzten. Die Einstellungen öffnen auf einer kurzen Seite mit der Suche und einer Zeile je Gruppe, jede mit eigener Seite; ein Suchtreffer öffnet diese Seite. Codesprachen stehen unter Sprache im Textformat, die Seite Kalender im Monatskalender.

Verknüpfte Einträge einer AXT-Datei, etwa Gewichte und Tierarztbesuche einer Katze, werden Teile der Notiz der Katze, darunter als ein Dokument. Einträge anderer Typen werden Notizen, beschrieben mit Symbolen und Texten ihrer App, und die Gewichte eines Tiers werden eine Strichliste unter seiner Notiz.

Die Detailansicht eines Zugangs zeigt seinen Einmalcode mit den verbleibenden Sekunden, nicht nur der geöffnete Zugang.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Open the app: it starts on the Dashboard. Tap each Quick button: Text, Voice, Photo, Gallery, Paste, File, Editor and Reminder. Star an Area, a Topic and a Note and find them under Favourites, below Quick; lock that Area, close it and Unlock its Favourites from the Dashboard's row. Open Logins, Tallies, Shopping Lists and Checklists under Go to, and search "kind:login" plus a word.
• People: search, All, New Person and import a vCard; Join two Persons and pick Left, Right or Both. In Grooming tick Same Person and tap Do it on a group.
• Finances: This month's In, Out and Left, an Account, Import statement, and Categories and Payee rules. On a Note with a user name and a password in its lines, This Note ▸ Make a Login…; tap a one-time code to copy it, also on the Login's detailed card, where the seconds count down.
• Sync: each paired Device shows Reachable or Not found and its last sync; tap its own Sync now with the other Device on and off the network.
• Ask's ⚙: switch on Let Ask change your Notes, ask it to file or change a Note, then Review on the Ask page and Accept or Reject.
• The Agenda's buttons New Reminder, New Routine and Quiet today; the editor's tabs, a second tap folding one; Settings' groups, and a search hit opening its group's page.
Known
• The Dashboard counts the Notes of locked Areas too: a number says nothing of what they hold.
• Accept or Reject on Ask's review takes all of its changes together.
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
• The app uses the network only for sync, the speech model download and Ask: your question and the Notes the AI model reads go to the provider you entered.
• Optional App Lock (PIN, fingerprint) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill and save them in apps and the browser (Autofill).
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. Optionally, Android's backup to Google stores the encrypted Backup file and nothing else.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.

<b>Other</b>
• English and German. Light and dark theme. Text in three sizes.
• Free and open source, licensed under Apache-2.0 or MIT.
```

<!-- block id=play_full_de limit=4000 lang=de title="Vollständige Beschreibung, de-DE" where="Main store listing · b i u br count" -->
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
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
• Optionale App-Sperre (PIN, Fingerabdruck) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter, Einmalcodes, ab Android 14 Passkeys; Autofill, Speichern in Apps und Browser.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die Android-Sicherung bei Google speichert optional nur die verschlüsselte Datei.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.

<b>Sonstiges</b>
• Deutsch und Englisch. Helles und dunkles Design. Text in drei Größen.
• Kostenlos und quelloffen (Apache-2.0 oder MIT).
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
• The app uses the network only for sync, the speech model download and Ask: your question and the Notes the AI model reads go to the provider you entered.
• Optional App Lock (PIN, Face ID or Touch ID) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords and one-time codes and take in the password exports of other apps.
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. The iPhone's own backup leaves the app's data out.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.

Other
• English and German. Light and dark theme. Text in three sizes. iOS 26 or newer.
• Free and open source, licensed under Apache-2.0 or MIT.
```

<!-- block id=appstore_desc_de limit=4000 lang=de title="Beschreibung, Deutsch" where="Plain text" -->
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
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
• Optionale App-Sperre (PIN, Face ID oder Touch ID) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter und Einmalcodes, auch aus Passwort-Exporten anderer Apps.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die iPhone-Datensicherung lässt die Daten der App aus.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.

Sonstiges
• Deutsch und Englisch. Helles und dunkles Design. Text in drei Größen. Ab iOS 26.
• Kostenlos und quelloffen (Apache-2.0 oder MIT).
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

1.2.0 makes one listing line untrue in each of the four descriptions: capture is "opened from the + button", and obf-1277 moved capture from the Agenda's "+" to the Dashboard's Quick section, so the Agenda has no "+" any more. One pending edit per description names the Dashboard (Startseite) in its place; the Quick section by name would not fit the English Play description, at 3995 characters. `play_full_de` is at 3999, so its edit also turns "wo das Telefon es erlaubt" into "wo möglich" on the same line. Lengths with every edit: `play_full_en` 3996, `play_full_de` 3987, `appstore_desc_en` 3996, `appstore_desc_de` 3992. Not proposed: the Agenda line still holds (it still lists today's Routines and Reminders, the missed ones and the Unsorted banner); People and Finances (obf-1280, obf-1283) work on the Person and Account the line of kinds already names; the Dashboard itself, Make a Login… (obf-1287), joining Persons (obf-1281, obf-1282) and Ask changing Notes (obf-1288) are things the listing names no list for, and Ask's network line stays true.

<!-- edit block=play_full_en status=accepted -->
Changelog 1.2.0, Changed: "Capture moved from the Agenda's "+" to the Dashboard's Quick section" (obf-1277)
```
• Text, photo and voice Notes, opened from the + button, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows one.
```
```
• Text, photo and voice Notes, opened from the Dashboard, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows one.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.2.0, Changed: "Capture moved from the Agenda's "+" to the Dashboard's Quick section" (obf-1277); "wo möglich" keeps the description under 4000 characters
```
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste, wo das Telefon es erlaubt.
```
```
• Text-, Foto- und Sprachnotizen, geöffnet über die Startseite, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste, wo möglich.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.2.0, Changed: "Capture moved from the Agenda's "+" to the Dashboard's Quick section" (obf-1277)
```
• Text, photo and voice Notes, opened from the + button, the Capture widget on the home screen and the lock screen, or the Control Center controls for voice, text and photo.
```
```
• Text, photo and voice Notes, opened from the Dashboard, the Capture widget on the home screen and the lock screen, or the Control Center controls for voice, text and photo.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.2.0, Changed: "Capture moved from the Agenda's "+" to the Dashboard's Quick section" (obf-1277)
```
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, das Widget „Erfassen“ auf Start- und Sperrbildschirm oder die Steuerelemente im Kontrollzentrum für Sprache, Text und Foto.
```
```
• Text-, Foto- und Sprachnotizen, geöffnet über die Startseite, das Widget „Erfassen“ auf Start- und Sperrbildschirm oder die Steuerelemente im Kontrollzentrum für Sprache, Text und Foto.
```

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale. Drawn anew for 1.2.0: phone frames 1 and 8, the Agenda with its row of buttons and its bar of three (obf-1279, obf-1276), and 5, the Dashboard with Quick first in place of the Agenda's "+" fan (obf-1277); tablet frames 1, 3, 4, 5 and 8, the sidebar starting with the Dashboard (obf-1276). Phone 2, 3, 4, 6 and 7 and tablet 2, 6 and 7 are reused. Feature graphic 1024 × 500, unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/phoneScreenshots/1-agenda.png · play/de-DE/images/phoneScreenshots/1-agenda.png` | 1080 × 1920 | Agenda: the row of buttons New Reminder, New Routine, New Session, Quiet today, today's Routines, two Frogs, the Unsorted banner, the bar's icons: All Routines, Month calendar, Running |
| 2 | `play/en-US/images/phoneScreenshots/2-capture.png · play/de-DE/images/phoneScreenshots/2-capture.png` | 1080 × 1920 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `play/en-US/images/phoneScreenshots/3-diary.png · play/de-DE/images/phoneScreenshots/3-diary.png` | 1080 × 1920 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `play/en-US/images/phoneScreenshots/4-editor.png · play/de-DE/images/phoneScreenshots/4-editor.png` | 1080 × 1920 | Note editor: Undo, Redo and Find in the top bar, dated parts under tear lines, the groups at the bottom |
| 5 | `play/en-US/images/phoneScreenshots/5-fan.png · play/de-DE/images/phoneScreenshots/5-fan.png` | 1080 × 1920 | The Dashboard: Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `play/en-US/images/phoneScreenshots/6-alarm.png · play/de-DE/images/phoneScreenshots/6-alarm.png` | 1080 × 1920 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/phoneScreenshots/7-history.png · play/de-DE/images/phoneScreenshots/7-history.png` | 1080 × 1920 | Routine history with Streak and Adherence |
| 8 | `play/en-US/images/phoneScreenshots/8-dark.png · play/de-DE/images/phoneScreenshots/8-dark.png` | 1080 × 1920 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: All Routines, Month calendar, Running |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/tenInchScreenshots/1-agenda.png · play/de-DE/images/tenInchScreenshots/1-agenda.png` | 1440 × 2560 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda and its row of buttons |
| 2 | `play/en-US/images/tenInchScreenshots/2-capture.png · play/de-DE/images/tenInchScreenshots/2-capture.png` | 1440 × 2560 | The quick note over the sidebar layout |
| 3 | `play/en-US/images/tenInchScreenshots/3-diary.png · play/de-DE/images/tenInchScreenshots/3-diary.png` | 1440 × 2560 | An Area's diary of Note cards beside the sidebar |
| 4 | `play/en-US/images/tenInchScreenshots/4-editor.png · play/de-DE/images/tenInchScreenshots/4-editor.png` | 1440 × 2560 | The Note editor as a dialog over the list, its groups as tabs at the bottom |
| 5 | `play/en-US/images/tenInchScreenshots/5-fan.png · play/de-DE/images/tenInchScreenshots/5-fan.png` | 1440 × 2560 | The Dashboard, Quick first, beside the sidebar |
| 6 | `play/en-US/images/tenInchScreenshots/6-alarm.png · play/de-DE/images/tenInchScreenshots/6-alarm.png` | 1440 × 2560 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/tenInchScreenshots/7-history.png · play/de-DE/images/tenInchScreenshots/7-history.png` | 1440 × 2560 | Routine history beside the sidebar |
| 8 | `play/en-US/images/tenInchScreenshots/8-dark.png · play/de-DE/images/tenInchScreenshots/8-dark.png` | 1440 × 2560 | The sidebar layout in the dark theme |

## Screenshots: App Store

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale. Drawn anew for 1.2.0: iPhone frames 1 and 8, the Agenda with its row of buttons and its bar of three (obf-1279, obf-1276), and 5, the Dashboard with Quick first in place of the Agenda's "+" fan (obf-1277); iPad frames 1, 3, 4, 5 and 8, the sidebar starting with the Dashboard (obf-1276). iPhone 2, 3, 4, 6 and 7 and iPad 2, 6 and 7 are reused.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/1-agenda.png` | 1320 × 2868 | Agenda: the row of buttons New Reminder, New Routine, New Session, Quiet today, today's Routines, two Frogs, the Unsorted banner, the bar's icons: All Routines, Month calendar, Running |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/2-capture.png` | 1320 × 2868 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/3-diary.png` | 1320 × 2868 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/4-editor.png` | 1320 × 2868 | Note editor: Undo, Redo and Find in the top bar, dated parts under tear lines, the groups folded on the bar at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/5-fan.png` | 1320 × 2868 | The Dashboard: Quick (Text, Voice, Photo, Gallery, Paste, File, Editor, Reminder), Favourites, then Go to with Agenda, Areas, People, Finances, Logins, Tallies |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/6-routines.png` | 1320 × 2868 | All Routines and Reminders with New Routine or Reminder and New Session in the bar, the Cupertino back arrow |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/7-history.png` | 1320 × 2868 | Routine history with Streak and Adherence |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/8-dark.png` | 1320 × 2868 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: All Routines, Month calendar, Running |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/1-agenda.png` | 2064 × 2752 | The sidebar (Dashboard, Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda and its row of buttons New Reminder, New Routine, New Session, Quiet today |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/2-capture.png` | 2064 × 2752 | The quick note over the sidebar layout |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/3-diary.png` | 2064 × 2752 | An Area's diary of Note cards beside the sidebar, which starts with the Dashboard |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/4-editor.png` | 2064 × 2752 | The Note editor as a dialog over the list, its groups This Note, Add, Share, Tidy as tabs at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/5-fan.png` | 2064 × 2752 | The Dashboard, Quick first, beside the sidebar |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/6-routines.png` | 2064 × 2752 | All Routines and Reminders beside the sidebar |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/7-history.png` | 2064 × 2752 | Routine history beside the sidebar |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/8-dark.png` | 2064 × 2752 | The sidebar layout in the dark theme, the sidebar starting with the Dashboard |

## Play Console, in order

1. Testing, Internal testing: the tag pipeline uploads the AAB; open the new release.
2. Release notes: en-US and de-DE from above, inside the language tags the console shows.
3. Next, then review, then Start rollout to Internal testing, then promote.
4. Store listing: paste the full descriptions en-US and de-DE from above where the console still shows an older text or an edit below is accepted; nothing uploads them.
5. Store listing: replace phone screenshots 1, 5 and 8 and replace tablet screenshots 1, 3, 4, 5 and 8 from above.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames 1, 5 and 8 (iPhone 6.9″) and Replace iPad frames 1, 3, 4, 5 and 8 (iPad 13″) from above, as `deliver` skips the screenshots.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
