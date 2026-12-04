# Release notes 1.0.0

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.0.0" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md).

## Summary

Version 1.0.0. Live: 0.11.0 on Google Play and on the App Store, read with `live.py` on 2026-12-04. Every text here describes the `## [1.0.0]` section against 0.11.0: Logins with one-time codes and the password import and export choice, Android's Autofill and passkeys, Legacy Contacts, Grooming, Favourites, the richer formatted text (underline, colours, sizes, highlights, photos, rings and arrows, covered text), Select all, the Check field of a Tally, Report answer, the phone's Ask straight to the provider, the kind picker, lists as in usual editors, the Agenda bar on a narrow phone, the green ! on every tap, and a recording removed apart from its Transcript. Desktop-only entries (text selection and rich Copy, the unsaved-text restore, Replace and Outline, the reading card, the sticky format bar, typing in long Notes, Ctrl+K, the selection bar, the AI port's removal) stay out of the store texts. Autofill and passkeys are Android only: they stay out of every App Store text. Listing: the obf-1194 lines on what Ask sends and two lines shortened to make room, accepted on 2026-12-04. Frames: 1, 4, 5 and 8 of every set drawn anew, and the App Store's 6: the Agenda bar, the Note editor's Favourite switch and All Routines' new buttons changed.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 0.11.0
live_appstore: 0.11.0
head: 1.0.0
sections: 1.0.0
frames: regenerated
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• Logins: passwords, one-time codes, and an import from other password apps.
• On Android: Autofill, and passkeys in the browser from Android 14.
• Legacy Contacts open your sealed Backups with their Legacy Sheet.
• Grooming, Favourites, Select all and covered text.
• Text: underline, colours, sizes, highlights, photos, rings and arrows.
Changed
• Ask asks the provider you enter, straight from the phone.
• One picker for a line's kind; lists work as in usual editors.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Zugänge: Passwörter, Einmalcodes und Import aus anderen Passwort-Apps.
• Unter Android: Autofill und Passkeys im Browser ab Android 14.
• Nachlasskontakte öffnen deine Sicherungen mit ihrem Nachlassblatt.
• Aufräumen, Favoriten, Alle auswählen und verdeckter Text.
• Text: Unterstreichen, Farben, Größen, Hervorhebung, Fotos, Einkreisen und Pfeile.
Geändert
• Fragen geht vom Telefon direkt an deinen Anbieter.
• Eine Auswahl für die Art einer Zeile; Listen wie in Editoren üblich.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
Logins keep your passwords: addresses, a username, a covered password, a generator and the one-time code of a site, which shows with its time left. Password exports of other apps come in as Logins, and an export asks whether passwords go along.

Legacy Contacts: a person you trust receives your Backups sealed for them and can open them only with their printed Legacy Sheet. They open a held legacy in a space of its own and take Areas over into their Notes.

Grooming finds exact duplicates, empty Notes, done Checklists, older versions and Notes about one subject, and tidies or merges each group when you ask. Favourites put your starred Areas, Topics and Notes at the top.

Formatted text has underline, six colours, four sizes and highlights. Photos sit between paragraphs, rings and arrows mark words and move with them, and covered text stays hidden until tapped. Enter continues a list, Backspace takes the mark off, and one picker sets a line's kind.

Ask now asks the provider you enter, straight from the phone, and Report answer opens a mail about an answer. Select all ticks every card the list shows. A Tally with a Check field shows when it was last ticked and counts per week, month and year.

The Agenda's bar fits a narrow phone: New Routine and New Session moved to All Routines and Reminders. A green ! answers every tap that does something. A recording and its Transcript are removed each on its own.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Zugänge bewahren deine Passwörter: Adressen, Benutzername, ein verdecktes Passwort, ein Generator und der Einmalcode einer Seite, der mit seiner Restzeit erscheint. Passwort-Exporte anderer Apps kommen als Zugänge herein, und ein Export fragt, ob die Passwörter mitgehen.

Nachlasskontakte: Eine Person deines Vertrauens erhält deine Sicherungen für sie versiegelt und öffnet sie nur mit ihrem gedruckten Nachlassblatt. Einen gehaltenen Nachlass öffnet sie in einem eigenen Bereich und übernimmt Bereiche in ihre Notizen.

Aufräumen findet genaue Doppel, leere Notizen, erledigte Checklisten, ältere Fassungen und Notizen zu einem Thema und räumt jede Gruppe auf oder führt sie zusammen, wenn du es willst. Favoriten stellen deine markierten Bereiche, Themen und Notizen nach oben.

Formatierter Text kann Unterstreichen, sechs Farben, vier Größen und Hervorhebung. Fotos stehen zwischen Absätzen, Einkreisen und Pfeile markieren Wörter und wandern mit ihnen, und verdeckter Text bleibt verborgen, bis man tippt. Enter setzt eine Liste fort, Rücktaste nimmt die Markierung weg, und eine Auswahl setzt die Art einer Zeile.

Fragen geht jetzt vom Telefon direkt an deinen eingetragenen Anbieter, und Antwort melden öffnet eine Mail zu einer Antwort. Alle auswählen hakt jede Karte an, die die Liste zeigt. Eine Strichliste mit einem Feld zum Abhaken zeigt, wann zuletzt abgehakt wurde, und zählt pro Woche, Monat und Jahr.

Die Leiste der Agenda passt auf ein schmales Telefon: Neue Routine und Neue Einheit stehen jetzt unter Alle Routinen und Erinnerungen. Ein grünes ! antwortet auf jeden Tipp, der etwas tut. Eine Aufnahme und ihr Transkript werden jedes für sich entfernt.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Make a Note a Login: password, generator, and a one-time code from an otpauth link or QR code; import a Chrome or Bitwarden CSV.
• Android: turn on Autofill and the passkey provider in Settings, fill a Login into an app, save and use a passkey on a website in Chrome.
• Name a Legacy Contact, print the Legacy Sheet, and on the contact's Device open the held legacy with it.
• Run Grooming on a store with duplicates and older versions; merge a group, then Undo.
• Format text: underline, colours, highlight, a photo between paragraphs, a ring and an arrow, ||covered|| text.
Known
• Autofill and passkeys are not on the iPhone yet.
• Passkeys work in browsers only, not in other apps.
• A passkey saved while the app is open shows after the next sync or a restart.
• Restoring a Backup with Add brings Logins back without their passkeys.
```

## Play: listing

The live text, the same as in `fastlane/metadata/android/`, verbatim. Changed only through an accepted edit below.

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
Old Brain Fix is a note and reminder app for Android. A desktop app for Linux, Windows and macOS uses the same data. There is no account and no server; all data is stored on the user's own devices.

<b>Capture</b>
• Text, photo and voice Notes, opened from the + button, home-screen widgets, Quick Settings tiles, app shortcuts, or a hardware button where the phone allows assigning one.
• Content shared from other apps is saved as a Note.
• Print to Old Brain Fix from any app; the page comes in as a PDF.
• Each Note records the time of capture. Optional: the location (shown as a Named Place such as "Home" when one matches), the current calendar event and the connected Bluetooth device.
• Voice Notes are transcribed on the device with Whisper (English and German). The speech model (148 MB) is downloaded once, on request.
• Text in photos and screenshots is recognised on the device with RustO.
• Transcripts and recognised text are included in search.
• Any file can be attached to a Note; a PDF opens full screen, and its text is searched.

<b>Organising</b>
• New Notes are kept in Unsorted. A notification (Nudge) reports Unsorted Notes at a set interval; Quiet Hours suppress it at night.
• Notes are filed into Areas and Topics (two levels), each with a colour and an icon; tags nest, such as #life/health.
• Notes can be edited, amended and merged. Deleted items stay in the trash for 30 days.
• A Note can become a Checklist, a Shopping List whose items come back after a set number of days, weeks, months or years, a Tally with entries and charts, or a Session that picks Tallies. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.

<b>Routines and Reminders</b>
• Any Note can have Reminders (one time) and Routines (repeating by a recurrence rule, several times a day if needed). Heads-ups can warn ahead of time.
• Alarms ring at the exact minute, also on the lock screen, and are restored after a restart. This requires the "Alarms & reminders" permission.
• An alarm that is neither marked Done nor snoozed rings again at a set interval (Re-nag, default 10 minutes). Optionally, after a set number of repeats it is shown as a full-screen alarm with sound.
• The Agenda lists today's Routines and Reminders, missed ones and the number of Unsorted Notes. It is also available as a home-screen widget.
• Each Routine has a history with streak and adherence.
• Routines and Reminders can be written to a device calendar or exported as an ICS file.

<b>Sync and sharing</b>
• Phone and desktop sync directly over the local network (TLS, paired by QR code or typed code), through a shared folder such as Syncthing or Nextcloud (end-to-end encrypted), or through an encrypted file sent with any app.
• A single Area can be shared with another person. Other Areas are not shared.
• Your Profile unites all of your Devices. Your name, a unique code and an optional picture show on the Notes you share with others.
• A Note can be sent to another person as a file, together with its Routines and Reminders. The receiver can accept or decline it.
• Notes, Topics or whole Areas go to people as a Pack of copies, and to other apps as AXT files.

<b>Privacy and security</b>
• No account, no server, no analytics, no advertising.
• The app uses the network only for sync, the speech model download and Ask: your question and the Notes the AI model reads go to the provider you entered.
• Optional App Lock (PIN, fingerprint) and Area Locks. Capture and alarms keep working while locked.
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. Optionally, Android's backup to Google stores the encrypted Backup file and nothing else.

<b>Other</b>
• English and German. Light and dark theme. Text in three sizes.
• Free and open source, licensed under Apache-2.0 or MIT.
```

<!-- block id=play_full_de limit=4000 lang=de title="Vollständige Beschreibung, de-DE" where="Main store listing · b i u br count" -->
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für Android. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Es gibt kein Konto und keinen Server; alle Daten liegen auf den eigenen Geräten.

<b>Erfassen</b>
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, Widgets, Schnelleinstellungen, App-Verknüpfungen oder eine Hardwaretaste, wo das Telefon es erlaubt.
• Aus anderen Apps Geteiltes wird als Notiz gespeichert.
• Aus jeder App an Old Brain Fix drucken; die Seite kommt als PDF an.
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“, wenn einer passt), den laufenden Kalendertermin und das verbundene Bluetooth-Gerät.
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
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Wiederholungsregel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
• Alarme klingeln minutengenau, auch auf dem Sperrbildschirm, und werden nach einem Neustart wiederhergestellt. Dafür ist die Berechtigung „Wecker und Erinnerungen“ nötig.
• Ein Alarm, der weder erledigt noch verschoben wird, klingelt in festem Abstand erneut (Erneut erinnern, Standard 10 Minuten), optional nach einer einstellbaren Zahl von Wiederholungen als Vollbild-Alarm mit Ton.
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl der unsortierten Notizen. Sie gibt es auch als Widget.
• Jede Routine hat einen Verlauf mit Serie und Einhaltung.
• Routinen und Erinnerungen können in einen Gerätekalender geschrieben oder als ICS-Datei exportiert werden.

<b>Abgleich und Teilen</b>
• Telefon und Desktop gleichen sich direkt im lokalen Netz ab (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner wie Syncthing oder Nextcloud (Ende-zu-Ende-verschlüsselt) oder über eine verschlüsselte Datei, die eine beliebige App verschickt.
• Ein einzelner Bereich lässt sich mit einer anderen Person teilen, andere nicht.
• Dein Profil vereint alle deine Geräte. Name, eindeutiger Code und optionales Bild stehen an den Notizen, die du mit anderen teilst.
• Eine Notiz geht samt Routinen und Erinnerungen an eine Person, die sie annimmt oder ablehnt, oder als AXT-Datei an andere Apps.

<b>Datenschutz und Sicherheit</b>
• Kein Konto, kein Server, keine Analyse, keine Werbung.
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
• Optionale App-Sperre (PIN, Fingerabdruck) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die Android-Sicherung bei Google speichert optional nur die verschlüsselte Datei.

<b>Sonstiges</b>
• Deutsch und Englisch. Helles und dunkles Design. Text in drei Größen.
• Kostenlos und quelloffen (Apache-2.0 oder MIT).
```

<!-- block id=play_privacy_url limit=255 lang=en title="Privacy policy URL" where="Policy and programs · App content · Privacy policy" -->
```
https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
```

## App Store: listing

The text in `fastlane/metadata/ios/`, verbatim; the App Store still shows 0.5.1's description, without the lines 0.6.0 and 0.6.1 added to these files. Changed only through an accepted edit below.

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
• Encrypted Backups (Argon2id, XChaCha20-Poly1305) into a chosen folder, optionally weekly, with a printable Recovery Sheet. The iPhone's own backup leaves the app's data out.

Other
• English and German. Light and dark theme. Text in three sizes. iOS 26 or newer.
• Free and open source, licensed under Apache-2.0 or MIT.
```

<!-- block id=appstore_desc_de limit=4000 lang=de title="Beschreibung, Deutsch" where="Plain text" -->
```
Old Brain Fix ist eine Notiz- und Erinnerungs-App für iPhone und iPad. Eine Desktop-App für Linux, Windows und macOS nutzt dieselben Daten. Es gibt kein Konto und keinen Server; alle Daten liegen auf den eigenen Geräten.

Erfassen
• Text-, Foto- und Sprachnotizen, geöffnet über den +-Knopf, das Widget „Erfassen“ auf Start- und Sperrbildschirm oder die Steuerelemente im Kontrollzentrum für Sprache, Text und Foto.
• Aus anderen Apps geteilte Texte, Links und Bilder öffnen sich beim nächsten Start der App im Erfassen.
• Jede Notiz speichert den Zeitpunkt der Erfassung. Optional: den Ort (als benannter Ort wie „Zuhause“, wenn einer passt), den laufenden Kalendertermin und das Auto oder die Kopfhörer, über die der Ton läuft.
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
• Jede Notiz kann Erinnerungen (einmalig) und Routinen (wiederkehrend nach einer Wiederholungsregel, bei Bedarf mehrmals täglich) haben. Auf Wunsch mit Vorwarnungen.
• Sie kommen als zeitkritische Benachrichtigungen mit Erledigt und Später.
• Eine Benachrichtigung, die weder erledigt noch verschoben wird, kommt in festem Abstand wieder (Erneut erinnern, Standard 10 Minuten), optional klingelt sie nach einer einstellbaren Zahl von Wiederholungen als iPhone-Alarm, auch im Stummmodus und im Fokus.
• Die Agenda zeigt die Routinen und Erinnerungen des Tages, verpasste Termine und die Zahl der unsortierten Notizen. Sie ist auch ein Widget, dessen Kästchen sich ohne die App abhaken lassen.
• Jede Routine hat einen Verlauf mit Serie und Einhaltung.
• Die Agenda kann die Termine gewählter Kalender zeigen. Routinen und Erinnerungen können in einen Kalender geschrieben oder als ICS-Datei exportiert werden.

Abgleich und Teilen
• Deine Geräte gleichen sich direkt im lokalen Netz ab, solange die App offen ist (TLS, gekoppelt per QR-Code oder eingetippten Code), über einen geteilten Ordner in iCloud Drive oder Möbius Sync (Ende-zu-Ende-verschlüsselt) oder über eine verschlüsselte Datei, die eine beliebige App verschickt.
• Ein einzelner Bereich lässt sich mit einer anderen Person teilen, andere nicht.
• Eine Notiz kann samt Routinen und Erinnerungen als Datei an eine andere Person geschickt werden, die sie annimmt oder ablehnt.
• Notizen, Themen oder ganze Bereiche gehen als Paket mit Kopien an Menschen und als AXT-Dateien an andere Apps.

Datenschutz und Sicherheit
• Kein Konto, kein Server, keine Analyse, keine Werbung.
• Die App nutzt das Netzwerk nur für den Abgleich, den Download des Sprachmodells und Fragen: Deine Frage und die Notizen, die das KI-Modell liest, gehen an deinen eingetragenen Anbieter.
• Optionale App-Sperre (PIN, Face ID oder Touch ID) und Bereichssperren. Erfassen und Alarme gehen auch gesperrt.
• Verschlüsselte Sicherungen (Argon2id, XChaCha20-Poly1305) in einen gewählten Ordner, optional wöchentlich, mit einem druckbaren Wiederherstellungsblatt. Die iPhone-Datensicherung lässt die Daten der App aus.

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

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale, frames 1, 5 and 8 drawn anew for the Agenda bar, frame 4 for the Note editor's kind picker and Favourite switch. Feature graphic 1024 × 500, unchanged.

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

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale, frames 1, 5 and 8 drawn anew for the Agenda bar, frame 4 for the Note editor's kind picker and Favourite switch, frame 6 for the new buttons of All Routines and Reminders.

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
4. Store listing: replace phone screenshots 1, 4, 5, 8 and replace tablet screenshots 1, 4, 5, 8, in en-US and de-DE.
5. Store listing: paste the full descriptions en-US and de-DE from above; their Ask line changed, and nothing uploads them.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames 1, 4, 5, 6, 8 (iPhone 6.9″) and Replace iPad frames 1, 4, 5, 6, 8 (iPad 13″), in English and German.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
