# Release notes 1.0.1

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.0.1" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md) and [OLDER_CHANGES.md](../OLDER_CHANGES.md).

## Summary

Version 1.0.1. Live: 0.11.0 on Google Play and on the App Store, read with `live.py` on 2026-12-05 (the public versions; whether 1.0.0 sits on a test track or in review was not read). 1.0.0 is live in neither store. Every text here describes the `## [1.0.0]` section of OLDER_CHANGES.md and the `## [1.0.1]` section of the changelog against 0.11.0, so a keeper on 0.11.0 reads 1.0.0's Logins, Legacy Contacts, Grooming, Favourites, Select all, covered text, the richer formatted text, the phone's Ask straight to the provider and the Agenda bar, with 1.0.1's additions folded in: Ask's conversation kept until Start over, Earlier questions, the chat bubbles, answers about the app from the user guide, Ask listing Notes and reading a Tally's entries, Grooming merging same-named Areas and Topics, a taken Area or Topic name refused, and the fixes a 0.11.0 keeper could hit (a Tally opened from a link, Another one in a Session, the help Area after pairing). 1.0.1 entries that only correct what 1.0.0 brought (Logins no longer offered to merge, the What's new of a test build, the tips for 1.0.0's things and where they land) are folded into those things or left out. Desktop-only entries (the watchdog and hang report, the AI port and AI Tasks back with "Keep the port open", the Ask panel's text size, Up and Down in Ask's field, a drag over a card's text, an AI Task's Note as formatted text) stay out of the store texts. Autofill, passkeys and the Passwords and passkeys row are Android only: they stay out of every App Store text. Listing: 1.0.1 brings no edit; lines for Logins and Legacy Contacts (1.0.0) were added after the user's decision of 2026-12-05, every edit below accepted by the user the same day and applied to the blocks and the fastlane files. The blocks are the fastlane files with every accepted edit; Google Play's live description still lacks the edits accepted for 0.7.0 (Heads-ups), 0.9.0 (AXT files) and 1.0.0 (what Ask sends, two lines shortened) and the German shortenings that made room, and the App Store's live English description lacks only the 1.0.0 edits (its German description was not read: the lookup reads the US store). So the Play descriptions are pasted, and the App Store's go up with the submitting dispatch. Frames reused: no 1.0.1 change reaches a page on a store frame (the tips are never on a frame, obf-1043; the Tally card is not on frame 4), so the sets drawn for 1.0.0 are current at HEAD. As 1.0.0 is live in neither store, the sets above still go up wherever the listing does not show them yet (1.0.0 drew 1, 4, 5, 8 of every set and the App Store's 6 anew).

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 0.11.0 (1.0.0 not live)
live_appstore: 0.11.0 (1.0.0 not live)
head: 1.0.1
sections: 1.0.0, 1.0.1
frames: reused
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• Logins: passwords, one-time codes, import from password apps.
• Android: Autofill, and passkeys in the browser from Android 14.
• Legacy Contacts open your sealed Backups with their Legacy Sheet.
• Grooming, Favourites, Select all and covered text.
• Text: underline, colours, sizes, highlights, photos, rings and arrows.
• Ask keeps its answers until Start over and lists Earlier questions.
Changed
• Ask goes straight to your provider.
• A taken Area or Topic name is refused.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Zugänge: Passwörter, Einmalcodes, Import aus Passwort-Apps.
• Android: Autofill, Passkeys im Browser ab Android 14.
• Nachlasskontakte öffnen Sicherungen per Nachlassblatt.
• Aufräumen, Favoriten, Alle auswählen und verdeckter Text.
• Text: Unterstreichen, Farben, Größen, Hervorhebung, Fotos, Einkreisen, Pfeile.
• Fragen behält Antworten bis Neu beginnen, zeigt Frühere Fragen.
Geändert
• Fragen geht direkt an deinen Anbieter.
• Vergebene Namen für Bereich oder Thema werden abgelehnt.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
Logins keep your passwords: addresses, a username, a covered password, a generator and the one-time code of a site, which shows with its time left. Password exports of other apps come in as Logins, and an export asks whether passwords go along.

Legacy Contacts: a person you trust receives your Backups sealed for them and can open them only with their printed Legacy Sheet. They open a held legacy in a space of its own and take Areas over into their Notes.

Grooming finds exact duplicates, empty Notes, done Checklists, older versions and Notes about one subject, and tidies or merges each group when you ask. It also offers to merge two Areas, or two Topics of one Area, with the same name and shared with the same people. A name another Area, or another Topic of the same Area, already has is refused, whatever its case. Favourites put your starred Areas, Topics and Notes at the top.

Formatted text has underline, six colours, four sizes and highlights. Photos sit between paragraphs, rings and arrows mark words and move with them, and covered text stays hidden until tapped. Enter continues a list, Backspace takes the mark off, and one picker sets a line's kind.

Ask now asks the provider you enter, straight from the phone. Each question stands at the right in a bubble with its answer below, as in a chat app, and the conversation stays on the Device until Start over. Earlier questions lists the last 100. Asked about the app itself, Ask answers from the user guide with a link to its section; it can also list Notes by title, kind, place and time, and read a Tally's latest entries. Report answer opens a mail about an answer.

Select all ticks every card the list shows. A Tally with a Check field shows when it was last ticked and counts per week, month and year. The Agenda's bar fits a narrow phone: New Routine and New Session moved to All Routines and Reminders. A green ! answers every tap that does something. A recording and its Transcript are removed each on its own. Tips explain the new things once.

A Tally opened from a link shows its chart and its latest entries above its setup. Another one in a Session goes round the whole pool again instead of switching between two Tallies. After pairing two Devices with their own Profiles, the help Area "Old Brain Fix" shows only once.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Zugänge bewahren deine Passwörter: Adressen, Benutzername, ein verdecktes Passwort, ein Generator und der Einmalcode einer Seite, der mit seiner Restzeit erscheint. Passwort-Exporte anderer Apps kommen als Zugänge herein, und ein Export fragt, ob die Passwörter mitgehen.

Nachlasskontakte: Eine Person deines Vertrauens erhält deine Sicherungen für sie versiegelt und öffnet sie nur mit ihrem gedruckten Nachlassblatt. Einen gehaltenen Nachlass öffnet sie in einem eigenen Bereich und übernimmt Bereiche in ihre Notizen.

Aufräumen findet genaue Doppel, leere Notizen, erledigte Checklisten, ältere Fassungen und Notizen zu einem Thema und räumt jede Gruppe auf oder führt sie zusammen, wenn du es willst. Es bietet auch an, zwei Bereiche oder zwei Themen eines Bereichs zusammenzuführen, die gleich heißen und mit denselben Personen geteilt sind. Einen Namen, den schon ein anderer Bereich oder ein anderes Thema desselben Bereichs trägt, weist die App ab, auch in anderer Schreibweise. Favoriten stellen deine markierten Bereiche, Themen und Notizen nach oben.

Formatierter Text kann Unterstreichen, sechs Farben, vier Größen und Hervorhebung. Fotos stehen zwischen Absätzen, Einkreisen und Pfeile markieren Wörter und wandern mit ihnen, und verdeckter Text bleibt verborgen, bis man tippt. Enter setzt eine Liste fort, Rücktaste nimmt die Markierung weg, und eine Auswahl setzt die Art einer Zeile.

Fragen geht jetzt vom Telefon direkt an deinen eingetragenen Anbieter. Jede Frage steht rechts in einer Sprechblase, ihre Antwort darunter, wie in einer Chat-App, und das Gespräch bleibt auf dem Gerät bis Neu beginnen. Frühere Fragen zeigt die letzten 100. Bei Fragen zur App selbst antwortet Fragen aus der Anleitung mit einem Link zum Abschnitt; außerdem listet es Notizen nach Titel, Art, Ort und Zeit auf und liest die neuesten Einträge einer Strichliste. Antwort melden öffnet eine Mail zu einer Antwort.

Alle auswählen hakt jede Karte an, die die Liste zeigt. Eine Strichliste mit einem Feld zum Abhaken zeigt, wann zuletzt abgehakt wurde, und zählt pro Woche, Monat und Jahr. Die Leiste der Agenda passt auf ein schmales Telefon: Neue Routine und Neue Einheit stehen jetzt unter Alle Routinen und Erinnerungen. Ein grünes ! antwortet auf jeden Tipp, der etwas tut. Eine Aufnahme und ihr Transkript werden jedes für sich entfernt. Tipps erklären das Neue einmal.

Eine Strichliste, die ein Link öffnet, zeigt ihr Diagramm und ihre neuesten Einträge über ihrer Einrichtung. „Noch eine“ in einer Einheit geht wieder den ganzen Vorrat durch, statt zwischen zwei Strichlisten zu wechseln. Nach dem Koppeln zweier Geräte mit eigenen Profilen erscheint der Hilfe-Bereich „Old Brain Fix“ nur noch einmal.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Ask a few questions, follow a link in an answer, leave and restart the app: the conversation stays until Start over, and Earlier questions lists the questions.
• Ask something about the app itself: the answer comes from the user guide with a link to its section. Ask for the Notes of an Area by title or time, and for a Tally's entries of the last week.
• Rename an Area to another Area's name in a different case: it is refused. Two same-named Areas shared with the same people: Grooming offers to merge them.
• Open a Tally from a link: its chart and latest entries show above its setup. In a Session, tap Another one until every Tally came: it goes round the whole pool again.
• Android: Settings, Passwords and passkeys says what is on and opens Android's list of providers.
Known
• Ask on the phone only reads; it changes no Notes.
• Autofill and passkeys are not on the iPhone yet.
• Passkeys work in browsers only, not in other apps.
• A passkey saved while the app is open shows after the next sync or a restart.
• Restoring a Backup with Add brings Logins back without their passkeys.
```

## Play: listing

The text in `fastlane/metadata/android/`, verbatim, with every accepted edit. Google Play still shows the text before the edits accepted for 0.7.0 (Heads-ups), 0.9.0 (AXT files) and 1.0.0 (what Ask sends, two lines shortened), and before the German shortenings that made room; nothing uploads it, so the full descriptions are pasted. Changed only through an accepted edit below.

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
• Text, photo and voice Notes, opened from the + button, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows one.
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
• A Note can become a Checklist, a Shopping List whose items come back after a set time, a Tally with entries and charts, or a Session that picks Tallies. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.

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
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill them into apps and the browser (Autofill).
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
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste, wo das Telefon es erlaubt.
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
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste oder Einheit werden. Ihr Text lässt sich mit Überschriften, Listen, Tabellen und Statuskästchen formatieren.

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
• Zugänge: Passwörter, Einmalcodes und ab Android 14 Passkeys; Autofill in Apps und Browser.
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

The text in `fastlane/metadata/ios/`, verbatim. The App Store still shows 0.11.0's description, without the 1.0.0 edits (what Ask sends, the starter-set sentence taken out); the submitting dispatch's `fastlane deliver` uploads the files. Changed only through an accepted edit below.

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
• Text, photo and voice Notes, opened from the + button, the Capture widget on the home screen and the lock screen, or the Control Center controls for voice, text and photo.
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
• A Note can become a Checklist, a Shopping List whose items come back, a Tally or a Session. Its text can be formatted with headings, lists, tables, boxes to tick and links that open other Notes and places in the app.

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
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, das Widget „Erfassen“ auf Start- und Sperrbildschirm oder die Steuerelemente im Kontrollzentrum für Sprache, Text und Foto.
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
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste oder Einheit werden. Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.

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

One per changed listing line. The accepted ones are carried over from 1.0.0, which is live in neither store: accepted by the user on 2026-12-04 and applied to their blocks and the fastlane files. The rest follow the user's decision of 2026-12-05 that the listing names Logins and Legacy Contacts (both 1.0.0), one line each under Privacy and security of all four descriptions; the App Store lines name neither Autofill nor passkeys. Each shortening is its own edit, made only where a description would pass 4000 characters. Accepted by the user on 2026-12-05 and applied: `play_full_en` 3998, `play_full_de` 3992, `appstore_desc_en` 3973, `appstore_desc_de` 3995. 1.0.1 itself brings no edit: no listing line is made untrue (the network sentence still holds: answers about the app come from the bundled user guide, and listing Notes and reading a Tally are what the AI model reads), and Ask's Earlier questions, the chat bubbles, Grooming's merge of same-named Areas and the refused taken names are things the listing names no list for.

<!-- edit block=play_full_en status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Text in photos and screenshots is recognised on the device with RustO, German letters and the euro sign included.
```
```
• Text in photos and screenshots is recognised on the device with RustO.
```

<!-- edit block=play_full_en status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health. A starter set of Areas is offered at first start.
```
```
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health.
```

<!-- edit block=play_full_en status=accepted -->
Changelog 1.0.0, Changed: "The privacy policy and the store texts say what Ask sends to the provider you enter" (obf-1194)
```
• The app uses the network only for sync, for questions to your own desktop and for the speech model download.
```
```
• The app uses the network only for sync, the speech model download and Ask: your question and the Notes the AI model reads go to the provider you entered.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Text in Fotos und Screenshots wird auf dem Gerät mit RustO erkannt, auch Umlaute, ß und €.
```
```
• Text in Fotos und Screenshots wird auf dem Gerät mit RustO erkannt.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln. Beim ersten Start gibt es eine Auswahl an Bereichen.
```
```
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.0.0, Changed: "The privacy policy and the store texts say what Ask sends to the provider you enter" (obf-1194)
```
• Die App nutzt das Netzwerk nur für den Abgleich, für Fragen an den eigenen Desktop und den Download des Sprachmodells.
```
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health. A starter set of Areas is offered at first start.
```
```
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.0.0, Changed: "The privacy policy and the store texts say what Ask sends to the provider you enter" (obf-1194)
```
• The app uses the network only for sync, for questions to your own desktop and for the speech model download.
```
```
• The app uses the network only for sync, the speech model download and Ask: your question and the Notes the AI model reads go to the provider you entered.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.0.0, Changed: obf-1194, the line shortened to keep the description under 4000 characters for the Ask sentence (obf-1194)
```
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln. Beim ersten Start gibt es eine Auswahl an Bereichen.
```
```
• Notizen werden in Bereiche und Themen (zwei Ebenen) einsortiert, jeweils mit Farbe und Symbol; #Wörter wie #leben/gesundheit lassen sich verschachteln.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.0.0, Changed: "The privacy policy and the store texts say what Ask sends to the provider you enter" (obf-1194)
```
• Die App nutzt das Netzwerk nur für den Abgleich, für Fragen an den eigenen Desktop und den Download des Sprachmodells.
```
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
```

<!-- edit block=play_full_en status=accepted -->
Changelog 1.0.0, Added: "Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop" (obf-1195; with obf-1196, obf-1197, obf-1198), the listing names it as the user decided on 2026-12-05
```
• Optional App Lock (PIN, fingerprint) and Area Locks. Capture and alarms keep working while locked.
```
```
• Optional App Lock (PIN, fingerprint) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill them into apps and the browser (Autofill).
```

<!-- edit block=play_full_en status=accepted -->
Changelog 1.0.0, Added: "Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet" (obf-1201), the listing names it as the user decided on 2026-12-05
```
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. Optionally, Android's backup to Google stores the encrypted Backup file and nothing else.
```
```
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. Optionally, Android's backup to Google stores the encrypted Backup file and nothing else.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: no account and no server stay named under Privacy and security.
```
Old Brain Fix is a note and reminder app for Android. A desktop app for Linux, Windows and macOS uses the same data. There is no account and no server; all data is stored on the user's own devices.
```
```
Old Brain Fix is a note and reminder app for Android. A desktop app for Linux, Windows and macOS uses the same data. All data is stored on the user's own devices.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• A Note can become a Checklist, a Shopping List whose items come back after a set number of days, weeks, months or years, a Tally with entries and charts, or a Session that picks Tallies. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.
```
```
• A Note can become a Checklist, a Shopping List whose items come back after a set time, a Tally with entries and charts, or a Session that picks Tallies. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Alarms ring at the exact minute, also on the lock screen, and are restored after a restart. This requires the "Alarms & reminders" permission.
```
```
• Alarms ring at the exact minute, also on the lock screen, and survive a restart. This requires the "Alarms & reminders" permission.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the App Store description's wording.
```
• The Agenda lists today's Routines and Reminders, missed ones and the number of Unsorted Notes. It is also available as a home-screen widget.
```
```
• The Agenda lists today's Routines and Reminders, missed ones and the number of Unsorted Notes. It is also a home-screen widget.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the App Store description's wording.
```
• A Note can be sent to another person as a file, together with its Routines and Reminders. The receiver can accept or decline it.
```
```
• A Note can be sent to another person as a file, with its Routines and Reminders, to accept or decline.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Each Note records the time of capture. Optional: the location (shown as a Named Place such as "Home" when one matches), the current calendar event and the connected Bluetooth device.
```
```
• Each Note records the time of capture. Optional: the location (as a Named Place such as "Home"), the current calendar event and the connected Bluetooth device.
```

<!-- edit block=play_full_en status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Text, photo and voice Notes, opened from the + button, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows assigning one.
```
```
• Text, photo and voice Notes, opened from the + button, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows one.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.0.0, Added: "Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop" (obf-1195; with obf-1196, obf-1197, obf-1198), the listing names it as the user decided on 2026-12-05
```
• Optionale App-Sperre (PIN, Fingerabdruck) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
```
```
• Optionale App-Sperre (PIN, Fingerabdruck) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter, Einmalcodes und ab Android 14 Passkeys; Autofill in Apps und Browser.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.0.0, Added: "Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet" (obf-1201), the listing names it as the user decided on 2026-12-05
```
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die Android-Sicherung bei Google speichert optional nur die verschlüsselte Datei.
```
```
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die Android-Sicherung bei Google speichert optional nur die verschlüsselte Datei.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: no account and no server stay named under Privacy and security.
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für Android. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Es gibt kein Konto und keinen Server; alle Daten liegen auf den eigenen Geräten.
```
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für Android. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Alle Daten liegen auf den eigenen Geräten.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“, wenn einer passt), den laufenden Kalendertermin und das verbundene Bluetooth-Gerät.
```
```
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“), den laufenden Kalendertermin und das verbundene Bluetooth-Gerät.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Alarme klingeln minutengenau, auch auf dem Sperrbildschirm, und werden nach einem Neustart wiederhergestellt. Dafür ist die Berechtigung „Wecker und Erinnerungen“ nötig.
```
```
• Alarme klingeln minutengenau, auch auf dem Sperrbildschirm, und überstehen einen Neustart. Dafür ist die Berechtigung „Wecker und Erinnerungen“ nötig.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Dein Profil vereint alle deine Geräte. Name, eindeutiger Code und optionales Bild stehen an den Notizen, die du mit anderen teilst.
```
```
• Dein Profil vereint alle deine Geräte. Name, eindeutiger Code und optionales Bild stehen an den Notizen, die du teilst.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the app's button names Erledigt and Später, and Min. for Minuten.
```
• Ein Alarm, der weder erledigt noch verschoben wird, klingelt in festem Abstand erneut (Erneut erinnern, Standard 10 Minuten), optional nach einer einstellbaren Zahl von Wiederholungen als Vollbild-Alarm mit Ton.
```
```
• Ein Alarm ohne Erledigt oder Später klingelt in festem Abstand erneut (Erneut erinnern, Standard 10 Min.), optional nach einstellbar vielen Wiederholungen als Vollbild-Alarm mit Ton.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Telefon und Desktop gleichen sich direkt im lokalen Netz ab (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner wie Syncthing oder Nextcloud (Ende-zu-Ende-verschlüsselt) oder über eine verschlüsselte Datei, die eine beliebige App verschickt.
```
```
• Telefon und Desktop gleichen sich direkt im lokalen Netz ab (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner wie Syncthing oder Nextcloud (Ende-zu-Ende-verschlüsselt) oder per verschlüsselter Datei über jede App.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Routinen und Erinnerungen können in einen Gerätekalender geschrieben oder als ICS-Datei exportiert werden.
```
```
• Routinen und Erinnerungen lassen sich in einen Gerätekalender schreiben oder als ICS-Datei exportieren.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl der unsortierten Notizen. Sie gibt es auch als Widget.
```
```
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl unsortierter Notizen. Sie gibt es auch als Widget.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Wiederholungsregel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
```
```
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Regel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
```

<!-- edit block=play_full_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the Ask settings are where the provider is entered.
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
```
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.0.0, Added: "Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop" (obf-1195; with obf-1196, obf-1199), the listing names it as the user decided on 2026-12-05
```
• Optional App Lock (PIN, Face ID or Touch ID) and Area Locks. Capture and alarms keep working while locked.
```
```
• Optional App Lock (PIN, Face ID or Touch ID) and Area Locks. Capture and alarms keep working while locked.
• Logins keep passwords and one-time codes and take in the password exports of other apps.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.0.0, Added: "Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet" (obf-1201), the listing names it as the user decided on 2026-12-05
```
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. The iPhone's own backup leaves the app's data out.
```
```
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. The iPhone's own backup leaves the app's data out.
• Legacy Contacts open your Backups, sealed for them, only with their printed Legacy Sheet.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.0.0, Added: "Logins: a kind for passwords with addresses, username, a covered password and a generator, on the phone and the desktop" (obf-1195; with obf-1196, obf-1199), the listing names it as the user decided on 2026-12-05
```
• Optionale App-Sperre (PIN, Face ID oder Touch ID) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
```
```
• Optionale App-Sperre (PIN, Face ID oder Touch ID) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Zugänge: Passwörter und Einmalcodes, auch aus Passwort-Exporten anderer Apps.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.0.0, Added: "Legacy contacts: another person's Device receives your Backups sealed for them and opens them only with their printed Legacy Sheet" (obf-1201), the listing names it as the user decided on 2026-12-05
```
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die iPhone-Datensicherung lässt die Daten der App aus.
```
```
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die iPhone-Datensicherung lässt die Daten der App aus.
• Nachlasskontakte öffnen für sie versiegelte Sicherungen nur mit ihrem Nachlassblatt.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: no account and no server stay named under Privacy and security.
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für iPhone und iPad. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Es gibt kein Konto und keinen Server; alle Daten liegen auf den eigenen Geräten.
```
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für iPhone und iPad. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Alle Daten liegen auf den eigenen Geräten.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“, wenn einer passt), den laufenden Kalendertermin und das Auto oder die Kopfhörer, über die der Ton läuft.
```
```
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“), den laufenden Kalendertermin und das Auto oder die Kopfhörer, über die der Ton läuft.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the app's button names Erledigt and Später, and Min. for Minuten.
```
• Eine Benachrichtigung, die weder erledigt noch verschoben wird, kommt in festem Abstand wieder (Erneut erinnern, Standard 10 Minuten), optional klingelt sie nach einer einstellbaren Zahl von Wiederholungen als iPhone-Alarm, auch im Stummmodus und im Fokus.
```
```
• Eine Benachrichtigung ohne Erledigt oder Später kommt in festem Abstand wieder (Erneut erinnern, Standard 10 Min.), optional klingelt sie nach einstellbar vielen Wiederholungen als iPhone-Alarm, auch im Stummmodus und im Fokus.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Deine Geräte gleichen sich direkt im lokalen Netz ab, solange die App offen ist (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner in iCloud Drive oder Möbius Sync (Ende-zu-Ende-verschlüsselt) oder über eine verschlüsselte Datei, die eine beliebige App verschickt.
```
```
• Deine Geräte gleichen sich direkt im lokalen Netz ab, solange die App offen ist (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner in iCloud Drive oder Möbius Sync (Ende-zu-Ende-verschlüsselt) oder per verschlüsselter Datei über jede App.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the Play description's wording.
```
• Eine Notiz kann samt Routinen und Erinnerungen als Datei an eine andere Person geschickt werden, die sie annimmt oder ablehnt.
```
```
• Eine Notiz geht samt Routinen und Erinnerungen als Datei an eine Person, die sie annimmt oder ablehnt.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl der unsortierten Notizen. Sie ist auch ein Widget, dessen Kästchen sich ohne die App abhaken lassen.
```
```
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl unsortierter Notizen. Sie ist auch ein Widget, dessen Kästchen sich ohne die App abhaken lassen.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Wiederholungsregel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
```
```
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Regel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content: the Ask settings are where the provider is entered.
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
```
```
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen Anbieter.
```

<!-- edit block=appstore_desc_de status=accepted -->
Shortening to make room for the Logins and Legacy Contacts lines, same content.
```
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten Start der App im Erfassen.
```
```
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten App-Start im Erfassen.
```

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale, reused: no 1.0.1 change reaches a page on them. They were drawn for 1.0.0 (frames 1, 5 and 8 for the Agenda bar, frame 4 for the Note editor's kind picker and Favourite switch), which is live in no store. Feature graphic 1024 × 500, unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/phoneScreenshots/1-agenda.png · play/de-DE/images/phoneScreenshots/1-agenda.png` | 1080 × 1920 | Agenda: today's Routines, two Frogs, the Unsorted banner, the folder, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |
| 2 | `play/en-US/images/phoneScreenshots/2-capture.png · play/de-DE/images/phoneScreenshots/2-capture.png` | 1080 × 1920 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `play/en-US/images/phoneScreenshots/3-diary.png · play/de-DE/images/phoneScreenshots/3-diary.png` | 1080 × 1920 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `play/en-US/images/phoneScreenshots/4-editor.png · play/de-DE/images/phoneScreenshots/4-editor.png` | 1080 × 1920 | Note editor: Undo, Redo and Find in the bar, dated parts under tear lines, This Note with the kind picker and the Favourite switch, Add |
| 5 | `play/en-US/images/phoneScreenshots/5-fan.png · play/de-DE/images/phoneScreenshots/5-fan.png` | 1080 × 1920 | The Agenda's "+" fanned out under the bar's icons: Editor, File, Paste, Gallery, Photo, Voice, Text |
| 6 | `play/en-US/images/phoneScreenshots/6-alarm.png · play/de-DE/images/phoneScreenshots/6-alarm.png` | 1080 × 1920 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/phoneScreenshots/7-history.png · play/de-DE/images/phoneScreenshots/7-history.png` | 1080 × 1920 | Routine history with Streak and Adherence |
| 8 | `play/en-US/images/phoneScreenshots/8-dark.png · play/de-DE/images/phoneScreenshots/8-dark.png` | 1080 × 1920 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/tenInchScreenshots/1-agenda.png · play/de-DE/images/tenInchScreenshots/1-agenda.png` | 1440 × 2560 | The sidebar (Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its bar's icons without New Reminder and ⋮ |
| 2 | `play/en-US/images/tenInchScreenshots/2-capture.png · play/de-DE/images/tenInchScreenshots/2-capture.png` | 1440 × 2560 | The quick note over the sidebar layout |
| 3 | `play/en-US/images/tenInchScreenshots/3-diary.png · play/de-DE/images/tenInchScreenshots/3-diary.png` | 1440 × 2560 | An Area's diary of Note cards beside the sidebar |
| 4 | `play/en-US/images/tenInchScreenshots/4-editor.png · play/de-DE/images/tenInchScreenshots/4-editor.png` | 1440 × 2560 | The Note editor as a dialog over the list: This Note with the kind picker and the Favourite switch, Add, Share, Tidy |
| 5 | `play/en-US/images/tenInchScreenshots/5-fan.png · play/de-DE/images/tenInchScreenshots/5-fan.png` | 1440 × 2560 | The Agenda's "+" fanned out beside the sidebar, under the bar's icons |
| 6 | `play/en-US/images/tenInchScreenshots/6-alarm.png · play/de-DE/images/tenInchScreenshots/6-alarm.png` | 1440 × 2560 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/tenInchScreenshots/7-history.png · play/de-DE/images/tenInchScreenshots/7-history.png` | 1440 × 2560 | Routine history beside the sidebar |
| 8 | `play/en-US/images/tenInchScreenshots/8-dark.png · play/de-DE/images/tenInchScreenshots/8-dark.png` | 1440 × 2560 | The sidebar layout in the dark theme, the bar's icons without ⋮ |

## Screenshots: App Store

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale, reused: no 1.0.1 change reaches a page on them. They were drawn for 1.0.0 (frames 1, 5 and 8 for the Agenda bar, frame 4 for the Note editor's kind picker and Favourite switch, frame 6 for the new buttons of All Routines and Reminders), which is live in no store.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/1-agenda.png` | 1320 × 2868 | Agenda: today's Routines, two Frogs, the Unsorted banner, the folder, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/2-capture.png` | 1320 × 2868 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/3-diary.png` | 1320 × 2868 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/4-editor.png` | 1320 × 2868 | Note editor: Undo, Redo and Find in the bar, dated parts under tear lines, This Note with the kind picker and the Favourite switch, Add |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/5-fan.png` | 1320 × 2868 | The Agenda's "+" fanned out under the bar's icons: Editor, File, Paste, Gallery, Photo, Voice, Text |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/6-routines.png` | 1320 × 2868 | All Routines and Reminders with New Routine or Reminder and New Session in the bar, the Cupertino back arrow |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/7-history.png` | 1320 × 2868 | Routine history with Streak and Adherence |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/8-dark.png` | 1320 × 2868 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/1-agenda.png` | 2064 × 2752 | The sidebar (Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its bar's icons without New Reminder and ⋮ |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/2-capture.png` | 2064 × 2752 | The quick note over the sidebar layout |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/3-diary.png` | 2064 × 2752 | An Area's diary of Note cards beside the sidebar |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/4-editor.png` | 2064 × 2752 | The Note editor as a dialog over the list: This Note with the kind picker and the Favourite switch, Add, Share, Tidy |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/5-fan.png` | 2064 × 2752 | The Agenda's "+" fanned out beside the sidebar, under the bar's icons |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/6-routines.png` | 2064 × 2752 | All Routines and Reminders full screen, New Routine or Reminder and New Session in the bar |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/7-history.png` | 2064 × 2752 | Routine history beside the sidebar |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/8-dark.png` | 2064 × 2752 | The sidebar layout in the dark theme, the bar's icons without ⋮ |

## Play Console, in order

1. Testing, Internal testing: the tag pipeline uploads the AAB; open the new release.
2. Release notes: en-US and de-DE from above, inside the language tags the console shows.
3. Next, then review, then Start rollout to Internal testing, then promote.
4. Store listing: replace phone screenshots none and replace tablet screenshots none for 1.0.1. Where the listing does not show the sets above yet (1.0.0 is live in no store; it drew phone and tablet 1, 4, 5 and 8 anew), upload them from above in en-US and de-DE.
5. Store listing: paste the full descriptions en-US and de-DE from above; Google Play still shows the text before the accepted edits, and nothing uploads them.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames none (iPhone 6.9″) and Replace iPad frames none (iPad 13″) for 1.0.1. Where App Store Connect does not show the sets above yet (1.0.0 is live in no store; it drew iPhone and iPad 1, 4, 5, 6 and 8 anew), upload them from above in English and German; `deliver` skips the screenshots.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
