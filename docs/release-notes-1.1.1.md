# Release notes 1.1.1

Paste source for the Google Play Console and App Store Connect: the release's What's new (the tag pipeline reads the `play_notes_en` and `play_notes_de` blocks, and the apps bundle them as the in-app "What's new in 1.1.1" Note), tester notes and both store listings. The changes themselves are in [CHANGELOG.md](../CHANGELOG.md).

## Summary

Version 1.1.1. Live: 1.0.1 on Google Play and on the App Store, read with `live.py` on 2026-12-11; 1.1.0 was tagged but never went live in either store. So every text here describes the `## [1.1.0]` and `## [1.1.1]` sections of the changelog against 1.0.1: everything the 1.1.0 record names, and from 1.1.1 a contact that is already a Person filling in its new details instead of a second Person, contacts imported once into the Area People without stalling the phone, Grooming looking only for the kinds ticked at its top, offering Persons with every field the same, holding at most 10 Notes about one subject and showing the next group at the top after Do it or Later, and a locked Area that locks again covering its page with Unlock. The 1.1.0 record's rules hold: desktop-only entries stay out, a Routine's own sound, the phone's contacts and saving a password from another app are Android only, named "Android" in the Play notes and kept out of every App Store text. The Play notes leave out the 1.1.0 lines on long Notes in pages, AXT and Notifications on this phone to fit 500 characters with the 1.1.1 changes. Listing: 1.1.1 makes no listing line untrue and brings nothing the listing names a list for; the blocks are 1.1.0's, with the edits the user accepted for 1.1.0, which neither store shows yet. Frames: 1.1.1 changes no page on a store frame; frame 4 (the Note editor, drawn anew for 1.1.0) is still to be uploaded, as no 1.1.0 went to the stores.

- [Play Kit](https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ)
- [App Store Kit](https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T)

<!-- store-kit
live_play: 1.0.1
live_appstore: 1.0.1
head: 1.1.1
sections: 1.1.0, 1.1.1
frames: none to regenerate; 4 (drawn for 1.1.0, never uploaded) to upload; the rest reused
-->

## Play: release notes

The same text is the in-app What's new Note on every platform.

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Internal testing release" -->
```
Added
• People: birthdays, contacts, vCards.
• Accounts: transactions, categories, statements.
• Relate to…, a Note's parts as one document, Split to own Note.
• Pasted and imported text keeps its format.
• Ask: a model per question, several chats.
• Android: a Routine's own sound; Save puts passwords into Logins.
Changed
• The editor's buttons fold onto a bar.
• Grooming looks only for the kinds you tick.
Fixed
• Contacts come in once, into People.
• An Area that locks again covers its page.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Internal testing release" -->
```
Neu
• Personen: Geburtstage, Kontakte, vCards.
• Konten: Buchungen, Kategorien, Auszüge.
• Beziehung zu …, Teile als Dokument, In eigene Notiz auslagern.
• Eingefügter und importierter Text behält Format.
• Fragen: Modell pro Frage, mehrere Unterhaltungen.
• Android: Ton je Routine; Speichern legt Passwörter in Zugänge.
Geändert
• Editorknöpfe in einer Leiste.
• Aufräumen sucht nur angehakte Arten.
Behoben
• Kontakte kommen einmal in Personen.
• Sperrt ein Bereich wieder, deckt er die Seite zu.
```

## App Store: What's New

<!-- block id=appstore_whatsnew_en limit=4000 lang=en title="What's New, English" where="Version information" -->
```
People: a Note can be a Person with names, birthday, phone numbers, emails and addresses, and Search finds it. A birthday reminds you every year by an all-day Routine on the Person. People come in from a shared contact or a vCard file and go out as vCard; a card that matches a Person adds its new numbers, addresses and details to it instead of making it again, and People go into the Area People. Met with someone… picks a Person or makes one, and the Person shows when you last met and how often.

Accounts: a Note can be an Account in one currency that keeps transactions and shows its balance and sums per category and month. Your own categories can be renamed, a payee's category fills in its next transactions, and bank statements come in from CAMT or CSV files, skipping transactions already there.

Relate to… links a Note to another as related, part of, about, met or follows, with a note, and both Notes show it. The parts of a Note show below it as one document, in an order you drag. Split to own Note makes marked text a Note of its own. A long Note reads in pages of about 25 lines, or whole with one switch.

Text pasted from Word, Teams or a web page, and text read out of Word, OpenDocument and PDF files, keeps its headings, bold, italic, lists, tables and links. The editor's buttons sit folded on a bar at the bottom, each group opening in place.

Ask picks the model for each question from those your provider offers, and keeps several chats: New chat starts an empty one, and Chats opens an earlier one.

Every record of an AXT file becomes a Note. An app you accept with Always take from this sender is not asked about again, and Take from an app nearby and Send to an app nearby… exchange records with another app on your local network through a QR code. AXT files from all your Devices carry one key, so other apps see you as one sender.

Grooming looks only for the kinds you tick at its top, Same content alone at first, each Device keeping its own ticks. It offers to delete empty Areas and Topics, offers Persons with every field the same, holds at most 10 Notes in a group about one subject, and after Do it or Later shows the next group at the top. File into… shows the Areas folded, the Note's own Area open. In Advanced, a Routine's Ring also holds its Re-nag and Escalation, and Packs and sent Notes carry each Routine's Ring.

Text read out of a PDF, photo or recording goes straight into the Note, also an empty one, and stays when the file is removed. Notifications on this phone, in Settings, lets the iPhone stay silent while your other Devices ring. Each Section has its own format button, and Merge into… joins only Notes that fit together. When a locked Area locks again while its page or one of its Notes is open, the page is covered by Unlock, and the text you typed stays.
```

<!-- block id=appstore_whatsnew_de limit=4000 lang=de title="Neue Funktionen, Deutsch" where="Version information" -->
```
Personen: Eine Notiz kann eine Person sein, mit Namen, Geburtstag, Telefonnummern, E-Mails und Adressen, und die Suche findet sie. Ein Geburtstag erinnert dich jedes Jahr mit einer ganztägigen Routine an der Person. Personen kommen aus einem geteilten Kontakt oder einer vCard-Datei herein und gehen als vCard hinaus; eine Karte, die zu einer Person passt, gibt ihr ihre neuen Nummern, Adressen und Angaben, statt sie neu anzulegen, und Personen kommen in den Bereich Personen. Treffen mit jemandem … wählt eine Person oder legt eine an, und die Person zeigt, wann ihr euch zuletzt getroffen habt und wie oft.

Konten: Eine Notiz kann ein Konto in einer Währung sein, das Buchungen hält und seinen Kontostand und Summen pro Kategorie und Monat zeigt. Deine eigenen Kategorien lassen sich umbenennen, die Kategorie eines Zahlungspartners füllt seine nächsten Buchungen aus, und Kontoauszüge kommen aus CAMT- oder CSV-Dateien herein, ohne schon vorhandene Buchungen doppelt.

Beziehung zu … verknüpft eine Notiz mit einer anderen, als „Hängt zusammen mit“, „Teil von“, „Über“, „Getroffen“ oder „Folgt auf“, mit einer Anmerkung, und beide Notizen zeigen es. Die Teile einer Notiz stehen unter ihr als ein Dokument, in einer Reihenfolge, die du ziehst. In eigene Notiz auslagern macht markierten Text zu einer eigenen Notiz. Eine lange Notiz liest sich in Seiten von etwa 25 Zeilen, oder mit einem Schalter als Ganze Notiz.

Text, der aus Word, Teams oder einer Webseite eingefügt wird, und Text aus Word-, OpenDocument- und PDF-Dateien behält Überschriften, Fett, Kursiv, Listen, Tabellen und Links. Die Knöpfe des Editors liegen eingeklappt in einer Leiste unten, und jede Gruppe öffnet sich an Ort und Stelle.

Fragen wählt das Modell für jede Frage aus denen, die dein Anbieter anbietet, und behält mehrere Unterhaltungen: Neue Unterhaltung beginnt eine leere, Unterhaltungen öffnet eine frühere wieder.

Jeder Eintrag einer AXT-Datei wird eine Notiz. Eine App, die du mit „Von diesem Absender immer übernehmen“ annimmst, wird nicht mehr gefragt, und „Von einer App in der Nähe übernehmen“ und „An eine App in der Nähe senden …“ tauschen Einträge mit einer anderen App im lokalen Netz per QR-Code aus. AXT-Dateien aller deiner Geräte tragen einen Schlüssel, sodass andere Apps dich als einen Absender sehen.

Aufräumen sucht nur nach den Arten, die oben angehakt sind, zuerst nur Gleicher Inhalt, und jedes Gerät behält seine eigenen Haken. Es bietet an, leere Bereiche und Themen zu löschen, bietet Personen mit lauter gleichen Feldern an, hält höchstens 10 Notizen in einer Gruppe über dieselbe Sache und zeigt nach Erledigen oder Später die nächste Gruppe oben. Ablegen in … zeigt die Bereiche eingeklappt, den Bereich der Notiz offen. In Erweitert hält das Klingeln einer Routine auch Erneut erinnern und Eskalation, und Pakete und gesendete Notizen tragen das Klingeln jeder Routine mit.

Text aus einem PDF, einem Foto oder einer Aufnahme kommt direkt in die Notiz, auch in eine leere, und bleibt, wenn die Datei entfernt wird. Benachrichtigungen auf diesem Handy, in den Einstellungen, lässt das iPhone still bleiben, während deine anderen Geräte klingeln. Jeder Abschnitt hat seinen eigenen Format-Knopf, und Zusammenführen mit … verbindet nur Notizen, die zusammenpassen. Sperrt ein Bereich wieder, während seine Seite oder eine seiner Notizen offen ist, deckt Entsperren die Seite zu, und dein getippter Text bleibt.
```

## Tester notes

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="TestFlight test information · Play internal track" -->
```
What to test
• Make a Note a Person with a birthday: an all-day Routine appears on it. Import a vCard file, and on Android the phone's contacts; export People as vCard.
• Make a Note an Account, add transactions with categories, then Import statement with a CAMT or CSV file twice: the second time adds nothing.
• Relate to… two Notes, make one Part of the other and drag the parts; mark text and Split to own Note. Open a long Note: it reads in pages.
• Paste text from Word or a web page, and attach a Word or PDF file: the formatting stays. Open the editor: its groups sit folded on the bar.
• Ask: pick a model from the provider's list, start a New chat, open an earlier one from Chats.
• Switch off Notifications on this phone in Settings ▸ Alarms: nothing rings here while other Devices ring. On Android, give a Routine a sound of its own, picked or recorded.
• On Android 9 or later, with Old Brain Fix as the Autofill service, sign in to an app or a web page and tap Save: after the fingerprint, the password goes into its Login, or into a new Login in Unsorted.
• Open Grooming: only Same content is ticked. Tick Junk and Empty places: it searches again and keeps the ticks. Tap Later or Do it on a group: the next group is at the top.
• Import the same vCard file twice, and on Android the phone's contacts twice: the second time makes no new Person, and a changed number goes into the Person. Imported People are in the Area People.
• Lock an Area, open one of its Notes and type, then leave the app for longer than the re-lock time: the editor is covered by Unlock; after the PIN the text is still there.
Known
• A Routine's own sound does not ring on the iPhone yet; it rings with its notification sound.
• Importing the phone's contacts is Android only.
• Saving a password from another app is Android only, from Android 9.
• A Heads-up already showing stays until dismissed after Notifications on this phone is switched off.
```

## Play: listing

The text in `fastlane/metadata/android/`, verbatim, with every accepted edit. Google Play still shows the text before the edits accepted for 0.7.0, 0.9.0, 1.0.0 and 1.0.1 (live.py on 2026-12-08); nothing uploads it, so the full descriptions are pasted. Changed only through an accepted edit below.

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

The text in `fastlane/metadata/ios/`, verbatim. The App Store's live English description is this text (live.py on 2026-12-08; the German one was not read); the submitting dispatch's `fastlane deliver` uploads the files. Changed only through an accepted edit below.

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

The eight edits of 1.1.0, all accepted then and still not shown by either store; 1.1.1 adds none, as it makes no listing line untrue and brings nothing the listing names a list for; the user agreed to no listing edit on 2026-12-11. For 1.1.0: one per changed listing line; the user accepted all eight. Saving a password from another app (obf-1263) is Android only, so only the Play descriptions name it; lengths with it: `play_full_en` 3995, `play_full_de` 3998. 1.1.0 makes no listing line untrue. It brings two kinds of Note a reader would look for, Person (obf-1241) and Account (obf-1245), so each description's line of kinds names them; on Google Play the Tally's "that picks Tallies" makes room. The German descriptions would pass 4000 characters, so each gets a shortening, its own edit. Lengths with every edit: `play_full_en` 3988, `play_full_de` 3991, `appstore_desc_en` 3995, `appstore_desc_de` 3989. Not proposed: a Routine's own sound (obf-1256, obf-1258; a line under Routines and Reminders would need a further cut in every Play description), the bank statement import (obf-1247) and Relations (obf-1237), which the listing names no list for.

<!-- edit block=play_full_en status=accepted -->
Changelog 1.1.0, Added: "A Note can be a Person with names, birthday, phone numbers, emails and addresses" (obf-1241) and "A Note can be an Account in one currency that keeps transactions" (obf-1245)
```
• A Note can become a Checklist, a Shopping List whose items come back after a set time, a Tally with entries and charts, or a Session that picks Tallies. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.
```
```
• A Note can become a Checklist, a Shopping List whose items come back after a set time, a Tally with charts, a Session, a Person or an Account. Its text can be formatted with headings, lists, tables, code blocks, boxes to tick and links that open other Notes and places in the app.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.1.0, Added: "A Note can be a Person …" (obf-1241) and "A Note can be an Account …" (obf-1245)
```
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste oder Einheit werden. Ihr Text lässt sich mit Überschriften, Listen, Tabellen und Statuskästchen formatieren.
```
```
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste, Einheit, Person oder Konto werden. Ihr Text lässt sich mit Überschriften, Listen, Tabellen und Statuskästchen formatieren.
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.1.0, Added: obf-1241 and obf-1245, the same line shortened to keep the description under 4000 characters for Person and Konto
```
Ihr Text lässt sich mit Überschriften, Listen, Tabellen und Statuskästchen formatieren.
```
```
Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.
```

<!-- edit block=appstore_desc_en status=accepted -->
Changelog 1.1.0, Added: "A Note can be a Person …" (obf-1241) and "A Note can be an Account …" (obf-1245)
```
• A Note can become a Checklist, a Shopping List whose items come back, a Tally or a Session. Its text can be formatted with headings, lists, tables, boxes to tick and links that open other Notes and places in the app.
```
```
• A Note can become a Checklist, a Shopping List whose items come back, a Tally, a Session, a Person or an Account. Its text can be formatted with headings, lists, tables, boxes to tick and links that open other Notes and places in the app.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.1.0, Added: "A Note can be a Person …" (obf-1241) and "A Note can be an Account …" (obf-1245)
```
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste oder Einheit werden. Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.
```
```
• Eine Notiz kann Checkliste, Einkaufsliste mit wiederkehrenden Zeilen, Strichliste, Einheit, Person oder Konto werden. Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.
```

<!-- edit block=appstore_desc_de status=accepted -->
Changelog 1.1.0, Added: obf-1241 and obf-1245, the same line shortened to keep the description under 4000 characters for Person and Konto
```
Ihr Text lässt sich mit Überschriften, Listen und Tabellen formatieren.
```
```
Ihr Text kennt Überschriften, Listen und Tabellen.
```

<!-- edit block=play_full_en status=accepted -->
Changelog 1.1.0, Added: "On Android, Save after a sign-in in another app or the browser puts the password into its Login or a new one" (obf-1263)
```
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill them into apps and the browser (Autofill).
```
```
• Logins keep passwords, one-time codes and, from Android 14, passkeys, and fill and save them in apps and the browser (Autofill).
```

<!-- edit block=play_full_de status=accepted -->
Changelog 1.1.0, Added: "On Android, Save after a sign-in in another app or the browser puts the password into its Login or a new one" (obf-1263)
```
• Zugänge: Passwörter, Einmalcodes und ab Android 14 Passkeys; Autofill in Apps und Browser.
```
```
• Zugänge: Passwörter, Einmalcodes, ab Android 14 Passkeys; Autofill, Speichern in Apps und Browser.
```

## Screenshots: Play

Phone 1080 × 1920 and 10-inch tablet 1440 × 2560 per locale. Frame 4 was drawn anew for 1.1.0: the Note editor's groups sit folded on a bar at the bottom (obf-1239); no store got it, so it is uploaded now. The others are reused: no 1.1.0 or 1.1.1 change reaches a page on them. Feature graphic 1024 × 500, unchanged.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/phoneScreenshots/1-agenda.png · play/de-DE/images/phoneScreenshots/1-agenda.png` | 1080 × 1920 | Agenda: today's Routines, two Frogs, the Unsorted banner, the folder, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |
| 2 | `play/en-US/images/phoneScreenshots/2-capture.png · play/de-DE/images/phoneScreenshots/2-capture.png` | 1080 × 1920 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `play/en-US/images/phoneScreenshots/3-diary.png · play/de-DE/images/phoneScreenshots/3-diary.png` | 1080 × 1920 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `play/en-US/images/phoneScreenshots/4-editor.png · play/de-DE/images/phoneScreenshots/4-editor.png` | 1080 × 1920 | Note editor: Undo, Redo and Find in the top bar, dated parts under tear lines, the groups folded on the bar at the bottom |
| 5 | `play/en-US/images/phoneScreenshots/5-fan.png · play/de-DE/images/phoneScreenshots/5-fan.png` | 1080 × 1920 | The Agenda's "+" fanned out under the bar's icons: Editor, File, Paste, Gallery, Photo, Voice, Text |
| 6 | `play/en-US/images/phoneScreenshots/6-alarm.png · play/de-DE/images/phoneScreenshots/6-alarm.png` | 1080 × 1920 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/phoneScreenshots/7-history.png · play/de-DE/images/phoneScreenshots/7-history.png` | 1080 × 1920 | Routine history with Streak and Adherence |
| 8 | `play/en-US/images/phoneScreenshots/8-dark.png · play/de-DE/images/phoneScreenshots/8-dark.png` | 1080 × 1920 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `play/en-US/images/tenInchScreenshots/1-agenda.png · play/de-DE/images/tenInchScreenshots/1-agenda.png` | 1440 × 2560 | The sidebar (Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its bar's icons without New Reminder and ⋮ |
| 2 | `play/en-US/images/tenInchScreenshots/2-capture.png · play/de-DE/images/tenInchScreenshots/2-capture.png` | 1440 × 2560 | The quick note over the sidebar layout |
| 3 | `play/en-US/images/tenInchScreenshots/3-diary.png · play/de-DE/images/tenInchScreenshots/3-diary.png` | 1440 × 2560 | An Area's diary of Note cards beside the sidebar |
| 4 | `play/en-US/images/tenInchScreenshots/4-editor.png · play/de-DE/images/tenInchScreenshots/4-editor.png` | 1440 × 2560 | The Note editor as a dialog over the list, its groups folded on the bar at the bottom |
| 5 | `play/en-US/images/tenInchScreenshots/5-fan.png · play/de-DE/images/tenInchScreenshots/5-fan.png` | 1440 × 2560 | The Agenda's "+" fanned out beside the sidebar, under the bar's icons |
| 6 | `play/en-US/images/tenInchScreenshots/6-alarm.png · play/de-DE/images/tenInchScreenshots/6-alarm.png` | 1440 × 2560 | Alarm ring screen with Done and Snooze |
| 7 | `play/en-US/images/tenInchScreenshots/7-history.png · play/de-DE/images/tenInchScreenshots/7-history.png` | 1440 × 2560 | Routine history beside the sidebar |
| 8 | `play/en-US/images/tenInchScreenshots/8-dark.png · play/de-DE/images/tenInchScreenshots/8-dark.png` | 1440 × 2560 | The sidebar layout in the dark theme, the bar's icons without ⋮ |

## Screenshots: App Store

iPhone 6.9″ 1320 × 2868 and iPad 13″ 2064 × 2752 per locale. Frame 4 was drawn anew for 1.1.0: the Note editor's groups sit folded on a bar at the bottom (obf-1239); no store got it, so it is uploaded now. The others are reused: no 1.1.0 or 1.1.1 change reaches a page on them.

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/1-agenda.png` | 1320 × 2868 | Agenda: today's Routines, two Frogs, the Unsorted banner, the folder, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/2-capture.png` | 1320 × 2868 | The quick note: its text at the top, "Remind me to sort it in" 10 min, 30 min, 1 h, and Open in the editor |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/3-diary.png` | 1320 × 2868 | An Area's diary of Note cards in full, the search field on its own band, added parts under tear lines, Select in the bar and the pencil on each card |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/4-editor.png` | 1320 × 2868 | Note editor: Undo, Redo and Find in the top bar, dated parts under tear lines, the groups folded on the bar at the bottom |
| 5 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/5-fan.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/5-fan.png` | 1320 × 2868 | The Agenda's "+" fanned out under the bar's icons: Editor, File, Paste, Gallery, Photo, Voice, Text |
| 6 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/6-routines.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/6-routines.png` | 1320 × 2868 | All Routines and Reminders with New Routine or Reminder and New Session in the bar, the Cupertino back arrow |
| 7 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/7-history.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/7-history.png` | 1320 × 2868 | Routine history with Streak and Adherence |
| 8 | `../../fastlane/metadata/ios/en-US/screenshots/iphone-6.9/8-dark.png · ../../fastlane/metadata/ios/de-DE/screenshots/iphone-6.9/8-dark.png` | 1320 × 2868 | Agenda in the dark theme, scrolled to the rest of the week, the bar's icons: Areas, All Routines, Month calendar, Quiet today, Running, Profile, no ⋮ |

| # | Files | Size | What is on it |
|---|---|---|---|
| 1 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/1-agenda.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/1-agenda.png` | 2064 × 2752 | The sidebar (Agenda, Unsorted, All Notes, Frogs, the Areas, Tags, Trash) beside the Agenda, its bar's icons without New Reminder and ⋮ |
| 2 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/2-capture.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/2-capture.png` | 2064 × 2752 | The quick note over the sidebar layout |
| 3 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/3-diary.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/3-diary.png` | 2064 × 2752 | An Area's diary of Note cards beside the sidebar |
| 4 | `../../fastlane/metadata/ios/en-US/screenshots/ipad-13/4-editor.png · ../../fastlane/metadata/ios/de-DE/screenshots/ipad-13/4-editor.png` | 2064 × 2752 | The Note editor as a dialog over the list, its groups folded on the bar at the bottom |

## Play Console, in order

1. Testing, Internal testing: the tag pipeline uploads the AAB; open the new release.
2. Release notes: en-US and de-DE from above, inside the language tags the console shows.
3. Next, then review, then Start rollout to Internal testing, then promote.
4. Store listing: paste the full descriptions en-US and de-DE from above; Google Play still shows the text before the edits accepted for 0.7.0, 0.9.0, 1.0.0, 1.0.1 and 1.1.0, and nothing uploads them.
5. Store listing: replace phone screenshots none and replace tablet screenshots none, as 1.1.1 changes no frame; where the console still shows the 1.0.1 editor frame, take frame 4 from above, drawn for 1.1.0.

## App Store Connect, in order

1. The tag pipeline uploads the build to TestFlight; try it on an iPhone and an iPad, and the tester notes above go into Test Information.
2. The What's New above is in `fastlane/metadata/ios/en-US/release_notes.txt` and `fastlane/metadata/ios/de-DE/release_notes.txt` (written by `tool/store_release.py appstore`).
3. Replace frames none (iPhone 6.9″) and Replace iPad frames none (iPad 13″), as 1.1.1 changes no frame; where App Store Connect still shows the 1.0.1 editor frame, take frame 4 from above, drawn for 1.1.0, as `deliver` skips the screenshots.
4. Submit with Actions, Release, Run workflow: the tag, publish on, submit_app_store on. `fastlane deliver` uploads the listing and What's New from `fastlane/metadata/ios/`, and submits the build that run uploads.
5. After approval, release the version by hand.
